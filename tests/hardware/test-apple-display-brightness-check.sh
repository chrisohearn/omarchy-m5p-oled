#!/bin/bash
# Hardware-free replica test for tests/hardware/k114s-apple-display-brightness-check.sh (#74).
# Exercises fake sysfs, dev, root, kernel config, sudoers, asdcontrol, and Hyprland stubs.
set -u
here=$(cd "$(dirname "$0")" && pwd)
S="$here/k114s-apple-display-brightness-check.sh"

t=$(mktemp -d) || exit 2
trap 'rm -rf -- "$t"' EXIT

fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

setup_env() {
  local d=$1
  rm -rf -- "$d"
  mkdir -p "$d/bin" "$d/root/usr/share/omarchy-platform" "$d/sys/class/drm" "$d/dev/usb"

  for c in bash sh awk grep sed gzip timeout cat head sort; do
    ln -sf "$(command -v "$c")" "$d/bin/$c"
  done
  if command -v jq >/dev/null 2>&1; then
    ln -sf "$(command -v jq)" "$d/bin/jq"
  fi

  cat >"$d/config" <<'CFG'
CONFIG_USB_HIDDEV=y
CONFIG_USB_HID=y
CONFIG_DRM_APPLE=m
CONFIG_TYPEC_DP_ALTMODE=m
CFG

  cat >"$d/root/usr/share/omarchy-platform/displays.conf" <<'CONF'
backlight-skip display-pipe
backlight-skip 228600000.dsi.0
backlight-prefer apple-panel-bl
ddc-require-connector-ddc
CONF

  # DRM connectors matching Stage B r3m.spk-1 (eDP-1 without ddc; DP-1 and HDMI-A-1 disconnected with ddc)
  mkdir -p "$d/sys/class/drm/card2-eDP-1" "$d/sys/class/drm/card2-DP-1/ddc" "$d/sys/class/drm/card2-HDMI-A-1/ddc"
  printf 'connected\n' >"$d/sys/class/drm/card2-eDP-1/status"
  printf 'disconnected\n' >"$d/sys/class/drm/card2-DP-1/status"
  printf 'disconnected\n' >"$d/sys/class/drm/card2-HDMI-A-1/status"

  # Helpers
  for h in omarchy-brightness-display omarchy-brightness-display-apple; do
    printf '#!/bin/sh\nexit 0\n' >"$d/bin/$h"
    chmod +x "$d/bin/$h"
  done

  cat >"$d/bin/omarchy-hyprland-monitor-focused-apple" <<'APPLEMON'
#!/bin/bash
monitor="${1:-}"
hyprctl monitors -j | jq -e --arg monitor "$monitor" '
  .[]
  | select(if $monitor == "" then .focused == true else .name == $monitor end)
  | select(.make == "Apple Computer Inc" and (.model | test("StudioDisplay|ProDisplayXDR|Studio XDR")))
' >/dev/null
APPLEMON
  chmod +x "$d/bin/omarchy-hyprland-monitor-focused-apple"

  cat >"$d/bin/asdcontrol" <<'ASD'
#!/bin/sh
if [ "${1:-}" = "--list-all" ]; then
  echo 'Vendor= 0x5ac (Apple), Product=0x1114 [Apple Studio Display (2022, 27")]'
  echo 'Vendor= 0x5ac (Apple), Product=0x9243 [Apple Pro XDR Display (2019, 32")]'
  exit 0
fi
exit 0
ASD
  chmod +x "$d/bin/asdcontrol"

  cat >"$d/bin/sudo" <<'SUDO'
#!/bin/sh
if [ "${1:-}" = "-n" ] && [ "${2:-}" = "-l" ]; then
  shift 2
  cmd=$1; shift
  [ -n "$cmd" ] || exit 1
  case "$*" in
    "--detect /dev/usb/hiddev0"|"/dev/usb/hiddev0"|"/dev/usb/hiddev0 -- +5%"|"/dev/usb/hiddev0 -- -5%")
      [ "${DENY_MINUS:-0}" = 1 ] && [ "$*" = "/dev/usb/hiddev0 -- -5%" ] && exit 1
      exit 0
      ;;
  esac
  exit 1
fi
if [ "${1:-}" = "-n" ]; then
  shift
  exec "$@"
fi
exit 1
SUDO
  chmod +x "$d/bin/sudo"

  cat >"$d/bin/hyprctl" <<'HYPR'
#!/bin/sh
cat <<'JSON'
[
  {
    "name": "eDP-1",
    "make": "Apple Computer Inc",
    "model": "Apple Panel",
    "serial": "SECRET-INTERNAL-SERIAL",
    "focused": true,
    "disabled": false
  }
]
JSON
HYPR
  chmod +x "$d/bin/hyprctl"
}

run_check() {
  local d=$1
  shift
  out=$(PATH="$d/bin" \
    K114S_ROOT="$d/root" \
    K114S_SYSFS="$d/sys" \
    K114S_DEV="$d/dev" \
    K114S_CONFIG="$d/config" \
    bash "$S" "$@" 2>&1)
  rc=$?
}

# 1. Baseline Stage-B state (no external display)
setup_env "$t/c1"
run_check "$t/c1"
if [ "$rc" -eq 0 ] \
   && grep -q 'PASS CONFIG_USB_HIDDEV=y' <<<"$out" \
   && grep -q 'PASS .*displays.conf sets ddc-require-connector-ddc' <<<"$out" \
   && grep -q 'PASS asdcontrol --list-all lists 2 supported Apple display(s)' <<<"$out" \
   && grep -q 'PASS sudo -n -l permits all asdcontrol forms' <<<"$out" \
   && grep -q 'INFO no .*/usb/hiddev\* or .*/hiddev\* present' <<<"$out" \
   && grep -q '== done: no FAIL' <<<"$out" \
   && ! grep -q 'SECRET-INTERNAL-SERIAL' <<<"$out"; then
  ok "baseline Stage-B state passes without external display or leaking serials"
else
  bad "baseline rc=$rc out=$out"
fi

# 2. Missing CONFIG_USB_HIDDEV
setup_env "$t/c2"
sed -i 's/^CONFIG_USB_HIDDEV=y$/# CONFIG_USB_HIDDEV is not set/' "$t/c2/config"
run_check "$t/c2"
if [ "$rc" -eq 1 ] && grep -q 'FAIL CONFIG_USB_HIDDEV is missing' <<<"$out"; then
  ok "missing CONFIG_USB_HIDDEV fails"
else
  bad "missing CONFIG_USB_HIDDEV rc=$rc out=$out"
fi

# 3. Missing displays.conf
setup_env "$t/c3"
rm -f "$t/c3/root/usr/share/omarchy-platform/displays.conf"
run_check "$t/c3"
if [ "$rc" -eq 1 ] && grep -q 'FAIL missing or unreadable .*displays.conf' <<<"$out"; then
  ok "missing displays.conf fails"
else
  bad "missing displays.conf rc=$rc out=$out"
fi

# 4. displays.conf missing ddc-require-connector-ddc
setup_env "$t/c4"
printf 'backlight-prefer apple-panel-bl\n' >"$t/c4/root/usr/share/omarchy-platform/displays.conf"
run_check "$t/c4"
if [ "$rc" -eq 1 ] && grep -q 'FAIL .*displays.conf lacks ddc-require-connector-ddc' <<<"$out"; then
  ok "displays.conf missing ddc-require-connector-ddc fails"
else
  bad "displays.conf missing ddc-require rc=$rc out=$out"
fi

# 5. Missing omarchy-brightness-display-apple helper
setup_env "$t/c5"
rm -f "$t/c5/bin/omarchy-brightness-display-apple"
run_check "$t/c5"
if [ "$rc" -eq 1 ] && grep -q 'FAIL missing helper omarchy-brightness-display-apple' <<<"$out"; then
  ok "missing omarchy-brightness-display-apple helper fails"
else
  bad "missing helper rc=$rc out=$out"
fi

# 6. sudo -n -l denies -- -5%
setup_env "$t/c6"
out=$(PATH="$t/c6/bin" DENY_MINUS=1 K114S_ROOT="$t/c6/root" K114S_SYSFS="$t/c6/sys" K114S_DEV="$t/c6/dev" K114S_CONFIG="$t/c6/config" bash "$S" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && grep -q 'FAIL sudo -n -l refused: .* -- -5%' <<<"$out"; then
  ok "sudoers denial on -- -5% fails"
else
  bad "sudoers deny rc=$rc out=$out"
fi

# 7. Attached Apple Studio Display (hiddev0 + 50% + Hyprland DP-1 match + no serial leak)
setup_env "$t/c7"
: >"$t/c7/dev/usb/hiddev0"
printf 'connected\n' >"$t/c7/sys/class/drm/card2-DP-1/status"
cat >"$t/c7/bin/asdcontrol" <<'ASD'
#!/bin/sh
case "$1" in
  --list-all)
    echo 'Vendor= 0x5ac (Apple), Product=0x1114 [Apple Studio Display (2022, 27")]'
    ;;
  --detect)
    shift
    echo "${1}: USB Monitor - SUPPORTED.	Vendor= 0x5ac (Apple), Product=0x1114 [Apple Studio Display (2022, 27\")]"
    ;;
  *)
    echo "${1}: BRIGHTNESS=30000"
    ;;
esac
ASD
chmod +x "$t/c7/bin/asdcontrol"
cat >"$t/c7/bin/hyprctl" <<'HYPR'
#!/bin/sh
cat <<'JSON'
[
  {
    "name": "eDP-1",
    "make": "Apple Computer Inc",
    "model": "Apple Panel",
    "serial": "SECRET-INTERNAL-SERIAL",
    "focused": false,
    "disabled": false
  },
  {
    "name": "DP-1",
    "make": "Apple Computer Inc",
    "model": "StudioDisplay",
    "serial": "SECRET-STUDIO-SERIAL-999",
    "focused": true,
    "disabled": false
  }
]
JSON
HYPR
chmod +x "$t/c7/bin/hyprctl"
run_check "$t/c7"
if [ "$rc" -eq 0 ] \
   && grep -q 'PASS asdcontrol --detect matched Apple display at .*/usb/hiddev0' <<<"$out" \
   && grep -q 'PASS asdcontrol read brightness on .*/usb/hiddev0: 50%' <<<"$out" \
   && grep -q 'PASS omarchy-hyprland-monitor-focused-apple matched DP-1 (model=StudioDisplay)' <<<"$out" \
   && ! grep -q 'SECRET-STUDIO-SERIAL-999' <<<"$out" \
   && ! grep -q 'SECRET-INTERNAL-SERIAL' <<<"$out"; then
  ok "attached Studio Display passes hiddev detect, 50% readback, and Hyprland match without serial leaks"
else
  bad "attached Studio Display rc=$rc out=$out"
fi

# 8. Attached Apple monitor with unrecognized EDID model (FutureDisplay)
setup_env "$t/c8"
: >"$t/c8/dev/usb/hiddev0"
cat >"$t/c8/bin/asdcontrol" <<'ASD'
#!/bin/sh
case "$1" in
  --list-all) echo 'Vendor= 0x5ac (Apple), Product=0x1114 [Apple Studio Display (2022, 27")]' ;;
  --detect) shift; echo "${1}: USB Monitor - SUPPORTED.	Vendor= 0x5ac (Apple), Product=0x1114" ;;
  *) echo "${1}: BRIGHTNESS=30000" ;;
esac
ASD
chmod +x "$t/c8/bin/asdcontrol"
cat >"$t/c8/bin/hyprctl" <<'HYPR'
#!/bin/sh
cat <<'JSON'
[
  { "name": "eDP-1", "make": "Apple Computer Inc", "model": "Apple Panel", "serial": "S1", "focused": false, "disabled": false },
  { "name": "DP-1", "make": "Apple Computer Inc", "model": "FutureDisplay", "serial": "S2", "focused": true, "disabled": false }
]
JSON
HYPR
chmod +x "$t/c8/bin/hyprctl"
run_check "$t/c8"
if [ "$rc" -eq 1 ] && grep -q 'FAIL external Apple monitor DP-1 (model=FutureDisplay) did NOT match omarchy-hyprland-monitor-focused-apple' <<<"$out"; then
  ok "unrecognized Apple EDID model fails"
else
  bad "unrecognized Apple model rc=$rc out=$out"
fi

# 9. Attached StudioDisplay in Hyprland with NO Apple hiddev device
setup_env "$t/c9"
cat >"$t/c9/bin/hyprctl" <<'HYPR'
#!/bin/sh
cat <<'JSON'
[
  { "name": "eDP-1", "make": "Apple Computer Inc", "model": "Apple Panel", "serial": "S1", "focused": false, "disabled": false },
  { "name": "DP-1", "make": "Apple Computer Inc", "model": "StudioDisplay", "serial": "S2", "focused": true, "disabled": false }
]
JSON
HYPR
chmod +x "$t/c9/bin/hyprctl"
run_check "$t/c9"
if [ "$rc" -eq 1 ] && grep -q 'FAIL Hyprland sees Apple external display DP-1 but asdcontrol found no Apple hiddev device' <<<"$out"; then
  ok "StudioDisplay without hiddev device fails"
else
  bad "StudioDisplay without hiddev rc=$rc out=$out"
fi

# 10. Non-Apple hiddev (UNSUPPORTED USB monitor / UPS) + non-Apple external monitor
setup_env "$t/c10"
: >"$t/c10/dev/usb/hiddev0"
printf 'connected\n' >"$t/c10/sys/class/drm/card2-DP-1/status"
cat >"$t/c10/bin/asdcontrol" <<'ASD'
#!/bin/sh
case "$1" in
  --list-all) echo 'Vendor= 0x5ac (Apple), Product=0x1114 [Apple Studio Display (2022, 27")]' ;;
  --detect) shift; echo "${1}: USB Monitor - UNSUPPORTED.	Vendor= 0x046d, Product=0x1234" ;;
esac
ASD
chmod +x "$t/c10/bin/asdcontrol"
cat >"$t/c10/bin/hyprctl" <<'HYPR'
#!/bin/sh
cat <<'JSON'
[
  { "name": "eDP-1", "make": "Apple Computer Inc", "model": "Apple Panel", "serial": "S1", "focused": false, "disabled": false },
  { "name": "DP-1", "make": "Dell Inc.", "model": "DELL U2723QE", "serial": "S3", "focused": true, "disabled": false }
]
JSON
HYPR
chmod +x "$t/c10/bin/hyprctl"
run_check "$t/c10"
if [ "$rc" -eq 0 ] \
   && grep -q 'INFO hiddev node(s) present, none matched a supported Apple display' <<<"$out" \
   && grep -q 'INFO external monitor DP-1 is non-Apple with a ddc symlink' <<<"$out" \
   && ! grep -q 'PASS asdcontrol --detect matched' <<<"$out"; then
  ok "non-Apple hiddev and non-Apple monitor produce INFO only, exit 0"
else
  bad "non-Apple case rc=$rc out=$out"
fi

# 11. CLI --bogus -> 2, --help -> 0
run_check "$t/c1" --bogus
if [ "$rc" -eq 2 ]; then
  ok "bogus argument exits 2"
else
  bad "bogus argument rc=$rc"
fi
run_check "$t/c1" --help
if [ "$rc" -eq 0 ] && grep -q 'Read-only prerequisite' <<<"$out"; then
  ok "--help exits 0"
else
  bad "--help rc=$rc out=$out"
fi

[ "$fail" -eq 0 ] && echo "test-apple-display-brightness-check: all passed"
exit "$fail"
