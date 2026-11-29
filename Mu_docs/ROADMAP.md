# Mu Engine Roadmap

Persistent snapshot of the active engineering todo. Session todos are ephemeral;
this file is the source of truth for order and scope.

Last updated: 2026-11-18

## Ground Rules

- 3D is the primary target; 2D is a bonus shipped last.
- bgfx is the committed renderer. SDL3 is window/input/audio only.
- Scripting is intentionally shifted back, after assets.
- Linux is the current build host; Windows, macOS, and Web are first-class goals.
- M0/M1 are complete. bgfx presents on Wayland and X11; the SDL3 presenter
  remains available as a fallback.

## Roadmap

### M3 - Window and bgfx

- [x] M3 renderer: fix bgfx swapchain/presentation so the window maps and animates every frame
- [x] M3 renderer: Linux platform-data matrix (Wayland/X11), renderer type + fallback selection
  - Done: bgfx is the default renderer; `MU_SDL_RENDERER` forces SDL fallback.
  - Done: `MU_BGFX_RENDERER` selects auto/noop/vulkan/opengl/gles/d3d11/d3d12/metal/webgpu;
    `MU_BGFX_FALLBACK=0|false|off` makes the request strict.
  - Done: SDL backend name (`wayland`/`x11`/`win32`/`cocoa`/`android`/`uikit`) is logged with
    the bgfx native type; all six SDL native-handle properties are resolved.
  - Verified: Wayland presents (`wl_surface.attach`/`commit`) and maps; X11 maps.
  - Verified Linux: strict Vulkan initializes on Wayland and X11; a strict D3D11 request fails
    over to the SDL presenter; unknown renderer names fall back to auto.
  - Verified Linux pacing: X11 bgfx held ~60 fps; Wayland bgfx and SDL both showed ~30 fps
    during an unfocused run, pointing at compositor/window-focus pacing rather than the backend.
  - Done: resize/reset handling via `Renderer.resize`, platform size polling, and
    `bgfx_reset` with an updated swap chain.
- [ ] M3 renderer: verify platform-data matrix on Win32, Cocoa, Android, UIKit
- [ ] Build: per-platform coral.crlb targets, link blocks, packaged archive selection; remove Linux-only hardcoded paths
- [x] Core loop: fixed-timestep accumulator, dt clamp, vsync/frame pacing, deterministic headless stepping
  - Done: accumulator in `Loop.frame`, 0.25 s frame-time clamp, and `Loop.run` stepping exact `FIXED_DT` frames.
  - Verified: bgfx Vulkan and `MU_SDL_RENDERER=1` both report ~60 fps on Wayland;
    X11 can still drop to ~30 fps intermittently.
- [x] Core loop: remove the `_nullPhysicsUpdate` placeholder and require a real physics slot; `Loop::new` should not silently run with no simulation
  - Done: `Loop.new` now takes a physics context and update callback; `engine/main` passes `physicsSystem` directly.
  - Done: removed the physics probe path from `engine/main`.
- [x] Core diagnostics: bgfx debug callback, SDL error reporting, startup/frame telemetry
  - Done: bgfx C callback wired for fatal/trace; profiler/cache/capture slots are stubs.
  - Done: SDL window-size and renderer-vsync failures now report `SDL_GetError`.
  - Done: frame stats include sim ticks, average ms, and worst ms; run summary includes ticks.
- [ ] Renderer: diagnose intermittent ~30 fps presentation on Wayland/X11; capture focus/visibility and present timing

### Math and scene

- [x] Math: complete Vec2/Vec3/Vec4/Quat (axis-angle, slerp, matrix conversion, inverse)
  - Done: vector neg/xyz helpers; Quat axis-angle, inverse, normalize, dot, slerp,
    Mat3 conversion, and Mat3 inverse/transpose.
  - Verified with a temporary probe: rotation, inverse, shortest-path slerp,
    axis-angle round trip, and matrix round trip.
- [x] Math: Mat4, perspective, ortho, lookAt, TRS, normal matrix, frustum planes
  - Done: column-major Mat4 with mul/transform/project/transpose, perspective and
    perspectiveGL, ortho and orthoGL, lookAt, trs, normalMatrix, and Frustum planes.
- [x] Scene: engine component types (Camera, MeshRenderer, Light, RigidBody, Collider, Character) registered in ComponentRegistry
  - Done: `scene/components.crl` defines the six component types, per-type stores,
    type constants, and `componentsInit` registration.
- [x] Render extraction: scene entities resolve to render handles/draw list; ECS stays renderer-agnostic
  - Done: `render/extract.crl` turns live MeshRenderer entities into typed mesh/material
    handles plus world transforms in a caller-owned DrawList.
  - Done: the loop rebuilds the draw list before every present and passes it through
    `Renderer.draw`; scene and component code remain renderer-agnostic.
  - Verified with a temporary probe: live/dead filtering, missing-component filtering,
    handle and transform extraction, and draw-list capacity clamping.

### Renderer and materials

- [x] Render resources: mesh/material/texture/shader handles with explicit ownership and release
  - Done: `render/resources.crl` provides a single source of truth for `MeshHandle`, `MaterialHandle`,
    `TextureHandle`, `ShaderHandle`, and `ProgramHandle` with upper-16-bit generation tracking.
  - Done: caller-provided and default static table storage with slot reuse and dangling-handle protection.
  - Done: resource release routes to bgfx destroy calls when bgfx is ready, and safely no-ops headless/null.
  - Done: `extract.crl` references handles from `render::resources`; default tables wired into engine lifecycle.
  - Verified with `MU_RENDER_PROBE=1`: handle allocation, generation bumping, dangling checks,
    slot recycling, and clean release.
- [x] Render pipeline: vertex layouts, vertex/index buffers, transient buffers
  - Done: `render/vertex_layout.crl` owns a handle-tracked layout table (generation
    bumping, slot reuse, dead-handle safety) on bgfx's C99 layout API; storage from
    the game allocator; layouts begin with the active renderer type (NOOP while headless).
  - Done: `render/mesh_buffers.crl` attaches static vertex/index buffers to mesh records
    via bgfx memory refs (caller-owned data, size derived from the layout stride) and
    allocates per-frame transient buffers from bgfx's ring.
  - Done: wired into the engine lifecycle (init after render resources, shutdown at exit).
  - Verified with `MU_RENDER_PROBE=1`: layout create/add/end/stride, generation bumping,
    invalid-input rejection, static attach + replace, transient alloc/stride/index16
    checks, all against a NOOP bgfx device, with clean teardown.
- [x] Render pipeline: shader/program path (cooked/embedded bgfx binaries)
  - Done: `render/shader.crl` registers cooked shaderc binaries as staged
    ShaderHandles (caller-owned bytes; bgfx keeps the ref) and links
    vertex+fragment pairs and compute shaders into programs, enforcing stage
    pairing at the API level.
  - Done: programs do not own their shaders (destroyShaders=0); destroy order
    is program first, then shaders; everything routes through the resource
    manager's bgfx-routed destroys.
  - Verified with `MU_RENDER_PROBE=1` section 10 against a NOOP bgfx device:
    stage/null/empty rejection, junk-binary graceful handling, dead-handle
    link rejection, destroy + dangling checks.
  - Note: `tools/cook_shaders.sh` + `tools/cook_shaders.cpp` cook GLSL to
    bgfx `.sc` binaries via system `shaderc_shared` (external cook; no
    vendored shaderc in-repo).
- [x] Render pipeline: GLSL -> shaderc cook step (vendored toolchain or external cook)
  - Done: `tools/cook_shaders.sh` recooks every `assets/shaders/**/*.{vert,frag,comp}`
    to `<name>.sc` next to the source; `assets/shaders/lighting/lit_cube.*.sc`
    are the current cooked outputs.
- [x] Materials: base color, metallic/roughness, normal maps, alpha modes, culling, depth state
  - Done: `render/material.crl` owns the semantic model on MaterialRecord:
    base color factor, clamped metallic/roughness, three texture slots
    (base color / normal / metallic-roughness) with live-handle validation
    and INVALID_TEXTURE clearing, glTF-style alpha modes (opaque/mask/blend
    with cutoff), face culling, and depth test/write state bits.
  - Done: MaterialRecord gained alphaMode/alphaCutoff; fresh materials get
    engine defaults (opaque, back-face cull, depth test+write).
  - Note: the state bits are engine semantics; translating them into bgfx
    render state lands with the draw path (camera pass).
  - Verified with `MU_RENDER_PROBE=1` section 11: defaults, factor clamping,
    slot binding/validation/clearing, alpha-mode validation, cull/depth bit
    manipulation, destroy + dead-handle rejection.
- [x] Camera pass: view/projection uniforms, clear, depth, multiple views, resize handling
  - Done: `render/camera.crl` owns per-view camera state on a module default table
    (`cameraInitDefault`/`cameraShutdown`) with view/projection matrices, clear, depth,
    multiple views, and resize handling; `engine/main` wires the default camera.
  - Verified with `MU_RENDER_PROBE=1` section 12: default camera creation, apply,
    matrix math, frustum, bgfx view transform, clean teardown.
- [x] Primitive meshes: cube, sphere, plane, capsule; mesh component wiring
  - Done: `render/primitives.crl` owns primitive generators (cube 24v/36i, plane 4v/6i,
    sphere 84v/144i, capsule 228v/384i) behind a shared `_primUpload` mesh helper that
    builds POSITION/NORMAL/TEXCOORD0 layouts and attaches static buffers.
  - Verified with `MU_RENDER_PROBE=1` section 14: cube upload/attach/destroy through
    camera apply + bgfx NOOP draw submission; clean teardown.
  - Done: `MeshRenderer.prim` (PRIM_CUBE/PLANE/SPHERE/CAPSULE) resolves lazily
    through `primMesh()` in `render/primitives.crl`; `extractDrawList` prefers
    `prim` over the raw `mesh` handle, so scene data selects primitives
    without engine code. Mu-side `lib/scene.mu` mirrors the field + constants.
    Demo entities now declare `PRIM_CUBE` instead of raw handles.
- [~] Lighting: directional + point lights, normals/tangents, physically based shading baseline
  - Done: `render/lights.crl` extracts scene `Light` components + world
    transforms into the frame uniform block (first directional wins, up to
    four point slots; local +Z = toward the light). `lit_cube` shader gained
    `uLightColor`/`uViewPos`/`v_world` and unrolled `uPointPos0..3`/
    `uPointColor0..3` uniforms (12 vec4s total); `bgfx.crl` owns all light
    uniforms. Demo spawns a directional sun + point light as scene entities.
  - Verified: full 12-uniform point-light shader runs stable on Vulkan
    (10/10 clean runs) after bgfx was rebuilt from `bgfx.cmake` master —
    `packaged/linux-x86_64/lib/{libbgfx,libbimg,libbx}.a` are fresh builds
    (originals kept as `*.orig`); `bgfx_init_t` binding updated for the
    current layout (backendType/diagnostics). `tools/cook_shaders.cpp`
    emits bin-v14 metadata (`num` as u16). Remaining: tangents,
    physically based shading baseline.
- [~] Debug draw: transient line-list renderer (`render/debug_draw.crl`) with
  `debugLine`/`debugBox`/`debugAxes`/`debugGrid`; collider/query visualizers remain

### First playable loop

- [ ] 3D demo: lit cube on the Jolt ground with a movable camera; validate physics<->render sync
- [~] Input: keyboard/mouse state, just-pressed/released, wheel, focus loss (`platform/input.crl`);
  gamepad and mouse capture remain
- [x] Input: named rebindable action map (`platform/actions.crl`), runtime
  rebinding, synthetic events (`inputInjectKey`/`inputInjectMouse`)
- [~] Gameplay: fly/FPS/orbit camera modes (`engine/flycam.crl`,
  RMB-look + action-map movement + wheel; `camera.controller` cvar);
  third-person follow and editor camera remain
- [ ] Gameplay: Jolt character controller movement, jump, stairs/slopes, moving platforms
- [~] Physics: contact events via Jolt ContactListener -> entity-pair queue
  (`physics/contacts.crl`, drained by `contactDrain`); triggers via
  `addTriggerBox`/`addTriggerSphere` + `contactEventIsTrigger`; joints,
  ragdolls remain

### Scene data

- [~] Scene format: text grammar + runtime loader (`engine/sceneload.crl`,
  `MU_SCENE=` env); versioned header, named parents, typed component blocks.
  Writer/prefab-instance overrides remain
- [ ] Scene identity: entity id recycling with generations, dangling-handle safety
- [ ] Scene storage: revisit archetypes vs per-type arrays at first perf need

### Assets (M5)

- [~] Assets: registry (`assets/registry.crl`) — path/alias lookup, FNV GUIDs,
  refcounted acquire/release, loader data slots. GUID sidecars, dependency
  graph, and real unload remain
- [ ] Assets: loaders for stb images, cgltf glTF, tinyexr HDR, drlibs/stb_vorbis audio, stb_truetype fonts, FastNoiseLite, MikkTSpace
- [ ] Assets: async/background loading, hot-reload watcher, import metadata
- [ ] Assets: cooked packs with miniz/zstd, container format, shipping build path

### Debug and profiling

- [~] Debug: CVars (`core/cvar.crl`, typed registry + `MU_CVAR_*` env overrides +
  `MU_CVARS=1` dump); debug console and on-screen stats/log overlay remain
- [~] Debug: profiler instrumentation (`core/profiler.crl`, named CPU zones
  gated by `prof.enabled`, dumped at teardown); GPU zones and frame plots remain

### Scripting (M2, shifted back)

- [ ] Script: muc WallVM IR ingestion and execution; main.mu runs in the loop
- [ ] Script: lifecycle hooks onLoad/onUpdate/onEvent/onUnload and per-entity instances via ScriptBindings
- [ ] Script: expand Mu:: natives across log, timing, scene, render, physics, input, audio
- [ ] Script: @component auto-registration and component get/set natives
- [ ] Script: signals/events registry with queued deterministic dispatch
- [ ] Script: game allocator integration, @drop handling, script hot reload

### Renderer depth

- [ ] Render: directional shadow maps with PCF, then cascaded shadows
- [ ] Render: skybox, fog, HDR, tonemap, bloom, FXAA/MSAA, post-processing stack
- [ ] Render: frustum culling, instancing/batching, LOD, occlusion culling
- [ ] Render: forward+/clustered lighting, decals, lightmaps/GI
- [ ] Render: shader/material graph

### Animation, navigation, jobs, networking

- [ ] Animation: skeletal meshes, state machines, blend trees, IK, retargeting
- [ ] Navigation: navmesh generation, path queries, steering/agents
- [ ] Jobs: task system, parallel system scheduling, async asset work
- [ ] Networking: if multiplayer becomes a goal, replication/prediction/RPC layer

### Audio (M6)

- [ ] Audio: SDL3 streams, stb_vorbis/drlibs decode, master/music/sfx/ui bus mixer, voice handles
- [ ] Audio: 3D spatialization and bus effects

### UI (M6)

- [ ] UI: immediate-mode core, layout/containers/widgets, theme tokens, focus states
- [ ] UI: SDF fonts, nine-patch, localization, accessibility, game HUD/menus

### Editor (M7+)

- [ ] Editor: plan, scene viewport, hierarchy, inspector, asset browser, console, profiler, gizmos
- [ ] Editor: in-engine Mu script editor (syntax highlighting, diagnostics, live reload), integrated terminal
- [ ] Editor: play mode, prefab editing, export/cook workflow

### Platforms and testing

- [ ] Platform: Web/Emscripten main-callback loop, threads on/off split, GLES3 feature floor
- [ ] Platform: Windows/macOS/Android build, packaging, CI matrix
- [~] Testing: `src/tests/` module — 9 suites, 189 checks, headless via `MU_TEST=1` (see Mu_docs/TESTING.md). Remaining: CI wiring, replay/frame-step debugging

### 2D bonus

- [ ] 2D bonus: sprites, tilemaps, 2D lights/particles, 2D physics path
- [ ] 2D bonus: 2D tooling/import and UI integration

### Shipping

- [ ] Shipping: export/cook pipeline, per-platform packaging, game project template

## Immediate Next Step

bgfx presentation root cause was a struct-layout mismatch: the packaged
`libbgfx.a` uses an older `bgfx_init_t` layout than upstream master.
`platformData` is at offset 24 and `swapChain` at 48. The previous binding put
them at 40/64, so `nwh` landed in `width`, bgfx saw a null window handle, and
created a headless Vulkan device.

Done:

1. GLSL -> shaderc cook step — `tools/cook_shaders.sh` (external cook via
   system shaderc) covers every shader source; `.sc` outputs live beside them.
2. Primitive meshes — `MeshRenderer.prim` kind ids resolve through `primMesh()`
   at extraction; demo scene data drives cube rendering end-to-end.

Next:

1. Keep `MU_SDL_RENDERER=1` as the temporary SDL presenter fallback.
2. Diagnose intermittent ~30 fps presentation on Wayland/X11; capture
   focus/visibility and present timing.
3. Lighting: directional + 4 point lights done (bgfx rebuilt from master
   cleared the Vulkan uniform crash). Remaining: tangents + PBR baseline.
4. Debug draw: lines, grid, axes, collider wireframes, physics/query
   visualizers.
