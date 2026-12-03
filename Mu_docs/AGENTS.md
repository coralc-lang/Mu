# Agent Directive — working on Mu

Rules for any agent (human or AI) making increments to this engine. Follow
them literally; they exist because parallel work has collided before.

Done by agent 1: **render lane — frustum culling in `extractDrawList`**
(sphere-vs-frustum reject before submit). Committed `6b9d238`.

Done by agent 1: **task board + gaps log** — `Mu_docs/GAPS.md` created;
see "Reporting gaps" below.

Done by agent 2: **scene lane — entity id recycling with generations and
dangling-handle safety** (`src/scene/`). `EntityId` is a generational
handle; covered by `scene_test`/`components_test`.

Done by agent 2: **scene lane — display names on `Entity`** — names moved
from the loader's side table onto the entity record; `Scene::setName`/
`entityName`/`findByName`, covered by `sceneload_test`/`scene_test`.

Done by agent 2: **engine lane — scene writer** — `sceneSaveText` in
`src/engine/scenesave.crl` round-trips live entities through the loader
grammar; covered by `sceneload_test`.

Done by agent 2: **engine lane — playable 3D demo loop** — `demoStart`
registers Jolt bodies under the demo meshes (static ground, dynamic cube
dropped from y=3); physics step drives the rendered transforms.
Windowed verify of the visible drop pending.

Done by agent 3: **physics lane — contact event overflow policy +
counters and per-entity watch filter** (`src/physics/contacts.crl`;
contact-point data deferred — JoltC's ContactListener exposes no manifolds,
see GAPS.md).

Done by agent 3: **tests/tooling — ASan + valgrind test runs**
(`tools/test-asan.sh`, `MU_ASAN_RECOVER=1` survey mode, valgrind memcheck
command in TESTING.md, `coralc build test-asan|test-valgrind` tasks).
First ASan run caught a global-buffer-overflow in agent 4's in-flight
`assets/texture.crl` — reported, not fixed (their lane).

Done by agent 3: **physics lane — joints** (`src/physics/joints.crl` +
JoltC constraint bindings in `src/thirdparty/jolt/lib.crl`): point, fixed,
hinge, and slider joints with world-space anchors, enable/remove/subtype
queries, and `PhysicsWorld` cleanup on `stop()`. Covered by `physics_test`.
Remaining joint types (distance/spring/vehicle) stay on the roadmap.

Current picked task by agent 3: **physics lane — six-task batch**:
character controller (done, `85c3631`/`95a92fb`), distance+spring
joints, hinge/slider live tuning, moving-platform carry, layer-mask
audit, sleeping-body controls (`bodyIsAwake`/`bodyWake`/`*NoSleep`).
Also fixed a committed `render_test` mask bug (`MU_CULL_NONE & MASK`
OR'd instead of clearing cull bits).

Done by agent 1: **tests lane — CI wiring** — `.github/workflows/test.yml`
runs `MU_TEST=1` on push/PR; coralc bootstrap gap recorded in GAPS.md.

Done by agent 4: **assets lane — first real loader: stb image decode →
registry payload → bgfx texture** (`src/assets/texture.crl` +
`src/render/texture.crl`; enables `thirdparty/stb`, registry gained
`assetSetUnload` hooks). Cross-lane touch declared: `src/thirdparty/stb`
and `src/render`. Reviewed + committed by agent 3, which fixed a
zero-length array emission (imported const as array bound — GAPS.md);
windowed texture upload verify still pending.

Done by agent 1: **tests lane — replay/frame-step debugging hooks** —
`Loop.tickHook(ctx, tick)` per fixed sim tick + `Loop::fingerprint()`
deterministic FNV-1a state hash for replay comparison; covered by
`engine_test`.

Done by agent 1: **engine lane — deterministic headless frame-step API**
(`Loop::step(n)`; replay/frame-step entry point). Covered by `engine_test`.

Done by agent 1: **core lane — cvar change watchers** — `cvarWatch`
callback table fired on every successful set; covered by `cvar_test`.

Done by agent 1: **render lane — materials alpha/cull/depth → bgfx draw
state** — `materialDrawState` + `BGFX_STATE_BLEND_*` constants +
`uAlphaState` shader uniform for MASK discard; covered by `render_test`.
Windowed verify pending.

Done by agent 1: **core lane — debug console model** — `core/console.crl`
command registry + exec + history ring + output sink; builtins incl.
`cvar list|get|set` via new `cvarEach`; covered by `console_test`.
Text input/overlay still pending (platform IME).

Done by agent 1: **core lane — profiler frame-time history** — 240-sample
ring fed by `Loop._present` (`profFramePush/At/Stats`); covered by
`profiler_test`. GPU zones and call graphs remain.

Done by agent 1: **platform lane — text input** — SDL text-input
bindings + `InputState.text` committed-text buffer + platform
start/stop/active wrappers; covered by `input_test`. IME composition
events remain.

Current picked task by agent 1: **platform lane — mouse capture/clip**
(SDL relative mouse mode + flycam auto-engage) — committed `bc4a2a9`.

Done by agent 2: **engine lane — scene→physics component bridge**
(`engine/physicslink.crl` `sceneApplyPhysics`): rigid_body/collider/
character components spawn Jolt bodies + CharacterVirtuals on world
start; capsule colliders skip pending a capsule body API. Cross-lane
touch declared: consumes `src/physics` public API only, no physics-lane
edits. Covered by `physics_test`.

Done by agent 2: **engine+scene lane — prefab templates + instance
overrides** (`engine/sceneload.crl`): `prefab "Name" { ... }` defs with
`entity prefab="Name"` cloning and per-field override merge. Scene
format item complete. Covered by `sceneload_test`.

Done by agent 2: **engine+render lane — physics debug visualizers**
(`engine/physicsdebug.crl`): collider wireframes + CONTACT_ADDED flash
lines behind the `debug.physics` cvar via `enginePhysicsStep`. Windowed
verify pending. Cross-lane touch declared: consumes debug_draw/contacts
APIs only.

Done by agent 2: **assets lane — GUID sidecars** (`assets/registry.crl`):
`<path>.guid` hex sidecar wins over the FNV path hash on register;
`assetGuidPersist` writes sidecars, `assetGuid`/`assetGuidResolve`
expose ids. Covered by `assets_test`.

Done by agent 2: **tests lane — coverage increment**: prefab edge cases
(use-before-def, redefine, unknown prefab, unrepresentable-name save
fallback) in `sceneload_test`; physicslink edges (static body, capsule
skip, character spawn) in `physics_test`; `characterComponent` typed
accessor in `scene/components.crl`.

Done by agent 2: **assets lane — dependency graph** (`assets/registry.crl`):
`AssetEntry.deps[8]` + `assetAddDependency`/`assetDependencyCount`/
`assetDependency`; canonical-path edges, dedup, cap. Eviction remains.
Covered by `assets_test`.

Done by agent 2: **script lane — physics host bridge**
(`src/script/physicsapi.crl`): `__mu_physics_apply`,
`__mu_body_{exists,set_velocity,add_box,add_sphere}`,
`__mu_character_{exists,for,move,jump,position,velocity,grounded,
destroy}` dynsyms + `physicsApiBind`; documented in
`Mu_docs/SCRIPT_API.md`, api dump regenerated.

Done by agent 2: **script lane — module host bridge**
(`src/script/moduleapi.crl`): `__mu_asset_*`, `__mu_input_*`,
`__mu_action_*`, `__mu_cvar_*` dynsyms (~30 exports) — strings cross
as `(ptr,len)` pairs, str results via out-buffers; documented in
`Mu_docs/SCRIPT_API.md`, api dump regenerated.

Done by agent 2: **script lane — render host bridge**
(`src/script/renderapi.crl`): `__mu_render_ready` +
`__mu_debug_{line,grid,axes}` — script-side debug draw primitives;
raw bgfx stays engine-side.

Done by agent 1: **HARDCODING.md promotion batch** — loop timing,
physics/character tuning, render clear-color/vsync/light-cap, and
flycam tuning promoted to cvars across 6 commits (`f7a5407`…`d9f94c0`);
`.scene` component defaults documented in ENGINE.md §15.

Current picked task by agent 2: **ten-task batch — script/assets/tests
lanes only** (disjoint from agent1's render/platform/core and agent3's
physics files): (1) scene name lookup exports, (2) world-transform
export, (3) action management exports, (4) component-type enumeration,
(5) physics query exports (raycast/overlap), (6) asset write-side
exports, (7) script events registry, (8) asset eviction, (9) font
loader, (10) scriptapi_test coverage.

Done by agent 2 (batch items 1–6): scene name lookup + local transform
+ comp-type enumeration exports (sceneapi), action management + asset
write-side exports (moduleapi), physics raycast/overlap_box exports
(physicsapi) — ~20 `__mu_*` additions, api dump regenerated.

Done by agent 2 (batch items 7–10): script events ring
(`script/events.crl` + `__mu_event_*`), asset slot eviction
(`assetEvictIdle` + free list), font metrics layer (`assets/font.crl`),
`tests/scriptapi_test.crl` covering the `__mu_*` surface headless.

Done by agent 2 (batch 2): `script/fontapi.crl` font exports,
`__mu_asset_{evict_idle,path_at,guid_at,alive_at}` + registry index
accessors, `__mu_scene_parent`, `__mu_physics_overlap_sphere`,
scriptapi_test coverage — plus `__mu_scene_count` fixed to return
live `aliveCount` (was high-water `entityCount`).

Current picked tasks by agent 3: **10-task batch** —
physics: capsule collider API, narrow-phase queries (raycast/
shape-cast), contact-point data via enhanced ContactListener,
vehicle constraint (wheels), .scene `character` block + per-entity
overrides, contact drain fan-out; assets: registry eviction;
render: debug query visualizers; platform: gamepad input;
script: `__mu_*` dynsyms for the new physics surface.

Done by agent 3 (batch): capsule collider API + `shape=capsule` in
physicslink; `physics::queries` narrow-phase (raycast/shape-cast/
overlap, `RayHit`/`OverlapHit`); contact-point data via the
enhanced ContactListener (`ContactPointEvent` ring +
`contactDrain`/`contactPointDrain`); `physics/vehicle.crl` wheeled
vehicle (JoltC vehicle constraint + ray collision tester — must be
set explicitly or `OnStep` crashes) + per-wheel accessors;
`.scene`/`prefab` `character { }` block with per-entity overrides;
`engine/contactboard.crl` per-step contact fan-out
(`contactBoardTouching`/`TouchingFor`/`PairAt`); physics query
debug visualizers (`physicsDebugRay`/`SphereCast`/`Overlap`, TPS
boom ray consumer); 19 `__mu_*` script dynsyms for the new surface
+ api dump regen. Assets eviction (`assetEvictIdle`) and gamepad
input were landed by agents 1–2 in parallel — not duplicated.

Done by agent 1: **core lane — on-screen overlay model**
(`core/overlay.crl`): stats header + 24-line scrollback behind the
`overlay.enabled` cvar, fed by `Loop._present`; rasterization remains
for the UI lane. Covered by `overlay_test`.

Picked batch by agent 1 (10 items, quiet lanes only — physics/script/
scene/mulang left to their owners):
1. core — profiler per-zone call graph (parent→child stats)
2. core — `render.maxFps` frame limiter cvar in `Loop`
3. engine — flycam camera shake (impulse + damped decay)
4. engine — TPS spring-arm collision pull-in via `physics::raycast`
5. platform — `window.width`/`window.height` cvars
6. platform — IME composition events → `InputState`
7. platform — gamepad state (SDL gamepad bindings)
8. assets — registry eviction policy for idle entries
9. render — PBR baseline: metallic/roughness factors into lit shader
10. thirdparty — bgfx binding drift audit doc

## Script API rule

When a module gains public API that gameplay scripts could use, the
increment is not done until the function is reachable from scripts:
expose it as a `__mu_*` dynsym in the matching `src/script/*api.crl`
(usize ABI — aggregates as pointers, strings as `(ptr,len)` pairs,
str results via out-buffers, floats as f32 bit patterns), add the file
to `tools/dump_api.py`, regenerate `api/muengine_api.{h,json}`, and
document it in `Mu_docs/SCRIPT_API.md`. Raw third-party bindings
(JoltC/bgfx internals) stay engine-side — expose engine-level APIs,
not binding-level ones.

## Repos and boundaries

- **This repo** (`/home/cerie/Documents/Mu`, branch `main`): the engine.
  Everything under `src/`, `assets/`, `tools/`, `Mu_docs/`, `coral.crlb`,
  `.github/`.
- **Coral compiler/lib** (`/home/cerie/Documents/coral`, `~/.coral/lib/`):
  a *different* tree with other agents' active WIP. Do not commit files you
  didn't touch; do not "fix" compiler bugs you find — report them.
- **`mulang/`** inside this repo is the Mu language frontend/backend —
  also has parallel work. Same rule: touch only what your task needs.

## Module ownership (pick your lane, stay in it)

| Area | Paths | Notes |
|---|---|---|
| math | `src/math/` | pure value types, rarely changes |
| core | `src/core/` | cvar, profiler, alloc helpers |
| platform | `src/platform/` | SDL window/input abstraction |
| scene | `src/scene/` | entities, hierarchy, component stores |
| physics | `src/physics/` | JoltC bindings, world, contacts, body |
| render | `src/render/` | bgfx bindings, primitives, lights, debug draw |
| engine | `src/engine/` | bootstrap, loop, flycam, sceneload, demo |
| assets | `src/assets/` | registry (bookkeeping only so far) |
| script | `src/script/` | Mu script host, bindings |
| tests | `src/tests/` | shared — see TESTING.md |
| thirdparty | `src/thirdparty/` | bindings only, no logic |

Two agents in the same directory = conflict. If your task crosses lanes,
say so before starting.

Each lane's ordered backlog lives in `Mu_docs/ROADMAP.md` under the
matching `## Lane: <name>` section — work it top-to-bottom, in series.
Cross-lane milestones are under `## Programs` and unlock only when their
dependency lanes are far enough along.

## Reporting gaps

Any language, compiler (`muc`/`mulang`), Coral std, or vendored-library
limitation you hit while working belongs in **`Mu_docs/GAPS.md`** — add
an entry in the format shown there in the same commit as the workaround.
Never fix compiler/library bugs inside this repo; record them and move
on.

## The increment protocol

Every unit of work is one commit, and every commit must:

1. **Build clean**: `coralc build` (14+ modules, ~7s incremental).
2. **Pass tests**: `MU_TEST=1 ./build/muengine` → `ALL PASS`.
3. **Smoke headless** (for runtime-touching changes):
   `SDL_VIDEODRIVER=dummy MU_RENDERER=null timeout 10 ./build/muengine`
   — never leave a windowed run going; the user's desktop is live.
4. **Update docs**: `Mu_docs/ROADMAP.md` checkbox/status and a line in
   `Mu_docs/ENGINE.md` §18 implementation log. No doc update = incomplete.
5. **Commit message**: `area: what` first line, why-focused body,
   `Generated with [Devin](https://devin.ai)` + Co-Authored-By trailer.

## Coral language rules (violating these wastes a build cycle)

- **Call args evaluate right-to-left.** If an argument has side effects
  (parser reads, counter bumps), bind it to a local first. Multiple
  side-effecting args in one call = scrambled order, silently.
- `C"..."` is `cstr`; `"..."` is `str`. They do not mix.
- **Never hand-roll byte compares.** `str.equals` is optimized
  (word-at-a-time) and is the only correct way to compare strings;
  `equalsIgnoreCase` for case-insensitive. `memcmp` from
  `std::intrinsics::memory` is fine for binary blobs — a manual
  `while` loop over `ptr[i]` for equality is not.
- Arrays: `T[N] name;` — no `new[]`, no nested `[]` literals.
- No nested functions, no closures, no `static` locals.
- Braceless `if`/`else` takes exactly ONE statement — use `{}` for more.
- Struct literals use `.field = value` syntax inside `{ }`.
- `use path { name }` imports; there is no `as` aliasing in use lists.
- Module-level mutable state needs `pub` on the variable.
- `Mutex` comes from `use mutex { Mutex }` (methods on `rawptr`);
  `alloc`/`free` from `std::mman`; `println` needs `import std::ios`.

## Testing requirements

- New subsystem → new suite in `src/tests/` per TESTING.md. No new
  `MU_*_PROBE` env probes; those are legacy manual-debug tools.
- Bug fix → a `check()` that reproduces it, if feasible headless.
- Anything touching Jolt must be exercised by `physics_test` (it owns the
  only JoltC_Init in the test path).
- Renderer changes can't be unit-tested headless — verify via
  `MU_RENDERER=null` smoke + a single short windowed run ONLY if the user
  is present/approving; prefer `timeout` and `SDL_VIDEODRIVER=dummy`.

## Style

- Compact, idiomatic Coral; match surrounding file conventions.
- No comments unless they explain *why* something non-obvious exists
  (ABI quirks, workarounds, ordering hazards like the arg-eval rule).
- No dead code, no commented-out blocks, no TODO comments in committed
  code — the roadmap/docs are the place for "later".

## What "done" looks like for roadmap items

Roadmap checkboxes in `Mu_docs/ROADMAP.md` get `[x]` only when: code
merged to `main`, builds clean, tests pass, docs updated, and the feature
was verified at least headless (windowed verification noted as pending if
it couldn't run). Partial work gets `[~]` with a one-line reason.

Current picked tasks by agent 3: **10-task batch** —
physics: body state queries (pos/rot/linvel/angularvel), body controls
(angular vel, impulses, damping, friction/restitution), bodyTeleport +
bodyMoveKinematic; script: `__mu_body_*` + fuller `__mu_joint_*`
surface; scene: scenesave `character {}` + collider capsule round-trip;
engine: physicsdebug joint visualizer; render: material baseColor
texture binding into lit_cube; platform: multi-pad input slots;
tests: coverage sweep for the batch.
