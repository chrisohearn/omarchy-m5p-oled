#!/bin/bash
# Exercise the Stage 2 assembler with real dtc and disposable loader inputs.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
assembler=${1:-$here/../../build/make-stage2.sh}
work=$(mktemp -d)
trap 'rm -r -- "$work" </dev/null' EXIT
printf 'fixture m1n1\n' > "$work/m1n1.bin"
printf 'fixture U-Boot\n' > "$work/u-boot-nodtb.bin"
make_tree() {
  printf '/dts-v1/;\n/ {\n  model = "K114s test containing apple,k114s";\n  %s\n};\n' "$2" |
    dtc -I dts -O dtb -o "$work/$1.dtb"
}
make_tree correct 'compatible = "apple,k114s", "apple,t6050", "apple,arm-platform";'
make_tree sibling 'compatible = "apple,k114c", "apple,t6050", "apple,arm-platform";'
make_tree child-only 'compatible = "apple,k114c"; sample { compatible = "apple,k114s"; };'
printf 'not a device tree\n' > "$work/unreadable.dtb"
{
  cat "$work/m1n1.bin" "$work/correct.dtb"
  gzip -c "$work/u-boot-nodtb.bin"
} > "$work/expected.bin"
sh "$assembler" "$work/correct.dtb" "$work/output.bin" "$work" > "$work/log"
cmp "$work/expected.bin" "$work/output.bin"
for name in sibling child-only unreadable; do
  if sh "$assembler" "$work/$name.dtb" "$work/output.bin" "$work" > "$work/log" 2>&1; then
    printf 'FAIL accepted %s DTB\n' "$name" >&2
    exit 1
  fi
  cmp "$work/expected.bin" "$work/output.bin"
done
printf 'Stage 2 builder fixture passed\n'
