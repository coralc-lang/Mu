#!/usr/bin/env bash
# Cook GLSL shader sources to bgfx CSO binaries via shaderc.
# Usage: bash tools/cook_shaders.sh
set -e
cd "$(dirname "$0")/.."

CXX="${CXX:-g++}"
COOK_BIN="build/tools/cook_shaders"
mkdir -p "$(dirname "$COOK_BIN")"

"$CXX" -std=c++17 -O2 -o "$COOK_BIN" tools/cook_shaders.cpp -lshaderc_shared

found=0
while IFS= read -r f; do
  case "$f" in
    *.vert) st=vertex;;
    *.frag) st=fragment;;
    *.comp) st=compute;;
    *) continue;;
  esac
  "$COOK_BIN" "$f" "$f.sc" "$st"
  found=$((found+1))
done < <(find assets/shaders -type f \( -name '*.vert' -o -name '*.frag' -o -name '*.comp' \) | sort)

echo "cooked $found shader(s)"
