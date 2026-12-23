#!/bin/bash
# k114s-display-check.sh against a made-up healthy Mac, then with one thing broken at a time.
set -u
check=$(cd "$(dirname "$0")" && pwd)/k114s-display-check.sh
W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT
bad=0 n=0 m=""
secret='rd.luks.key=/k/unlock.file root=UUID=0000'

mac() { # a healthy Mac in $m
  m=$W/$((++n)); mkdir -p "$m/bin" "$m/bl" "$m/dt/chosen" "$m/dt/display-subsystem" "$m/dt/soc/dcp@48ae00000/panel" \
    "$m/dev/dri/by-path" "$m/sys/class/drm/card2-eDP-1" "$m/sys/class/backlight/apple-panel-bl" \
    "$m/sys/bus/platform/drivers/aurora/1.gpu/drm/renderD128"
  local dcp=$m/dt/soc/dcp@48ae00000
  printf 'published\0' >"$m/dt/chosen/aurora,t6050-dcp-handoff"
  printf 'okay\0' | tee "$dcp/status" >"$m/dt/display-subsystem/status"
  printf '3D6C8857-E6F1-3D2E-9DFF-587028AE0C6E\0' >"$dcp/apple,firmware-uuid"
  printf '\0\0\0\033\0\0\0\002\0\0\0\0' >"$dcp/apple,firmware-compat"
  printf '\0\0\0\012' >"$dcp/panel/apple,min-brightness"
  : >"$m/dev/dri/by-path/platform-display-subsystem-card"
  echo 3024x1986 >"$m/sys/class/drm/card2-eDP-1/modes"
  for f in max_brightness:1000 brightness:500 actual_brightness:500; do
    echo "${f#*:}" >"$m/sys/class/backlight/apple-panel-bl/${f%:*}"
  done
  printf '%s\n' "chosen bootargs $secret" 'GPU: T6050 enabled' 'dcpext0 stays with iBoot: no handoff' \
    'internal display handed off: firmware 27.2, bw-scratch' >"$m/loader.log"
  printf '%s\n' "Kernel command line: $secret appledrm" '[drm] Initialized apple 1.0.0 for display-subsystem on minor 2' \
    'brightness requests below 10 nits are raised to 10 nits' >"$m/dmesg"
  # 1043 is the interrupt's own number and must not be counted
  printf '  CPU0 CPU1\n 77: 100 200 AIC 1043 Level 2302600000.mailbox-recv\n' >"$m/irq"
  echo '[{"name":"eDP-1","width":3024,"height":1986,"refreshRate":120.0,"scale":2.0,"vrr":true}]' >"$m/monitors"
  tool systemctl 'echo no'
  tool dmesg "cat '$m/dmesg'"
  tool sleep "sed -i 's/100 200/400 500/' '$m/irq'"
  tool modetest 'printf "\t50 vrr_capable:\n\t\tflags: range\n\t\tvalues: 0 1\n\t\tvalue: 1\n"'
  # like the real one: without the session's variable it needs -i 0 and the caller's runtime folder
  tool hyprctl "[ -n \"\${HYPRLAND_INSTANCE_SIGNATURE:-}\" ] || [ \"\$XDG_RUNTIME_DIR \$1 \$2\" = '/run/user/4242 -i 0' ] ||
    { echo 'HYPRLAND_INSTANCE_SIGNATURE not set!'; exit 1; }; cat '$m/monitors'"
}
tool() { printf '#!/bin/sh\n%s\n' "$2" >"$m/bin/$1"; chmod +x "$m/bin/$1"; }
run() {
  out=$(env -u HYPRLAND_INSTANCE_SIGNATURE SUDO_UID=4242 PATH="$m/bin:$PATH" K114S_DT="$m/dt" K114S_SYS="$m/sys" \
    K114S_DEV="$m/dev" K114S_INTERRUPTS="$m/irq" K114S_BACKLIGHT_STATE="$m/bl" "$@" \
    bash "$check" --loader-log "$m/loader.log" --wait 1 --hypr 2>&1); rc=$?
}
fail() { echo "FAIL $1"; grep -E '^BAD|Error|line [0-9]' <<<"$out" | sed 's/^/       /'; bad=1; }
healthy() { run "${@:2}"; [ "$rc $(grep -c '^BAD' <<<"$out")" = "0 0" ] || fail "$1"; }
broken() { run; [ "$rc $(grep -c '^BAD' <<<"$out")" = "1 1" ] && grep -q "^BAD .*$2" <<<"$out" || fail "$1"; }

mac; healthy "a healthy Mac, run with sudo"
grep -q -e luks -e 'root=' <<<"$out" && fail "it printed the command line"
grep -q 'GPU answers: 300 -> 900 ' <<<"$out" || fail "it counts more than the per-CPU columns"
grep -q '^info  loader log: dcpext0 stays' <<<"$out" || fail "it hides what the loader did with the outside displays"
mac; healthy "a healthy Mac, run in the desktop session" HYPRLAND_INSTANCE_SIGNATURE=x
mac; mv "$m/dt/chosen/aurora,t6050-dcp-handoff" "$m/dt/chosen/asahi,t6050-dcp-handoff"; healthy "a loader that uses the old names"
mac; : >"$m/dmesg"; healthy "no root: the kernel log is empty"
grep -q '^info  cannot read the kernel log' <<<"$out" || fail "it does not say that the kernel log was left out"

mac; printf 'refused\0' >"$m/dt/chosen/aurora,t6050-dcp-handoff"; broken "the loader refused the hand-off" "hand-off .*refused"
mac; echo 'internal display handoff refused' >>"$m/loader.log"; broken "a refusal in the loader log" "loader log: .*refused"
mac; printf '\0\0\0\013' >"$m/dt/soc/dcp@48ae00000/panel/apple,min-brightness"; broken "another brightness floor in the tree" "lowest brightness"
mac; echo 2560x1600 >>"$m/sys/class/drm/card2-eDP-1/modes"; broken "a mode of another panel" "modes"
mac; tool modetest 'printf "50 vrr_capable:\nvalue: 0\n"'; broken "a panel that cannot follow the picture" "vrr_capable"
mac; echo 'exit 1' >>"$m/bin/modetest"; broken "a modetest that fails after a good answer" "vrr_capable.*unreadable"
mac; tool systemctl 'echo yes'; broken "systemd restored an old brightness" "systemd"
mac; echo 'DCP has crashed' >>"$m/dmesg"; echo 'exit 1' >>"$m/bin/dmesg"; broken "a crash in a log that reads only half-way" "DCP has crashed"
mac; sed -i /nits/d "$m/dmesg"; broken "no brightness floor in the kernel log" "raised to 10 nits"
mac; tool sleep :; broken "a GPU that stops answering" "GPU does not answer"
mac; sed -i s/120.0/60.0/ "$m/monitors"; broken "Hyprland at 60 Hz" "Hyprland: eDP-1"
mac; echo '[]' >"$m/monitors"; broken "Hyprland without the panel" "built-in panel"
mac; echo 'no session' >"$m/monitors"; broken "Hyprland not running" "no list of monitors"
bash "$check" --expect published >/dev/null 2>&1; [ $? = 2 ] || { out=""; fail "an unknown option is accepted"; }

[ "$bad" = 0 ] && echo "display-check test: $n made-up Macs passed"
exit "$bad"
