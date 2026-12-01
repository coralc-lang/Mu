# Primitive shape construction — exact code path

Where every visible shape in the demo comes from, stage by stage, with
the line numbers to read when something looks wrong.

## 1. Spawn (entity + material + physics)

`src/engine/demo.crl`

- `_demoSpawn` (demo.crl:88) — creates the scene entity, writes a
  `Transform` (position/rotation/scale), adds a `MeshRenderer` component
  and fills `mesh`/`material`/`prim` fields (prim set at demo.crl:101).
- `_demoSpawnDynamic` (demo.crl:109) — wraps `_demoSpawn` and adds the
  matching Jolt body: `addBox`/`addSphere`/`addCapsule` (demo.crl:115-119).
  Physics shape derives from `scale`, see §5.
- `demoStart` (demo.crl:190+) — builds materials, drops cube/sphere/
  capsule + static ground.
- `demoUpdate` (demo.crl:~330) — `G` key (`inputKeyPressed(...,10)`)
  calls `_demoDropNext` → `_demoSpawnDynamic` cycling prim kinds.

## 2. Extract (scene → draw list)

`src/render/extract.crl:70-98` — for every live entity with a
`MeshRenderer`: if `prim != PRIM_NONE`, `mesh = primMesh(prim)`
(extract.crl:81-82) — the raw `mesh` handle is ignored for primitives.
World transform → `Mat4::trs`, optional frustum cull via the mesh's
bounding sphere, then a `DrawItem {entity, mesh, material, transform}`.

## 3. Primitive kind ids

`src/render/primitives.crl:335-339` — `PRIM_NONE=0, CUBE=1, PLANE=2,
SPHERE=3, CAPSULE=4` stored in `MeshRenderer.prim`.

## 4. Mesh construction (the strip you asked for)

All in `src/render/primitives.crl`. Everything is generated into two
static staging buffers, then uploaded once and cached:

- `PrimV`/`PrimI` staging arrays (primitives.crl:31-32) —
  **`f32[4096]` verts-as-8-floats and `u16[4096]` indices.** Any
  retessellation that pushes past these silently corrupts memory —
  this exact overflow segfaulted the windowed run once already
  (fixed `c28b738`). Check counts before raising rows/cols.
- `_pushVert` (primitives.crl:36) — appends pos(3)+normal(3)+uv(2)
  = 8 floats per vertex at `PrimV[PrimVCnt*8]`.
- `_pushIndex`/`_pushQuad` (primitives.crl:50,56) — u16 indices.
- `_pushGridVert` (primitives.crl:157) — lat/long vertex:
  `theta` around Z, `phi` pole-to-pole; **i=0 and i=rows are degenerate
  pole rings** (all `cols` verts at the same point — wasted verts,
  harmless pinch at the poles in UV space).
- `_pushGridIndices` (primitives.crl:190) — quad → 2 tris per cell.
  **bgfx's front face is CW** (y-up view space, per bgfx docs + the
  `01-cubes` example winding); all emitted tris must wind CW when seen
  from outside. **`flip` selects winding**: needed when ring `i` sits
  *above* ring `i+1` (sphere pole-to-pole). Cylinder-style grids (ring
  i below i+1) take `flip=false`. Wrong flip = inside-out shape,
  culled invisible. Cube/plane quads go through `_quad`, whose corner
  order must likewise be CW-from-outside.
- `_fillSphere` (primitives.crl:222) — full sphere, calls
  `_pushGridIndices(..., true)`.
- `_fillCap` (primitives.crl:239) — hemisphere for capsule ends;
  `flip` must be `false` for the top cap (+z), `true` for the bottom.
- `_primUpload` (primitives.crl:66) — builds the vertex layout
  (POS3f/NORMAL3f/TEXCOORD0_2f), creates the MeshRecord, computes the
  local-space bounding sphere used by frustum culling, uploads
  vertex+index buffers.
- `primMesh` (primitives.crl:346) — lazily builds + caches each kind
  in `PrimCache[8]`/`PrimReady[8]` on first use.

### Current tessellation / counts

| Prim | Construction | Verts | Indices |
|---|---|---|---|
| CUBE | 6 `_quad` calls, unit faces ±1 | 24 | 36 |
| PLANE | 1 `_quad` in z=0 | 4 | 6 |
| SPHERE | `_fillSphere(12,24)` unit sphere r=1, z-poles | 312 | 1728 |
| CAPSULE | 7×16 cylinder r=0.5 z∈[-1,1] + 2× `_fillCap(8,16)` hemispheres r=0.5 at z=±1 | 400 | 2112 |

## 5. Scale → physics mapping (demo only)

`_demoSpawnDynamic` (demo.crl:115-119):

- CUBE: `addBox(halfExtent = scale * 0.5)` — scale is full extent.
- SPHERE: `addSphere(radius = scale.x)` — mesh is **unit radius**, so
  radius = uniform scale x.
- CAPSULE: `addCapsule(halfHeight = scale.x, radius = scale.x * 0.5)` —
  mesh cylinder half-height is 1.0 and cap radius 0.5 **before** the
  entity scale is applied; the Jolt capsule gets `scale.x`/`0.5*scale.x`
  which matches a mesh scaled by `scale.x` only if scale is uniform.

Non-uniform `scale` breaks the sphere/capsule physics match (ellipsoid
render, capsule/sphere collider) — keep scales uniform for primitives.

## 6. Shading inputs the shapes rely on

- `lit_cube.frag` — GGX/Smith/cook-torrance; `uMaterial` =
  (metallic, roughness) from `MaterialRecord`; `uBaseColor` RGBA;
  `uAlphaState` drives MASK discard / BLEND.
- Normals are **vertex normals in local space**; non-uniform scale will
  skew them (no normal-matrix fixup in the vertex shader).
- UVs exist but no texture is sampled yet — `v_texcoord0` is unused by
  the current shader.

## Known weirdness checklist (what to look at first)

- Sphere pole pinch: degenerate pole rings + UV seam at theta wrap —
  expected, cosmetic.
- Capsule UVs are approximate (caps reuse grid UVs) — cosmetic only.
- If a shape is invisible: check `_pushGridIndices` flip for that
  surface, then material cull mode (`materialSetCulling`).
- If the app crashes on startup after a retessellation: `PrimV`/`PrimI`
  capacity (primitives.crl:31-32) vs the `_primUpload` counts.
- If physics and render disagree: §5 scale mapping.
