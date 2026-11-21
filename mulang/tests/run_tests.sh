for f in tests/pass/*.mu; do
  n=$(basename $f .mu)
  ./build/muc --emit-ir -o "tests/output/ir/${n}.wir" "$f" >/tmp/opencode/probe 2>&1; ec_ir=$?
  ./build/muc --emit-asm -o "tests/output/asm/${n}.s" "$f" >/tmp/opencode/probe 2>&1; ec_asm=$?
  if [ $ec_ir -eq 0 ]; then t="ir=ok"; else t="ir=fail"; fi
  if [ $ec_asm -eq 0 ]; then a="asm=ok"; else a="asm=fail"; fi
  echo "$n: $t $a"
done