#!/bin/bash
# Software test of tests/k114s-usb-check.sh against made-up sysfs trees. No hardware involved.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d) || exit 1; trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# mkport ROOT N CTL USB PHY [bound-ctl bound-usb bound-phy]
mkport() {
  local r=$1 n=$2 ctl=$3 usb=$4 phy=$5 bc=${6:-1} bu=${7:-1} bp=${8:-1}
  mkdir -p "$r/devices/spmi/$ctl/typec/port$n" "$r/class/typec" "$r/bus/platform/devices/$usb" \
           "$r/bus/platform/devices/$phy" "$r/drivers/sn201202x" "$r/drivers/dwc3-apple" \
           "$r/drivers/apple-t6050-dp-phy" "$r/bus/usb/devices" "$r/devices/spmi/$ctl/of_node/connector"
  printf 'USB-C Test %s\0' "$n" > "$r/devices/spmi/$ctl/of_node/connector/label"
  ln -sfn "../../devices/spmi/$ctl/typec/port$n" "$r/class/typec/port$n"
  ln -sfn "../.." "$r/devices/spmi/$ctl/typec/port$n/device"
  [ "$bc" = 1 ] && ln -sfn "../../../drivers/sn201202x" "$r/devices/spmi/$ctl/driver"
  [ "$bu" = 1 ] && ln -sfn "../../../../drivers/dwc3-apple" "$r/bus/platform/devices/$usb/driver"
  [ "$bp" = 1 ] && ln -sfn "../../../../drivers/apple-t6050-dp-phy" "$r/bus/platform/devices/$phy/driver"
  : > "$r/devices/spmi/$ctl/typec/port$n/supplier:platform:$usb"
  : > "$r/devices/spmi/$ctl/typec/port$n/supplier:platform:$phy"
  echo "host [device]" > "$r/devices/spmi/$ctl/typec/port$n/data_role"
  echo "source [sink]" > "$r/devices/spmi/$ctl/typec/port$n/power_role"
}
# mkpowerport ROOT N CTL [bound-ctl] : power-only PD controller (such as MagSafe hpm5, no connector)
mkpowerport() {
  local r=$1 n=$2 ctl=$3 bc=${4:-1}
  mkdir -p "$r/devices/spmi/$ctl/typec/port$n" "$r/class/typec" "$r/drivers/sn201202x" \
           "$r/bus/usb/devices" "$r/devices/spmi/$ctl/of_node"
  ln -sfn "../../devices/spmi/$ctl/typec/port$n" "$r/class/typec/port$n"
  ln -sfn "../.." "$r/devices/spmi/$ctl/typec/port$n/device"
  [ "$bc" = 1 ] && ln -sfn "../../../drivers/sn201202x" "$r/devices/spmi/$ctl/driver"
  echo "host [device]" > "$r/devices/spmi/$ctl/typec/port$n/data_role"
  echo "source [sink]" > "$r/devices/spmi/$ctl/typec/port$n/power_role"
}
partner() { mkdir -p "$1/devices/spmi/$3/typec/port$2/port$2-partner"; echo "$4" > "$1/devices/spmi/$3/typec/port$2/data_role"; }
xhci() { mkdir -p "$1/bus/platform/devices/$2/xhci-hcd.1.auto/usb1" "$1/bus/platform/devices/$2/xhci-hcd.1.auto/usb2"; }
device() {
  local d="$1/bus/platform/devices/$2/xhci-hcd.1.auto/usb1/1-1"; mkdir -p "$d"
  echo 0bda > "$d/idVendor"; echo 8156 > "$d/idProduct"; echo 480 > "$d/speed"
  echo "USB 10/100/1G/2.5G LAN" > "$d/product"; echo "SECRETSERIAL0001" > "$d/serial"
}
run() { K114S_SYSFS=$1 K114S_DT=${dt:-$tmp/no-device-tree} bash "$here/k114s-usb-check.sh" --no-journal; }
expect() { # NAME ROOT WANT-RC PATTERN...
  local name=$1 root=$2 rc=$3 out got; shift 3
  out=$(run "$root"); got=$?
  [ "$got" = "$rc" ] || { bad "$name: exit $got, want $rc"; echo "$out"; return; }
  for pat in "$@"; do echo "$out" | grep -q -E "$pat" || { bad "$name: no line matches /$pat/"; echo "$out"; return; }; done
  echo "$out" | grep -q SECRETSERIAL && { bad "$name: a serial number was printed"; return; }
  ok "$name"
}

r=$tmp/idle; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy; mkport "$r" 1 2-0c 382280000.usb 383000000.phy
expect "two idle ports" "$r" 0 '^port0 IDLE .*"USB-C Test 0", controller 1-0a \[sn201202x\]' '^port1 IDLE ' 'partner no'

r=$tmp/charger; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy; partner "$r" 0 1-0a "host [device]"
expect "charger or other host attached" "$r" 0 '^port0 NOT-A-HOST '

r=$tmp/nohost; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy; partner "$r" 0 1-0a "[host] device"
expect "device attached, no xHCI" "$r" 1 '^port0 NO-HOST .*data host'

r=$tmp/empty; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy; partner "$r" 0 1-0a "[host] device"; xhci "$r" 2aa280000.usb
expect "xHCI up, nothing enumerated" "$r" 1 '^port0 HOST-EMPTY .*2 root hub\(s\), 0 device'

r=$tmp/ok; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy; mkport "$r" 1 2-0c 382280000.usb 383000000.phy
partner "$r" 0 1-0a "[host] device"; xhci "$r" 2aa280000.usb; device "$r" 2aa280000.usb
expect "device enumerated" "$r" 0 '^port0 OK .*1 device' '1-1 480Mb/s 0bda:8156 USB 10/100/1G/2.5G LAN' '^port1 IDLE '

r=$tmp/unbound; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy 1 0 1
expect "dwc3-apple not bound" "$r" 1 '^port0 NOT-PROBED .*usb 2aa280000.usb \[-\]'

r=$tmp/phyunbound; mkport "$r" 0 1-0a 2aa280000.usb 2ab000000.phy 1 1 0
expect "PHY not bound" "$r" 1 '^port0 NOT-PROBED .*phy 2ab000000.phy \[-\]'

r=$tmp/none; mkdir -p "$r/class/typec" "$r/bus/usb/devices"
expect "no ports" "$r" 2 'no Type-C ports registered'

r=$tmp/stageb
mkport "$r" 0 1-0c 2a2280000.usb 2a3000000.phy
mkport "$r" 1 1-0a 2aa280000.usb 2ab000000.phy
mkport "$r" 2 2-0c 382280000.usb 383000000.phy
mkpowerport "$r" 3 1-08 1
expect "Stage B three USB-C ports plus MagSafe hpm5" "$r" 0 \
  '^port0 IDLE ' '^port1 IDLE ' '^port2 IDLE ' \
  '^port3 POWER-ONLY .*controller 1-08 \[sn201202x\], no USB connector'

r=$tmp/atc0ok
mkport "$r" 0 1-0c 2a2280000.usb 2a3000000.phy
mkport "$r" 1 1-0a 2aa280000.usb 2ab000000.phy
mkport "$r" 2 2-0c 382280000.usb 383000000.phy
mkpowerport "$r" 3 1-08 1
partner "$r" 0 1-0c "[host] device"; xhci "$r" 2a2280000.usb; device "$r" 2a2280000.usb
expect "ATC0 enumerated alongside MagSafe hpm5" "$r" 0 \
  '^port0 OK .*1 device' '^port1 IDLE ' '^port2 IDLE ' '^port3 POWER-ONLY '

r=$tmp/magsafeunbound
mkpowerport "$r" 0 1-08 0
expect "unbound MagSafe hpm5" "$r" 1 '^port0 NOT-PROBED .*controller 1-08 \[-\]'

r=$tmp/nosuppliers
mkport "$r" 0 1-0c 2a2280000.usb 2a3000000.phy
rm -f "$r/devices/spmi/1-0c/typec/port0"/supplier:platform:*
expect "connector port missing USB/PHY suppliers" "$r" 1 '^port0 NOT-PROBED .*phy none \[-\], usb none \[-\]'

dt=$tmp/dt; mkdir -p "$dt/soc@200000000/phy@2a3000000"; : > "$dt/soc@200000000/phy@2a3000000/apple,tunable-lane0-rx-top-cio"
r=$tmp/withheld; mkport "$r" 0 1-0c 2a2280000.usb 2a3000000.phy 1 1 0
expect "loader withheld the left-back PHY settings" "$r" 1 '^left-back port: PHY settings MISSING' '^port0 NOT-PROBED '
: > "$dt/soc@200000000/phy@2a3000000/apple,tunable-auspll"
r=$tmp/passed; mkport "$r" 0 1-0c 2a2280000.usb 2a3000000.phy
expect "loader passed on the left-back PHY settings" "$r" 0 '^left-back port: the loader passed on' '^port0 IDLE '

[ $fail = 0 ] && echo "test-usb-check: all passed"
exit $fail
