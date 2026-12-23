#!/bin/bash
# Checks the device tree that a kernel source tree builds for this Mac.
# Run it before a new device tree goes into Stage 2.
# run.sh: skip (needs a kernel tree)
#
#   bash tests/test-live-dtb.sh KTREE
#
# KTREE   the kernel's source tree with this repository's patches applied. Only read; arch/arm64/boot/dts/apple,
#         include/dt-bindings and scripts/dtc/include-prefixes are enough.
# Needs python3, clang and dtc. It checks the description; only a trial boot shows that it works.
# The boot flash rules are not checked here: packaging/linux-k114s/PKGBUILD and check-package.sh enforce them.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
ktree=${1:?usage: test-live-dtb.sh KTREE}
W=$(mktemp -d) || exit 1
trap 'rm -rf -- "$W"' EXIT
fail=0
no() { echo "FAIL $*"; fail=1; }

for board in t6050-k114s t6050-k116s; do
  bash "$here/build/build-dtb.sh" "$ktree" $board "$W" --no-depfile
done

sum=$(sha256sum "$W/t6050-k114s.dtb" | cut -d' ' -f1)
in_use=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["in_use"]["device_tree"]["sha256"])' \
  "$here/pins/sources.json")
[[ $sum == "$in_use" ]] && note="the tree in use" || note="not the tree in use, ${in_use:0:12}"
echo "t6050-k114s.dtb sha256 $sum ($note)"

python3 -I - "$here/linux/k114s-fdt" "$W/t6050-k114s.dtb" <<'PY' || fail=1
import runpy, sys
nodes = runpy.run_path(sys.argv[1])["parse_properties"](open(sys.argv[2], "rb").read())
port, dart, aop = "/pcie@1cb0000000/pci@1,0", "/soc@200000000/iommu@411000000", "/soc@200000000/aop@290c00000"
bad = 0
for what, path, props in (
    ("SD card reader", port + "/mmc@0,0", {"compatible": b"pci17a0,9755", "cd-inverted": b"", "wp-inverted": b""}),
    ("SD card reader's port", port, {"pwren-gpios": b""}),
    ("SD card reader's DART", dart, {"apple,manual-availability": b""}),
    ("light sensor", aop + "/als", {"compatible": b"apple,t6050-aop-als", "firmware-name": b"apple/aop-als-cal.bin"}),
    ("lid angle sensor", aop + "/las", {"compatible": b"apple,t6050-aop-las"}),
):
    node = nodes.get(path, {})
    parents = ["/".join(path.split("/")[:n]) for n in range(2, path.count("/") + 2)]
    problems = [p + " is missing" for p in parents if p not in nodes]
    problems += [p + " is disabled" for p in parents if nodes.get(p, {}).get("status", b"okay\0") not in (b"okay\0", b"ok\0")]
    problems += ["no " + (v.decode() or k) for k, v in props.items() if k not in node or v not in node[k]]
    for problem in problems:
        print("FAIL %s: %s" % (what, problem))
    bad += len(problems)
sys.exit(bad > 0)
PY

usb=(python3 -I "$here/tests/lint-usb-dtb.py" --reference "$W/t6050-k116s.dtb")
"${usb[@]}" "$W/t6050-k114s.dtb" || fail=1
python3 -I "$here/tests/lint-usb4-dtb.py" "$W/t6050-k114s.dtb" || fail=1

# The USB check must notice each of these faults.
broken() { # EXPECTED-MESSAGE DTS-SNIPPET
  local out
  { cat "$W/t6050-k114s.dts.tmp"; echo "$2"; } | dtc -q -O dtb -o "$W/broken.dtb" -
  out=$("${usb[@]}" "$W/broken.dtb") && { no "the USB check accepts: $2"; return; }
  grep -q "left-back: $1" <<<"$out" || no "the USB check does not say '$1' for: $2"
}
broken '/soc@200000000/phy@2a3000000 is missing or disabled' '&atc0_phy { status = "disabled"; };'
broken 'PHY has no apple,guest-port-reserved' '&atc0_phy { /delete-property/ apple,guest-port-reserved; };'
broken 'alias atcphy0' '/ { aliases { /delete-property/ atcphy0; }; };'
broken '/soc@200000000/spmi@28a188000/usb-pd@c is missing or disabled' '&hpm0 { status = "disabled"; };'
broken '/soc/usb@2a2280000 is missing or disabled' '&usb_drd0 { status = "disabled"; };'
broken 'supplier .* is disabled' '&ps_atc0_usb { status = "disabled"; };'
broken '.* differs from the reference tree' '&atc0_phy { apple,tunable-lane0-rx-top-cio = <0x35c 0xe00 0x400>; };'

(( fail == 0 )) && echo "test-live-dtb: all passed"
exit $fail
