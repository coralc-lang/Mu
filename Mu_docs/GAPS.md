# Gaps — language, compiler, and library limitations

Running log of capability gaps discovered while building the engine:
things the Coral language, the `muc`/Mu compiler, vendored libraries, or
the Coral std cannot do (or do only awkwardly), plus the workaround the
engine currently uses. Agents must add an entry here whenever they hit
one — see `AGENTS.md` §"Reporting gaps". Do **not** fix compiler/library
bugs in place; this repo only records them (compiler fixes belong to the
`coral`/`mulang` trees, owned by other agents).

Format per entry:

```
## <short title> — <area: language | muc | std | thirdparty | engine ABI>
- **Where:** file/symbol that works around it.
- **Gap:** what is missing or wrong.
- **Status:** open | workaround-in-place | upstream-fixed
- **Notes:** repro, upstream issue, or removal condition.
```

---

## Call arguments evaluate right-to-left — language

- **Where:** everywhere; bit us in `engine/sceneload.crl` (parser reads
  scrambled when passed as sibling args).
- **Gap:** no sequenced evaluation guarantee; multiple side-effecting
  arguments in one call produce silent order-dependent bugs.
- **Status:** workaround-in-place — bind side-effecting args to locals
  before the call. Documented in `AGENTS.md` and `TESTING.md`.
- **Notes:** candidate for a language-level warning or left-to-right
  guarantee upstream.

## No nested functions / closures / static locals — language

- **Where:** engine code uses file-scope fn tables and explicit context
  pointers instead (e.g. `Loop` script/physics fn-ptr slots, callback
  vtables in `render/bgfx.crl`).
- **Not a Gap but the language design:** no first-class function values beyond plain fn pointers; no
  way to capture context, so every callback needs a `rawptr ctx`.
- **Status:** workaround-in-place — fn-ptr + ctx pattern throughout.
- **Notes:** fine for now; revisit if the script host ever needs
  per-binding closures.

## `C"..."` cstr vs `"..."` str do not mix — language

- **Where:** every bgfx/SDL extern call site (`C"uModel"`, `C"main"`).
- **Gap:** extern signatures demand `cstr`; engine strings are `str`.
  Conversion is manual and easy to get wrong.
- **Status:** workaround-in-place — `C"..."` literals at extern
  boundaries only.
- **Notes:** a `str -> cstr` helper or implicit boundary conversion
  would remove a whole class of mistakes.

## No nested `[]` array literals; `T[N] name;` only — language

- **Where:** all static tables (`MuDrawItems`, `MuCvars`, component
  stores).
- **Gap:** cannot write `{{1,2},{3,4}}`-style nested literals or
  heap-resizable arrays in the language; fixed-capacity statics are the
  only aggregate storage pattern.
- **Status:** workaround-in-place — caller-owned static buffers passed
  to constructors (`Scene::new`, `DrawList::new`).
- **Notes:** matches the engine's no-hidden-allocation rule; probably
  stays.

## Braceless `if`/`else` takes exactly one statement — language

- **Where:** style rule enforced everywhere.
- **Not a Gap but a language design:** `if (c) a; b;` silently scopes only `a`; multi-statement. ti wouldnot make sense if it wereallowed
  branches need `{}`.
- **Status:** workaround-in-place — braces always used for clarity.
- **Notes:** a lint/dangling-else warning upstream would help.

## `dist/coralc-linux.c` bootstrap predates `coral.crlb` schema=2 — toolchain

- **Where:** `.github/workflows/test.yml` bootstraps coralc by compiling
  `coralc-lang/coralc@main:dist/coralc-linux.c`, then self-compiling
  `compiler/coral.crlb` (schema=1) to get a current compiler.
- **Gap:** the packaged C bootstrap (last regenerated 2026-11-20) cannot
  parse this repo's `coral.crlb` (`schema = 2`; `target`/`platform`/
  `link`/`task` blocks → "unknown block name"). No GitHub releases or CI
  artifacts provide a prebuilt coralc.
- **Status:** workaround-in-place — CI builds the seed coralc from the C
  source, uses it to self-compile the compiler from `compiler/` sources,
  then builds the engine with the result. Adds ~1–2 min to CI.
- **Notes:** whenever `package.sh` next regenerates `dist/*.c`, the CI
  can drop the self-compile step. Until then every fresh machine/CI needs
  this two-stage bootstrap.

## `.sc` uniform `num` field width vs packaged bgfx — thirdparty ABI

- **Where:** `tools/cook_shaders.cpp` emits u8 `num`; upstream master
  `readUniformNum` expects u16 at bin version 14.
- **Gap:** packaged `libbgfx.a` predates the u16 widening; cooked
  shaders written for upstream master crash `Shader::create`.
- **Status:** workaround-in-place — cook tool matches the vendored ABI.
  Revisit when `packaged/` libs are rebuilt per platform.
- **Notes:** recorded in `ENGINE.md` §9 and the bgfx rebuild log entry.

## `build/<out>.d/` accumulates stale `.c`/`.o` files — toolchain

- **Where:** `tools/test-asan.sh` TU discovery.
- **Gap:** coralc emits per-TU C into `<output>.d/` but never prunes files
  from older builds; the name suffix (`<mod>.crl_<n>.c`) shifts as modules
  change, so globbing `*.c` picks up stale sources whose symbols no longer
  match `coral_pch.h` (implicit-declaration failures at compile).
- **Status:** workaround-in-place — the script compiles exactly the set
  printed by `coralc build --dry-run --emit-c`.
- **Notes:** upstream could prune `<out>.d/` per build or emit a manifest.

## Imported const emits `[0]` as a fixed-array bound — muc

- **Where:** `assets/texture.crl` (`ImageAsset[1024] MuImageAssets` uses a
  literal bound as the workaround).
- **Gap:** `ImageAsset[ASSET_MAX]` — where `ASSET_MAX` is a `pub const u32`
  imported from `assets::registry` — emits
  `ImageAsset MuImageAssets[0]` in the generated C. Every access then
  writes past a zero-length global into adjacent globals (ASan:
  global-buffer-overflow; silent corruption without sanitizers).
  Same-module `pub const` bounds (`WORLD_JOINT_CAP`, `CONTACT_QUEUE_CAP`,
  registry's own `ASSET_MAX`) do fold correctly, so this looks specific to
  cross-module consts.
- **Status:** workaround-in-place — literal array bound + comment.
- **Notes:** repro is one line: declare `T[OTHER_MODULE_CONST] g;` in any
  module and inspect the emitted C. Compiler-side fix belongs upstream.

## `str == str` has no defined semantics — language

- **Where:** `src/tests/console_test.crl` originally wrote
  `consoleHistoryAt(0) == "help"`; compile fails T0033
  "comparison on this type has no defined semantics".
- **Gap:** `str` is a view type (ptr+len) but `==` is not defined for
  it — not even pointer/length equality. There is also no `!=`.
- **Status:** workaround-in-place — `str.equals(other)` (case-sensitive,
  already used in `render/bgfx.crl`) or `equalsIgnoreCase` from
  `std::strutil`.
- **Notes:** a `==`/`!=` operator for `str` would remove the papercut;
  today every string compare reaches for a named method instead.

## `cchar` vs integer-literal comparisons need explicit casts — language

- **Where:** `src/platform/input.crl` `_textInput` —
  `text->text[i] != 0` fails T0033 (`cchar` vs `i32`); the fix is
  `(u8)text->text[i] != 0`.
- **Gap:** indexing a `const cchar*` yields `cchar`, which does not
  compare against integer literals (`0`, `'\0'`) or promote to `u8`
  implicitly. Every C-string loop pays a cast per comparison.
- **Status:** workaround-in-place — explicit `(u8)`/`(i32)` casts at
  each site.
- **Notes:** `cchar` is presumably `i8`; an implicit conversion to the
  usual integer promotions (or comparison against char literals) would
  match C expectations. Low severity but hits every FFI string loop.

## Fixed-array declaration order is `T[N] name`, not `T name[N]` — language

- **Where:** `src/render/bgfx.crl` — `f32 alphaParams[4];` fails P0025
  "invalid/unsupported array declaration syntax"; the accepted form is
  `f32[4] alphaParams;`.
- **Gap:** the C-style postfix array declarator is rejected with a
  decent error, but the prefix form is unusual enough that it was
  written wrong on first attempt — and it is inconsistent with how
  function params and struct fields elsewhere read.
- **Status:** workaround-in-place — write `T[N] name` everywhere
  (AGENTS.md documents the `T[N] name;` rule for globals; locals and
  params follow the same form).
- **Notes:** cosmetic; the error message already points at the fix.

## Register allocator has no cost model — muc/mulang

- **Where:** compiler trees (`coral`/`mulang`); surfaced as recurring
  hand-optimizations in engine code (e.g. `ctx64`-style helpers written
  to dodge expensive codegen patterns, repeated per site instead of
  fixed once in the backend).
- **Gap:** the register allocator appears to run its graph-coloring
  pass unconditionally. Desired policy: graph allocation only at `-O3`
  **and** only on large functions; linear-scan (or equivalent cheap
  pass) everywhere else. Compile time and the pressure to hand-tune
  around codegen both suffer today.
- **Status:** open — needs backend work in the compiler trees; Mu-side
  workaround is to keep generated-code hot spots small and avoid
  patterns that trigger pathological allocation.
- **Notes:** also track the `ctx64` pattern — every time an agent adds
  a manual optimization shim for something the compiler should do,
  note it here so the backend fix can retire the shim.
