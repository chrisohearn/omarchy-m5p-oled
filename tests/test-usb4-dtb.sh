#!/bin/bash
# Build upstream's t6050-k114s.dts, which describes the USB4/Thunderbolt routers, and check them.
# Software test only.
#
#   tests/test-usb4-dtb.sh KTREE      KTREE: aurora-silicon/linux at or after c5ae4a8583a9 (the r3j base; it is not written to)
#
# The carried r3j patches change only flash and speaker nodes, so the unpatched upstream tree is checked.
# Needs clang and dtc on PATH. The ADT check needs root and the Mac's "adt" MTD partition; it is skipped without them.
set -euo pipefail
K=$(readlink -f "${1:?usage: test-usb4-dtb.sh KTREE}"); here=$(cd "$(dirname "$0")/.." && pwd)
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
mkdir -p "$out/k"; cp -r "$K/arch" "$K/include" "$K/scripts" "$out/k/"; chmod -R u+w "$out/k"
for f in t6050-j714s-left-usb4.dtsi t6050-max-atc2-router.dtsi; do
  [ -f "$out/k/arch/arm64/boot/dts/apple/$f" ] || { echo "FAIL KTREE lacks $f (needs aurora-silicon/linux #1791 and #1841)"; exit 1; }
done
grep -q T6050_ATC2_USB4_ROUTER "$out/k/arch/arm64/boot/dts/apple/t6050-k114s.dts" ||
  { echo "FAIL KTREE's t6050-k114s.dts does not define the router macros (needs c5ae4a8583a9 or later)"; exit 1; }
"$here/build/build-dtb.sh" "$out/k" t6050-k114s "$out/o" --no-depfile && echo "built upstream t6050-k114s"
python3 -I "$here/tests/lint-usb4-dtb.py" "$out/o/t6050-k114s.dtb" || { echo "FAIL usb4 lint"; exit 1; }
if grep -q '"adt"' /proc/mtd 2>/dev/null && { [ "$(id -u)" = 0 ] || sudo -n true 2>/dev/null; }; then
  sudo python3 -I "$here/tests/k114s-adt-usb4-facts.py" "$out/o/t6050-k114s.dtb"
  echo "ok   upstream k114s tree builds, has three routers and matches the ADT"
else echo "ok   upstream k114s tree builds and has three routers (ADT facts SKIPPED: needs root on the Mac)"; fi
