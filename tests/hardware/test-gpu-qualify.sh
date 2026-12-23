#!/bin/bash
# k114s-gpu-qualify.sh against a fake /sys, /proc and kernel log. Nothing here waits: a stand-in sleep runs
# whatever the case wants to happen between two samples.
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
fail=0
mkdir -p "$t/bin" "$t/sys/class/drm/card0" "$t/sys/class/drm/card2/device/power" "$t/sys/class/hwmon/hwmon0" "$t/proc"
d=$t/sys/class/drm/card2/device   # card0 is the display card: the GPU has to be found by its agx_stats file
printf 'util_device_percent 7\nutil_renderer_percent 5\npstate unsupported\npower_mw unsupported\nbusy_ns 1000000\n' >"$d/agx_stats"
echo unsupported >"$d/power/runtime_status"; echo 2 >"$d/idle_off_delay_ms"
echo macsmc_hwmon >"$t/sys/class/hwmon/hwmon0/name"; echo 61000 >"$t/sys/class/hwmon/hwmon0/temp1_input"
printf '#!/bin/bash\n. "%s/between"\n' "$t" >"$t/bin/sleep"; chmod +x "$t/bin/sleep"
irq() { echo " 67: $1 200 AIC2 1 Level 2302600000.mailbox-recv"; }
moves=$(printf 'n=$(($(cat "%s/n") + 500)); echo $n >"%s/n"; echo " 67: $n 200 AIC2 1 Level 2302600000.mailbox-recv" >"%s/proc/interrupts"' "$t" "$t" "$t")

check() { # NAME WANT_STATUS WANT_TEXT BETWEEN_SAMPLES [ENV=VALUE...]
  local name=$1 want=$2 text=$3 out rc; echo "$4" >"$t/between"; shift 4
  echo 100 >"$t/n"; irq 100 >"$t/proc/interrupts"; echo "boot ok" >"$t/klog"
  out=$(env PATH="$t/bin:$PATH" K114S_KLOG="$t/klog" K114S_SYSFS="$t/sys" K114S_PROC="$t/proc" "$@" \
    bash "$here/k114s-gpu-qualify.sh" 1 2 2>&1); rc=$?
  [[ $rc = "$want" && $out == *"$text"* && $out != *"No such file"* ]] ||
    { echo "FAIL $name: exit $rc, want $want and '$text'"; echo "$out"; fail=1; }
}
check "healthy run" 0 "RESULT: PASS" "$moves"
check "telemetry the driver lacks is listed, not failed" 0 "unsupported GPU telemetry: pstate power_mw" "$moves"
check "no interrupt arrives" 1 "mailbox interrupt moved 0" ":"
check "no GPU" 2 "no readable" "$moves" K114S_SYSFS="$t/none"
check "a fault line appears" 1 "RESULT: FAIL (fault lines 1" "$moves; grep -q fault '$t/klog' || echo 'aurora: GPU fault' >>'$t/klog'"
check "no kernel log" 1 "kernel log unreadable before sampling" "$moves" K114S_KLOG="$t/none"
check "the kernel log goes away" 1 "kernel log unreadable during sampling" "$moves; rm -f '$t/klog'"
printf '#!/bin/sh\necho "-- No entries --"\n' >"$t/bin/journalctl"
printf '#!/bin/sh\ncat "$FAKE_DMESG"\n' >"$t/bin/dmesg"; chmod +x "$t/bin/journalctl" "$t/bin/dmesg"
check "an empty journal and no dmesg" 1 "kernel log unreadable before sampling" "$moves" K114S_KLOG= FAKE_DMESG="$t/none"
check "an empty journal, dmesg readable" 0 "RESULT: PASS" "$moves" K114S_KLOG= FAKE_DMESG="$t/klog"
[ "$fail" = 0 ] && echo "gpu-qualify test: 9 cases passed"
exit $fail
