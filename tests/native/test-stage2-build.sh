#!/bin/bash
# Exercise the Stage 2 assembler with real dtc and disposable loader inputs.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
assembler=${1:-$here/../../build/make-stage2.sh}
work=$(mktemp -d) || exit 1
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

# The release reader and checkout diagnostics share the structure walk.
reader=$here/../../linux/k114s-fdt
diff=$here/../dtb-node-diff.py
dtc -I dtb -O dtb -V 16 -o "$work/version16.dtb" "$work/correct.dtb"
python3 -I "$diff" "$work/correct.dtb" "$work/version16.dtb" > "$work/diff"
[[ $(cat "$work/diff") == 'summary: 0 nodes added, 0 removed' ]]
python3 - "$work/correct.dtb" "$work/bad-token.dtb" <<'PY'
import struct
import sys
from pathlib import Path

blob = bytearray(Path(sys.argv[1]).read_bytes())
off, = struct.unpack_from(">I", blob, 8)
size, = struct.unpack_from(">I", blob, 36)
# Put an unknown token directly before FDT_END and update the structure bounds.
blob[off + size - 4:off + size - 4] = struct.pack(">I", 0x99)
struct.pack_into(">I", blob, 4, len(blob))
struct.pack_into(">I", blob, 12, off + size + 4)
struct.pack_into(">I", blob, 36, size + 4)
Path(sys.argv[2]).write_bytes(blob)
PY
if "$reader" "$work/bad-token.dtb" root-compatible > "$work/log" 2>&1 ||
   python3 -I "$diff" "$work/correct.dtb" "$work/bad-token.dtb" > "$work/log" 2>&1; then
  echo 'FAIL a DTB reader accepted an unknown structure token' >&2
  exit 1
fi
printf 'Stage 2 builder fixture passed\n'
