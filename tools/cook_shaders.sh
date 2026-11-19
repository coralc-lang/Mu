#!/usr/bin/env bash
# Cook bgfx shader sources to bgfx CSO binaries via the shaderc CLI.
# Usage: bash tools/cook_shaders.sh
set -e
cd "$(dirname "$0")/.."
OUT_DIR="assets/shaders"
found=0
for f in $(find "$OUT_DIR" -name "*.vert" -o -name "*.frag"); do
  base=$(basename "$f")
  stage="${base##*.}"
  case "$stage" in
    vert) st=vertex;;
    frag) st=fragment;;
    comp) st=compute;;
    *) st=vertex;;
  esac
  out="$f.sc"
  echo "cooking $f (type=$st) -> $out"
  shaderc -f "$f" --type "$st" -p glsl -o "$out"
  found=$((found+1))
done
echo "cooked $found shader(s)"
