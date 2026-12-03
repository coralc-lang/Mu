# Mu Engine — Design Notes

**Mu Engine** — a game engine written in **Coral**, with **Mu** as its
scripting language (Mu scripts : engine = GDScript : Godot). Lives in this
repo alongside the Mu compiler (`Mu_coral/`), the language spec (`DESIGN.md`),
and the copied Coral std (`std/`). Everything below is **Decided** unless
listed under Open items.

---

## 1. Goals — **Decided**

- One repo = language + engine. The Mu compiler (`muc`) is the toolchain; the
  engine is its first and primary client. **`muc` emits WallVM IR**
  (see `IR.md`); the script host consumes it.
- Engine core in Coral (compiled natively), gameplay in Mu (compiled by
  `muc`).
- **Multiplatform, everywhere:** Linux, Windows, macOS, **and Web** — all
  four are first-class targets, not afterthoughts. Every subsystem chosen
  below is judged against that bar.
- **3D-first:** meshes, cameras, lighting, 3D physics are in scope. The
  engine is for small/mid-scale 3D games (indie scale complexity, honest
  scope).
- **Headless first.** M0–M2 run with no window; the renderer is a stub
  interface from day one so real backends slot in later without touching
  gameplay or scene code.
- Scaffold, not perfection: every subsystem starts as a real interface with a
  minimal implementation, growing milestone by milestone.

## 2. Technology choices — **Decided**

| Concern | Choice | Why |
|---|---|---|
| Windowing / input / gamepad | **SDL3** | Only option with first-party support for all four targets (Linux X11+Wayland, Windows, macOS, Web/Emscripten), plus dialogs/clipboard; GLFW has no official web platform, sokol is X11-only and single-window |
| Audio | **SDL3 audio** | Comes free with the windowing choice; works on all four targets incl. Web |
| Rendering | **bgfx** | Graphics-API agnostic — GLES3 / OpenGL / Vulkan / Metal / D3D11 / D3D12 / WebGPU chosen at runtime from one code path, so "any backend" comes for free; GLES3 keeps Web + low-end phones in range. Behind the engine's renderer interface |
| Script output | **WallVM IR** (`muc` → host) | The compiler's decided backend |
| Assets | **Handle-based + hot reload** | Stable id/alias per asset; source formats in dev with hot reload, cooked packs for shipping |
| UI style | **Custom immediate-mode UI** | One paradigm for game HUD/menus and the future editor, drawn by the renderer (Dear ImGui-style) |

## 3. Architecture layers — **Decided**

```
scripts/            Mu gameplay scripts (*.mu)
Mu_engine/
  script/           script host: loads WallVM IR, exposes natives, drives lifecycleA
  scene/            entities, components, transform hierarchy
  render/           renderer interface (stub → GL backend at M3+)
  input/            input abstraction over SDL3 events
  audio/            audio over SDL3
  ui/               immediate-mode UI (game UI + future editor)
  assets/           handle table, aliases, loaders, hot-reload watcher
  core/             game loop, time, logging, math glue
  platform/         window/event loop over SDL3 (headless mode until M3)
```

- Upper layers only call lower ones. Nothing below `script/` knows Mu exists
  except the script host itself.
- The renderer/input/audio/ui are **interfaces with a null implementation**
  until their milestone — the engine runs headless, but call sites are
  already written against the final API.
- **Error convention:** failure sites return std `Option`/`Result` — never
  bool or status codes. `Option` when absence needs no message (lookup miss,
  full storage, decode failure with no vendor reason); `Result<T, E>` when
  the caller may report why — `E = str` for engine-written literals,
  `E = String` when the message is copied out of a vendor buffer before it
  is freed. Predicates (`has`, `alive`) stay `bool`; idempotent no-ops stay
  `void`. Vendor ports expose raw externs; engine-facing wrappers
  (`stb::loadImage`, `tinyexr::loadEXR`, `drlibs::loadWavF32`, ...) do the
  wrapping.

## 4. Scene model — **Decided**

- `Scene` owns `Entity` records (stable `u32` id, alive flag) and per-type
  component storage (struct arrays keyed by component type, appended by id).
- Transform hierarchy: parented entities (3D transform + children).
- No inheritance anywhere — matches Mu's composition-only rule (DESIGN §2).
- **Scaffold (2026-10-09):**
  - `ComponentRegistry` (in `scene/scene.crl`) — the component **type
    table**: `add(name, store)` once per type (duplicate/full → `Err`),
    then `storeFor(name)` / `has(entity, name)` resolve by name. The M0
    demo registers `demo`; @component auto-registration (DESIGN §16) and
    the M2 component get/set natives (§11) feed/dispatch through this
    same table — one add line per component type.
  - `ScriptBindings` (in `script/bindings.crl`) — entity → script path:
    composition-only attachment, multiple scripts per entity,
    `bind` rejects dead entities, `unbind` / `countFor`. M2 instantiates
    one script instance per binding (§5).
  - Still open (§17): id recycling/generations, archetypes — per-type
    arrays stay until a perf need forces a revisit.
- Systems are plain Coral functions run in a fixed order by the loop:
  `sceneUpdate(scene, dt)`, later `physicsStep`, `scriptUpdate`, …
- Mu scripts receive entities by id and access components through engine
  natives — scripts never see Coral memory directly.

## 5. Mu script integration — **Decided**

- Scripts are `.mu` files under `Mu_engine/scripts/` (demo: `main.mu`).
- The engine exposes its API as a **Mu library, prelude-style** (DESIGN
  §14): built-ins like `frame()` are always in scope — scripts never must
  declare them, and calls are bare identifiers (no `@` prefix; `@` never
  starts an expression, DESIGN §1). An explicit `use Mu::<module>::<fn>;`
  (DESIGN §2 — e.g. `use Mu::timing::frame;`) is the idiomatic way to
  *record* which library symbols a script depends on — reader tracking,
  `{...}` grouping, `as` aliases — it does not gate access. The **native
  registry** is keyed by those full library paths (`Mu::...` → function
  pointer); the host resolves every referenced symbol at load and errors
  with the path if missing. **`@extern` is reserved for genuinely foreign
  functions** — C/C++ the engine does not provide (DESIGN §14) — engine
  API never goes through `@extern`.
- **Scripts bind to entities:** `ScriptBindings` pairs an entity id with a
  script path (§4 scaffold), alive-checked at `bind` time. M2 runs one
  script instance per binding with the entity as its context.
- Script lifecycle hooks the engine calls each frame:
  `fn onLoad()`, `fn onUpdate(dt: f32)`, `fn onEvent(...)`, `fn onUnload()`.
  Any of these may be absent. `muc` emits `<name>.manifest.json` next to
  the compiled library mapping each hook to its mangled `.so` symbol;
  the host dlopens the library and resolves hooks through it.
- **Extension manifest (`*.muext`, Godot `.gdextension` style):** an
  INI-style file declaring which compiled library the engine loads per
  platform. `[lib]` entries are keyed `"<os>.<arch>"` with `os.*` and `*`
  fallbacks; paths resolve relative to the manifest's directory:

  ```
  [lib]
  linux.x86_64   = "build/game.so"
  windows.x86_64 = "build/game.dll"
  macos.arm64    = "build/game.dylib"
  ```

  Library selection order: `MU_EXTENSION=<file.muext>` → `./mu.muext`
  (conventional default) → `MU_SCRIPT=<file.so>` (direct path, debug).
  Platform matching uses the engine's compile-time target
  (`flag (platform)` / `flag (arch)`), so a manifest can ship entries for
  every platform and each build picks its own.
- Script host lives in `src/script/`: `loader.crl` (dlopen + manifest
  hooks + per-tick `__mu_log_*` drain), `extension.crl` (`.muext`
  parse/match), `bootstrap.crl` (singletons, library selection,
  Loop wiring). `main()` only calls `scriptBoot()` /
  `scriptLoadConfigured()` / `scriptShutdown()`.
- Scripts are compiled by `muc` ahead of time to **WallVM IR** (asset-pipeline
  step); the script host runs it. The host API is stubbed behind
  `ScriptHost.load()` until M2.
- Value boundary: only Mu's engine-known types cross it — `EntityId (u32)`,
  scalars, `Vec2/Vec3` (DESIGN §3 built-ins), `str`. No Coral structs leak
  into Mu.
- Memory: script code never allocates or frees by hand — the compiler
  injects alloc/free (DESIGN §6, engine side §10); all Mu heap traffic
  routes through the engine game allocator.

## 6. Main loop — **Decided**

```
while running:
    dt = clock.tick()          # fixed max, clamped
    platform.pump()            # SDL3 events → input (no-op headless)
    scene.update(dt)
    script.update(dt)
    ui.frame()                 # immediate-mode build pass
    render.draw(scene, ui)     # null renderer: no-op until M3
    frame++
```

- Fixed logical timestep (1/60) with the loop capped for tests (e.g. 600
  frames in CI), variable dt allowed later.
- Loop is drivable headless and deterministically (no wall-clock dependence
  in tests). On Web, the same loop is driven by SDL's main-callbacks /
  requestAnimationFrame — structure the loop body as a callable `frame()`
  from day one.

## 7. Directory layout — **Decided**

```
Mu/
  DESIGN.md  IR.md  IMPORTANT.md  grammar.md   # language docs
  ENGINE.md                                     # this file
  Mu_coral/          # muc sources (Coral)
  Mu_examples/       # language examples
  std/               # copied Coral std
  Mu_engine/
    coral.crlb       # build file (modules, tasks, deps, phases)
    src/
      engine/        # entry module: lib.crl + main.crl (the `main()` entry)
      math/          # Vec3/Quat/RVec3 — methods, chainable
      scene/         # entities, transform hierarchy, ComponentStore
      render/        # Renderer fn-ptr interface (+ null backend)
      physics/       # JoltC v5.6.0 extern port
      sdl/           # SDL 3.4.18 extern port (window/input/audio only, ready before M3)
      bgfx/          # bgfx C99 extern port (graphics-API-agnostic backend, ready before M3/M4)
      stb/           # stb_image/write/truetype port (assets, SDF fonts)
      cgltf/         # cgltf port (glTF 2.0 mesh import)
      miniz/         # miniz port (deflate/zip for cooked packs)
      tinyexr/       # EXR decode/encode port (HDR, lightmaps)
      drlibs/        # WAV/MP3/FLAC decode port (dr_libs)
      fastnoise/     # FastNoiseLite port (procedural noise)
      mikktspace/    # MikkTSpace port (tangent generation)
      alloc/         # mimalloc game allocator (std::allocator surface)
      core/          # logging, FIXED_DT, the Loop
      platform/      # headless pump/quit (SDL3 lands at M3)
      script/        # ScriptHost + FNV-1a binding table; IR execution at M2
    native/          # CMakeLists, jolt_smoke.c, mu_{stb,cgltf,drlibs,fnl}.c impl TUs
    third_party/     # jolt (5.6.0), JoltPhysicsC, SDL (3.4.18), stb, cgltf, miniz,
                     # tinyexr, dr_libs, FastNoiseLite, MikkTSpace — trimmed, .git-stripped
    scripts/         # Mu scripts (main.mu first)
```

- One Coral module per layer directory (`math`, `scene`, ...), each with a
  `lib.crl` surface; cross-layer imports use the Mu_coral form
  `import <module>::<file> { ... }` (e.g. `import scene::scene { Scene }`).
  The entry module is `engine` (coral.crlb `entry = "engine"`), holding
  `main()`.

## 8. Milestones — **Decided**

- **M0 — Scaffold:** build file, module skeleton, all layer stubs, headless
  main loop running N frames, scene with entities + a simple system.
- **M1 — Script host API:** `ScriptHost` with load/update/free stubs, native
  registry with a handful of natives (`log`, `frame`, spawn/despawn), demo
  `main.mu` calling into it (compilation of `main.mu` still external).
- **M2 — muc ↔ host:** `muc`'s WallVM IR output consumed and executed by the
  script host; `main.mu`'s `onUpdate` actually runs inside the loop.
- **M3 — Window + render:** SDL3 window + event pump, bgfx backend
  behind the renderer interface, input events live.
- **M4 —** 3D scene basics: camera, meshes, materials, lighting.
- **M5 —** assets: handle table, aliases, loaders, hot reload.
- **M6 —** audio (SDL3) + immediate-mode UI.
- **M7+ —** physics, editor (each gets its own plan section first).

## 9. Features — **Decided**

Core features adopted now (cheap to design early, painful to retrofit):

- **Signals/events** — decoupled engine↔script and script↔script callbacks
  (Godot-style); scripts connect by name, no direct references.
- **Prefab/instance system** — reusable entity templates with per-instance
  overrides (Godot scenes / Unity prefab variants).
- **Scene file format** — text, human-readable, diffable serialization of
  scenes + prefabs; designed before the editor exists.
- **`@component` binding** — Mu structs marked `@component` (DESIGN §16)
  auto-register with the scene; the script side of the scene model.
- **Input action mapping** — gameplay binds to named, rebindable actions,
  never raw keys (Godot InputMap).
- **Audio buses** — per-bus volume/effects mixer from day one; the mixer
  architecture is decided now even though audio code lands at M6.
- **Asset import metadata (GUID sidecars)** — every source asset gets a
  stable id; renames/moves never break references. This is the foundation
  the handle/alias system (M5) sits on, so the format is decided early.
- **Debug console + overlay** — on-screen stats, log, and **CVars**
  (Valve/Unreal style) tunable at runtime; headless mode prints them.
- **Profiler** — CPU frame zones + GPU timers behind a single instrumentation
  API, always compiled, costs ~nothing when unused.
- **Mu script editor, in-engine** — the editor embeds a script editor for
  `.mu` files like Godot's: **syntax highlighting**, code folding, auto-indent,
  error underlines from `muc` diagnostics, and live reload. The highlighter
  reuses the Mu lexer (`Mu_coral` mu-lexer) so editor highlighting can never
  drift from the compiler's view of the language.
- **Integrated terminal** — an editor terminal (split-pane capable) for
  builds, `muc`, git, and any shell command; Mu/`muc`-aware shortcuts.
- **UI ambition: one of the most beautiful UIs.** Not an afterthought — the
  immediate-mode UI layer is a design target in its own right: strong
  typography (SDF fonts), coherent theme tokens (spacing/radius/palette),
  subtle motion/easing, focus states, dark-first design, and editor chrome
  that looks considered. UI quality is a milestone gate, not a polish item.
- **Physics engine: Jolt 5.6.0 + JoltC.** Jolt is pinned at **v5.6.0**;
  its C API is **EvergineTeam/JoltPhysicsC** (targets v5.6.0, MIT, 259-test
  suite), ported 1:1 to Coral as `src/physics/jolt.crl` (raw `extern` decls,
  ABI-checked typedefs: ObjectLayer = u16, BroadPhaseLayer = u8,
  BodyID = u32); the headless integrator lives in `src/physics/sim.crl`. Native side builds static
  `libJoltC.a` + `libJolt.a` from `native/CMakeLists.txt`. Character
  controller, collision layers, queries, ragdolls keep their own plan (M7).
- **Game allocator: mimalloc (Coral std).** Not a top-level std file — it
  lives recursively at `std/x86_64/{linux,windows}/memory/allocators/
  mimalloc.crl`, exported through `std/lib.crl` as `std::allocator`
  (submodules `mimalloc`, `allocator`, `tlsf`); the platform manifests pick
  the copy. The engine wraps it in `src/alloc` (`gameAllocator()` →
  `std::allocator { mimalloc::MiAlloc, allocator::Allocator }`). Jolt keeps
  its default malloc path for now (hookable later if profiling says so).
- **Asset codecs: vendored now, ports ready.**
  `stb_image`/`stb_image_write` (PNG, JPEG, BMP, TGA, GIF, HDR, ... — the
  whole common-image decode/encode path, so no separate libpng/libjpeg),
  `stb_image_resize2` (scaling/mips), `stb_truetype` (SDF font baking for
  the UI), `stb_vorbis` (Ogg Vorbis decode for audio — SDL3 outputs, stb
  decodes), `tinyexr` (OpenEXR decode/encode for HDR/lightmaps — shares
  our single miniz), `dr_libs` (dr_wav/dr_mp3/dr_flac — WAV/MP3/FLAC
  whole-file decode), `cgltf` (glTF 2.0 — the mesh/scene import format),
  `miniz` (deflate + zip for cooked packs), `MikkTSpace` (reference
  tangent generator for normal-mapped glTF), `FastNoiseLite` (procedural
  noise). Structured data — JSON/TOML/CSV/INI/XML/UUID — comes from std
  (`std::parser::*`), no vendored parser. All repos are vendored under
  `third_party/` (trimmed, .git-stripped), bound in
  `src/{stb,cgltf,miniz,tinyexr,drlibs,fastnoise,mikktspace}`, and their
  implementations compile through `native/mu_*.c`, tinyexr.cc,
  stb_vorbis.c, miniz's own sources and mikktspace.c into
  `build/native/libmualibs.a`.

- **Shader cooking (`.sc`).** `tools/cook_shaders.sh` compiles
  `assets/shaders/**/*.vert|frag|comp` to bgfx shader binaries via
  `tools/cook_shaders.cpp` (Google shaderc → SPIR-V, wrapped in bgfx's
  binary container). Format caveat: the packaged `libbgfx.a` reads the
  per-uniform `num` field as **u8 for every shader-bin version** — upstream
  master's `readUniformNum` widened it to u16 at bin version 14, but the
  vendored build predates that. `cook_shaders.cpp` emits u8 `num` to match;
  writing u16 misaligns every uniform record and crashes
  `Shader::create` (`bgfx::copy` reads a garbage `shaderSize` out of a
  uniform name — observed as `0x046c6564` = `"del\x04"` off `uModel`).

## 10. Memory model (engine side) — **Decided**

- Mu is AOT (muc → WallVM IR). Memory decisions are made **at compile
  time**: the compiler's smart analysis injects alloc/free where needed —
  scope-based free + escape analysis (DESIGN §6). **No GC, no reference
  counting, no manual alloc/free in script code.**
- **Drop trait:** types that need freeing implement `@drop` (DESIGN §6) —
  `drop()` runs from the injected scope-free: the **leak guard** for
  owned resources (release at scope end, early returns included), so
  neither scripts nor engine code frees drop-types by hand. Where a drop
  type replaces an old manual free, leave a marker comment at the scope
  end instead: `// x goes out of scope here — freed automatically`, so
  reviewers see ownership rather than hunt for a missing free.
- Every Mu heap allocation (escaping objects, arrays, strings) goes
  through **the engine game allocator** — mimalloc behind std's `Allocator`
  (`src/alloc`, §9). The script host hands `gameAllocator()` to the
  generated code at load time; scripts never see or choose an allocator.
- Engine-side Coral follows the same rule as layers land: static
  pre-allocated storage where the shape is fixed (M0 scene storage),
  `gameAllocator()` everywhere else.
- Jolt stays on its default malloc path for now (§9) — profiling decides
  later.
- Consequence for CI: allocation is deterministic and bounded — capped
  headless runs (§6) never depend on GC pauses or runtime RC decisions.

## 11. Script host & binding table (M1/M2) — **M1 live / M2 planned**

- **Binding identity is compiler-owned.** `muc` mangles and hashes canonical
  symbols; the engine never parses `.mu`, expands `use` groups, demangles, or
  compares names at runtime. Full details: [`BINDINGS.md`](BINDINGS.md).
- **Hash:** FNV-1a 64 over the compiler's exact symbol bytes
  (`src/core/hash.crl`), fixed constants, no per-run seed.
- **Binding table** (`src/script/abi.crl`) — open-addressed
  `u64 -> Binding`, caller-provided static storage (like `Scene`, §10):
  - `Binding::Function { Native }` — signature-tagged function pointer
    (`variant Native`, one arm per boundary signature, not per function).
  - `Binding::Type { size, align }` — optional type-layout metadata for
    tools/hot reload/@component access; not needed to resolve symbols.
  - Registration uses compiler-emitted hash constants. Hand-written
    `Mu::...` source strings are not ABI names and are not registered.
  - `lookup(hash)` probes by hash only; duplicate/full tables fail at
    registration. The table is optional safety; direct linked symbols work
    without it.
- **`ScriptHost`** (`src/script/loader.crl`) is the IR/lifecycle seam:
  `load()`, `update(dt)`, `free()`. `load` records the module; M2 replaces it
  with WallVM IR ingestion (`IR.md`). `requireHash` / `requireFunction`
  resolve compiler-emitted hashes against the table for diagnostics.
- **`ScriptBindings`** (`src/script/bindings.crl`) remains the
  entity → script-path attachment (§4/§5).
- **`scriptSystem`** is ticked by `Loop` through a fn-ptr slot at the §6
  position; core never imports script (same pattern as `Renderer.draw`).
- **Growth path:** a native that fits an existing signature is one static
  function + one `addFunction(hash, Native::XxxFn { ... })` line. A new
  boundary signature is one new `Native` arm. No loader/parser change.
  Boundary types only (§5): `EntityId (u32)`, scalars, `Vec2/Vec3`, `str`.
- **Types:** no runtime type table is required. Type hashes resolve through
  the same `BindingTable`; layout entries are optional safety metadata.

## 12. Signals — **Planned**

- One engine-owned registry: signal name → subscriber list (engine
  systems + scripts addressed by id).
- `connect(name, target)` / `disconnect(name, target)` **by name only**
  (§9) — no direct references, nothing to dangle (Godot-style).
- Payload restricted to boundary types (§5): `EntityId`, scalars, `str`.
- Deterministic order (§6): registration order; emission is queued and
  dispatched in the script phase — a signal never re-enters the frame
  mid-dispatch.
- Names are interned strings; unknown-signal checks happen at connect
  time, not per emit.

## 13. Input (M3) — **Planned**

- SDL3 events (`src/sdl`) → input layer state: down / up / just-pressed /
  just-released per key and button, mouse position/delta/wheel, gamepad
  axes and buttons via `SDL_EVENT_GAMEPAD_*`.
- Just-pressed/released bits are frame-local: cleared when the event pump
  runs, read by `script.update` — matching §6 order.
- **Action mapping (§9):** gameplay binds to named rebindable actions
  (`jump`, `fire`), never raw keys; the action table is data, rebindable
  at runtime (debug console, §9).
- Headless: no events, all action state idle; tests inject synthetic
  events straight into the input layer (deterministic, §6).

## 14. Audio (M6) — **Planned**

- Output: SDL3 audio streams (`src/sdl` — `SDL_OpenAudioDeviceStream`,
  `SDL_PutAudioStreamData`).
- Decode: `stb_vorbis` for Ogg plus `dr_libs` — dr_wav / dr_mp3 / dr_flac
  — for WAV/MP3/FLAC (`src/drlibs`: Option-returning whole-file loaders,
  §9 codecs).
- **Bus mixer decided now (§9):** engine-owned mix graph — `master`,
  `music`, `sfx`, `ui`, plus user buses, each with volume/mute; voices
  submit PCM, the mixer applies bus levels into the device stream. The
  architecture lands before any sounds do.
- Voice model: one-shot (auto-freed) + persistent handles (loops, music);
  handles are `u32` ids like entities — scripts never see SDL types.
- 3D spatialization stays in the feature backlog (§16).

## 15. Scene & prefab file format — **Planned**

- Text, human-readable, diffable (§9). One file = one scene or one
  prefab — same grammar, versioned header.
- Entity blocks reference parents by name; components are typed key/value
  blocks keyed by `@component` name (§9). Files never contain array
  indices — runtime ids are assigned on load.
- GUID sidecars (§9) sit next to source assets; renames/moves update the
  sidecar, never the references.
- Prefab instance = prefab reference + per-instance overrides, written
  with the same fields the scene writer emits; instantiation = spawn tree,
  then apply overrides.
- Loader lands with assets (M5), writer with the editor (M7+) — the
  format is designed now so runtime and editor share one grammar.

### Component defaults on load

Fresh store slots get these values before any keys in the block apply
(`src/engine/sceneload.crl`); the writer emits every field, so files in
the wild are explicit — defaults only matter for hand-written scenes:

- `transform` — identity (zero position/rotation, unit scale)
- `camera` — fov 60° (1.0472 rad), aspect 16:9, near 0.1, far 100
- `light` — color white, intensity 1.0
- `rigid_body` — motion `static`, mass 1.0, velocity 0,
  `friction`/`restitution` = −1 (inherit the world's
  `physics.friction`/`physics.restitution` cvars; ≥ 0 overrides per body)
- `collider` — shape `box`, half_extent (0.5, 0.5, 0.5), radius 0.5

`character` has no `.scene` block yet — CharacterVirtuals come from the
component store (scripts/physicslink), tuned by `world.charDefaults`
fed from the `character.*` cvars.

## 16. Feature backlog — **stubs (decide when milestone approaches)**

Deferred features, kept here so they are not forgotten:

- **Shader/material graph** — visual node editor producing GLSL; before any
  material tooling (M4+ materials start with plain GLSL files).
- **Navmesh + pathfinding agents** — generation, queries, steering; own plan
  before implementation.
- **Job/task system** — parallel system scheduling + async loading; revisit
  when a system actually needs it (probably post-M6).
- **Animation system** — skeletal meshes, state machines, blend trees, IK,
  retargeting; needed for real 3D characters (post-M4).
- **Networking** — replication, prediction, or RPC-style high-level layer;
  only if multiplayer is a goal.
- **Export/inspector annotations** — expose script fields to the editor
  inspector (Godot `@export`); pairs with the editor milestone.
- **Rendering extras** — forward+ clustering, shadow cascades, occlusion
  culling, LOD, decals, lightmaps/GI, post stack (bloom/tonemap/SSAO),
  instancing/batching, skybox.
- **Physics** — character controller, collision layers, triggers,
  ray/shape queries, ragdolls (own plan; M7+; engine decided in §9).
- **Background asset loading** — dependency graph, refcounted unload,
  bundles/addressables for shipping.
- **UI toolkit depth** — anchors/containers, theming, nine-patch, SDF text.
- **Loc. & save data** — string tables, font fallback; save-game API.
- **Replay/frame-step debugging** — deterministic record & re-simulate
  (our deterministic loop makes this viable).

## 17. Open items

- **Component storage details:** archetypes vs per-type arrays (start with
  per-type arrays; revisit at first perf need).
- **Entity id policy:** id recycling, generations (dangling-id safety).
- **Cooked asset format:** the pack/container layout for shipping builds.
- **Editor:** not scaffolded until a plan section exists (M7+).
- **Web constraints:** threads-on/off build split, GLES3 feature floor
  (bgfx's OpenGLES backend) — revisit at M3.

### Review — post-increment audit (scene ids → prefabs → physicslink →
debug draw → GUID/deps → coverage → character registry)

- **Physics leak on entity destroy (bug, high).** `MuScene.onDestroy`
  is `componentsDestroyEntity` only — it clears component stores but
  leaves Jolt bodies and CharacterVirtuals bound to the dead entity.
  `step`/`characterSync` skip dead entities for transform writes, yet
  the physics objects keep simulating, keep colliding, and hold stale
  generational handles forever. Worse: a recycled slot gets a *new*
  handle, so `bodyExists`/`characterExists` dedup won't see the orphan —
  `sceneApplyPhysics` can stack a second body on the recycled entity.
  Fix direction: chain physics cleanup into the destroy hook
  (engine-side wrapper calling `destroyBody` + `characterDestroy`).
- **Dedup skip asymmetry (minor).** `sceneApplyPhysics` skips an entity
  when `bodyExists || characterExists` — an entity that already has a
  body but later gains a `character` component (or vice versa) never
  receives the missing rep. Fine for load-time application; revisit if
  runtime component mutation becomes a flow.
- **`characterCreate` is root-only.** Bridge-spawned characters on
  parented entities fail with a warning — Jolt constraint, not a bug;
  gameplay should parent the mesh, not the physics entity.
- **Contact drain ownership.** `physicsDebugDraw` is the contact queue's
  only engine consumer and only drains while `debug.physics` is on —
  events accumulate/drop (bounded, counted) otherwise. If scripts ever
  consume contacts, the drain needs a fan-out instead.
- **Prefab name token unvalidated (trivial).** `_readPrefab` takes
  whatever token follows `prefab` as the name; non-string names just
  never match lookups.
- **`assetGuidPersist` ordering.** GUIDs resolve at register time — a
  sidecar written *after* registration doesn't retroactively update the
  entry. Contract: persist sidecars before renames/moves, not after.

## 18. Implementation log

- **Script bridge batch 2** — `script/fontapi.crl`: `__mu_font_{load,
  scale,glyph_index,metrics,glyph_box}` over `assets/font.crl`
  (handles are small ints, failures all-ones usize). moduleapi gained
  `__mu_asset_{evict_idle,path_at,guid_at,alive_at}` slot enumeration;
  sceneapi `__mu_scene_parent`; physicsapi `__mu_physics_overlap_sphere`.
  Registry gained `assetPathAt`/`assetGuidAt`/`assetAliveAt` index
  accessors. scriptapi_test covers all of them; api dump regenerated.
- **Script bridge — new physics surface** — `script/physicsapi.crl`
  gained 19 `__mu_*` dynsyms covering everything added to physics
  since the last export batch: `__mu_body_add_capsule`,
  `__mu_joint_{add_point,add_distance,remove}` (anchors cross as
  12-byte `RVec3`-compatible buffers, handles as opaque usizes),
  `__mu_vehicle_{create,drive,destroy,wheel_count}` +
  `__mu_vehicle_wheel_{steer,set_steer,spin,contact,suspension}`
  (f32 results return as bit patterns, -1.0f = bad index), and the
  contact board: `__mu_contact_touching`, `__mu_contact_board_pairs`,
  `__mu_contact_board_pair`, `__mu_contact_touching_for`. Script-side
  no-op paths covered in `scriptapi_test`; `api/` dump regenerated,
  `SCRIPT_API.md` tables updated. Bug caught by the new checks:
  `_f32ToBits` originally read 8 bytes off a 4-byte `f32` — now
  zero-extends through `u32`.
- **Vehicle per-wheel API** — `physics/vehicle.crl` gained
  `vehicleWheelSteer`/`SetSteer`, `vehicleWheelSpin`/`SetSpin`,
  `vehicleWheelRotation`, `vehicleWheelHasContact`,
  `vehicleWheelSuspension`, `vehicleWheelContactNormal` over JoltC's
  `VehicleConstraint_GetWheel` + `Wheel_*` accessors (wheel handles
  are borrowed — valid while the constraint lives). Test note: wheel
  contact is per-wheel bookkeeping, so assertions aggregate across
  the four wheels rather than pinning one index.
- **Physics query visualizers** — `physicsdebug.crl` gained
  `physicsDebugRay`/`physicsDebugSphereCast`/`physicsDebugOverlap`:
  each runs the real narrow-phase query and draws the result
  immediate-mode (green to impact + axes marker on hit, red full
  sweep on miss; sphere wireframes via the extracted `_sphereWire`
  helper shared with collider debug). First consumer: the TPS
  spring-arm boom ray in `flycam` draws when `debug.physics` is on.
  Render-path only — headless smoke clean, windowed verify pending.
- **Contact board (per-step fan-out)** — `engine/contactboard.crl`:
  `enginePhysicsStep` now calls `contactBoardUpdate()` after every
  `physicsSystem` tick, draining both contact rings into a stable
  snapshot (`contactBoardPairAt`/`PointAt`) regardless of
  `debug.physics`. A persistent touching-pair set folds ADDED/REMOVED
  across steps so `contactBoardTouching(a,b)` answers "touching now?"
  while `contactBoardHas` answers "touched this step?";
  `contactBoardTouchingFor` lists an entity's partners. Overflow is
  counted (`contactBoardTouchStats`); `contactBoardClear` runs at
  teardown. `physicsdebug` consumes the board instead of draining the
  ring — queue pressure no longer depends on the debug cvar.
  `physics_test` covers snapshot/touch-set lifecycle via `contactInject`.
- **`.scene` character blocks + component-slot zeroing** — the
  `Character` component grew to the full tuning set (radius, height,
  speed, slope, mass, strength, layer) and `sceneload` parses
  `character { }` blocks on entities and inside `prefab` templates.
  Fields <=0 (layer ~0u) inherit `world->charDefaults`, so partial
  overrides are safe and a bare `character {}` means "all defaults".
  `ComponentStore.add` now zero-fills the slot — previously a recycled
  slot leaked the previous tenant's fields into the new component.
  Also fixed `_parseF32`: the digit*place accumulation drifted by an
  ulp vs correctly-rounded literals on non-dyadic values (0.4, 1.8);
  it now delegates to `strtod` for tokens <96 chars. Covered by
  `sceneload_test` (entity + prefab + per-field override merge) and a
  `physics_test` inherit-path check.
- **Wheeled vehicles** — `physics/vehicle.crl` wraps JoltC's
  `VehicleConstraint` + `WheeledVehicleController`: `vehicleCreate`
  builds four `WheelSettingsWV` (fronts steer, rears share one
  differential), a controller-settings object, and the constraint,
  which is registered both as a `Constraint` (via the
  `AsConstraint` view) and as a `PhysicsStepListener`
  (`AddVehicleStepListener`) — both halves tracked in
  `PhysicsWorld.vehicles` and torn down in `stop()`/`vehicleDestroy`.
  Two non-obvious requirements found the hard way: Jolt does NOT
  default `mVehicleCollisionTester`, so `OnStep` null-derefs without
  an explicit `VehicleCollisionTesterRay` on the chassis' own
  ObjectLayer; and `BodyLockInterface_UnlockRead` already deletes the
  lock — pairing it with `BodyLockRead_Destroy` double-frees, so
  `vehicleFor`-style lookups use `BodyLockRead_Create`/`GetBody`/
  `Destroy` only. `physics_test` covers attach + wheel count + drive.
- **Demo shape drop** — the playable demo now spawns cube + sphere +
  capsule at start (staggered drops, distinct PBR materials exercising
  metallic/roughness) and `G` drops the next primitive cycling
  cube→sphere→capsule at deterministic staggered offsets via
  `_demoSpawnDynamic` (entity + matching Jolt body).
- **Flycam shake + TPS spring arm** — `flyCamShake(amplitude)` adds a
  decaying oscillation (`flycam.shakeMax/Freq/Decay` cvars); the offset
  is removed before mode logic and re-applied after, so it never
  accumulates into the real transform, and `flyCamDetach` cleans up.
  TPS mode gained a spring arm: `flyCamSetPhysics(world)` (wired to
  `MuPhysics` in the demo) raycasts the boom target→camera each frame
  and eases `armDist` toward the first hit minus a 0.3 margin.
  `_flyCamOrbitUpdate` takes the effective distance as a parameter.
  Covered by `engine_test` (shake decay/restore, boom distance);
  raycast pull-in itself is windowed-verify pending.
- **Window size cvars** — `window.width`/`window.height` (i32, default
  1280×720) feed `platformSetWindowSize` before `platformInit`;
  non-positive values fall back to `PLATFORM_DEFAULT_*`. Verified
  headless via `MU_CVAR_WINDOW_*` env override.
- **IME composition + text-input fix** — `InputState` gained a
  persistent `ime` buffer (`inputImeText`/`inputInjectIme`) fed by
  `SDL_EVENT_TEXT_EDITING`; commits and cancels clear it. Also fixed
  `SDL_EVENT_TEXT_INPUT` in the SDL bindings: it was 0x304
  (KEYMAP_CHANGED) instead of 0x303, so real committed text never
  reached `InputState.text` — synthetic injection masked it.
  Covered by `input_test`.
- **bgfx binding audit + ABI fixes** — full `src/thirdparty/bgfx/` audit
  vs upstream `include/bgfx/c99/bgfx.h`@master
  (`Mu_docs/BGFX_BINDING_AUDIT.md`). Fixed `bgfx_set_view_rect`: upstream
  gained `i16 x/y` + `minDepth/maxDepth` floats — the stale 5-arg binding
  left the view depth range as garbage on every call. Also corrected
  `bgfx_callback_vtbl_t.cacheRead` bool→u8. Encoder family is bound but
  `bgfx_encoder_begin` isn't — dead until multithreaded submit.
- **Gamepad input** — `SDL_INIT_GAMEPAD` in `platformInit`;
  `src/thirdparty/sdl/gamepad.crl` binds the SDL3 gamepad API
  (enumerate/open/close/axis/button) and `events.crl` gained the
  `SDL_EVENT_GAMEPAD_*` range. `InputState` snapshots the primary pad:
  `padConnected`, normalized `padAxis[6]` (triggers [0,1]),
  `padDown`/`padPressed`/`padReleased` over `SDL_GamepadButton`
  numbering, with `inputPad*` accessors and `__mu_pad_*` script
  exports (regenerated `api/`). Covered by `input_test`; real-device
  verification pending.
- **Font metrics layer + scriptapi_test** — `assets/font.crl`: stbtt
  font handles over caller/registry-owned TTF bytes (256-byte opaque
  info slots, FONT_MAX=8): `fontLoad`/`fontMetrics`/`fontScale`/
  `fontGlyphIndex`/`fontCodepointBox`. Bitmap/SDF rasterization stays
  with the UI lane; no font ships in-repo so only reject paths are
  test-covered. `tests/scriptapi_test.crl`: first suite exercising the
  `__mu_*` dynsym surface headless — scene names/transforms/component
  types, cvar typed get/set, asset register/acquire/release, action
  bind+inject, event ring, and physics/render safe no-op paths.
- **Script events + asset eviction** — `script/events.crl`: 64-slot
  named-event ring (FNV name hash + u64 payload + frame stamp),
  drop-oldest overflow, `eventEmit`/`eventEmitHash`/`eventPeek`/
  `eventPoll`/`eventPending`/`eventClear` plus `__mu_event_{emit,poll,
  pending,clear}` dynsyms; `eventsInit` wired in `scriptBoot`. Assets:
  registry dead slots now recycle — `AssetEntry.freeNext` +
  `MuAssetFreeHead` free list fed by `assetRelease`-to-zero, and new
  `assetEvictIdle()` sweeps refcount-0 entries that aren't anyone's
  dependency (unload hook runs, slot freed). Covered by `assets_test`.
- **Frame limiter** — `render.maxFps` cvar (float, 0 = unlimited)
  drives `Loop.maxFps`; `frame()` paces itself to the frame budget via
  `_paceUntil` (SDL_Delay for whole ms through new
  `platformDelayMs`, monotonic spin for the sub-ms tail). Live retune
  via `loopWatchTiming`. `run()`/`step()` stay uncapped — pacing is an
  interactive-path concern. Covered by `engine_test`.
- **Script bridge expansion (batch 1–6)** — `__mu_*` surface grew by
  ~20 exports: scene names both ways (`find_by_name`, `entity_name`,
  `set_name`), `get_local_transform`, component-type enumeration
  (`comp_type_count`/`comp_type_name`), action management
  (`action_add`/`bind_key`/`bind_mouse`/`clear_binds`), asset write-side
  (`asset_alias`, `asset_guid_persist`), and physics queries
  (`physics_raycast`, `physics_overlap_box` — RayHit/OverlapHit copied
  into caller buffers). String args stay `(ptr,len)` pairs; str results
  use out-buffers. Documented in SCRIPT_API.md.
- **Profiler call graph** — `core/profiler.crl` gained a parent→child
  edge table (`ProfEdgeStat`, 64 pairs): `profEnd` records the zone
  still on the stack as parent, `profEdgeCount`/`profEdgeCalls` expose
  it, `profDump` prints the edges, `profReset` clears them. Covered by
  `profiler_test`.
- **Overlay model** — `core/overlay.crl`: fixed line buffer for the
  future on-screen overlay. `overlayFrame(ticks, frames, entities)`
  rebuilds a 5-line stats header (fps + frame-ms avg/max from the
  profiler ring, sim/present counters, live entity count) into a
  static byte arena — no per-frame alloc; `overlayAddLine` feeds a
  24-line scrollback ring, `overlayConsoleOut` is a console sink that
  mirrors lines into the ring and stdout. `Loop._present` calls it
  when `overlay.enabled` is set (default off). Covered by
  `overlay_test`.
- **Review leftovers** — `_readPrefab` now rejects non-name tokens
  (ident/string only) and skips the malformed body brace-balanced, so
  a bad `prefab {` line can't swallow a slot; `assetGuidPersist` doc
  records the ordering contract (sidecars before renames — guids
  resolve at register time). Covered by `sceneload_test`.
- **Flycam tuning cvars** — `flycam.lookSensitivity`,
  `flycam.minSpeed`, `flycam.maxSpeed`, and `flycam.pitchLimitDeg`
  (degrees, converted to radians) join the existing `flycam.speed`;
  all read per-frame through a `_fc` helper that falls back to the old
  constants when the cvar table is absent (tests/headless).
- **Render script bridge** — new `src/script/renderapi.crl` exposes
  `__mu_render_ready` plus `__mu_debug_{line,grid,axes}` so scripts can
  draw the same debug primitives the engine's physics visualizer uses
  (appended to the frame's line batch, flushed at draw). Vec3/Vec4 as
  pointers, floats as f32 bit patterns. Raw bgfx stays unexposed.
- **Render state cvars** — `render.clearColor` ("r,g,b,a" str, parsed
  to the RRGGBBAA u32) drives `MuClearColor` in `render::bgfx`, read by
  both the boot-time view-0 clear and every `cameraApply`; malformed
  values keep the previous color. `render.vsync` toggles
  `MuBgfxResetFlags` (`BGFX_RESET_VSYNC`/`NONE`) live via
  `bgfxApplyResetFlags`. The 4-point-light cap is now the named
  `MU_POINT_LIGHT_MAX` in `render::lights`, shared by the extractor
  arrays and the bgfx uniform registration/uploads (the shader's baked
  array size is documented as the coupling point).
- **Physics tuning cvars** — `PhysicsWorld` gained tuning fields
  (`maxBodyPairs`, `maxContactConstraints`, `tempAllocBytes`,
  `jobThreads` (-1 = Jolt auto), `collisionSteps`, `defaultFriction`,
  `defaultRestitution`, `defaultConvexRadius`, `charDefaults`) seeded
  with the old literals; `engineApplyPhysicsCvars` feeds them from 17
  new `physics.*`/`character.*` cvars at world start. `setGravity` is
  the live-update path (watchers on `physics.gravityX/Y/Z`).
  `RigidBody` gained `friction`/`restitution` (-1 = inherit world
  default) with `friction=`/`restitution=` keys in `.scene` load+save;
  `setBodyMaterial` overrides live bodies via JoltC. `characterConfig`
  now delegates to `world.defaultCharacterConfig()` — one preset source.
- **Module script bridge** — new `src/script/moduleapi.crl` extends the
  `__mu_*` surface beyond physics to the rest of the engine:
  `__mu_asset_*` (registry find/register/acquire/release/guid/data/
  dependency graph), `__mu_input_*` + `__mu_action_*` (keys, mouse,
  wheel, text, named actions via `platformInput()`), and
  `__mu_cvar_*` (count + typed get/set). Strings cross as `(ptr, len)`
  pairs reconstructed with `str::fromParts`; string results use
  caller out-buffers returning source length; floats as f32 bit
  patterns. No bind step needed — all three modules are global
  singletons. ~30 exports; documented in `Mu_docs/SCRIPT_API.md`.
- **Physics script bridge** — new `src/script/physicsapi.crl` exposes the
  physics surface to scripts as `__mu_*` dynsyms (registered in
  `tools/dump_api.py`, declarations in `api/muengine_api.*`):
  `__mu_physics_apply`, `__mu_body_{exists,set_velocity,add_box,
  add_sphere}`, `__mu_character_{exists,for,move,jump,position,
  velocity,grounded,destroy}`. All args/results cross as `usize`;
  Vec3s as pointers, scalar floats as f32 bit patterns. Bound via
  `physicsApiBind(&MuScene, &MuPhysics)` at the end of
  `engineInitPhysics`; every export no-ops safely before bind.
  Gameplay-level only — raw JoltC stays unexposed. Documented in
  `Mu_docs/SCRIPT_API.md`.
- **Joint accessor safety + slider API + destroy aliasing (review
  fixes)** — self-review of the joints/character batch found: JoltC
  constraint getters `static_cast` to the concrete type unchecked, so
  typed accessors on the wrong joint were UB — all now guard on
  `jointSubType` first; slider gained `jointSliderPosition`/
  `SetLimits`/`HasLimits`/`Motor` (bindings added); `characterDestroy`
  captured the handle after tombstoning the table slot, which would
  have passed null to `JoltC_CharacterVirtual_Destroy` when called via
  the canonical `characterFor` pointer — handle is captured first.
  Separately, the post-increment audit's top finding (entities leaving
  orphaned Jolt bodies/characters on destroy) is fixed: bootstrap's
  `onDestroy` now chains physics cleanup (`characterFor` +
  `characterDestroy` + `destroyBody`).
- **Loop timing cvars** — `engine.fixedDt`, `engine.maxFrameTime`, and
  `engine.statsInterval` are registered in `engineInitCore`;
  `Loop::new` adopts them (falling back to the 1/60, 0.25 s, 1 s
  defaults when absent or non-positive) and `loopWatchTiming` retunes a
  live loop on `cvar set`. `Loop` gained `maxFrameTime`/`statsInterval`
  fields replacing the file-scope constants.
- **Physics spawn dedup + character registry** — `PhysicsWorld` gained a
  `Character[64]` table keyed by entity: `characterCreate` rejects
  duplicate entities and stores the canonical `Character` (structs moved
  to `physics::world`), `characterDestroy(world, ch)` (signature changed
  — world arg added) tombstones the slot so `characterFor` pointers stay
  valid, `stop()` destroys any remaining characters (previously leaked).
  New queries: `bodyExists`, `characterExists`, `characterFor` (returns
  the drivable table instance — use it instead of the detached struct
  `characterCreate` returns). `sceneApplyPhysics` skips entities that
  already have either, so repeated calls can't stack duplicate bodies.
- **Text input** — `platformSetTextInput`/`platformTextInputActive` wrap
  `SDL_StartTextInput`/`SDL_StopTextInput`/`SDL_TextInputActive` (new
  `thirdparty/sdl/keyboard.crl` bindings). `InputState` gained a 256-byte
  `text` buffer: `inputPump` copies each `SDL_EVENT_TEXT_INPUT` cstr into
  it (bounded, cleared per frame like edge flags), `inputText` exposes
  the str view, `inputInjectText` feeds tests. Composition events
  (SDL_EVENT_TEXT_EDITING) are not decoded yet — committed text only.
  Covered by `input_test`; real IME/windowed verify pending.
- **Sleeping-body controls** — `bodyIsAwake` (JoltC `IsActive`) lets
  callers skip work on solver-slept bodies; `bodyWake` forces
  `ActivateBody` + `ResetSleepTimer`; `addBoxNoSleep`/`addSphereNoSleep`
  set `AllowSleeping=false` at creation for bodies that must never
  sleep. `physics_test` verifies a settled box sleeps while its NoSleep
  twin stays active, and that `bodyWake` reactivates. Contact-queue
  drain into scene arrays remains open.
- **Profiler frame-time history** — `profFramePush`/`profFrameCount`/
  `profFrameAt`/`profFrameStats` keep a 240-sample ring of
  present-to-present frame times in ms (oldest-first reads, min/max/avg
  over the window). `Loop._present` feeds it unconditionally on every
  drive path — a ring write is cheap and the future stats overlay wants
  history even with `prof.enabled` off. Deliberately excluded from
  `Loop::fingerprint` (wall-clock, not sim state). Covered by
  `profiler_test`.
- **Debug console model** — `core/console.crl`: fixed-capacity command
  registry (`consoleAddCommand`, case-insensitive), `consoleExec` trims
  + records a 64-entry history ring + dispatches on the first token,
  and all output routes through a settable sink (`consoleSetOutput`)
  so tests and a future overlay share one path. Builtins: `help`,
  `echo`, `history`, and `cvar list|get|set` — the last two ride a new
  `cvarEach` enumerable dump added to `cvar.crl` (same "name = value"
  formatting as `cvarDump`, routed through a callback). Text input and
  the on-screen overlay remain platform/UI work. Covered by
  `console_test`.
- **Joints: distance/spring + live tuning + platform carry** —
  `jointAddDistance`/`jointSetDistance`/`jointDistanceRange` wrap JoltC
  `DistanceConstraint` (hard min/max, live-settable); `jointAddSpring`
  reuses it with `limitsSpringSettings` in frequency/damping mode so
  anchors pull to a rest length instead of locking. Hinge gained
  `jointHingeAngle`/`SetLimits`/`HasLimits`/`Motor` and
  `jointAddHingeMotor` — motor torque limits must exist at creation, so
  the motor variant takes velocity+cap up front (`jointHingeMotor` alone
  only flips state/target on an already-configured hinge). Slider gained
  `jointSliderPosition`/`SetLimits`. `characterMove` now blends the
  ground body's linear velocity into the requested motion so characters
  ride moving platforms. `physics_test` covers all of it plus a 3-layer
  collision-mask audit. Note: `JoltC_HingeConstraint_SetMotorSettings`
  takes `MotorSettings` **by value** — avoided; configure via settings
  at creation instead.
- **Material alpha → draw path** — `materialDrawState(rec)` in
  `render/material.crl` is the single semantic-flags→bgfx-state
  translation (pure, headless-tested): depth test/write →
  `DEPTH_TEST_LESS`/`WRITE_Z`, cull → `CULL_CW`/`CULL_CCW`,
  `MU_ALPHA_BLEND` → `BGFX_STATE_BLEND_ALPHA` (new blend constants in
  `thirdparty/bgfx/types.crl`, values verified against upstream
  `defines.h`). MASK has no fixed-function state in bgfx, so the lit
  shader gained a `uAlphaState` vec4 (mode, cutoff) that discards below
  cutoff; `bgfx.crl` sets it per draw alongside the existing uniforms.
  Shader recooked via `tools/cook_shaders.sh`. Covered by `render_test`
  (state-word equality per mode); windowed blend/mask visual verify
  pending.
- **Character stairs verified** — `physics_test` now walks a capsule up
  four 0.3 m static-box risers using the stock
  `ExtendedUpdateSettings` walk-stairs defaults (no tuning needed at this
  scale); the test stops the character on the top tread since continuing
  would walk it off the far edge. Slope-angle tuning and moving-platform
  carry remain open.
- **Cvar change watchers** — `cvarWatch(name, ctx, fn)` registers a
  `void(rawptr, str)` callback (≤32, fixed table) fired synchronously
  after every successful `cvarSet*` on that name, case-insensitive.
  Kind-mismatch and unknown-name sets stay silent; env overrides at
  registration don't notify (no watchers can exist yet). Gives
  per-frame systems a push path instead of polling the whole table.
  Covered by `cvar_test`.
- **Character controller coverage** — `physics/character.crl` (CharacterVirtual
  capsule) gained `characterGroundVelocity` / `characterGroundBody` for
  moving-platform queries, and `physics_test` now exercises the full loop:
  capsule lands and reports on-ground state, walks horizontally, is blocked
  by a wall, jumps and lands, and destroy/recreate works. Stairs/slope
  tuning and moving-platform carry remain open on the roadmap.
- **Mouse capture** — `platformSetMouseCapture`/`platformMouseCaptured`
  wrap `SDL_SetWindowRelativeMouseMode` (SDL 3.2+): cursor hidden, clipped
  to the window, motion arrives as raw deltas. `flyCamUpdate` engages it
  on `flycam.look` press and releases on detach, so hold-to-look no
  longer runs off the window edge. Headless-safe (no window → false).
  Windowed verify of capture behavior pending.
- **Playable demo physics sync** — `demoStart` now captures the cube and
  ground entity ids and registers Jolt bodies for them (`addBox`: static
  ground slab, dynamic cube dropped from y=3). `physicsSystem` already
  writes simulated transforms into scene locals each tick before
  `scene.update` composes worlds, so the rendered cube visibly falls and
  settles — the physics↔render sync path is now exercised end-to-end.
  Windowed verification of the visible drop is pending; headless runs
  skip the demo (no bgfx device).
- **Physics joints** — `physics/joints.crl` wraps the JoltC constraint API
  (`thirdparty/jolt` bindings for `Constraint`, the four world-space
  settings structs, create/destroy, and `PhysicsSystem` add/remove).
  `jointAddPoint/Fixed/Hinge/Slider` take entity ids + world-space anchor
  pairs (coincident anchors preserve the current relative pose), hinge
  and slider take a world-space axis; `jointRemove`, `jointSetEnabled`,
  `jointIsEnabled`, `jointSubType` round out the handle API. `WorldJoint`
  records live in `PhysicsWorld` so `stop()` removes every constraint
  before destroying bodies. Covered by `physics_test` (weld holds height,
  point pair closes up, hinge hangs, slider locks off-axis, enable/remove
  paths).
- **Sanitizer verification** — `tools/test-asan.sh` compiles the emitted C
  TUs with `-fsanitize=address` into `build/muengine-asan` and runs
  `MU_TEST=1`; `MU_ASAN_RECOVER=1` surveys past known bugs. Valgrind
  memcheck via `coralc build test-valgrind`. First ASan run caught a
  global-buffer-overflow in agent 4's in-flight `assets/texture.crl`
  (reported, not fixed — other lane).
- **Scene writer** — `engine/scenesave.crl` `sceneSaveText` serializes live
  entities back to the `sceneLoadText` grammar: names (with a deterministic
  `Entity<slot>` fallback for unnamed/unrepresentable names so parent links
  still resolve), local transform, parent by name, and the transform/light/
  mesh_renderer/camera/rigid_body/collider blocks the loader reads. Floats
  emit via `%.9g` (shortest f32 round-trip); non-finite values collapse to
  0 since the lexer would read them as idents. The Character component has
  no scene-file block and is not written. Round-trip covered by
  `sceneload_test` (save → reload → same entities, parents, transforms).
- **Scene→physics bridge** — `engine/physicslink.crl` `sceneApplyPhysics`
  walks live entities once the Jolt world starts and materializes
  rigid_body/collider/character components into bodies and
  CharacterVirtuals (box/sphere shapes, dynamic flag + initial velocity;
  capsule colliders warn-and-skip until a capsule body API exists).
  Called from `engineInitPhysics`, so `MU_SCENE` entities are physical
  without script wiring; covered by `physics_test`.
- **Scene prefabs** — `prefab "Name" { ...component blocks... }` stores a
  component template (transform + light/mesh_renderer/camera/rigid_body/
  collider) in a 64-entry table; `entity "E" prefab="Name" { ... }`
  clones it before the entity's own blocks parse. Component readers now
  only reset defaults on a fresh store slot, so override blocks merge
  per-field (an `intensity = 8` light override keeps the prefab's kind
  and color). Prefabs must be defined before use; the writer emits
  instances flattened, so round-trips stay lossless. Covered by
  `sceneload_test`.
- **Physics debug draw** — `engine/physicsdebug.crl` `physicsDebugDraw`
  emits collider wireframes (12-edge boxes through the entity world
  matrix, 3-ring spheres scaled by the largest axis) plus a flash line
  between entities on each `CONTACT_ADDED` event. Runs from
  `enginePhysicsStep`, the loop's sim callback wrapper, gated by the
  `debug.physics` cvar; it is the contact queue's only engine-side
  consumer today. Windowed verify pending.
- **Asset GUID sidecars** — `assets/registry.crl` resolves entry GUIDs via
  `assetGuidResolve`: a `<path>.guid` file (16 hex digits, whitespace
  tolerated, 0/malformed falls back) wins over the FNV-1a path hash, so
  identity survives renames; `assetGuidPersist` writes the sidecar for
  the import pipeline, and `assetGuid` exposes the resolved id. Covered
  by `assets_test` (persist → copy sidecar to a new path → same guid,
  malformed sidecar → hash fallback).
- **Coverage increment** — prefab edge cases in `sceneload_test`
  (use-before-def gets nothing, redefine replaces the template, unknown
  prefab leaves a bare entity, unrepresentable names fall back to
  `Entity<slot>` on save/reload) and physicslink edge cases in
  `physics_test` (static collider without rigid_body, capsule skip,
  character component → CharacterVirtual). Added
  `components.crl::characterComponent` typed accessor; `sceneApplyPhysics`
  uses it. Note: component stores are global slot tables shared across
  test scenes — absence assertions need `onDestroy` cleanup first.
- **Asset dependency graph** — `AssetEntry` gained `deps[8]` canonical
  paths + count; `assetAddDependency` records edges (dedup, alias-safe —
  stores the dep's canonical path), `assetDependencyCount`/`assetDependency`
  read them back. Bookkeeping only for now; eviction will consult it.
  Covered by `assets_test` (dedup, canonical storage, unknown rejection,
  cap enforcement).
- **First asset loader (stb image)** — `assets/texture.crl` reads through
  `std::fs`, decodes with `stb_image` to RGBA8 via the in-memory wrapper
  (`stb::wrapper::loadImageFromMemory`, so runtime paths stay `str`),
  registers/refcounts the payload in `assets/registry.crl`, and lazily
  uploads it through `render/texture.crl` (`bgfx_create_texture_2d`, format
  RGBA8, default sampler). The registry gained `assetSetUnload`: at refcount
  zero the loader frees pixels and destroys the texture before the slot
  clears. `thirdparty/stb` is enabled in `coral.crlb` (alias `stb`).
  Covered by `assets_test` (4x4 PNG decode, dedup, refcount/unload, missing
  file, headless upload failure); windowed texture upload verify pending.
- **CI test workflow** — `.github/workflows/test.yml` runs `MU_TEST=1`
  on every push/PR. coralc has no releases and its `dist/*.c` bootstrap
  predates `coral.crlb` schema=2, so the workflow compiles the seed
  compiler, self-compiles `compiler/coral.crlb`, then builds the engine
  (all native libs are committed under `packaged/` + `build/native/`).
- **Contact queue policy** — `physics/contacts.crl` gained `ContactStats`
  counters (pushed/dropped/filtered/drained), an explicit drop-newest
  overflow policy, a per-entity watch filter (`contactWatchEnable/Add/
  Remove/Clear`), and `contactInject` for synthetic entity-pair events;
  covered by `physics_test`.
- **Entity display names** — `Entity` gained `name` (a `str` borrowing the
  scene source text). `Scene::setName`/`entityName`/`findByName` validate
  the generational handle and only match live entities; `create()` resets
  the name so recycled slots don't leak the previous entity's identity.
  `sceneload` dropped its `MuSceneNames`/`MuSceneIds` side table — parent
  resolution and post-load lookup both go through `findByName`. Covered by
  `sceneload_test` (Sun/Crate/Floor lookups) and `scene_test` (stale-handle
  rejection, name cleared on recycle).
- **Generational entity ids** — `EntityId` is now a handle: low 16 bits
  storage slot, high 16 bits slot generation (`entityIndex`/
  `entityGeneration`/`entityHandle` in `scene/scene.crl`). `Scene` keeps a
  free list of dead slots; `create()` recycles LIFO and `destroy()` bumps
  the slot generation, detaches children, then fires `onDestroy`.
  `componentsDestroyEntity` clears every component store before recycle.
  All scene ops resolve handle→slot and require an exact `entities[slot].id`
  match, so stale ids fail `alive`/`setLocal`/`worldTransform`/`setParent`/
  `destroy`. Direct `entities[]` indexing in physics/tests goes through
  `entityIndex()`; script `__mu_comp_*`/`__mu_*_get/set` validate the live
  handle before touching slot-indexed stores. `Scene.count` is now a
  high-water slot count (sceneload counts loaded entities explicitly).
  Covered by `scene_test` (recycle + stale-handle checks) and
  `components_test` (destroy-hook clearing).
- **Deterministic frame-step API** — `Loop::step(n)` advances exactly n
  fixed sim+present pairs with no wall-clock reads, accumulator, or
  platform pump; `run()`/`frame()` remain the interactive paths. This is
  the entry point replay tests and frame-step debugging build on.
  Covered by `engine_test`.
- **Replay/debug hooks** — `Loop.tickHook(ctx, tick)` fires once per
  fixed sim tick inside `_simulate` (after `script.update`, with the
  post-increment `simTicks`), on every path (`frame`, `run`, `step`).
  `Loop::fingerprint()` returns a deterministic FNV-1a hash mixing the
  tick/present counters, live-entity count, and each live entity's
  handle + composed world transform (raw f32 bits, so NaN payloads
  can't flake the comparison). Identical `step()` runs fingerprint
  equal; divergent scenes don't. Component/velocity state is out of
  scope for now — extend the mix when a lane needs it. Covered by
  `engine_test` (hook count/ordering, equal/divergent fingerprints).
- **Gaps log** — `Mu_docs/GAPS.md` records language/compiler/library
  limitations and their workarounds; `AGENTS.md` requires an entry per
  discovery.
- **Frustum culling** — `extractDrawList` rejects draw items whose mesh
  bounds sphere misses the camera frustum. `MeshRecord` gained
  `boundsCenter`/`boundsRadius` (radius < 0 = unbounded, always drawn);
  primitives compute theirs from position verts at upload, other meshes
  stay unbounded until loaders author bounds. `extractSetViewProj(view,
  proj)` feeds the frustum once per frame from `demoUpdate`;
  `render.frustumCulling` cvar toggles it. `Frustum::intersectsSphere`
  lives in math; covered by `render_test` (12 checks).
- **bgfx vendored rebuild** — packaged `libbgfx/libbimg/libbx` were a stale
  snapshot that misread `.sc` uniform metadata past ~64B of fragment
  uniforms (Vulkan/radv crash in `vkCreateGraphicsPipelines`; GL unaffected).
  Rebuilt from `bgfx.cmake` master; `bgfx_init_t` updated for the new ABI;
  `tools/cook_shaders.cpp` emits u16 `num` for bin v14. Full 12-uniform
  point-light shader stable 10/10 on Vulkan. Other platforms still need the
  CI rebuild (`build-bgfx.yml`, per-platform `workflow_dispatch`).
- **Scene iteration optimization** — dense alive-id list + compose-epoch
  memoization; extract/lights iterate `aliveEntities`, not the id space.
  Setup logic streamed out of `main.crl` into `engine/{bootstrap,state}.crl`.
- **`.muext` extension manifest** — Godot `.gdextension`-style INI declaring
  per-platform script libs (`os.arch` keys, `os.*`/`*` fallbacks). Selection:
  `MU_EXTENSION` → `./mu.muext` → `MU_SCRIPT`. Script singletons/binding
  table/env resolution live in `script/bootstrap.crl`.
- **Debug draw** — `render/debug_draw.crl`: transient line-list renderer
  (`debugLine/Box/Axes/Grid`), own cooked `debug/line` shader, flushed in
  `_bgfxDraw`. Demo draws grid + axes + point-light marker.
- **Camera controllers** — `engine/flycam.crl`: yaw/pitch controller bound to
  a `Camera` slot; RMB-look, action-map movement, wheel speed multiplier.
  Modes: free-fly and FPS (ground-plane move, full view pitch, no vertical —
  jump reserved for the character controller). `camera.controller` cvar.
- **Input action map** — `platform/actions.crl`: 64 named actions × 8
  key/mouse bindings, runtime rebinding, down/pressed/released queries.
  `inputInjectKey`/`inputInjectMouse` provide synthetic events for tests.
- **CVars** — `core/cvar.crl`: typed registry (bool/int/float/str),
  case-insensitive lookup, `MU_CVAR_<NAME>` env overrides, `MU_CVARS=1` dump.
  Live: `debug.showGrid`, `debug.showAxes`, `flycam.speed`, `prof.enabled`,
  `camera.controller`, `engine.maxEntities`.
- **Profiler** — `core/profiler.crl`: `profBegin/profEnd` CPU zones (depth
  16, 32-zone table) around every loop stage; gated by `prof.enabled`,
  dumped at teardown.
- **Physics events + triggers** — `physics/contacts.crl`: Jolt
  `ContactListener` → mutex-guarded entity-pair ring drained by
  `contactDrain`; `addTriggerBox/Sphere` sensors +
  `contactEntityIsSensor`/`contactEventIsTrigger`.
- **MeshRenderer.prim** — entities declare `PRIM_CUBE/PLANE/SPHERE/CAPSULE`;
  `primMesh()` lazily caches primitive meshes at extract time.
- **Lighting** — `render/lights.crl` extracts scene `Light` components into
  the frame uniform block; `lit_cube` shades directional + 4-point lights
  with a metallic/roughness GGX/Smith/cook-torrance BRDF. `uMaterial`
  (metallic, roughness) is set per draw from `MaterialRecord`; diffuse
  scales by `1-metallic`, specular F0 mixes 0.04→albedo. (unrolled
  uniforms; array uniforms work on rebuilt bgfx).
- **C API dump** — `tools/dump_api.py` parses `__mu_*` exports + signatures
  from `src/script/*.crl` → `api/muengine_api.{h,json}`.
- **Coral `mu` lib split** (coral repo): `lib/mu/runtime.crl` →
  `alloc/text/log/cont/scene/types` domain modules with typed wrappers over
  the `__mu_*` boundary.
- **Shader blob truncation fix** — cooked `.sc` loaders used fixed
  `u8[4096]` buffers; `lit_cube.frag.sc` (6272 B) silently truncated,
  so bgfx built the VkShaderModule from 6068 "SPIR-V" bytes whose tail
  was out-of-bounds static data → invalid SPIR-V → Mesa RADV NULL-deref
  in `vkCreateGraphicsPipelines`. Buffers now `u8[16384]` and both
  loaders warn when a read hits capacity (GAPS.md has the full trail).
