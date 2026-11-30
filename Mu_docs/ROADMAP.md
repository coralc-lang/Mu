# Mu Engine Roadmap

Persistent snapshot of the active engineering todo. Session todos are ephemeral;
this file is the source of truth for order and scope.

Last updated: 2026-11-18

## How to use this file

Work is grouped into **lanes** — one lane per module area, matching the
ownership table in `Mu_docs/AGENTS.md`. Each lane is an ordered backlog:
items are listed top-to-bottom in dependency order, so an agent (or human)
assigned a lane works the list in series, commits each increment per the
AGENTS.md protocol, and moves down.

Lanes marked `foundation` are mostly complete and change rarely; `active`
lanes are where the current engineering effort goes. `programs` at the
bottom are cross-cutting milestones that span several lanes — they unlock
only after their dependency lanes are far enough along.

Checkbox legend: `[x]` done · `[~]` partially done (reason on the line) ·
`[ ]` not started.

## Ground Rules

- 3D is the primary target; 2D is a bonus shipped last.
- bgfx is the committed renderer. SDL3 is window/input/audio only.
- Scripting is intentionally shifted back, after assets.
- Linux is the current build host; Windows, macOS, and Web are first-class goals.
- M0/M1 are complete. bgfx presents on Wayland and X11; the SDL3 presenter
  remains available as a fallback.

---

## Lane: math — `src/math/` (foundation)

- [x] Vec2/Vec3/Vec4/Quat (axis-angle, slerp, matrix conversion, inverse)
- [x] Mat4, perspective, ortho, lookAt, TRS, normal matrix, frustum planes

## Lane: core / debug — `src/core/` + console/overlay (foundation+)

- [~] CVars (`core/cvar.crl`): typed registry, `MU_CVAR_*` env overrides,
  `MU_CVARS=1` dump, `cvarWatch` change callbacks (fire on every
  successful set, case-insensitive, ≤32 watchers). Remaining: console
  command binding (`cvar set` from the debug console once it exists)
- [~] Profiler (`core/profiler.crl`): named CPU zones gated by
  `prof.enabled`, teardown dump, frame-time history ring
  (`profFramePush`/`profFrameAt`/`profFrameStats`, 240 samples fed by
  `Loop._present`). Remaining: GPU zones (per-zone call graphs done —
  parent→child edge table + `profEdgeCalls`, dumped by `profDump`)
- [~] Debug console: `core/console.crl` model — command registry, exec
  dispatch, 64-entry history ring, settable output sink, builtins
  (`help`/`echo`/`cvar list|get|set`/`history`) — covered by
  `console_test`. Remaining: on-screen rasterization (needs a font
  path)
- [~] On-screen stats/log overlay — `core/overlay.crl` line-buffer
  model: stats header (fps, frame ms avg/max, tick/frame counters,
  live entities) rebuilt per present + 24-line scrollback via
  `overlayAddLine`, `overlayConsoleOut` console-sink bridge, all gated
  by the `overlay.enabled` cvar — covered by `overlay_test`. Remaining:
  rasterization (font/UI lane)

## Lane: platform — `src/platform/` + window/present (active)

- [~] Input (`platform/input.crl`): keyboard/mouse state, just-pressed/
  released, wheel, focus loss, synthetic injection + `inputFrameBoundary`,
  mouse capture/clip (`platformSetMouseCapture` → SDL relative mouse mode,
  auto-engaged while `flycam.look` is held), text input
  (`platformSetTextInput` → SDL_Start/StopTextInput; committed UTF-8
  lands in `InputState.text`, `inputText`/`inputInjectText`), IME
  composition (`InputState.ime` persistent buffer, `inputImeText`/
  `inputInjectIme`; also fixed `SDL_EVENT_TEXT_INPUT` 0x304→0x303 — it
  was aliasing KEYMAP_CHANGED, so real committed text never arrived),
  gamepad (`gamepadButtons`/`gamepadAxes` snapshots on InputState fed
  by `SDL_EVENT_GAMEPAD_*` via new `sdl/gamepad.crl` bindings +
  `SDL_INIT_GAMEPAD`; `inputPadConnected/Axis/Down/Pressed/Released`
  primary-pad accessors, `__mu_pad_*` script exports; multi-pad and
  hot-plug remapping not yet handled). Remaining: multi-pad slots
- [ ] Renderer: diagnose intermittent ~30 fps presentation on Wayland/X11;
  capture focus/visibility and present timing
- [ ] Platform: Windows/macOS/Android build, packaging, CI matrix —
  includes rebuilding `packaged/<platform>/lib/libbgfx*.a` from
  `bgfx.cmake` master per platform (linux-x86_64 already rebuilt; the stale
  snapshot caused the Vulkan uniform crash)
- [ ] Platform: Web/Emscripten main-callback loop, threads on/off split,
  GLES3 feature floor
- [ ] Platform: verify bgfx platform-data matrix on Win32, Cocoa, Android,
  UIKit (native handles, `MU_BGFX_RENDERER` selection, fallback)
- [ ] Build: per-platform coral.crlb targets, link blocks, packaged archive
  selection; remove Linux-only hardcoded paths

## Lane: scene — `src/scene/` (active)

- [x] Scene format (`engine/sceneload.crl` + `scenesave.crl`): text grammar,
  runtime loader, versioned header, named parents, typed component blocks,
  `sceneSaveText` writer round-trip, and `prefab "Name" { ... }` templates
  instantiated via `entity "E" prefab="Name"` with per-field override
  merge — all verified by `sceneload_test`
- [x] Scene identity: entity id recycling with generations, dangling-handle
  safety — `EntityId` is a generational handle (low 16 bits slot, high 16
  bits generation); dead slots recycle via a free list and stale handles
  fail `Scene` validation. Component stores clear on destroy via
  `Scene.onDestroy`
- [x] Scene names: display names live on `Entity.name` — the loader's
  256-entry side table is gone; `Scene::setName`/`entityName`/
  `findByName` resolve live handles, names reset on slot recycle
- [ ] Scene storage: revisit archetypes vs per-type arrays at first perf need
  (ComponentStore is sparse per-entity-id today; `aliveIds`/`alivePos` dense
  list + `composeEpoch` memoization already landed)

## Lane: physics — `src/physics/` (active)

- [~] Contact events (`physics/contacts.crl`): Jolt ContactListener →
  mutex-guarded entity-pair ring, `contactDrain`, `ContactStats` counters
  (pushed/dropped/filtered/drained), drop-newest overflow policy, per-entity
  watch filter (`contactWatch*`), `contactInject` for synthetic events,
  and contact-point data — the listener is `CreateEnhanced`, so
  `ContactManifold` normal + world contact points land in a second
  entity-pair ring drained via `contactPointDrain`, point counters in
  `ContactStats`. Triggers via `addTriggerBox`/`addTriggerSphere` +
  `contactEventIsTrigger`. `engine/contactboard.crl` fans the rings
  out per sim tick into a queryable snapshot + persistent touching
  set (`contactBoardTouching`/`TouchingFor`); `physicsdebug` reads the
  board instead of draining the ring itself
- [~] Physics: joints (`physics/joints.crl`) — point/fixed/hinge/slider/
  distance/spring via JoltC constraints, world-space anchors,
  enable/remove/subtype queries; per-joint live tuning (hinge angle/
  limits/motor, slider position limits, distance min/max). Covered by
  `physics_test` incl. a 3-layer mask audit (mutually masked-off layers
  pass through each other, still land on shared ground). Remaining:
  ragdolls
- [~] Physics: wheeled vehicles (`physics/vehicle.crl`) —
  `vehicleCreate` attaches a Jolt `VehicleConstraint` (4 wheels,
  front steer / rear differential) to an entity's dynamic body,
  creating a box chassis when absent; `vehicleDrive`/`vehicleThrottle`
  feed driver inputs, `vehicleDestroy`/`vehicleWheelCount` manage the
  lifecycle (tracked in the world's vehicle table, cleaned in `stop()`).
  Gotcha encoded: Jolt leaves `mVehicleCollisionTester` null — a ray
  tester on the chassis' object layer is mandatory or `OnStep` segfaults.
  Per-wheel API: steer/spin get+set, rotation, contact state,
  suspension length, contact normal (`vehicleWheel*`). Covered by
  `physics_test` (attach, wheel count, drive input, per-wheel state).
  Remaining: trailers/tracked vehicles, per-wheel drive/brake split
- [~] Gameplay: Jolt character controller (`physics/character.crl` over
  CharacterVirtual) — create/move/jump/teleport/ground-state API;
  `physics_test` covers landing, walking, wall blocking, jump, stairs
  (0.3 m risers via ExtendedUpdate walk-stairs), ground-body/velocity
  queries, and moving-platform carry (ground velocity blended into
  `characterMove`); engine `physicslink` wires the `Character` component
  and dedupes repeat `sceneApplyPhysics` calls via `bodyExists`/
  `characterExists`; `characterFor(world, entity)` returns the canonical
  drivable `Character` for bridge-spawned entities. The `Character`
  component carries per-entity overrides (radius/height/speed/slope/
  mass/strength/layer; <=0 / ~0u inherit the `physics.character.*`
  cvar preset) settable from `.scene` `character { }` blocks and
  prefab templates; `ComponentStore.add` now zeroes recycled slots so
  fresh components can't leak stale fields. `_parseF32` switched to
  `strtod` — the digit*place walk was off by an ulp on non-dyadic
  literals. Remaining: slope-angle tuning defaults per biome/vehicle
- [~] Physics perf: sleeping bodies done — `addBoxNoSleep`/`addSphereNoSleep`
  opt out at creation, `bodyIsAwake`/`bodyWake` query/force the active set
  (JoltC `IsActive`/`ActivateBody`/`ResetSleepTimer`/`AllowSleeping`);
  broadphase layer audit covered in `physics_test`. Remaining: contact
  mutex → per-frame drain into scene arrays under heavy collision

## Lane: render — `src/render/` (active)

- [~] Lighting (`render/lights.crl` + `lit_cube`): directional + 4 point
  lights extracted from scene `Light` components; `lit_cube` is now
  metallic/roughness PBR (GGX/Smith/cook-torrance) fed by the
  `uMaterial` uniform from `MaterialRecord` factors — windowed visual
  verification pending. Remaining: tangents, texture sampling
  (baseColor/normal/metallicRoughness slots exist, not yet bound)
- [~] Debug draw (`render/debug_draw.crl`): `debugLine`/`debugBox`/
  `debugAxes`/`debugGrid` via transient buffers + own cooked shader.
  Collider wireframes + new-contact flashes shipped via
  `engine/physicsdebug.crl` behind the `debug.physics` cvar, plus
  query visualizers (`physicsDebugRay`/`SphereCast`/`Overlap` — run the
  real query, draw hit/miss through debug_draw; the TPS spring-arm ray
  is drawn when the cvar is on). Windowed verify pending
- [x] Render: frustum culling in `extractDrawList` (sphere-vs-frustum reject
  before submit — biggest available render win) — windowed verify pending
- [ ] Render: directional shadow maps with PCF, then cascaded shadows
- [ ] Render: skybox, fog, HDR, tonemap, bloom, FXAA/MSAA, post-processing
- [ ] Render: instancing/batching, LOD, occlusion culling (forward+/
  clustered lighting, decals, lightmaps/GI are later still)
- [ ] Render: shader/material graph
- [x] Materials → draw path: `materialDrawState` translates
  `MaterialRecord` alpha/cull/depth bits into the bgfx state word —
  BLEND adds `BGFX_STATE_BLEND_ALPHA`, MASK discards in the lit shader
  via the `uAlphaState` uniform (mode + cutoff), cull/depth map to
  CW/CCW + WRITE_Z/DEPTH_TEST_LESS. Covered by `render_test`; windowed
  visual verify pending

## Lane: engine — `src/engine/` (active)

- [~] 3D demo: lit cube dropped onto the Jolt ground with movable camera —
  `addBox` bodies under the demo meshes, physics step writes transforms
  back for extract. Windowed verify of the visible drop/settle pending
- [~] Gameplay cameras (`engine/flycam.crl`): fly + FPS modes + orbit +
  third-person follow (`flyCamFollow`), `camera.controller` cvar,
  screen shake (`flyCamShake` + `flycam.shake*` cvars), TPS spring-arm
  boom collision via `flyCamSetPhysics` + `physics::raycast`.
  Remaining: editor camera
- [x] Engine loop: deterministic headless frame-step API for replays/tests
  — `Loop::step(n)` runs n fixed sim+present pairs with no wall-clock or
  platform pump; covered by `engine_test`
- [x] Engine: scene writer round-trip — `sceneSaveText` serializes live
  entities (names, local transforms, parent links, component blocks) back
  to the loader grammar; covered by `sceneload_test`
- [x] Engine: scene→physics bridge — `sceneApplyPhysics`
  (`engine/physicslink.crl`) materializes rigid_body/collider/character
  components into Jolt bodies + CharacterVirtuals on world start;
  capsule colliders warn-and-skip pending a capsule body API

## Lane: assets — `src/assets/` (active, M5)

- [~] Registry (`assets/registry.crl`): path/alias lookup, GUIDs
  (`.guid` sidecar wins over the FNV path hash; `assetGuidPersist` writes
  sidecars), refcounted acquire/release, loader data slots, unload hooks,
  dependency edges (`assetAddDependency`, 8-asset cap, canonical paths).
  Remaining: eviction
- [~] Assets: loaders — stb image decode → registry payload → RGBA8 bgfx
  texture (`assets/texture.crl` + `render/texture.crl`); decode, dedup,
  refcount/unload and failure paths covered by `assets_test`, windowed
  texture upload verify pending. Remaining: cgltf glTF, tinyexr HDR,
  drlibs/stb_vorbis audio, FastNoiseLite, MikkTSpace (stb_truetype font
  metrics/glyph-index layer landed in `assets/font.crl`; bitmap/SDF
  rasterization remains for the UI lane)
- [ ] Assets: async/background loading, hot-reload watcher, import metadata
- [ ] Assets: cooked packs (miniz/zstd), container format, shipping path

## Lane: script — `src/script/` + `mulang/` (queued, after assets)

- [ ] Script: muc WallVM IR ingestion and execution; main.mu runs in the loop
- [ ] Script: lifecycle hooks onLoad/onUpdate/onEvent/onUnload and
  per-entity instances via ScriptBindings
- [ ] Script: expand Mu:: natives across log, timing, scene, render,
  physics, input, audio (dynsym surface exists for scene
  `__mu_scene_*`/`__mu_comp_*`, physics `__mu_physics_*`/`__mu_body_*`/
  `__mu_character_*`, and module `__mu_asset_*`/`__mu_input_*`/
  `__mu_action_*`/`__mu_cvar_*` — see `Mu_docs/SCRIPT_API.md`; Mu::
  binding-table names still pending)
- [ ] Script: @component auto-registration and component get/set natives
- [ ] Script: signals/events registry with queued deterministic dispatch
- [ ] Script: game allocator integration, @drop handling, script hot reload
- [ ] Script: unblocked by compiler work — muvm aggregate-value bugs
  (struct payloads, backward-branch loops) live in the coral tree, not here

## Lane: tests — `src/tests/` (active)

- [~] Test module: 11 suites headless via `MU_TEST=1`
  (see `Mu_docs/TESTING.md`). Remaining: coverage gaps per lane — each new
  subsystem lands with a suite per the AGENTS.md protocol
- [x] Testing: CI wiring — `.github/workflows/test.yml` bootstraps coralc
  (dist C seed → self-compile), builds the engine, runs `MU_TEST=1` on
  every push/PR. Steps verified locally end-to-end; first Actions run
  pending
- [x] Testing: replay/frame-step debugging hooks — `Loop.tickHook`
  fires once per fixed sim tick (post-increment `simTicks`) and
  `Loop::fingerprint()` mixes tick/present counters plus every live
  entity's world transform into a deterministic FNV-1a hash for
  replay comparison; covered by `engine_test`
- [x] Testing: sanitizer + valgrind runs — `tools/test-asan.sh` (ASan,
  `MU_ASAN_RECOVER=1` survey mode) and `coralc build test-valgrind`
  memcheck; commands documented in TESTING.md. First ASan run caught a
  global-buffer-overflow in the in-flight stb loader (reported)

## Lane: thirdparty — `src/thirdparty/` + `packaged/` (support)

- [ ] Rebuild `packaged/{windows,macos,arm64}/lib/libbgfx*.a` from
  `bgfx.cmake` master via CI dispatch (linux-x86_64 done locally)
- [x] Audit vendored binding drift vs upstream headers — first pass done:
  `Mu_docs/BGFX_BINDING_AUDIT.md` records method + findings. Caught and
  fixed `bgfx_set_view_rect` arity drift (missing min/maxDepth floats →
  garbage depth range) and `cache_read` bool→u8. Repeat after each bgfx bump

---

## Programs (cross-lane, unlock in order)

These span multiple lanes; start one only when its dependencies are far
enough along. Each program gets its own ordered sub-list when activated.

### Animation, navigation, jobs, networking

- [ ] Animation: skeletal meshes, state machines, blend trees, IK, retargeting (needs render lane: skinning path)
- [ ] Navigation: navmesh generation, path queries, steering/agents (needs physics lane: character controller)
- [ ] Jobs: task system, parallel system scheduling, async asset work (needs assets lane: async loading)
- [ ] Networking: if multiplayer becomes a goal — replication/prediction/RPC layer

### Audio (M6)

- [ ] Audio: SDL3 streams, stb_vorbis/drlibs decode, master/music/sfx/ui
  bus mixer, voice handles (needs assets lane: audio loaders)
- [ ] Audio: 3D spatialization and bus effects (needs render lane: listener pose)

### UI (M6)

- [ ] UI: immediate-mode core, layout/containers/widgets, theme tokens,
  focus states (needs platform lane: text input; core lane: cvar console hooks)
- [ ] UI: SDF fonts, nine-patch, localization, accessibility, game HUD/menus
  (needs assets lane: font/texture loaders)

### Editor (M7+)

- [ ] Editor: plan, scene viewport, hierarchy, inspector, asset browser,
  console, profiler, gizmos (needs render lane: debug draw + culling;
  scene lane: writer; core lane: console)
- [ ] Editor: in-engine Mu script editor (syntax highlighting, diagnostics,
  live reload), integrated terminal (needs script lane)
- [ ] Editor: play mode, prefab editing, export/cook workflow (needs
  assets lane: cooked packs)

### Platforms & packaging

- [ ] Platform: per-platform build/packaging/CI matrix (tracked in platform
  lane; this program owns release packaging + game project template)
- [ ] Shipping: export/cook pipeline, per-platform packaging, game project
  template (needs assets cooked packs + editor export workflow)

### 2D bonus (last)

- [ ] 2D bonus: sprites, tilemaps, 2D lights/particles, 2D physics path
- [ ] 2D bonus: 2D tooling/import and UI integration

---

## Immediate Next Step

Per-lane starting points (any lane can be picked up independently; tests
lane should ride along with every other lane per AGENTS.md):

1. **scene**: archetype-vs-array storage revisit at first perf need.
2. **render**: debug query visualizers, then shadow maps.
3. **physics**: joints, then the Jolt character controller (contact-point
   data needs a JoltC manifold binding first).
4. **engine**: windowed verify of the demo drop/settle, then gameplay
   depth on the loop.
5. **tests**: coverage gaps per lane as subsystems land.
6. **assets**: next loader (cgltf glTF); windowed verify
   for the stb texture path.
