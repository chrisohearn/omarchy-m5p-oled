#!/bin/bash
# k114s-hdmi-check.sh against a fake /sys and kernel log: a BAD line must also be a failing exit status.
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
fail=0
check() { # NAME WANT_STATUS WANT_TEXT
  local out rc
  out=$(PATH="$t/bin:$PATH" K114S_SYS=$t/sys bash "$here/k114s-hdmi-check.sh" 2>&1); rc=$?
  [[ $rc = "$2" && $out == *"$3"* ]] || { echo "FAIL $1: exit $rc, want $2 and '$3'"; echo "$out"; fail=1; }
}
mkdir -p "$t/bin" "$t/sys/class/drm"
printf '#!/bin/sh\ncat "%s"\n' "$t/log" >"$t/bin/dmesg"; chmod +x "$t/bin/dmesg"
echo '[ 1.0] apple-drm: dcpext0 HDMI bridge attached' >"$t/log"
check "no HDMI connector" 1 "BAD   no HDMI connector"
c=$t/sys/class/drm/card2-HDMI-A-1; mkdir "$c"
echo disconnected >"$c/status"; echo disabled >"$c/enabled"
check "nothing plugged in" 0 "no monitor seen"
echo connected >"$c/status"; echo enabled >"$c/enabled"; echo 3840x2160 >"$c/modes"
check "monitor plugged in" 0 "modes: 3840x2160"
echo '[ 9.0] apple-drm: dcpext0 HDMI link training failed' >>"$t/log"
check "link failure in the kernel log" 1 "BAD   dmesg: [ 9.0] apple-drm: dcpext0 HDMI link training failed"
[ "$fail" = 0 ] && echo "hdmi-check test: 4 cases passed"
exit $fail
