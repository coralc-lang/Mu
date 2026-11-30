# Testing — `src/tests/`

All engine unit tests live in the `tests` module (`src/tests/`). There are
no per-feature probe files anymore; the legacy `MU_RENDER_PROBE=1` /
`MU_PHYSICS_PROBE=1` env probes still exist for manual debugging but new
coverage goes here.

## Running

```
coralc build
MU_TEST=1 ./build/muengine        # full suite, exits nonzero on failure
coralc task test                  # same, via build file
```

## Sanitizers and valgrind

```
tools/test-asan.sh                # ASan build + suite (build/muengine-asan)
coralc build test-asan            # same, via build file
coralc build test-valgrind        # memcheck: MU_TEST=1 valgrind ./build/muengine
```

`tools/test-asan.sh` compiles the C files `coralc build --emit-c` emits
into `build/asan/` with `-fsanitize=address` and links
`build/muengine-asan` itself — `CORAL_CC` can't select a separate output
binary, and `build/<out>.d/` accumulates stale `.c` files, so the script
takes the TU list from `--dry-run --emit-c` (see GAPS.md). It runs
`MU_TEST=1` under ASan; any report fails the run.

`MU_ASAN_RECOVER=1 tools/test-asan.sh` rebuilds with
`-fsanitize-recover=address` and sets `halt_on_error=0`, so the suite
continues past each error — use it to survey all suites when one known
bug would otherwise abort early.

Valgrind memcheck (`test-valgrind`) complements ASan: it tracks
uninitialized reads and invalid frees in the uninstrumented vendored libs
(Jolt/bgfx/SDL), but does not poison globals — ASan catches
global-buffer-overflows valgrind misses. Run both when touching unsafe
code; either failing means the increment isn't done.

CI: `.github/workflows/test.yml` runs the same suite on every push/PR
(bootstraps coralc from `coralc-lang/coralc` sources first — see
`Mu_docs/GAPS.md`).

`MU_TEST=1` runs after `engineInitCore` and exits **before** renderer,
physics world, scripts, or the game loop start — suites must be fully
headless (no window, no GPU). Suites that need Jolt bring up their own
`PhysicsWorld` (JoltC_Init is process-global; `physics_test` is currently
the only suite that touches it — keep it that way or serialize carefully).

## Adding a suite

1. New file `src/tests/<name>_test.crl`.
2. `pub mod <name>_test = use <name>_test;` in `src/tests/lib.crl`.
3. Call its entry fn from `runAllTests()` in `src/tests/runner.crl`.

Use the harness (`tests::harness`): `suiteBegin("name")`, `check(cond,
"label")`, `suiteEnd()`. `check` prints `[test:FAIL]` lines and counts;
`testFailures()` feeds the runner's exit code. Aim for many small checks
with descriptive labels over few big ones.

## Rules for suite code

- **Headless only.** No SDL window, no bgfx device, no real files outside
  `assets/`. Use fixed stack/static buffers or `alloc`/`free` — never leak
  per-check.
- **Synthetic input**: `inputInjectKey`/`inputInjectMouse` +
  `inputFrameBoundary` (clears one-frame edge flags like `inputPump` does).
- **Physics**: construct a local `PhysicsWorld` on caller storage,
  `start()`/`stop()` it inside the suite. Do not rely on engine loop order.
- **Scenes**: `Scene::new(alloc(...), cap)` needs caller-provided
  `entities`/`aliveIds`/`alivePos` arrays (see existing suites for the
  static-buffer pattern).
- **Floats**: compare with tolerance (`F32::abs(a-b) < eps`), never `==` —
  compose/parsing introduces ulp error.
- **Determinism**: no wall-clock, no RNG without a fixed seed, no env vars
  except ones the suite sets itself.

## Coral pitfalls that have already bitten us

- Call arguments evaluate **right-to-left**. Never pass side-effecting
  calls (`_numAfterEquals()`-style parsers) as multiple args to one call —
  bind to locals first. This was a real shipped bug in `sceneload.crl`.
- `C"..."` is a cstr, not a `str` — use plain `"..."`.
- No adjacent string-literal concatenation; no nested fns; braceless `if`
  takes exactly one statement (use braces for multi-statement branches).
- `use x { f as g }` aliasing is not supported — give suite entry fns
  unique names.

## Coverage map (what each suite owns)

| Suite | Covers |
|---|---|
| `math_test` | Vec/Quat/Mat ops, Euler, slerp-ish paths |
| `scene_test` | spawn/destroy, hierarchy, world compose, epoch memo |
| `components_test` | component stores add/get/remove/has, strides |
| `cvar_test` | register/get/set typed, env override, dump, change watchers |
| `console_test` | command dispatch, history ring, cvar/echo/help builtins, output sink |
| `overlay_test` | stats header rebuild, scrollback ordering/ring wrap, clear |
| `input_test` | key/mouse edges across frame boundaries, actions, committed text, IME composition buffer, gamepad snapshot/edges |
| `assets_test` | registry acquire/release, aliases, GUIDs |
| `sceneload_test` | text grammar: transforms, lights, parenting, bad parents |
| `physics_test` | Jolt world lifecycle, gravity integration, contacts, sensors |
| `profiler_test` | zone begin/end nesting, call counts, dump, parent→child call-graph edges |
| `render_test` | `Frustum::intersectsSphere`, `extractDrawList` culling, unbounded meshes |
| `engine_test` | `Loop::step(n)` deterministic frame stepping, `tickHook` per-tick callback, `fingerprint()` replay hash, flycam shake decay/restore, TPS boom distance |
| `scriptapi_test` | `__mu_*` exports headless: scene names/transforms/components, cvar get/set, asset register/acquire, action bind, events ring, physics/render no-op paths |
