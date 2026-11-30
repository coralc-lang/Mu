#!/bin/sh
# Builds an ASan-instrumented muengine and runs the MU_TEST suite under it.
# coralc's CORAL_CC hook can't select a separate output binary, so this
# compiles the C files coralc emits into build/muengine.d/ directly.
# --dry-run --emit-c lists the current translation units (the .d dir
# accumulates stale .c files from older builds, so globbing is unsafe).
# Usage: tools/test-asan.sh
set -e
cd "$(dirname "$0")/.."

TUS=$(coralc build --dry-run --emit-c 2>/dev/null \
    | grep 'emit ' | grep '\.c' | sed 's/.*emit //; s/ (.*//')
[ -n "$TUS" ] || { echo "test-asan: no translation units emitted"; exit 1; }

OUT=build/asan
rm -rf "$OUT"
mkdir -p "$OUT"

# MU_ASAN_RECOVER=1 keeps going past each error (needs -fsanitize-recover);
# use it to survey all suites when one known bug would otherwise abort early.
RECOVER=""
[ "${MU_ASAN_RECOVER:-0}" = "1" ] && RECOVER="-fsanitize-recover=address"
CFLAGS="-std=gnu11 -fsanitize=address $RECOVER -fno-omit-frame-pointer -g -O1"

printf '%s\n' "$TUS" | xargs -P"$(nproc)" -I{} sh -c \
    "gcc $CFLAGS -c \"\$1\" -o \"build/asan/\$(basename \"\$1\" .c).o\"" _ {}

gcc -fsanitize=address -g -rdynamic "$OUT"/*.o -o build/muengine-asan \
    build/native/libmualibs.a \
    build/native/joltc/libJoltC.a build/native/joltc/libJolt.a \
    packaged/linux-x86_64/lib/libbgfx.a \
    packaged/linux-x86_64/lib/libbimg.a \
    packaged/linux-x86_64/lib/libbx.a \
    packaged/linux-x86_64/lib/libSDL3.so \
    -lstdc++ -lm -lpthread -ldl \
    -Wl,-rpath,'$ORIGIN/../packaged/linux-x86_64/lib' \
    -Wl,--export-dynamic \
    /home/cerie/.coral/shim_x64_sysv.o

if [ "${MU_ASAN_RECOVER:-0}" = "1" ]; then
    MU_TEST=1 ASAN_OPTIONS=halt_on_error=0:abort_on_error=0 ./build/muengine-asan
else
    MU_TEST=1 ./build/muengine-asan
fi
