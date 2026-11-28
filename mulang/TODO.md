# Mu — TODO

## Blocked on coralc (other agent's domain)

- [ ] **Enable `linkarm` in `src/mu-frontend/lib.crl`** — gets through sema
  but coralc's C backend doesn't emit `Vec<arm64::…>` template
  instantiations for the ported `muvm::linker::arm64` modules
  (`unknown type name 'Vec_crl__lib__muvm__linker__arm64__…'`).
  `linkarm.crl` shim is updated (`dynDll`, `allowDynUndef`) — one-line
  uncomment once coralc emits those types. All 13 arm64 linker files
  already qualified to `use muvm::linker::arm64::*` (synced to
  Documents/coral).

## Engine side — script loading & engine extension

- [ ] Engine exports `__mu_*` for real `dlopen` binding (linux:
  `-Wl,--export-dynamic` added to coral.crlb; verify symbols visible
  via `nm -D`; Windows: `dyn_dll` import path needs the engine as a
  DLL or import lib)
- [ ] Script loading: load compiled Mu `.so`/`.dll` modules, resolve
  `update`-style hooks through BindingTable (FNV-1a-64), per-entity
  script slots — `src/script/loader.crl`, `bindings.crl`, `abi.crl`
- [ ] Engine extension points: register host functions/types the Mu
  side can call (`use Mu::…` prelude bindings currently skipped by the
  module loader — needs decls)
- [ ] `__mu_log_*` drain integration: engine pulls `__mu_log_drain()`
  per frame/tick and decides display (console/UI/discard)

## Mu library (before engine integration, per plan)

- [ ] `mulang/lib/` string module: `str` methods already lower to
  `__mu_str_*` externs (implemented engine-side in `src/script/mustr.crl`);
  add Mu-side `lib/string.mu` wrappers if the language wants them
- [x] ~~`Array<T> = [literal]`~~ — REJECTED by user (builtin RtArray vs lib Array layouts intentionally differ)
  {ptr,len,cap} layouts differ — needs lowering in `lowerVar`)
- [x] Builtin containers `Set/Queue/Pool/Map/Bitset` `.new()` + methods
  (sema method tables + `__mu_<kind>_*` externs + engine runtime
  `src/script/mucont.crl`; verified live via MU_SCRIPT)
- [x] ~~Tuple literal + aggregate literal mixing SIGSEGV~~ — FIXED:
  lowerTuple read tty->params[i] (null for struct types); now uses the
  field IrType array it already built
- [x] `@dynlink` attribute — parser attr + backend externLib="dyn"
  (extern decls only; defined+pub export side pending .so export audit)
- [x] `for x in Set/Queue` and `for (k,v) in Map` — sema elem types
  (Map -> RtTuple), backend `lowerForContainer` + `__mu_<kind>_len/at`
  engine accessors (`src/script/mucont.crl`); Pool/Bitset rejected.
  Compiles + IR verified
- [x] Script scene/component API — `__mu_scene_*` + `__mu_comp_*` +
  per-type `__mu_{camera,mesh,light,body,collider,character}_{get,set}`
  exports (src/script/sceneapi.crl), Mu wrappers in lib/scene.mu,
  Transform added to lib/math.mu. Scalar ops verified live through
  .muext

## Smart allocation (smarter_alloc.md)

- [ ] Escape analysis, inject alloc/free, mimalloc heap

