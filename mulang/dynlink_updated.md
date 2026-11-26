# Loader-resolved undefined symbols in shared objects

*Implementation spec for muvm. Self-contained: IR → assembly → object →
linker. No external context needed.*

## 1. Problem

A shared object (`.so` / `.dll` / `.dylib`) must be able to reference
symbols that **do not exist at link time**. The dynamic loader resolves
them at load from the global scope: the host executable's exports,
already-loaded libraries, system libraries. No `DT_NEEDED` entry is
added — this is ordinary C semantics: a `.so` calling `printf` does not
link libc, the loader binds it.

Today the x86 linker cannot produce this:

- strong undefineds (`STB_GLOBAL` + `SHN_UNDEF`) are a hard error in
  `resolveSyms` (`linker/x86/resolve.crl`);
- weak undefineds silently resolve to absolute 0 — useless for real
  dependencies.

## 2. Mechanism overview

```
IR:   extern "dyn" "sym"(args) -> ret;        // externLib == "dyn"
  │
ASM:  .globl sym
      .type  sym, @function                    // never .weak, default vis
  │
OBJ:  SYM GLOBAL UND FUNC  sym                // ordinary strong undef
  │
LINK: Config.allowDynUndef = true
      resolveSyms: unresolved strong undefs -> GlobalDef{SHN_UNDEF,
                     STB_GLOBAL, isDynUndef=true}  (not an error)
      emit: .dynsym UND GLOBAL entries; no address, not an export
      relocs: calls -> PLT + JUMP_SLOT; data -> GOT + GLOB_DAT
```

Result: `readelf -sW out.so` shows `UND GLOBAL DEFAULT` for the symbol,
`readelf -d` shows no new `DT_NEEDED`, `readelf -r` shows the dynamic
relocations. At runtime the loader binds it or fails loudly at `dlopen`.

## 3. IR contract

`IrFunc` already has `isExtern`, `externLib`, `externSym`; the text form
`extern "lib" "sym"(args) -> ret;` round-trips through
`text/irParser.crl` (~L2570) and `text/irPrinter.crl` (~L1504).

Reserve the pseudo-library name **`"dyn"`**:

```llvm
extern "dyn" "host_provide_fn"(i64, ptr) -> i64;
extern "dyn" "engine_callback"() -> void;
```

- `externLib == "dyn"` ⇒ loader-resolved; `externSym` (or the bare
  function name when `externSym` is empty) is the dynamic symbol name.
- `externLib` naming a real file keeps the existing `DT_NEEDED` meaning.
- `externLib == ""` keeps the raw-name C-ABI import meaning.
- The parser accepts arbitrary lib strings already — `"dyn"` needs no
  grammar change. Add a named constant (e.g. `EXTERN_LIB_DYN`) in
  `irtypes`/`muvm.crl` so producers and consumers share it.
- `extern "dyn"` combined with a function body is meaningless — handle
  consistently with `isExtern`+body today (reject or ignore).
- `IrGlobal` has `isExtern` but **no** `externLib`/`externSym` fields.
  Data objects need the same marker eventually — add the fields plus an
  IR syntax (proposal: `global dyn @name ...;`) as a follow-up; v1 scope
  is functions.

## 4. Assembly emission (`target/fast`)

Extern decls emit no code of their own today — call sites just reference
the symbol name and the assembler materializes the undefined symbol
(`target/fast/x86_64.crl` L1680: `isExtern → return ""`).

For `externLib == "dyn"` decls, emit explicit binding directives:

```asm
.globl host_provide_fn
.type  host_provide_fn, @function
```

- x86: `.globl` + `.type name, @function` — both already in the
  assembler directive table (`assembly/x86/x86_64.crl` ~L2292–2313).
- arm64: emit the a64 assembler's equivalents (verify `.globl`/`.type`
  exist in its directive table; add if missing).
- **Never `.weak`** — weak undefs resolve to 0 in the linker.
- Default visibility only — no `.hidden`/`.protected`/`.internal`; the
  symbol must stay interposable so the loader can bind it.
- Emitting the directives even when the symbol is unreferenced is fine —
  it just records the dependency.

## 5. Assembler / object layer — verify, likely no work

`assembly/x86/obj.crl` L864: `bind = weak ? STB_WEAK : (global || !defined)
? STB_GLOBAL : STB_LOCAL` — an undefined symbol is **STB_GLOBAL by
default**. `.globl name` with no definition produces
`STB_GLOBAL/STT_FUNC/SHN_UNDEF`.

Confirm the same for the arm64 object writer, then move on. The object
contract is simply *an ordinary strong undefined global symbol*.

## 6. Linker (`linker/x86/`)

### 6.1 Config

Add an opt-in flag on `Config` (suggest `allowDynUndef`, default `false`).
Leaving strong symbols unresolved is only meaningful on request — do not
imply it from `outFmt`. Callers producing shared objects set it; callers
producing executables may also set it (executables can carry
loader-resolved undefs too — resolved from libraries they link).

### 6.2 Resolution (`resolve.crl`)

`resolveSyms` collects strong `SHN_UNDEF`s into `undefs` and errors on
leftovers. With the flag set, leftovers become `GlobalDef`s:

```
name       = symbol name
shndx      = SHN_UNDEF
bind       = STB_GLOBAL
type       = carry sym->type (STT_FUNC for calls, STT_OBJECT for data)
isDynUndef = true        // NEW — distinct from isImport
                        // (isImport = synthesized PE import thunk)
value/size = 0 / 0
```

Weak-undef→0 behavior stays untouched — dynlink never emits weak syms.

### 6.3 Dynamic symbol table (`emit.crl`)

`.dynsym` already writes `shndx == SHN_UNDEF → 0` for `isImport`
(~L156). Extend to `isDynUndef`: UND GLOBAL DEFAULT entries participate
in `.hash`/`.gnu.hash`, `DT_SYMTAB`, `DT_STRTAB` like defined exports,
but get **no address** and are **not** counted as exports.

### 6.4 Relocations (`layout.crl` / `reloc.crl` / `applyRels`)

References against dyn-undefs need *dynamic* relocations:

- **calls** (`R_X86_64_PC32`/`PLT32` vs the undef): allocate a PLT entry,
  point the call at it, emit `R_X86_64_JUMP_SLOT` (ELF64) /
  `JMP_SLOT` (PE) against the dynsym index.
- **data refs**: allocate a GOT slot, emit `R_X86_64_GLOB_DAT` (ELF64);
  PE via the existing import-address-table path.
- `defAddress`/`localAddress` must never be asked for a dyn-undef
  address — route through the PLT/GOT allocator.
- Existing `DT_JMPREL`, `DT_PLTRELSZ`, `DT_PLTGOT`, `DT_RELA`,
  `DT_RELASZ` bookkeeping covers the dyn formats — dyn-undef relocs slot
  into the same tables.
- Model on the `isImport`/`iatAddr` machinery — generalize it rather
  than duplicating a parallel path.

Mach-O/arm64: same design (`LC_DYLD_INFO` bind opcodes, `__stubs`/`__got`)
— after x86 proves it, sharing `Config`.

## 7. Acceptance test

```bash
# object:   readelf -s  shows  UND GLOBAL DEFAULT FUNC  host_provide_fn
# .so:      readelf -sW out.so | grep host_provide_fn   -> UND GLOBAL DEFAULT
#           readelf -dW out.so  -> no DT_NEEDED for a provider
#           readelf -rW out.so  -> JUMP_SLOT/GLOB_DAT referencing it
#           nm -D out.so        -> host_provide_fn shows U
# runtime:  host exports the symbol; dlopen binds it. Absent symbol ->
#           loader error at dlopen (loud, early — desired).
```

Add a `linktool`-style test or unit test asserting the `.dynsym`/reloc
layout. `asmtool`-level test: `extern "dyn"` decl → object with the UND
GLOBAL symbol.

## 8. Deliverables

1. Implementation: x86 ELF-dyn first, PE-dll second, exe opt-in third;
   arm64 when its port lands.
2. Documentation of the **final** names — the Config flag, the IR
   sentinel constant, the IR text form, emitted directives — appended to
   this file or a sibling doc.

# Dynamic-link (loader-resolved) symbols — implementation spec

*Spec for the muvm-side machinery. Written for an agent working in
`coral/lib/muvm` — no Mu-language knowledge required. Once implemented,
this document (updated with the final names) is the reference; the Mu
compiler side only needs to emit the IR form described in §2.*

## 1. Goal

A shared object (`.so` / `.dll` / `.dylib`) may reference symbols that do
not exist at link time. The dynamic loader resolves them at load/startup
from the **global scope**: the host executable's exports, already-loaded
libraries, system libraries. No `DT_NEEDED` entry is added — this is
"weak coupling by symbol name", exactly what C does when a `.so` calls
`printf` without linking libc directly.

Use case: a scripting-language runtime (`__mu_trap`, `__mu_malloc`,
logging intrinsics, string builtins) that the **host process** implements
and exports. The generated `.so` must bind to those symbols at load.

Contrast with the two existing mechanisms:

| mechanism | object symbol | link result |
|---|---|---|
| defined global | GLOBAL DEF | normal |
| `extern "lib.so" "sym"` | GLOBAL UND | `DT_NEEDED` on lib.so (link-time import) |
| **dynlink (this doc)** | **GLOBAL UND** | **stays UND in `.dynsym`; loader resolves** |

Weak undefineds (`STB_WEAK` + `SHN_UNDEF`) are **not** this: the current
x86 linker maps them to absolute 0 (`resolve.crl`, "Undefined weak
references resolve to 0"). Dynlink symbols must be **strong** undefineds
that the linker deliberately leaves unresolved in shared output.

## 2. IR contract

`IrFunc` already carries `isExtern`, `externLib`, `externSym`; the IR
text syntax `extern "lib" "sym"(args) -> ret;` parses and prints
(`text/irParser.crl` ~L2570, `text/irPrinter.crl` ~L1504).

Reserve the pseudo-library name **`"dyn"`**:

```llvm
extern "dyn" "__mu_trap"(i64, i64, i64, ptr, i64, ptr) -> void;
```

Semantics: `externLib == "dyn"` ⇒ *loader-resolved*; `externSym` (or the
bare func name when `externSym` is empty) is the dynamic symbol name.
`externLib` naming a real file keeps today's `DT_NEEDED` meaning.
`externLib == ""` keeps the raw-name C-ABI import meaning.

Notes for implementation:

- The parser currently accepts any lib string — `"dyn"` needs no grammar
  change. Add a named constant (e.g. `EXTERN_LIB_DYN` in `irtypes` or
  `muvm.crl`) so producers/consumers don't hard-code the literal.
- `IrGlobal` has `isExtern` but **no** `externLib`/`externSym` fields.
  Data objects (lookup tables, string blobs) need the same marker —
  add the two fields plus an IR syntax (proposal: `global dyn @name ...;`,
  your call) when implementing; functions are the v1 scope.
- `extern "dyn"` on a function **with a body** is meaningless — reject or
  ignore consistently with how `isExtern`+body is handled today.

## 3. Assembly emission (`target/fast`)

Extern decls currently emit **no** asm of their own — calls just
reference the symbol name and the assembler materializes an undefined
symbol (`target/fast/x86_64.crl` L1680: `isExtern → return ""`).

For `externLib == "dyn"` decls, emit explicit binding directives so the
object symbol is well-formed regardless of which references exist:

```asm
.globl __mu_trap
.type  __mu_trap, @function
```

- x86: `.globl` + `.type name, @function` (assembler supports both —
  `assembly/x86/x86_64.crl` directive table ~L2292–2313).
- arm64: equivalent directives in the a64 assembler (check its directive
  table for `.globl`/`.type` support; add if missing).
- **Never** emit `.weak` for dyn externs — weak undefs resolve to 0 in
  the linker (see §1).
- Visibility: default (do not emit `.hidden`/`.protected`) — the symbol
  must be interposable/preemptible so the loader can bind it.

If the decl is never referenced, `.globl` alone still produces the UND
symbol entry — that is fine and desirable (it documents the dependency).

## 4. Assembler / object layer — likely no work

`assembly/x86/obj.crl` L864 already computes binding as
`weak ? STB_WEAK : (global || !defined) ? STB_GLOBAL : STB_LOCAL` — an
undefined symbol is **STB_GLOBAL by default**. `.globl name` with no
definition yields `STB_GLOBAL/STT_FUNC/SHN_UNDEF` (with `.type`).

Verify (don't assume) for both x86 and arm64 object writers, then move
on. The object-level contract is simply: *an ordinary strong undefined
global function symbol* — nothing exotic.

## 5. Linker — the actual work

`linker/x86/link.crl` `Config` + `resolve.crl` + `emit.crl` +
`layout.crl`/`reloc.crl`.

### 5.1 Config

Add an explicit opt-in flag (name it what fits the codebase, e.g.
`allowDynUndef` / `sharedUndefs`), default `false`. Rationale: leaving
strong symbols unresolved is only meaningful for shared-object output —
callers must ask for it. `muc`/the Mu driver sets it for
`FMT_ELF_DYN`/`FMT_PE_DLL`/`FMT_MACHO_DYLIB` (and may set it for EXE
formats too — executables can also carry loader-resolved undefs; make it
the caller's choice, not implied by `outFmt`).

### 5.2 Resolution (`resolve.crl`)

`resolveSyms` currently collects every strong `SHN_UNDEF` into `undefs`
and errors if any remain after `defs`/`imps`/`shared` matching. With the
flag set, leftovers become `GlobalDef`s instead of an error:

```
name      = symbol name
shndx     = SHN_UNDEF
bind      = STB_GLOBAL
isDynUndef= true        // NEW marker — distinct from isImport
                        // (isImport = synthesized PE import thunk)
value/size/type        = 0 / 0 / STT_FUNC-or-0 (carry sym->type)
```

The existing "undefined weak → 0" rule is untouched — dynlink never
produces weak symbols (§3).

### 5.3 Dynamic symbol table (`emit.crl`)

`.dynsym` already has the `shndx == SHN_UNDEF → 0` write path used for
`isImport` (emit.crl ~L156). Extend the same treatment to `isDynUndef`:
UND GLOBAL DEFAULT entries participate in `.hash`/`.gnu.hash`,
`DT_SYMTAB`, `DT_STRTAB` exactly like defined exports. They must **not**
be counted as defined exports or given addresses.

### 5.4 Relocations (`layout.crl` / `reloc.crl` / `applyRels`)

This is the subtle part — a call/data reference against an unresolved
dynamic symbol needs a *dynamic* relocation, not a static address:

- **Function calls** (`R_X86_64_PC32`/`PLT32` against the undef):
  allocate a **PLT entry**; the call targets the PLT; emit
  `R_X86_64_JUMP_SLOT` (ELF64) / `JMP_SLOT` (PE) against the dynsym
  index. Model on the existing `isImport`/`iatAddr` path — generalize
  it, don't duplicate.
- **Data references** (mov/lea against the undef): allocate a **GOT
  slot**; emit `R_X86_64_GLOB_DAT` (ELF64). PE equivalent via the import
  address table path already present.
- `defAddress`/`localAddress` in `layout.crl` must not be asked for an
  address of a dyn-undef — route through the PLT/GOT allocator instead.
- `DT_JMPREL`, `DT_PLTRELSZ`, `DT_PLTGOT`, `DT_RELA`, `DT_RELASZ`,
  `DT_RELACOUNT`-style bookkeeping already exists for the dyn formats —
  dyn-undef relocs slot into the same tables.

Mach-O/arm64: same shape (`LC_DYLD_INFO` bind opcodes, `__stubs`/
`__got`); implement after x86 proves the design, sharing `Config`.

### 5.5 What "correct" looks like

```bash
# object: readelf -s shows  UND GLOBAL DEFAULT FUNC __mu_trap
# linked .so:
readelf -sW libfoo.so | grep __mu_trap   # UND GLOBAL DEFAULT
readelf -dW libfoo.so                    # no DT_NEEDED for the provider
readelf -rW libfoo.so                    # JUMP_SLOT/GLOB_DAT vs __mu_trap
nm -D libfoo.so                          # __mu_trap shows as U
# runtime: host exports __mu_trap; dlopen() binds it. Missing symbol
# → loader error at dlopen, loud and early.
```

## 6. Deliverables

1. Implementation on x86 (ELF dyn first; PE-dll second; exe opt-in
   third), arm64 when the port lands.
2. A short usage doc next to this one (or a saection here) recording the
   **final** names: the Config flag, the IR sentinel constant, the IR
   text form, and any assembler directives emitted.
3. A `linktool`-style test or unit test producing a `.so` with a known
   undefined symbol and asserting the `.dynsym`/reloc layout above.

The Mu compiler side (separate repo) will then emit
`extern "dyn" "<sym>"(...)` declarations for its runtime intrinsics —
nothing else needed from it.

---

# Implementation status — IR + assembly side (done)

## Final names

- **IR sentinel**: `EXTERN_LIB_DYN` — `pub const str` in
  `lib/muvm/base/irtypes.crl`, value `"dyn"`.
- **IR text form**: `func @name(args) ret extern "dyn" "sym";`
  (`externSym`, or the bare func name when `externSym` is empty, is the
  dynamic symbol name). **Two strings are required** — the single-string
  form `extern "dyn"` parses as *symbol* `"dyn"` with the default lib,
  not as the dyn lib marker.
- **Parser fix (this change)**: the two-string form previously discarded
  the second string (`externSym` was always the func name). It now sets
  `externLib = first`, `externSym = second` as documented. This also
  fixes `extern "lib.so" "real_sym"` for the DT_NEEDED path.
- **Asm directives emitted** (x86 + arm64, ELF and COFF asm):
  ```asm
      .globl <sym>
      .type  <sym>, @function
  ```
  emitted once per `externLib == "dyn"` func at module top, where `<sym>`
  is `externSym` (fallback `base.name`). Never `.weak`, default
  visibility. All symbol references (call, `leaq`/`adrp+add` address-of,
  `.quad` in const data) now emit `externSym` via `asmSymName()` in
  `target/fast/x86_64.crl` and `target/fast/arm64.crl` — previously they
  emitted the IR func name, which broke any `externSym != name`.
- **wasm32**: no special-casing — `extern "dyn" "sym"` emits
  `(import "dyn" "sym" (func ...))`. Every wasm import is host-resolved,
  so dynlink semantics hold under module name `"dyn"`.

## Verified

- `readelf -sW` on assembled objects (x86 ELF + arm64 ELF): dyn externs
  appear as `FUNC GLOBAL DEFAULT UND <sym>` — exactly the object contract.
- `--emit-ir` round-trips `extern "dyn" "real_host_sym"` and
  `extern "libc.so.6" "printf"` byte-identically.
- Suite: `run.sh` 232/0, `run_module.sh`, `run_checks.sh` green.

# Remaining work — assembler + linker (spec for the next implementer)

## Object layer: nothing needed (verified)

`assembly/x86/obj.crl` and `assembly/arm64/obj.crl` already emit
`STB_GLOBAL/STT_FUNC/SHN_UNDEF` for `.globl name` + `.type name,
@function` with no definition. No assembler changes required for v1.

## x86 assembler: one gap for v2 (data externs)

`sym@GOTPCREL(%rip)` is accepted syntactically but `stripAt()` removes
the `@`-suffix and emits a plain `RelPc32` — there is **no GOTPCREL
reloc kind**. Calls are unaffected (`call sym` → `RelPlt32` →
`R_X86_64_PLT32`). Only needed when `IrGlobal` externs (data objects)
arrive; add an `AsmRelocKind::RelGotPCREL` → `R_X86_64_GOTPCREL` then.

## Linker (`linker/x86/`) — the actual remaining work

1. `Config.allowDynUndef` (default false) on `Config` in `link.crl`.
2. `resolveSyms` (`resolve.crl`): with the flag, unresolved strong
   `SHN_UNDEF`s become `GlobalDef { shndx=SHN_UNDEF, bind=STB_GLOBAL,
   type=sym->type, isDynUndef=true, value=0, size=0 }` instead of erroring.
   Add the `isDynUndef` field next to `isImport`.
3. **Canonical-PLT simplification for v1**: since only *functions* are
   dyn-undefs in v1, every reloc against one (`PLT32`, `PC32`, `ABS64`)
   can resolve to the **PLT stub address**:
   - `PLT32`/`PC32` → `S + A - P` with S = stub vaddr (call and
     address-of both work — func ptr = PLT is canonical).
   - `ABS64` → write stub vaddr + `RELATIVE` fixup (PLT is in-DSO, slides
     correctly). `ABS32`/`32S` against a stub may not fit — reject or
     require GOT (v2).
   - No GOT/GLOB_DAT needed in v1. Add it when `IrGlobal` externs land.
4. `FMT_ELF_DYN` currently has **no PLT/GOT/.rela.plt at all** — only
   `.dynsym`/`.hash`/`.rela.dyn` (RELATIVE). Needed additions, modeled
   on the `elfDynExe` path (`layout.crl` L706–766, `emit.crl`
   `_writeDynExeTables`/`_writeDynExeStubs`):
   - `.plt` (nDynUndef × 16 bytes) appended to `.text`;
     `.got.plt` (nDynUndef × 8) in the RW segment;
     `.rela.plt` (nDynUndef × 24) in `.rodata`.
   - `JUMP_SLOT` entries: `r_offset` = GOT slot vaddr,
     `r_info` = `(dynsymIndex << 32) | R_X86_64_JUMP_SLOT`, addend 0.
   - dynsym index = position in `defs` order + 1 (the `_writeDynTables`
     layout already writes defs at `i+1`).
   - `.dynamic` gains `DT_PLTGOT`, `DT_JMPREL`, `DT_PLTRELSZ`,
     `DT_PLTREL=DT_RELA` (nDt 9 → 13).
   - Section headers: `.plt`, `.got.plt`, `.rela.plt` (shstrtab names
     already exist for the dyn-exe path).
   - PLT stub bytes: `ff 25 <disp32>` (`jmp *got_slot(%rip)`) — same as
     `_writeDynExeStubs`; GOT slots pre-filled with `plt+6` push-reloc
     trampoline or lazy-binding stub per BIND_NOW choice (dyn-exe path
     uses `DT_BIND_NOW`; .so can too for v1).
5. `_writeDynTables` (`emit.crl` ~L144): `isDynUndef` defs get
   `shndx = 0`, `value = 0`, `size = 0` — **skip `defAddress`** for them
   (it would fail/misresolve). They already participate in `.hash`
   automatically since it iterates all defs.
6. `reloc.crl`: when `findDef` returns an `isDynUndef` def, resolve S to
   the assigned PLT stub vaddr (store it on the `GlobalDef`, e.g.
   `def->value = pltStubAddr` during layout, mirroring `iatAddr`) and
   record the JUMP_SLOT. `defAddress` callers must route dyn-undefs to
   the PLT address, never a section address.
7. Exe opt-in: `FMT_ELF_EXE` + `allowDynUndef` can reuse the same PLT
   machinery (elfDynExe path already has PLT/GOT for `imps`) — treat
   dyn-undefs like import recs with no `DT_NEEDED`.
8. PE-dll: later — COFF use-record/`__imp_` path or the existing
   `isImport` thunk machinery.

## Acceptance (linker side)

```bash
readelf -sW out.so | grep real_host_sym   # UND GLOBAL DEFAULT FUNC
readelf -dW out.so                        # no DT_NEEDED for provider
readelf -rW out.so                        # JUMP_SLOT -> real_host_sym
nm -D out.so                              # real_host_sym shows U
# runtime: host exports it; dlopen binds. Missing -> loud dlopen error.
```
win64 style inconsistency (intentional): defined funcs on win64 emit .def name; .scl 2; .type 32; .endef — but .def isn't even in this assembler's directive table (dead text). My dyn externs emit .type @function unconditionally, which the assembler does parse → real ComplexType: Function in COFF. Functionally better; just not byte-identical convention. will be fixed later.

---

# Implementation status — x86 ELF linker (done)

## Final names

- **Config flag**: `Config.allowDynUndef` (`linker/x86/link.crl`),
  default `false`, set by the caller — not implied by `outFmt`.
- **Object marker**: `GlobalDef.isDynUndef` (`linker/x86/resolve.crl`),
  sibling to `isImport`.
- **IR side** (unchanged): `EXTERN_LIB_DYN` = `"dyn"` in
  `lib/muvm/base/irtypes.crl`; text form
  `func @name(args) ret extern "dyn" "sym";` (two strings required).

## What the linker does (x86-64, `FMT_ELF_DYN` only)

- `resolveSyms(..., allowDynUndef, ...)`: unresolved **strong**
  `SHN_UNDEF`s become `GlobalDef { shndx=SHN_UNDEF, bind=STB_GLOBAL,
  type=sym->type, isDynUndef=true }` instead of erroring. Weak-undef→0
  and script-symbol/`imps` precedence are unchanged; a real definition
  or archive member anywhere still wins.
- Any other `outFmt` + `isDynUndef` defs → hard error
  ("only supported for ELF shared object output"); i386 → hard error
  (i386 PLT needs absolute addressing that cannot slide).
- Layout (`linker/x86/layout.crl`): `.plt` = nDynUndef × 16 appended to
  `.text`; `.got.plt` = nDynUndef × 8 inside `.data` (`L->gotOff`);
  `.rela.plt` = nDynUndef × 24 after `.rela.dyn` in `.rodata`
  (`L->jmpRelOff`/`jmpRelSize`). `.dynamic` grows 9 → 14 entries:
  adds `DT_PLTGOT`, `DT_JMPREL`, `DT_PLTRELSZ`, `DT_PLTREL=DT_RELA`,
  `DT_BIND_NOW`.
- Canonical-PLT simplification (v1, functions only): `def->value` =
  PLT stub vaddr, `def->iatAddr` = GOT slot vaddr, assigned post-layout.
  `defAddress` returns the stub for `isDynUndef`, so `PC32`/`PLT32`
  (S+A−P) and `ABS64` (S+A + `RELATIVE` fixup, already counted by
  `_countAbs`) all work unchanged. `ABS32`/`32S` still error
  ("cannot slide") — GLOB_DAT/GOT data refs are the v2 item.
- Emit (`linker/x86/emit.crl`): `.dynsym` gets `UND GLOBAL DEFAULT
  <type>` entries (index = defs position + 1, shared with `.hash`);
  `.rela.plt` gets `R_X86_64_JUMP_SLOT` (r_offset = GOT slot vaddr,
  addend 0); PLT stubs are `ff 25 <disp32>` `jmp *got(%rip)` with
  zeroed GOT slots (safe under `DT_BIND_NOW`). `.symtab` writes the
  undef with `shndx=0, value=0`.

## Verified

- `readelf -sW out.so`: `FUNC GLOBAL DEFAULT UND <sym>` in `.dynsym`
  and `.symtab`; `nm -D` shows `U`.
- `readelf -dW`: `DT_PLTGOT/DT_JMPREL/DT_PLTRELSZ/DT_PLTREL/
  DT_BIND_NOW`, **no `DT_NEEDED`** for the provider.
- `readelf -rW`: `R_X86_64_JUMP_SLOT` per dyn-undef;
  `.quad sym` data refs → `R_X86_64_RELATIVE` with addend = PLT stub.
- Runtime: host compiled `-rdynamic` exporting the symbol;
  `dlopen(RTLD_NOW)` + `dlsym` + call returns correctly; absent
  symbol → loud `dlopen` error. Two-undef ordering verified.
- Regression: plain `.so` (no undefs) emits no `.plt`/`.rela.plt`;
  exe link unaffected; `--dyn-undef` without `--shared` errors.

## Remaining

- Exe opt-in (`FMT_ELF_EXE` + flag → reuse `elfDynExe` PLT machinery).
- PE-dll path (COFF `__imp_`/use records).
- arm64 linker port (`linker/arm64/` — same design, Mach-O bind
  opcodes for `FMT_MACHO_DYLIB`).
- v2 data externs: `IrGlobal` `externLib`/`externSym` fields +
  `global dyn @name` IR syntax, `R_X86_64_GOTPCREL` asm reloc kind,
  GLOB_DAT relocs.
# Implementation status — all backends (done)

`Config.allowDynUndef` + `Config.dynUndefDll` (`linker/{x86,arm64}/link.crl`)
now cover every supported output. Per-format mechanism:

## ELF shared object (`FMT_ELF_DYN`) — x86-64 and AArch64

Same design on both arches (`isDynUndef` defs, canonical PLT, JUMP_SLOT,
`DT_BIND_NOW`, no `DT_NEEDED`). arm64 stub is
`adrp x16,slot@PAGE; ldr x17,[x16,#off]; br x17; nop` (16-byte stride);
relocs are `R_AARCH64_JUMP_SLOT` (1026) / `R_AARCH64_RELATIVE` (1027).

## ELF executable (`FMT_ELF_EXE`) — x86-64 and AArch64

Opt-in via the same flag. Instead of `isDynUndef` defs, leftover strong
undefs become `Imports.addElf("", name)` records (kind=1, empty dll) →
ordinary `isImport` defs → the existing `elfDynExe` machinery emits
dynsym UND entries, `JUMP_SLOT`s, PLT stubs and GOT slots. `elfLibs`
skips empty dll names so **no `DT_NEEDED`** is produced; real shared-lib
inputs still contribute theirs. Result: `ET_EXEC`/`ET_DYN` exe with
`PT_INTERP`, `.dynsym`, `.hash`, `.rela.plt`, `DT_BIND_NOW` — symbols
resolve from the global scope (exe, preloads, libc).

Verified: x86 exe runs under `LD_PRELOAD=libprov.so` (exit 0) and fails
loudly (`symbol lookup error`) without it; arm64 exe verified under
qemu-aarch64 with the same preload pattern.

## PE (`FMT_PE_EXE` / `FMT_PE_DLL`) — x86-64 and AArch64

Windows has no global-scope resolution — imports must name a DLL.
`allowDynUndef` on PE output therefore requires
`Config.dynUndefDll`; leftover strong undefs become ordinary import
records (`Imports.add(dll, name)`) → the existing thunk + `.idata`
machinery, unchanged. `dynUndefDll` empty → hard error at link time.

Verified: `llvm-objdump -p` shows `DLL Name: hostapp.exe` /
`real_host_sym` hint-name import on both arches; arm64 thunk is
`adrp/ldr/br` through the IAT (was x86 `ff 25` bytes — fixed), and
`.quad sym` gets a `DIR64` base reloc.

## Mach-O (`FMT_MACHO_EXE` / `FMT_MACHO_DYLIB`) — AArch64

No flag needed and none used: `machoImports` already converts **every**
unresolved symbol into a loader-resolved import (bind opcodes). Verified:
`llvm-objdump --macho --bind` shows `real_host_sym` bound flat-namespace
in both `__data` slots.

## wasm32

No linker work: `extern "dyn" "sym"` emits `(import "dyn" "sym")` and
every wasm import is host-resolved. Verified the import survives
`wasmlink` into the output module.

## Latent arm64 clone bugs fixed along the way

- `finalizeElfDyn` emitted `R_X86_64_RELATIVE` (8) → now
  `R_AARCH64_RELATIVE` (1027).
- `_writeDynExeTables` emitted `R_X86_64_JUMP_SLOT` (7) → now 1026.
- `_writeDynExeStubs` emitted x86 `ff 25` PLT bytes → now aarch64
  `adrp/ldr/br` (16-byte stride kept).
- PE `.text` thunks emitted `ff 25` → now 12-byte `adrp/ldr/br`, stride
  8→12 in layout + `thunkAddr` assignment.
- `elfInterp` returned `/lib64/ld-linux-x86-64.so.2` → now
  `/lib/ld-linux-aarch64.so.1`.
- `emitCoffA64` wrote long symbol names in the `/nnn` *section-name*
  form → now `{0,0,0,0,strtabOff}` per the COFF symbol convention
  (matches `assembly/x86/obj.crl`). This broke every arm64 COFF object
  with a >8-char global name.

## Remaining

- v2 data externs (IR `externLib`/`externSym` on `IrGlobal`,
  `global dyn @name` syntax, `R_*_GOTPCREL` asm reloc, GLOB_DAT) —
  unchanged from before; canonical-PLT covers `.quad`/address-of today.
