#!/bin/bash
# Software test for the K114s USB-C ports (ATC0 left-back, ATC1 left-front, ATC2 right, and MagSafe
# hpm5) in the kernel's OWN K114s tree (aurora-silicon/linux#3598, r3k+ bases). Builds t6050-k114s.dtb
# and t6050-k116s.dtb from KTREE, checks three-port lint, compares against t6050-k116s.dtb (allowing
# only the documented 14" vs 16" RX_TOP CIO and nub-spmi-a1 reg differences), and verifies negative
# mutations fail. Compile and lint test only: nothing here runs on the Mac's ports.
#
#   tests/test-usb-base-dtb.sh KTREE [--real]
#
# KTREE   a kernel tree at aurora-silicon/linux#3598 or later (e.g. the r3k/r3l/r3m base; a sparse
#         checkout of arch/arm64/boot/dts/apple, include/dt-bindings and scripts/dtc/include-prefixes
#         is enough). Only read. Needs python3, clang and dtc on PATH.
# --real  also run the read-only ADT comparison on this Mac (needs root: sudo k114s-usb-root-probe.py adt).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
K=${1:?usage: test-usb-base-dtb.sh KTREE [--real]}; real=${2:-}
for f in t6050-k114s.dts t6050-k116s.dts t6050-atc0-enable.dtsi; do
  [ -f "$K/arch/arm64/boot/dts/apple/$f" ] || { echo "not an r3k+ kernel tree with $f: $K"; exit 2; }
done
W=$(mktemp -d); trap 'rm -rf -- "$W"' EXIT
mkdir -p "$W/k" "$W/out"
cp -r "$K/arch" "$K/include" "$K/scripts" "$W/k/"
chmod -R u+w "$W/k"

bash "$here/build/build-dtb.sh" "$W/k" t6050-k114s "$W/out" --no-depfile
bash "$here/build/build-dtb.sh" "$W/k" t6050-k116s "$W/out" --no-depfile
echo "ok   t6050-k114s.dtb and t6050-k116s.dtb compile"

python3 -I "$here/tests/lint-usb-dtb.py" --upstream --reference "$W/out/t6050-k116s.dtb" "$W/out/t6050-k114s.dtb"

got=$(python3 -I "$here/tests/lint-usb-dtb.py" "$W/out/t6050-k114s.dtb" || true)
if grep -q 'left-back port is described' <<< "$got"; then
  echo "ok   default two-port lint rejects upstream t6050-k114s.dtb (ATC0 is described there)"
else
  echo "FAIL default two-port lint accepted upstream t6050-k114s.dtb"
  echo "$got"
  exit 1
fi

fail=0
neg() { # NAME DTS-SNIPPET PATTERN
  local name=$1 snippet=$2 pat=$3 got
  { cat "$W/k/arch/arm64/boot/dts/apple/t6050-k114s.dts"; printf '\n%s\n' "$snippet"; } \
    > "$W/k/arch/arm64/boot/dts/apple/t6050-k114s-mut.dts"
  bash "$here/build/build-dtb.sh" "$W/k" t6050-k114s-mut "$W/out" --no-depfile
  got=$(python3 -I "$here/tests/lint-usb-dtb.py" --upstream --reference "$W/out/t6050-k116s.dtb" \
    "$W/out/t6050-k114s-mut.dtb" || true)
  if grep -q -E "$pat" <<< "$got"; then
    echo "ok   upstream lint catches: $name"
  else
    echo "FAIL upstream lint missed: $name"
    echo "$got"
    fail=1
  fi
}

neg phy-off '&atc0_phy { status = "disabled"; };' 'left-back: /soc@200000000/phy@2a3000000 is missing or disabled'
neg no-guest-reserved '&atc0_phy { /delete-property/ apple,guest-port-reserved; };' 'left-back: PHY has no apple,guest-port-reserved'
neg no-atcphy0-alias '/ { aliases { /delete-property/ atcphy0; }; };' 'left-back: alias atcphy0'
neg hpm0-off '&hpm0 { status = "disabled"; };' 'left-back: /soc@200000000/spmi@28a188000/usb-pd@c is missing or disabled'
neg drd0-off '&usb_drd0 { status = "disabled"; };' 'left-back: /soc/usb@2a2280000 is missing or disabled'
neg domain-off '&ps_atc0_usb { status = "disabled"; };' 'left-back: supplier .* is disabled'
neg bad-rx-top '&atc0_phy { apple,tunable-lane0-rx-top-cio = <0x35c 0xe00 0x400>; };' 'differs from the reference tree'

if [ "$real" = --real ]; then
  echo "-- this Mac's ADT (root)"
  sudo python3 -I "$here/tests/k114s-usb-root-probe.py" adt
fi

[ $fail = 0 ] && echo "test-usb-base-dtb: all passed"
exit $fail
