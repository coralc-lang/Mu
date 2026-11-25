# Dynamic linking — `@dynlink`

How Mu declarations reach symbols that **do not exist at link time** and are
resolved later by the OS dynamic loader from the host process's global scope.

This is the mechanism behind every engine-provided runtime call: `__mu_trap`,
`__mu_malloc`, `__mu_realloc`, `__mu_free`, the `log` intrinsics
(`log.md`), and the Coral string functions Mu `str` operations lower to.

## 1. The three symbol classes

| class | Mu syntax | object symbol | resolution |
|---|---|---|---|
| defined | `fn f() {...}` | GLOBAL DEF, mangled | this module |
| engine binding | `@extern fn f(...)` / prelude `use Mu::…` | per binding table | host verifies name+module+sig at load, fails loudly |
| **dynamic link** | **`@dynlink fn f(...);`** | **GLOBAL UND** | **dynamic loader, global scope** |

`@extern` and `@dynlink` are different contracts:

- `@extern` — the *engine binding table* owns the symbol. The host registers
  an implementation and the loader verifies the signature. Use for gameplay
  API (`log`, math, engine objects).
- `@dynlink` — the *dynamic loader* owns the symbol. No registration, no
  signature check beyond what the ABI gives us. The symbol must be exported
  into the process global scope by the host executable, another already
  loaded `.so`, or a system library. Use for runtime services (`__mu_*`),
  `log` intrinsics, and foreign C libraries when we don't want a
  `DT_NEEDED` entry.

A dynlink symbol that nobody provides is **not** an error at Mu compile
time. Whether it is an error at load time depends on binding: a strong
undefined dynamic symbol fails `dlopen`/startup relocation; a weak one
resolves to 0 and the caller must check. v1 emits **strong** undefineds —
a missing engine symbol should fail loudly at load, matching `@extern`'s
"fail loudly on mismatch" rule.

## 2. Surface syntax

`@dynlink` is an attribute in the §16 sense — `@name` before a declaration.
It may appear alone or combined with `@extern`-style bodiless declarations:

```mu
// bodiless: promise the dynamic loader will provide this
@dynlink fn __mu_trap(kind: i64, a: i64, b: i64,
                      file: str, line: i64, fn: str);

// defined + dynlink: export this function as a dynamic symbol
// (default visibility; callable from the host and other modules)
@dynlink pub fn tick(dt: f32) { ... }
```

Rules:

- Valid on `fn` (with or without body) and, later, on `var`/`const`
  globals — data objects get the same treatment (`GLOB_DAT` instead of
  `JUMP_SLOT`).
- On a bodiless `fn` it **implies** extern semantics — no body required,
  no body allowed (E0222-style placement error otherwise).
- Arguments are none — `@dynlink` takes no parameters (E0221).
- It composes with `pub`: `pub` controls Mu-module visibility, `@dynlink`
  controls linker visibility. `@dynlink` without `pub` still exports the
  symbol dynamically when the function is defined.
- It is **not** `#[[no_mangle]]`: the symbol name is still mangled per
  `mangle.md` unless `no_mangle` is also present. `@dynlink` decides
  *where the symbol comes from*; mangling decides *what it is called*.
- Duplicate `@dynlink` → E0220. `@dynlink` on `struct`/`variant`/`use` →
  E0222.

User code may use it for anything the host promises to export — engine
APIs, C libraries pulled in via `dlopen` scope, sibling Mu modules compiled
separately. The compiler's own generated externs (`__mu_*`, `log`
intrinsics, string builtins) are exactly the same mechanism — there is no
privileged channel.

## 3. IR marking

The IR already has the slot: `IrFunc.isExtern` + `externLib` + `externSym`,
printed as `extern "lib" "sym";` (`text/irParser.crl`, `text/irPrinter.crl`).
`IrGlobal.isExtern` covers data.

We extend the extern syntax with a **reserved library name**:

```llvm
extern "dyn" "__mu_trap"(i64, i64, i64, ptr, i64, ptr) -> void;
```

- `externLib == "dyn"` means *loader-resolved*: the assembler emits a
  **GLOBAL undefined** symbol (never weak — weak undefs resolve to 0 in
  the current linker and that is exactly the bug this replaces).
- `externLib` naming a real library keeps today's meaning — a
  `DT_NEEDED` candidate.
- `externLib == ""` + custom `externSym` stays the raw-name C-ABI import.

Why a pseudo-library slot instead of a new IR field: the lib/sym pair
already round-trips through parse/print, needs no `IrFunc` layout change,
and reads naturally — `"dyn"` is not a file the linker opens, it is a
resolution domain. The assembler recognizes the sentinel and emits
`.globl sym` + undefined; everything downstream sees an ordinary undefined
global.

For globals: `IrGlobal.isExtern` + a parallel marker. Globals currently
have no lib/sym fields — add `externLib`/`externSym` to `IrGlobal`
(same reserved-`"dyn"` rule) when the first dynlink data object lands.
IR text form: `global dyn @name ...;` — syntax TBD with the global work.

## 4. Pipeline

```
@dynlink fn f(...);          Mu source
      │  parser: Decl.attrs += "dynlink", body-less extern decl
      ▼
sema: resolves signature, marks Decl dynlink
      ▼
backend: IrFunc isExtern=1, externLib="dyn", externSym=mangled-or-raw name
      ▼
muasm: .globl <sym>  (undefined, GLOBAL bind — NOT .weak)
      ▼
object: SYM GLOBAL UND  ← today's weakHostSyms pass is replaced by this
      ▼
linker (outFmt = ELF_DYN / PE_DLL / MACHO_DYLIB):
      undefined globals are LEGAL in shared objects —
      emit them into .dynsym as UND, emit dynamic relocations:
        call sites  → PLT entry + R_*_JUMP_SLOT  (functions)
        data refs   → GOT slot + R_*_GLOB_DAT    (objects)
      DT_NEEDED is NOT added — resolution is the loader's job.
``

For `FMT_ELF_EXE` / `FMT_PE_EXE` output the same rule applies with one
difference: an executable may also carry undefined dynamic symbols
(resolved from libraries it links), so `allowDynUndef` applies there too —
but a *missing-at-runtime* symbol is a hard load failure, which is what we
want.

## 5. Linker changes required (muvm::linker::x86)

Today `resolveSyms` errors on every strong undefined and silently maps
weak undefs to 0 (`resolve.crl`: "Undefined weak references resolve to 0").
Both behaviors are wrong for dynlink.

1. `Config.allowDynUndef: bool` (default `false`; `muc` sets it for all
   shared-object outputs). When set, strong undefs that remain unresolved
   after the `defs`/`imps`/`shared` passes are **not** an error — each
   becomes a `GlobalDef` with `shndx = SHN_UNDEF`, `bind = STB_GLOBAL`,
   and a new `isDynUndef = true` marker (distinct from `isImport`, which
   means "synthesized import thunk" on PE).
2. `.dynsym` emission: dyn-undef defs are written as UND GLOBAL DEFAULT —
   the `emit.crl` dynsym writer already has the `shndx == SHN_UNDEF → 0`
   branch for `isImport`; extend it to `isDynUndef`.
3. Relocation application (`applyRels`/`layout`): a PC32/PLT32 reloc
   against a dyn-undef resolves to a **PLT entry** whose GOT slot carries
   `R_X86_64_JUMP_SLOT`; a data reloc resolves to a **GOT entry** with
   `R_X86_64_GLOB_DAT`. This mirrors what `ld` does for undefined symbols
   in `-shared` output. The `isImport`/`iatAddr` machinery is the model —
   generalize it rather than duplicating.
4. Hash/`.gnu.hash`, `DT_SYMTAB`, `DT_STRTAB`, `DT_JMPREL`, `DT_PLTRELSZ`,
   `DT_PLTGOT` all already exist for the dyn formats — dyn-undef syms slot
   into the same tables.
5. Symbol visibility: dyn-undef exports stay out of the *defined* export
   set — they appear in `.dynsym` as UND only. (They are still
   interposable by definition; that is the point.)

PE/Mach-O have the same shape (import directory / `LC_DYLD_INFO` bind
opcodes); the arm64 linker port inherits the same `Config` flag.

## 6. What the compiler generates with it

Everything the engine must provide at run time:

- `__mu_trap`, `__mu_malloc`, `__mu_realloc`, `__mu_free` — runtime
  services (`safety.crl`, mem pass). Emitted as `extern "dyn"` IR.
- `__mu_log_*` — the `log` intrinsics (`log.md`).
- String operations — Mu `str` is lowered to calls into the **Coral
  string implementation** (`core::str` / `std::string` entry points:
  concat, compare, slice, format helpers). `lib/` declares these once as
  `@dynlink` externs; the mulang "string library" is literally the
  compiler externing Coral's implementation — the host process embeds the
  Coral runtime and exports its symbols into global scope, so the Mu `.so`
  binds to them with no `DT_NEEDED` and no binding-table entries.
- User `@dynlink` declarations — gameplay glue the host chooses to export
  raw rather than register through `@extern`.

## 7. Open questions

- **Weak variant**: do we ever want `@dynlink(weak)` so a missing symbol
  degrades to 0 instead of failing `dlopen`? Useful for optional engine
  features; defer until a use case appears.
- **Versioning/symbol namespaces**: engine symbols are flat C names today
  (`__mu_*`). If two engines' symbols collide in one process, a prefix
  convention (`mu_engine_…`) may be needed — decide when the binding table
  lands.
- **`@dynlink` + `no_mangle` interaction** is defined (both apply), but
  audit that no generated code path emits `dyn` for a *defined* symbol —
  `"dyn"` is only meaningful on `isExtern` decls.
- Data objects (`IrGlobal`) get the marker when needed; the ELF side
  (GLOB_DAT) is designed here, the IR syntax is deferred.
