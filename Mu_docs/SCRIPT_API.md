# Mu Script API — `__mu_*` host bridge

Reference for the dynsym surface Mu scripts (and C-ABI consumers) bind
against `build/muengine`. Generated declarations live in
`api/muengine_api.h` / `api/muengine_api.json` (regenerate with
`python3 tools/dump_api.py` after adding exports).

Sources: `src/script/sceneapi.crl` (scene + components),
`src/script/physicsapi.crl` (physics world/bodies/characters),
`src/script/moduleapi.crl` (assets, input, actions, cvars),
`src/script/renderapi.crl` (debug draw + renderer state), plus the
runtime bridges `mualloc`/`mustr`/`mulog`/`mucont`.

## Calling conventions

- All args and results cross as `usize`/`uintptr_t`. There are no
  struct-by-value or string parameters.
- Aggregate values (Vec3, Transform, component records) pass as
  **pointers**: the caller supplies a buffer of the struct's size and
  the callee reads/writes it in place. Mu-side structs must match the
  engine layout (see `src/math/math.crl`, `src/scene/components.crl`).
- Scalar floats that have no float slot in the ABI (see below) travel
  as raw **f32 bit patterns** packed in a `usize`.
- `0`/`NIL` is the universal failure/null sentinel. Predicates return
  `1`/`0`.
- Every function **no-ops safely before init**: the bridge pointers are
  bound during engine init (`physicsApiBind` runs inside
  `engineInitPhysics`), and exports return `0` while unbound.

## Runtime

| Symbol | Signature | Notes |
|---|---|---|
| `__mu_alloc` / `__mu_realloc` / `__mu_free` | `usize(usize[,usize])` | Mu heap bridge |
| `__mu_memcpy` / `__mu_memset` | `void(usize,usize,usize)` | raw memory |
| `__mu_trap` | `void(u64,u64,u64,usize,u64,usize)` | runtime trap |
| `__mu_log_*` / `__mu_mulog_*` | — | logging (see `mulog.crl`) |

## Scene (`sceneapi.crl`)

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_scene_create` | → entity id | `NIL` when full |
| `__mu_scene_alive` | id → 0/1 | generational handle check |
| `__mu_scene_count` | → u64 | live entity count |
| `__mu_scene_destroy` | id → void | runs `onDestroy` cleanup |
| `__mu_scene_set_parent` | child, parent → 0/1 | |
| `__mu_scene_get_transform` / `__mu_scene_set_transform` | id, out/in ptr | world transform out / local transform in (40-byte `Transform`) |
| `__mu_scene_get_local_transform` | id, out ptr → 0/1 | local-space transform |
| `__mu_scene_find_by_name` | name ptr,len → entity id | `NIL` when absent |
| `__mu_scene_entity_name` | id, buf ptr,len → len | name via out-buffer |
| `__mu_scene_set_name` | id, name ptr,len → 0/1 | str borrows caller storage |
| `__mu_scene_parent` | id → parent entity id | `NIL` when root/dead/invalid |
| `__mu_comp_type_count` / `__mu_comp_type_name` | → count / i, buf ptr,len → len | component type names |
| `__mu_comp_add/has/remove/get/set` | id, typeIdx, … | component stores; type indices: Camera=0, MeshRenderer=1, Light=2, RigidBody=3, Collider=4, Character=5 |
| `__mu_camera/mesh/light/body/collider/character_get/set` | id, ptr | typed component records |

## Physics (`physicsapi.crl`) — added for gameplay scripting

World-level:

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_physics_apply` | → count | materializes scene `rigid_body`/`collider`/`character` components into Jolt bodies; idempotent via `bodyExists`/`characterExists` |

Rigid bodies:

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_body_exists` | entity → 0/1 | |
| `__mu_body_set_velocity` | entity, `Vec3*` → 0/1 | |
| `__mu_body_add_box` | entity, `Vec3*` halfExtents, dynamic → 0 | half extents, not full size |
| `__mu_body_add_sphere` | entity, radius **f32 bits**, dynamic → 0 | |
| `__mu_body_add_capsule` | entity, halfHeight **f32 bits**, radius **f32 bits**, dynamic → 0/1 | axis-aligned capsule |
| `__mu_physics_raycast` | `Vec3*` origin, `Vec3*` dir, `RayHit*` out → 0/1 | dir need not be unit; `fraction` is 0..1 of it |
| `__mu_physics_overlap_box` | `Vec3*` halfExtent, `Vec3*` pos, `Quat*` rot, `OverlapHit*` buf, cap → count | hits array out |
| `__mu_physics_overlap_sphere` | radius f32 bits, `Vec3*` pos, `OverlapHit*` buf, cap → count | |

Characters (drive `CharacterVirtual` controllers):

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_character_exists` | entity → 0/1 | |
| `__mu_character_for` | entity → `Character*` as usize, 0 if none | handle into `PhysicsWorld.characters` |
| `__mu_character_move` | charH, `Vec3*` horizontalVel, dt **f32 bits** → 0 | per-tick; call once per frame |
| `__mu_character_jump` | charH, speed **f32 bits** → 0 | `Character*` overload, no world arg |
| `__mu_character_position` | charH, `Vec3*` out → 1/0 | |
| `__mu_character_velocity` | charH, `Vec3*` out → 1/0 | |
| `__mu_character_grounded` | charH → 0/1 | |
| `__mu_character_destroy` | charH → 0 | tombstones the table slot |

Joints (world-space anchors as `Vec3`-compatible 12-byte buffers;
handles are opaque usizes, 0 = failure):

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_joint_add_point` | a, `Vec3*` anchorA, b, `Vec3*` anchorB → joint | spherical constraint |
| `__mu_joint_add_distance` | a, `Vec3*` anchorA, b, `Vec3*` anchorB, min **f32 bits**, max **f32 bits** → joint | min/max rest range |
| `__mu_joint_remove` | joint → 0/1 | |

Vehicles (uses the stock `defaultVehicleDesc` preset):

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_vehicle_create` | entity → 0/1 | chassis body must exist or be dynamic |
| `__mu_vehicle_destroy` | entity → 0/1 | |
| `__mu_vehicle_drive` | entity, fwd **f32 bits**, right **f32 bits**, brake **f32 bits**, handBrake **f32 bits** → 0/1 | inputs -1..1 / 0..1 |
| `__mu_vehicle_wheel_count` | entity → count | 0 if no vehicle |
| `__mu_vehicle_wheel_steer` | entity, index → **f32 bits** | current steer angle; -1.0 = bad index |
| `__mu_vehicle_wheel_set_steer` | entity, index, radians **f32 bits** → 0/1 | |
| `__mu_vehicle_wheel_spin` | entity, index → **f32 bits** | wheel angular velocity |
| `__mu_vehicle_wheel_contact` | entity, index → 0/1 | suspension in contact with ground |
| `__mu_vehicle_wheel_suspension` | entity, index → **f32 bits** | suspension compression 0..1 |

Contact board (drained once per sim tick by the engine — read the
snapshot, don't expect mid-frame events):

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_contact_touching` | a, b → 0/1 | persistent set; true until a REMOVED event |
| `__mu_contact_board_pairs` | → count | pairs that touched on the latest step |
| `__mu_contact_board_pair` | index, `ContactEvent*` out → 0/1 | `ContactEvent` = `{u32 a, u32 b, u8 kind}` (12-byte buffer) |
| `__mu_contact_touching_for` | entity, `BoardTouch*` buf, cap → count | `BoardTouch` = `{u32 a, u32 b}` (8 bytes each) |

### Lifetime & safety rules

- `Character*` handles point into a fixed 64-slot table inside
  `PhysicsWorld`. They remain valid until `__mu_character_destroy` or
  world teardown **reuses** the slot — do not hold handles across
  scene reloads; re-query `__mu_character_for` after spawns/destroys.
- Entity ids are generational handles (low 16 bits slot, high 16 bits
  generation); recycled slots invalidate stale ids at
  `__mu_scene_alive` and every entity-taking export.
- `RayHit` = `{u32 entity, u32 body, f32 fraction, Vec3 point}` (24 bytes);
  `OverlapHit` = `{u32 entity, u32 body, ...}` — see
  `src/physics/queries.crl` for exact layouts; copy struct-size buffers.
- Physics queries on entities without bodies return `0`/`NIL`, never
  crash; `__mu_body_set_velocity`/`add_*` are no-ops on missing or
  duplicate entities (Jolt add is idempotent-guarded by `bodyExists`).

## Assets / resource manager (`moduleapi.crl`)

String args are `(ptr, len)` pairs; see "String conventions" below.

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_asset_count` | → u32 | registered entries |
| `__mu_asset_find` | path ptr,len → i32 | index or -1 (all-ones usize) |
| `__mu_asset_register` | path ptr,len, type → i32 | type: 0 unknown, 1 image, 2 texture |
| `__mu_asset_acquire` / `__mu_asset_release` | path ptr,len → i32 | refcounted load/unload |
| `__mu_asset_guid` | path ptr,len → u64 | resolved GUID (sidecar wins) |
| `__mu_asset_guid_for` | path ptr,len → u64 | GUID without registering |
| `__mu_asset_data` | path ptr,len → ptr | loaded payload, 0 if absent |
| `__mu_asset_dependency_count` | path ptr,len → u32 | |
| `__mu_asset_dependency` | path ptr,len, idx, buf ptr,len → len | dep path via out-buffer |
| `__mu_asset_alias` | alias ptr,len, path ptr,len → 0/1 | register short alias |
| `__mu_asset_guid_persist` | path ptr,len → 0/1 | writes `.guid` sidecar — call BEFORE renames |
| `__mu_asset_evict_idle` | → count | sweeps refcount-0 non-dep-target entries |
| `__mu_asset_path_at` / `__mu_asset_guid_at` / `__mu_asset_alive_at` | i, buf ptr,len → len / i → u64 / i → 0/1 | slot-index enumeration; slots recycle — re-resolve by path for stable identity |

## Input (`moduleapi.crl`)

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_input_quit` | → 0/1 | SDL quit requested |
| `__mu_input_key_down/pressed/released` | scancode → 0/1 | SDL scancodes |
| `__mu_input_mouse_down/pressed/released` | button → 0/1 | |
| `__mu_input_mouse_x/y` | → i32 | position |
| `__mu_input_mouse_dx/dy` | → i32 | per-frame delta |
| `__mu_input_wheel_x/y` | → f32 bits | scroll deltas |
| `__mu_input_text` | buf ptr,len → len | committed text, out-buffer |

### Gamepad (primary pad only)

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_pad_connected` | → 0/1 | a gamepad is open |
| `__mu_pad_axis` | axis idx → f32 bits | normalized [-1,1]; triggers [0,1]; SDL_GamepadAxis order |
| `__mu_pad_down` / `__mu_pad_pressed` / `__mu_pad_released` | button idx → 0/1 | SDL_GamepadButton numbering |

## Actions (`moduleapi.crl`)

Named input actions (`platform/actions.crl`): `__mu_action_count`,
| `__mu_action_count` | → u32 | |
| `__mu_action_down` / `__mu_action_pressed` / `__mu_action_released` | name ptr,len → 0/1 | |
| `__mu_action_add` | name ptr,len → 0/1 | create action |
| `__mu_action_bind_key` | name ptr,len, scancode → 0/1 | |
| `__mu_action_bind_mouse` | name ptr,len, button → 0/1 | |
| `__mu_action_clear_binds` | name ptr,len → 0/1 | |

## Cvars (`moduleapi.crl`)

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_cvar_count` | → u32 | |
| `__mu_cvar_get_bool` | name ptr,len → 0/1 | |
| `__mu_cvar_get_int` | name ptr,len → i32 | |
| `__mu_cvar_get_float` | name ptr,len → f32 bits | |
| `__mu_cvar_get_str` | name ptr,len, buf ptr,len → len | out-buffer |
| `__mu_cvar_set` | name ptr,len, val ptr,len → 0/1 | generic string set |
| `__mu_cvar_set_bool` | name ptr,len, v → 0/1 | |
| `__mu_cvar_set_int` | name ptr,len, i32 → 0/1 | |
| `__mu_cvar_set_float` | name ptr,len, f32 bits → 0/1 | |

## Render / debug draw (`renderapi.crl`)

Engine-level debug primitives — same batch path the engine's physics
visualizer uses; flushed during the frame's draw. Safe before renderer
init (verts accumulate unflushed, bounded).

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_render_ready` | → 0/1 | bgfx device up |
| `__mu_debug_line` | `Vec3*` a, `Vec3*` b, `Vec4*` color → 0/1 | |
| `__mu_debug_grid` | `Vec3*` center, size f32 bits, step f32 bits, `Vec4*` color → 0/1 | XZ ground grid |
| `__mu_debug_axes` | `Vec3*` pos, scale f32 bits → 0/1 | RGB axis triad |

## Events (`events.crl`)

Named event ring, FIFO, capacity 64, drop-oldest on overflow. Engine
emitters pass `Loop::frameCount` via `eventEmit`; scripts emit with
frame 0.

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_event_emit` | name ptr,len, payload u64 → 0/1 | name hashed FNV-1a-64 |
| `__mu_event_poll` | out ptr → 0/1 | copies `{u64 nameHash, u64 payload, u64 frame, u64 used}` (32 bytes), oldest first |
| `__mu_event_pending` | → count | |
| `__mu_event_clear` | → 0 | drains the ring |

## Fonts (`fontapi.crl`)

Font bytes come from the asset registry (`assetData`) or any caller
buffer — borrowed for the handle's lifetime. Handles are small ints;
failures return all-ones usize.

| Symbol | Args → Result | Notes |
|---|---|---|
| `__mu_font_load` | data ptr, len → handle / -1 | stbtt init; rejects bad data |
| `__mu_font_scale` | h, pixels f32 bits → scale f32 bits | em-height scale |
| `__mu_font_glyph_index` | h, codepoint → index | 0 = .notdef |
| `__mu_font_metrics` | h, out ptr → 0/1 | writes 3×i32 {ascent,descent,lineGap} |
| `__mu_font_glyph_box` | h, codepoint, out ptr → 0/1 | writes 4×i32 {x0,y0,x1,y1} |

## String conventions (`moduleapi.crl`)

- **In**: string args are two `usize` values — byte pointer, then
  length. The engine borrows them for the call only; they need not be
  NUL-terminated.
- **Out**: functions returning text take a `(bufPtr, bufLen)`
  out-buffer and return the *source* length. If the return exceeds
  `bufLen`, the output was truncated — size the buffer to the return.

## Not yet exposed (deliberate)

- Raw JoltC surface (`JoltPhysicsSystem_*`, contact listener internals)
  — too low-level; gameplay scripts should use the functions above.
- `characterTeleport`, `characterGroundNormal/Velocity`, joint APIs —
  candidates for a follow-up once the Mu-side binding declarations land
  (see ROADMAP "Script: unblocked by compiler work").
- Float-returning getters — the usize ABI has no float return slot;
  position/velocity use out-pointers instead.
