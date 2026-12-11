#!/bin/bash
# Software test of tests/hardware/k114s-atc0-plug-test.sh against made-up sysfs and DT trees.
# No hardware and no root involved.
set -u
here=$(cd "$(dirname "$0")" && pwd)
S="$here/k114s-atc0-plug-test.sh"
tmp=$(mktemp -d) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

mkport() {
  local r=$1 n=$2 ctl=$3 label=$4 usb=$5 phy=$6 bc=${7:-1} bu=${8:-1} bp=${9:-1}
  mkdir -p "$r/devices/spmi/$ctl/typec/port$n" "$r/class/typec" "$r/bus/spmi/devices" "$r/bus/platform/devices/$usb" \
           "$r/bus/platform/devices/$phy" "$r/drivers/sn201202x" "$r/drivers/dwc3-apple" \
           "$r/drivers/apple-t6050-dp-phy" "$r/bus/usb/devices" "$r/devices/spmi/$ctl/of_node/connector"
  printf '%s\0' "$label" > "$r/devices/spmi/$ctl/of_node/connector/label"
  ln -sfn "../../../devices/spmi/$ctl" "$r/bus/spmi/devices/$ctl"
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

mkpowerport() {
  local r=$1 n=$2 ctl=$3
  mkdir -p "$r/devices/spmi/$ctl/typec/port$n" "$r/class/typec" "$r/bus/spmi/devices" "$r/drivers/sn201202x" \
           "$r/bus/usb/devices" "$r/devices/spmi/$ctl/of_node"
  ln -sfn "../../../devices/spmi/$ctl" "$r/bus/spmi/devices/$ctl"
  ln -sfn "../../devices/spmi/$ctl/typec/port$n" "$r/class/typec/port$n"
  ln -sfn "../.." "$r/devices/spmi/$ctl/typec/port$n/device"
  ln -sfn "../../../drivers/sn201202x" "$r/devices/spmi/$ctl/driver"
  echo "host [device]" > "$r/devices/spmi/$ctl/typec/port$n/data_role"
  echo "source [sink]" > "$r/devices/spmi/$ctl/typec/port$n/power_role"
}

# 1. 2-port tree without USB-C Left-back -> exits 2 with NOT-BOOTED
r=$tmp/twoport
mkport "$r" 0 1-0a "USB-C Left-front" 2aa280000.usb 2ab000000.phy
mkport "$r" 1 2-0c "USB-C Right" 382280000.usb 383000000.phy
out=$(K114S_SYSFS=$r K114S_DT=$tmp/nodt bash "$S" --status 2>&1); rc=$?
if [ "$rc" -eq 2 ] && grep -q '^NOT-BOOTED:' <<< "$out"; then
  ok "2-port tree without Left-back exits 2 with NOT-BOOTED"
else
  bad "2-port tree: rc=$rc out=$out"
fi

# 2. 3-port + MagSafe + Aura-exported ATC0 PHY tables -> exits 0
r=$tmp/threeport
dt=$tmp/dt-good
mkport "$r" 0 1-0c "USB-C Left-back" 2a2280000.usb 2a3000000.phy
mkport "$r" 1 1-0a "USB-C Left-front" 2aa280000.usb 2ab000000.phy
mkport "$r" 2 2-0c "USB-C Right" 382280000.usb 383000000.phy
mkpowerport "$r" 3 1-08
mkdir -p "$dt/soc@200000000/phy@2a3000000"
: > "$dt/soc@200000000/phy@2a3000000/apple,tunable-auspll"
: > "$dt/soc@200000000/phy@2a3000000/apple,tunable-lane0-rx-top-cio"
out=$(K114S_SYSFS=$r K114S_DT=$dt bash "$S" --status 2>&1); rc=$?
if [ "$rc" -eq 0 ] \
   && grep -q 'ATC0 PHY tables: 2 apple,tunable-\* properties (Aura exported ATC0 tunables)' <<< "$out" \
   && grep -q '^port0 IDLE .*"USB-C Left-back"' <<< "$out" \
   && grep -q '^port3 POWER-ONLY ' <<< "$out"; then
  ok "Stage-B --status with exported tables, 3 USB-C ports, and MagSafe passes"
else
  bad "3-port --status: rc=$rc out=$out"
fi

# 3. Aura withheld port-0 tables (no apple,tunable-auspll, unbound PHY) -> exits 1 NOT-PROBED + diagnostic
r=$tmp/withheld
dt=$tmp/dt-bad
mkport "$r" 0 1-0c "USB-C Left-back" 2a2280000.usb 2a3000000.phy 1 1 0
mkdir -p "$dt/soc@200000000/phy@2a3000000"
: > "$dt/soc@200000000/phy@2a3000000/apple,tunable-lane0-rx-top-cio"
: > "$dt/soc@200000000/phy@2a3000000/apple,tunable-lane1-rx-top-cio"
out=$(K114S_SYSFS=$r K114S_DT=$dt bash "$S" --status 2>&1); rc=$?
if [ "$rc" -eq 1 ] \
   && grep -q 'no apple,tunable-auspll (Aura withheld port 0: debug boot or pre-aura#574 Stage 2)' <<< "$out" \
   && grep -q '^port0 NOT-PROBED ' <<< "$out"; then
  ok "Aura withheld port-0 tables reports diagnostic and NOT-PROBED"
else
  bad "withheld tables: rc=$rc out=$out"
fi

# 4. Invalid argument -> exits 2
out=$(K114S_SYSFS=$r K114S_DT=$dt bash "$S" badarg 2>&1); rc=$?
if [ "$rc" -eq 2 ]; then
  ok "bad argument refused with exit 2"
else
  bad "bad argument returned rc=$rc"
fi

[ $fail = 0 ] && echo "test-atc0-plug-test: all passed"
exit $fail
