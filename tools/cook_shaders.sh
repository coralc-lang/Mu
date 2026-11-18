#!/usr/bin/env bash
# Cook GLSL shader sources to bgfx shader blobs (GLSL -> SPIR-V via glslang).
# Usage: bash tools/cook_shaders.sh
set -e
cd "$(dirname "$0")/.."
OUT_DIR="assets/shaders"
found=0
for f in $(find "$OUT_DIR" -name "*.vert" -o -name "*.frag"); do
  base=$(basename "$f")
  out="$f.spv"
  echo "cooking $f -> $out"
  glslangValidator -V "$f" -o "$out"
  found=$((found+1))
done
echo "cooked $found shader(s)"
