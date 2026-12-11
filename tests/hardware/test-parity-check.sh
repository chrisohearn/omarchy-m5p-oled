#!/bin/bash
# Software test of k114s-parity-check.sh: the exit status follows the BAD lines. Stubs stand in for dmesg and lspci.
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 2
trap 'rm -rf "$t"' EXIT
fail=0
ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; fail=1; }
mkdir "$t/bin"
printf '#!/bin/sh\necho "apple-pcie: port 1 link timeout"\n' >"$t/bin/dmesg"
printf '#!/bin/sh\necho "00:00.0 SD Host controller: Genesys Logic GL9755"\n' >"$t/bin/lspci"
chmod +x "$t/bin/dmesg" "$t/bin/lspci"
mkdir -p "$t/sys/class/mmc_host/mmc0"
run() { out=$(PATH=$t/bin:$PATH K114S_SYS=$t/sys "$here/k114s-parity-check.sh" "${1:-sd}" 2>&1); rc=$?; }
run sd
[[ $rc -eq 1 && $out == *"BAD   dmesg: apple-pcie: port 1 link timeout"* ]] && ok "a BAD dmesg line gives exit 1" || { bad "dmesg BAD (rc=$rc)"; echo "$out"; }
printf '#!/bin/sh\necho "apple-pcie: port 1 link up"\n' >"$t/bin/dmesg"
run sd
[[ $rc -eq 0 && $out != *BAD* ]] && ok "no BAD line gives exit 0" || { bad "clean run (rc=$rc)"; echo "$out"; }

# sensors: missing AOP/IIO devices fail
run sensors
[[ $rc -eq 1 && $out == *"BAD   no aop device"* && $out == *"BAD   no iio device"* ]] && ok "missing AOP and IIO devices give exit 1" || { bad "missing sensors (rc=$rc)"; echo "$out"; }

# sensors: benign crashlog endpoint line does not fail when AOP + ALS exist
mkdir -p "$t/sys/bus/platform/devices/290c00000.aop" "$t/sys/bus/platform/drivers/apple_aop" "$t/sys/bus/iio/devices/iio:device0"
ln -s "$t/sys/bus/platform/drivers/apple_aop" "$t/sys/bus/platform/devices/290c00000.aop/driver"
printf 'aop-sensors-als\n' >"$t/sys/bus/iio/devices/iio:device0/name"
printf '0.085321\n' >"$t/sys/bus/iio/devices/iio:device0/in_illuminance_input"
printf '#!/bin/sh\necho "apple-aop 290c00000.aop: RTKit: crashlog endpoint not in the endpoint map"\n' >"$t/bin/dmesg"
run sensors
[[ $rc -eq 0 && $out != *BAD* && $out == *"driver: apple_aop"* && $out == *"als illuminance: 0.085321"* ]] && ok "benign AOP crashlog endpoint line does not fail sensors check" || { bad "benign aop dmesg (rc=$rc)"; echo "$out"; }

# sensors: real AOP crash line fails
printf '#!/bin/sh\necho "apple-aop 290c00000.aop: RTKit: co-processor has crashed"\n' >"$t/bin/dmesg"
run sensors
[[ $rc -eq 1 && $out == *"BAD   dmesg: apple-aop 290c00000.aop: RTKit: co-processor has crashed"* ]] && ok "real AOP crash line gives exit 1" || { bad "aop crash dmesg (rc=$rc)"; echo "$out"; }
exit $fail
