# Hardcoded values audit

Survey of literals that other engines would expose as cvars, config
files, assets, or per-instance fields. Grouped by subsystem; each entry
notes the site, the value, and what "dynamic" would look like here.

**Status (post-promotion pass):** the loop timing, physics tuning,
render clear/vsync, and flycam rows below are now cvar- or
component-driven — see "Resolution status" at the bottom for what
landed and what remains.

Two mechanisms already exist and are the natural upgrade path:

- **cvars** (`core/cvar.crl`) — typed, runtime-settable, `MU_CVAR_*`
  env overrides, change watchers. Anything gameplay/render-facing
  should land here first.
- **`.scene` files** (`engine/sceneload.crl`) — per-entity component
  fields. Anything per-object belongs there, not in code.

Compile-time capacities are a deliberate design choice (static storage,
no allocator) — they are listed for completeness but are *not* gaps
unless a project outgrows them.

## Loop / timing — `src/core/core.crl`

| Site | Value | Should be |
|---|---|---|
| `FIXED_DT` (L17) | 1/60 s | cvar `engine.fixedDt` or config; affects determinism/replay |
| `MAX_FRAME_TIME` (L19) | 0.25 s spiral-of-death cap | cvar `engine.maxFrameTime` |
| `STATS_INTERVAL_SECONDS` (L18) | 1.0 s | cvar `engine.statsInterval` |
| `MuDrawItems` capacity (L103) | 4096 draw items | tied to `ENGINE_SCENE_CAPACITY`; fine as const |

## Debug console / profiler — `src/core/`

| Site | Value | Should be |
|---|---|---|
| `CVAR_MAX` (cvar.crl L18) | 128 cvars | capacity, ok as const |
| `CVAR_WATCH_MAX` (cvar.crl L41) | 32 watchers | capacity |
| `MuCvarEnvScratch` (cvar.crl L74) | 160 bytes, name limit ~150 | capacity |
| `CONSOLE_CMD_MAX` / `CONSOLE_HISTORY_MAX` (console.crl L13-14) | 32 / 64 | capacity; history depth could be a cvar later |
| `PROF_ZONE_MAX` / `PROF_STACK_MAX` / `PROF_FRAME_HISTORY` (profiler.crl L10-13) | 32 / 16 / 240 | capacity; 240 ≈ 4 s @60 fps is a UX choice, could be cvar `prof.history` |

## Platform / input — `src/platform/`

| Site | Value | Should be |
|---|---|---|
| `PLATFORM_DEFAULT_WIDTH`/`HEIGHT` (window.crl L21-22) | 1280×720 | cvar `display.width`/`display.height` or config; env override is the cheap fix |
| `INPUT_KEY_COUNT` (input.crl L16) | 512 keys | capacity (SDL scancode space) |
| `INPUT_TEXT_MAX` (input.crl L35) | 256-byte text buffer | capacity; IME composition can exceed this — see GAPS if hit |
| `ACTION_MAX` / `ACTION_BINDS_MAX` (actions.crl L16-17) | 64 actions / 8 binds each | capacity |

## Physics — `src/physics/`, `src/engine/bootstrap.crl`

| Site | Value | Should be |
|---|---|---|
| gravity (bootstrap.crl L111) | (0, −9.81, 0) | **cvar `physics.gravity`** — per-level/zero-g games need this |
| `DEFAULT_CAPACITY` (world.crl L35) | 4096 bodies | capacity |
| `WORLD_CHAR_CAP` (world.crl L71) | 64 characters | capacity |
| `WORLD_JOINT_CAP` (world.crl L97) | 64 joints | capacity |
| Jolt `PhysicsSystem_Init` (world.crl L239-243) | maxBodies=capacity, **numBodyMutexes=0, maxBodyPairs=1024, maxContactConstraints=1024** | the three 1024s are solver tuning — should be cvars or derived from capacity |
| Temp allocator (world.crl L209) | 16 MiB | cvar `physics.tempAllocMB` |
| Job system (world.crl L210) | 2048 jobs / 8 barriers / **1 thread** | thread count should be `hardware_concurrency − 1` or a cvar; 1 thread leaves perf on the table |
| `collisionSteps` (world.crl L332) | 1 | cvar `physics.collisionSteps` — tunneling fix knob |
| friction / restitution (body.crl L63-64) | 0.5 / 0.0 | **component fields on `RigidBody`** — every engine exposes these per-body |
| box convex radius (body.crl L95,103,127,184) | 0.05 | material/physics-material asset field |
| `characterConfig()` (character.crl L23-31) | radius .35, halfHeight .55, slope 50°, mass 70, strength 100 | partially per-character fields; slope/mass especially should be settable per entity or via cvar defaults |
| `CONTACT_QUEUE_CAP` / `CONTACT_WATCH_CAP` (contacts.crl L46,49) | 2048 / 256 | capacity |
| `MAX_LAYERS` (layers.crl L23) | 8 | capacity; the *layer assignments* are already data-driven |

## Scene / components — `src/scene/`

| Site | Value | Should be |
|---|---|---|
| `ENGINE_SCENE_CAPACITY` / `ENGINE_PHYSICS_CAPACITY` (state.crl L12-13) | 4096 | capacity; `engine.maxEntities` cvar already reports it |
| `COMPONENT_CAPACITY` (components.crl L60) | 4096 | capacity |
| `ENTITY_INDEX_LIMIT` (scene.crl L22) | 65535 live entities | generational-id design limit — document, don't change casually |

## Render — `src/render/`

| Site | Value | Should be |
|---|---|---|
| `MU_CLEAR_COLOR` (camera.crl L21) | 0x20242cff | cvar `render.clearColor` — every engine exposes this |
| camera defaults (camera.crl L101-103) | pos (0,0,5), target origin | demo/sceneload concern, not engine |
| sceneload camera defaults (sceneload.crl L462-465, 474-477) | fov 60°, aspect 16:9, near .1, far 100 | fine as file-format defaults; document in format spec |
| `DEFAULT_MESH/MATERIAL/TEXTURE` capacities (resources.crl L660-664) | 1024 / 1024 / 1024 / 256 / 256 | capacity |
| `DEFAULT_LAYOUT_CAPACITY` (vertex_layout.crl L73) | 256 | capacity |
| `DEFAULT_CAMERA_CAPACITY` (camera.crl L48) | 16 | capacity; multi-view needs more |
| **point light cap = 4** (lights.crl L21-22, L70) | `Vec4[4]` arrays, `points < 4` | shader uniform layout today; real engines sort/cluster lights — at minimum make the count a named const + cvar so the shader and extractor can't drift |
| light fallback values (lights.crl L34-35) | dir (0.371,0.743,0.557), white ×1.0 | ambient/fallback light should be cvars (`render.ambientDir`, etc.) |
| `DEBUG_MAX_VERTS` (debug_draw.crl L41) | 8192 verts | capacity |
| vsync | **1, hardcoded in bgfx init path** (bgfx.crl L193 log) | cvar `render.vsync` + `render.maxFps` — standard engine knobs |
| `MU_STATE_DEFAULT` (material.crl L41) | depth test+write, cull back | material asset field — already partially exposed via `materialDrawState` |

## Demo scene — `src/engine/demo.crl`

The entire demo is hardcoded by design (it's a smoke-test scene), but
these are the values a "real" first level would move into `.scene`/
materials:

- Shader blob buffers `DemoVertBlob`/`DemoFragBlob` = 4096 bytes (L49-50)
- Shader paths `assets/shaders/lighting/lit_cube.*.sc` (L122-124)
- Material colors: cube (1.0, 0.55, 0.2), ground (0.25, 0.28, 0.34) (L163-164)
- Spawn transforms: cube (0,3,0)×0.8, ground (0,−0.25,0)×(6,0.25,6) (L166-174)
- Physics half-extents: ground (3, .125, 3), cube (.4³) (L186-189)
- Sun dir (0.371, 0.743, 0.557), sun color (1, .96, .9) ×1.2; point light
  (1, .6, .3) ×6.0 at (2.5, 1.6, 1.5) (L196-215)
- Camera: fov 60°, near .1, far 100; pos (0, 3.2, 7), target (0, .8, 0) (L222-230)
- Grid 12×12 @1 m spacing, axes 1.5 m, light-marker lines (L274-289)

## Scene file format defaults — `src/engine/sceneload.crl`

- `PREFAB_CAP` = 64 (L271)
- Fresh-component defaults: camera fov 60°/aspect 16:9/near .1/far 100;
  light color white, intensity 1.0; body mass 1.0, motion static;
  collider halfExtent (.5,.5,.5), radius .5, shape box
- These are reasonable *format* defaults — the gap is documentation,
  not code. ENGINE.md should state them.

## Assets / script

| Site | Value | Should be |
|---|---|---|
| `ASSET_MAX` / `ASSET_DEP_CAP` (registry.crl L13,17) | 1024 / 8 deps | capacity |
| `IMAGE_CHANNELS` (texture.crl L28) | 4 (RGBA8) | fine for now; HDR/exr path will need a format field |
| `EXT_MAX_ENTRIES` (extension.crl L24) | 32 script symbols | capacity |
| `CONT_MAX` (mucont.crl L16) | 1024 containers | capacity |

## Already dynamic (env/config surface today)

`MU_CVAR_<NAME>` per-cvar override, `MU_CVARS=1` dump, `MU_SCENE`,
`MU_SDL_RENDERER`, `MU_BGFX_RENDERER`, `MU_BGFX_FALLBACK`, `MU_TEST`,
`MU_RENDER_PROBE`, `MU_EXTENSION`/`MU_SCRIPT` (script host).

## Recommended promotion order

1. ~~**cvars for tuning knobs**~~ — done: `engine.fixedDt`,
   `engine.maxFrameTime`, `engine.statsInterval`, `physics.*` (17),
   `character.*` (5), `render.clearColor`, `render.vsync`,
   `flycam.*` (5).
2. ~~**Per-body physics material fields**~~ — done: `RigidBody.friction`/
   `restitution` (.scene keys, −1 = inherit) + `setBodyMaterial`;
   `physics.convexRadius` cvar covers the shape default.
3. ~~**Character tuning**~~ — done: `world.charDefaults` fed by
   `character.*` cvars; per-entity overrides still future work.
4. **Light count** — `MU_POINT_LIGHT_MAX` now names the cap and the
   extractor/uniforms derive from it; the shader's baked array size is
   documented as the coupling point. Clustering stays a roadmap item.
5. ~~**Jolt solver constants**~~ — done: `physics.maxBodyPairs`,
   `maxContactConstraints`, `tempAllocMB`, `jobThreads` (-1 = Jolt
   auto-detect), `collisionSteps`.
6. Leave capacities as compile-time consts; revisit only if a title
   needs more (they're already centralized per subsystem).

## Resolution status

**Dynamic now:** loop timing (3 cvars + live watchers), physics
gravity (live `setGravity` + watchers), solver sizes/temp/threads/
collision steps, body material defaults + per-body friction/
restitution, convex radius, character preset, clear color, vsync,
flycam tuning.

**Still hardcoded (accepted or pending):**

- ~~`render.maxFps`~~ — done: `Loop.maxFps` paced by `_paceUntil`
  (SDL_Delay + monotonic spin) at the end of `frame()`; 0 = unlimited,
  live via watcher.
- Per-entity character overrides (slope/mass/strength per character) —
  `charDefaults` is world-wide today.
- Per-shape convex radius — `Collider` has no field; the cvar is the
  only knob until shape-level materials exist.
- Light *count* — compile-time bound by the shader uniform block;
  `MU_POINT_LIGHT_MAX` keeps C side consistent, raising it needs a
  shader edit + recook.
- ~~`PLATFORM_DEFAULT_WIDTH`/`HEIGHT`~~ — done: `window.width`/
  `window.height` cvars feed `platformSetWindowSize` before
  `platformInit`; the consts remain only as fallback defaults.
- Demo scene contents — intentionally hardcoded smoke-test scene;
  `.scene` files are the dynamic path.
- `.scene` format defaults — now documented in ENGINE.md §15.
