# bgfx binding audit

Audit of `src/thirdparty/bgfx/*.crl` against upstream
`include/bgfx/c99/bgfx.h` (the IDL-generated C header — the exact ABI the
prebuilt archives implement) at bkaradzic/bgfx **master**, which is what
`.github/workflows/build-bgfx.yml` builds (`git clone --depth 1`).

Re-run after any bgfx bump: fetch
`https://raw.githubusercontent.com/bkaradzic/bgfx/master/include/bgfx/c99/bgfx.h`
(+ `defines.h`) and diff every bound signature/struct field-by-field.
Struct layouts matter more than enums — `bgfx_init_t` already drifted
once.

## Method

- Every `pub extern` decl in `types/init/views/vertex_layout/resources/draw.crl`
  was compared argument-by-argument against the `BGFX_C_API` prototype.
- Every modeled struct in `types.crl` was compared field-by-field,
  including padding, against the c99 struct definitions.
- Enum constant blocks were spot-checked against the enum value comments.
- Coral emits plain C structs (`build/muengine.d/coral_pch.h`), so C
  alignment rules apply — natural alignment + tail padding, no surprises.

## Findings (2025-11 audit, bgfx master)

### Fixed in this pass

| Site | Drift | Fix |
|---|---|---|
| `views.crl` `bgfx_set_view_rect` | Upstream is `(id, i16 x, i16 y, u16 w, u16 h, f32 minDepth, f32 maxDepth)` — 7 args. Binding had the old 5-arg `(u16×4)` form. The two missing floats left the view depth range **undefined garbage** on every call (init, resize, camera apply). | Signature updated; all 4 call sites pass `0.0f, 1.0f`. |
| `types.crl` `bgfx_callback_vtbl_t.cacheRead` | Upstream `cache_read` returns `bool`; binding declared `u32`. Harmless on x86-64 (low byte is what the callee reads) but wrong. | Return type `u8`; `_bgfxCacheRead` impl updated. |

### Verified clean

- **Structs**: `bgfx_init_t` (incl. the `u8[5]` pad after `videoDecode` —
  5 bytes is correct: platformData needs 8-byte alignment),
  `bgfx_platform_data_t`, `bgfx_swap_chain_t`, `bgfx_init_limits_t`,
  `bgfx_memory_t`, `bgfx_vertex_layout_t`, `bgfx_texture_region_t`,
  `bgfx_transient_{index,vertex}_buffer_t`, `bgfx_instance_data_buffer_t`,
  `bgfx_uniform_info_t`, `bgfx_caps_gpu_t` — all field-for-field matches.
- **Enums**: renderer types 0–10, attrib 0–25, attrib types 0–8, texture
  formats 0–104, uniform types 0–4, topology, view mode, native window
  handle type, render frame — all match.
- **Handles**: `struct { uint16_t idx }` by value → `u16` typedefs,
  `BGFX_INVALID_HANDLE = 0xFFFF` — correct on all supported ABIs.
- **C `bool` params** (`hasMips`, `destroyShaders`, `index32`,
  `normalized`, `asInt`, `small`, encoder `forceNewEncoder`): 1 byte →
  `u8` — correct.
- **Pointer-typed params** modeled as `rawptr` (`bgfx_reset`'s
  `const bgfx_swap_chain_t*`, caps/stats/internal getters, memory
  returns, `bgfx_get_interface`) — ABI-identical.
- **State constants** (`BGFX_STATE_*`, `BGFX_CLEAR_*`, `BGFX_RESET_*`,
  `BGFX_DISCARD_ALL`, blend bits) verified against `defines.h`.

### Known gaps (not bugs — unbound surface)

- `bgfx_get_internal_data` upstream struct gained a third `queue`
  pointer (D3D12/Metal) — we return `rawptr`, unaffected.
- Encoder family is bound but **`bgfx_encoder_begin`/`bgfx_begin` is not**,
  so no encoder can be obtained yet — dead bindings until multithreaded
  submit lands.
- Unbound upstream surface (fine for now): compute/dispatch, indirect
  submit, image/buffer bindings, `set_view_uniform`, texture views,
  `create_vertex_layout` handle API, blit_buffer family, read-back
  helpers, debug overlay printf variants (variadic — intentionally
  skipped, see `init.crl` comment).
- `bgfx_reset` upstream takes `const bgfx_swap_chain_t*`; bound as
  `rawptr` and callers pass `&MuBgfxSwapChain` — correct today; if a
  typed binding is added later keep it const-correct.

## Rule going forward

Any bgfx archive refresh (`packaged/*/lib/libbgfx*.a`) must re-run this
audit **before** the bump is considered done — struct layout drift has
already bitten twice (`bgfx_init_t`, `set_view_rect`).
