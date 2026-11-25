# `muc` incremental build cache

`muc` caches the **final linked artifact** (`.so` / `.dll` / `.dylib` /
`.o`) per entry point, keyed by a fingerprint of every input that can
change the output. A cache hit skips parse → sema → backend → asm →
object → link entirely; the stored artifact is copied to the requested
output path.

## 1. Layout

```
<cache-root>/
  <tag>/                      one dir per entry point
    key                       text file holding the expected hash (16 hex)
    <hash>.<ext>              the artifact for that fingerprint
```

- `<cache-root>` = `.mu-cache/` next to `mu.toml` when a manifest is
  found; otherwise `./.mu-cache/` relative to the **current working
  directory** (not the entry file's directory).
- `<tag>` = `<entry-stem>-<pathhash8>` — e.g. `tlib-91138e26`. The path
  hash is the low 32 bits of FNV-1a over the entry path as given on the
  command line / in the manifest, so two different `main.mu` files in
  different directories never share a tag dir.
- `<hash>` = full 64-bit FNV-1a fingerprint as 16 lowercase hex chars.
- `<ext>` = the target's library extension (`so`, `dll`, `dylib`, `o`).

Example:

```
.mu-cache/
  tlib-91138e26/
    key                        → "7bd8d62c5c556201"
    7bd8d62c5c556201.so        → the cached libtlib.so
```

## 2. Lookup algorithm (per entry, in `compileEntry`)

1. Resolve `ext`, `outPath`, `optName`, `targetName`, `man->flags`.
2. `wantCache = (man->flags & MF_NOCACHE) == 0` — `[build] cache = false`
   disables caching entirely (no lookup, no store).
3. Compute `h = fingerprint(...)`, `hashHex = hex(h)`,
   `tagDir = <cache-root>/<tag>`.
4. Read `<tagDir>/key`. If it exists **and equals `hashHex`**, read
   `<tagDir>/<hashHex>.<ext>`; on success, `createDirAll(dirOf(outPath))`
   if needed, copy artifact → `outPath`, print `fresh <out> (cached)`,
   exit 0.
5. Otherwise run the full pipeline, link to `outPath`, then
   `createDirAll(tagDir)`, copy `outPath` → `<tagDir>/<hashHex>.<ext>`,
   and write `hashHex` → `<tagDir>/key` (key written only if the
   artifact copy succeeded).

The `key` file is redundant with the hash-named artifact — it exists so
a *stale* artifact left under an old hash can't be mistaken for a hit,
and so a partially-written artifact (write failure mid-copy) doesn't
produce a hit.

## 3. Fingerprint contents

FNV-1a (64-bit, offset `1469598103934665603`, prime `1099511628211`),
seeded with the salt string `"muc-cache-v1"`, then in order:

| input | how hashed | why |
|---|---|---|
| entry **source bytes** | full content (`fnvBytes`) | the primary input |
| entry **path** | path string + `statSig` | same content at a different path = different module name (`modPath`/mangling root) |
| **prelude** path used | path string + `statSig` | prelude decls are merged into every unit |
| `optName` | string (`O0`/`O1`/`O2`/`O3`/`debug`) | changes codegen |
| `targetName` | string (`host`/triple) | changes object format/link kind |
| `man->flags` | u32 (`MF_SAFETY`/`MF_STRIP`/`MF_NOCACHE`) | safety instrumentation changes codegen |
| `[project] name` / `version` | strings (empty when no manifest) | `name` → `modName` baked into the linked artifact by the linker |
| each **module file** loaded via `use`/`loadModuleFile` | path string + `statSig`, in load order | module decls feed the same unit |

`statSig(path)` = `(st_mtime << 20) ^ (st_size << 1) ^ st_ino` from
`stat(2)`; a missing file contributes the constant `0xDEADBEEF`.

`optName`/`targetName` are the **resolved** values — CLI flags override
manifest `[build]`/`[profile.*]` before fingerprinting, so
`--opt O3` vs manifest `opt = "O2"` produce different hashes correctly.
`--profile release` changes `man.opt`/`man.target` upstream, so it
invalidates through the same fields.

## 4. Invalidation semantics

- **Edit any `.mu` input** → mtime/size/ino changes → new hash → miss →
  rebuild. Verified: `touch file.mu` forces a relink even with identical
  content (mtime is part of the sig — conservative, always safe).
- **Entry source is content-hashed**; module/prelude files are
  **stat-only**. A module rewritten with identical size *and* identical
  mtime (e.g. `cp -p`, git checkout preserving timestamps) could
  false-hit. Entry can't — its bytes are hashed.
- **Add/remove a `use`** → `modFiles` list changes → miss.
- **Change `mu.toml` `[build]`/`[profile]` opt/target/safety/strip** →
  flags/names change → miss.
- **Change `[lib] prelude`** → `preludeUsed` path changes → miss (both
  the path string and its stat enter the hash).
- **Rename/move the entry file** → tag AND fingerprint change → new dir.

## 5. What bypasses the cache

- `--emit-ir`, `--tokens`, `--json`, `--buf`, `--lsp` — diagnostic
  modes return before the cache block.
- `--target` arm64 — the arm64 linker is unavailable; the `.o` is
  written directly and the function returns **before** the store block,
  so arm64 builds are never cached.
- `cache = false` in `[build]` (or `MF_NOCACHE`).

## 6. Multi-entry projects

Each manifest `[project] entry`/`entries[]` item is compiled by its own
`compileEntry` call with its own tag dir and hash — entries cache
independently. Two entries with identical source but different paths
get different tags (path is hashed) but could share an artifact hash;
their tag dirs stay separate regardless.

`[project] name` sets `modName` for the linker **only when a single
entry is built** — see §8.

## 7. Concurrency & failure behavior

- **No locking.** Two `muc` processes building the same entry can race
  on `createDirAll`/`writeString`. Artifact writes are single
  `writeString` calls; worst case is a torn artifact that fails the
  next read or a `key`/`artifact` mismatch — both degrade to a normal
  rebuild, never a wrong hit (the key must equal the hash *and* the
  artifact must read successfully).
- **No GC.** Every distinct fingerprint leaves a
  `<hash>.<ext>` behind; `.mu-cache` grows monotonically. Delete the
  directory to reset. A size-bounded/LRU policy is future work.
- **Corrupt artifact**: if `<hash>.<ext>` exists but is garbage (disk
  error, manual edit), it is copied verbatim — there is no checksum
  beyond the filename. The `key` file guards staleness, not integrity.
- **Output-dir restore**: on a hit, `dirOf(outPath)` is recreated if
  missing, so `rm -rf out/ && muc` still produces the artifact without
  recompiling.

## 8. Known gaps (by design for v1, candidates to fix)

1. **Compiler/muvm version is not in the fingerprint.** Upgrading `muc`
   or the muvm passes can change codegen while the hash stays the same
   → stale artifacts served. Fix: salt in a compiler version/build-id
   string (or hash the pass pipeline version constant).
2. ~~`[project] name` / `version` not fingerprinted~~ — **fixed**: both
   are hashed (empty strings when no manifest). `output` still isn't —
   it only changes the destination path, never the artifact bytes.
3. **Manifest `[lib] paths`/`roots` order** is not directly hashed —
   it only matters through which files get loaded (covered by
   `modFiles`) and in what order (load order is deterministic).
4. **No content hash for module/prelude files** — stat-only as noted
   in §4. Switching to content hashing costs a full read of every
   module per invocation; stat is the deliberate cheap choice. A
   middle ground: hash content only when `st_size`/`st_mtime` match a
   stored sidecar.
5. **Per-module incremental compilation** is not implemented — the
   cache is whole-entry. A module change rebuilds the entire entry
   (still skips nothing else, since everything is one IR unit anyway).
6. **`statSig` uses `st_ino`** — on filesystems without stable inode
   numbers (some network FS, FAT) hits may miss spuriously; that only
   costs a rebuild, never a wrong artifact.
