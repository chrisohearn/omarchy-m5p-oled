#!/bin/bash
# Software test for the SD card reader (issue #62) in the kernel's OWN K114s tree.
# Since aurora-silicon/linux #1648 and #1719 the K-board include t6050-k114-k116.dtsi describes the reader
# (GL9755 on PCIe port 1), so the r3k kernels need no fragment of ours. This builds t6050-k114s.dtb from a
# kernel tree and compares every reader value with the K114s ADT facts. Compile and replica test only:
# nothing here is hardware proof and nothing here touches the Mac.
#
#   tests/test-sd-base-dtb.sh KTREE [--real]
#
# KTREE   a kernel tree at the r3k base (aurora-silicon/linux f0e5ba150b9c or later; a sparse checkout of
#         arch/arm64/boot/dts/apple, include/dt-bindings and scripts/dtc/include-prefixes is enough). Only read.
#         Needs python3, clang (CPP) and dtc (DTC).
# --real  also compare the tree with THIS Mac's ADT (tests/k114s-adt-parity-facts.py; reading the ADT takes
#         root, so this one read-only step runs under sudo).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
K=${1:?usage: test-sd-base-dtb.sh KTREE [--real]}; real=${2:-}
[ -f "$K/arch/arm64/boot/dts/apple/t6050-k114s.dts" ] || { echo "not a kernel tree with t6050-k114s.dts: $K"; exit 2; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
bash "$here/build/build-dtb.sh" "$K" t6050-k114s "$W" --no-depfile
echo "ok   t6050-k114s.dtb compiles"
# the node and its enabled state are in the tree without any fragment of this repository
dts=$(dtc -I dtb -O dts "$W/t6050-k114s.dtb" 2>/dev/null)
for pat in 'compatible = "pci17a0,9755"' 'cd-inverted' 'wp-inverted' 'pwren-gpios' 'apple,manual-availability'; do
  grep -q -- "$pat" <<<"$dts" || { echo "FAIL the tree has no '$pat'"; exit 1; }
done
echo "ok   the tree carries the GL9755 node, its polarities, power and the manual-availability DART"
python3 -I "$here/tests/test-adt-parity-facts.py" --sd "$W/t6050-k114s.dtb"
if [ "$real" = --real ]; then
  echo "-- this Mac's ADT (root)"
  sudo python3 -I "$here/tests/k114s-adt-parity-facts.py" sd="$W/t6050-k114s.dtb"
fi
echo "test-sd-base-dtb: all passed"
