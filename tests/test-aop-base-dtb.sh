#!/bin/bash
# Software test for the AOP light and lid angle sensors (issue #67) in the kernel's OWN K114s tree.
# The K-board include t6050-k114.dtsi includes t6050-aop.dtsi, which enables the AOP, its mailbox, setup
# port and dart-aop, and the base's t6050-die0.dtsi puts the als child (calibration file
# apple/aop-als-cal.bin) and the las child under it. So the r3k kernels need no fragment of ours. This builds
# t6050-k114s.dtb from a kernel tree and compares the AOP values with the K114s ADT facts. Compile and replica
# test only: nothing here is hardware proof and nothing here touches the Mac.
#
#   tests/test-aop-base-dtb.sh KTREE [--real]
#
# KTREE   a kernel tree at the r3k base (aurora-silicon/linux f0e5ba150b9c or later; a sparse checkout of
#         arch/arm64/boot/dts/apple, include/dt-bindings and scripts/dtc/include-prefixes is enough). Only read.
#         Needs python3, clang (CPP), dtc (DTC) and fdtput.
# --real  also compare the tree with THIS Mac's ADT (tests/k114s-adt-parity-facts.py; reading the ADT takes
#         root, so this one read-only step runs under sudo).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
K=${1:?usage: test-aop-base-dtb.sh KTREE [--real]}; real=${2:-}
[ -f "$K/arch/arm64/boot/dts/apple/t6050-k114s.dts" ] || { echo "not a kernel tree with t6050-k114s.dts: $K"; exit 2; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
bash "$here/build/build-dtb.sh" "$K" t6050-k114s "$W" --no-depfile
echo "ok   t6050-k114s.dtb compiles"
dts=$(dtc -I dtb -O dts "$W/t6050-k114s.dtb" 2>/dev/null)
# the AOP and its sensor services are in the tree and enabled without any fragment of this repository
aop=$(awk '/^\t\taop@290c00000 \{/{f=1} f{print} f&&/^\t\t\};/{exit}' <<<"$dts")
[ -n "$aop" ] || { echo "FAIL the tree has no aop@290c00000 node"; exit 1; }
grep -qP '^\t\t\tstatus = "okay";' <<<"$aop" || { echo "FAIL aop@290c00000 is not enabled"; exit 1; }
for pat in 'apple,t6050-aop-als' 'apple,t6050-aop-las' 'firmware-name = "apple/aop-als-cal.bin"'; do
  grep -q -- "$pat" <<<"$aop" || { echo "FAIL the AOP node has no '$pat'"; exit 1; }
done
echo "ok   the tree enables the AOP and carries its als (with the calibration file name) and las children"
python3 -I "$here/tests/test-adt-parity-facts.py" --aop "$W/t6050-k114s.dtb"
if [ "$real" = --real ]; then
  echo "-- this Mac's ADT (root)"
  sudo python3 -I "$here/tests/k114s-adt-parity-facts.py" aopbase="$W/t6050-k114s.dtb"
fi
echo "test-aop-base-dtb: all passed"
