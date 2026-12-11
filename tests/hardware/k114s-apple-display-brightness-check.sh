#!/bin/bash
# Read-only prerequisite and live-probe check for external Apple display brightness (#74).
# See docs/r3-external-apple-display-brightness.md. Writes nothing, never touches apple-panel-bl,
# never runs ddcutil, and never prints monitor or USB serial numbers.
#
#   tests/hardware/k114s-apple-display-brightness-check.sh [-h|--help]
#
# Test hooks (tests/hardware/test-apple-display-brightness-check.sh only):
#   K114S_ROOT     prefix for /usr/share/omarchy-platform/displays.conf (default "")
#   K114S_SYSFS    sysfs root for /class/drm/... (default /sys)
#   K114S_DEV      dev root for /usb/hiddev* and /hiddev* (default /dev)
#   K114S_CONFIG   path to plain or .gz kernel config (default /proc/config.gz)
#
# Exit 0: no FAIL. Exit 1: at least one FAIL. Exit 2: bad CLI arguments.
set -u

if [ "$#" -gt 0 ]; then
  case "$1" in
    -h|--help)
      if [ "$#" -eq 1 ]; then
        sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
      fi
      ;;
  esac
  echo "usage: $0 [-h|--help]" >&2
  exit 2
fi

root=${K114S_ROOT:-}
sys=${K114S_SYSFS:-/sys}
dev=${K114S_DEV:-/dev}
cfg=${K114S_CONFIG:-}

fail=0
pass() { echo "PASS $1"; }
bad() { echo "FAIL $1"; fail=1; }
info() { echo "INFO $1"; }
skip() { echo "SKIP $1"; }
have() { command -v "$1" >/dev/null 2>&1; }

echo "== kernel HIDDEV config"
cfg_text=""
if [ -n "$cfg" ]; then
  if [ -r "$cfg" ]; then
    case "$cfg" in
      *.gz) cfg_text=$(gzip -dc "$cfg" 2>/dev/null || true) ;;
      *) cfg_text=$(cat "$cfg" 2>/dev/null || true) ;;
    esac
  fi
elif [ -r /proc/config.gz ]; then
  cfg_text=$(gzip -dc /proc/config.gz 2>/dev/null || true)
fi

if [ -z "$cfg_text" ]; then
  skip "kernel config not readable (missing /proc/config.gz or K114S_CONFIG)"
else
  line=$(grep -E '^CONFIG_USB_HIDDEV=[ym]$' <<<"$cfg_text" | head -1)
  if [ -n "$line" ]; then
    pass "$line"
  else
    bad "CONFIG_USB_HIDDEV is missing or not y/m (required for /dev/usb/hiddev*)"
  fi
  line=$(grep -E '^CONFIG_USB_HID=[ym]$' <<<"$cfg_text" | head -1)
  if [ -n "$line" ]; then
    pass "$line"
  else
    bad "CONFIG_USB_HID is missing or not y/m"
  fi
  while IFS= read -r line; do
    [ -n "$line" ] && info "$line"
  done < <(grep -E '^CONFIG_(DRM_APPLE|TYPEC_DP_ALTMODE)=[ym]$' <<<"$cfg_text" | sort)
fi

echo "== platform displays.conf"
displays_conf="$root/usr/share/omarchy-platform/displays.conf"
if [ ! -r "$displays_conf" ]; then
  bad "missing or unreadable $displays_conf"
else
  has_ddc_req=0
  has_prefer_apple=0
  while IFS=$' \t\r' read -r directive argument extra || [ -n "${directive:-}" ]; do
    case "$directive" in
      ""|\#*) continue ;;
    esac
    if [ "$directive" = "ddc-require-connector-ddc" ] && [ -z "${argument:-}" ]; then
      has_ddc_req=1
    elif [ "$directive" = "backlight-prefer" ] && [ "${argument:-}" = "apple-panel-bl" ] && [ -z "${extra:-}" ]; then
      has_prefer_apple=1
    fi
  done <"$displays_conf"
  if [ "$has_ddc_req" -eq 1 ]; then
    pass "$displays_conf sets ddc-require-connector-ddc"
  else
    bad "$displays_conf lacks ddc-require-connector-ddc"
  fi
  if [ "$has_prefer_apple" -eq 1 ]; then
    pass "$displays_conf prefers apple-panel-bl"
  else
    info "$displays_conf does not list backlight-prefer apple-panel-bl"
  fi
fi

echo "== asdcontrol and Omarchy helpers"
asd_bin=""
for cmd in asdcontrol omarchy-brightness-display omarchy-brightness-display-apple omarchy-hyprland-monitor-focused-apple; do
  if p=$(command -v "$cmd" 2>/dev/null); then
    pass "found $cmd ($p)"
    [ "$cmd" = "asdcontrol" ] && asd_bin=$p
  else
    bad "missing helper $cmd in PATH"
  fi
done

if [ -n "$asd_bin" ]; then
  list_out=$(timeout -k 5 10 "$asd_bin" --list-all 2>/dev/null || true)
  cnt=$(grep -Eic '0x0*5ac' <<<"$list_out" || true)
  if [ "${cnt:-0}" -ge 1 ]; then
    pass "asdcontrol --list-all lists $cnt supported Apple display(s)"
  else
    bad "asdcontrol --list-all listed no 0x5ac Apple displays"
  fi
fi

echo "== sudoers policy for asdcontrol (read-only)"
if ! have sudo; then
  bad "missing sudo in PATH"
elif [ -z "$asd_bin" ]; then
  skip "sudoers policy check (asdcontrol missing)"
else
  sudo_ok=1
  check_sudo_form() {
    local label=$1
    shift
    if ! sudo -n -l "$asd_bin" "$@" >/dev/null 2>&1; then
      bad "sudo -n -l refused: $asd_bin $label (check /etc/sudoers.d/50-asdcontrol and wheel group)"
      sudo_ok=0
    fi
  }
  check_sudo_form "--detect /dev/usb/hiddev0" --detect /dev/usb/hiddev0
  check_sudo_form "/dev/usb/hiddev0" /dev/usb/hiddev0
  check_sudo_form "/dev/usb/hiddev0 -- +5%" /dev/usb/hiddev0 -- +5%
  check_sudo_form "/dev/usb/hiddev0 -- -5%" /dev/usb/hiddev0 -- -5%
  if [ "$sudo_ok" -eq 1 ]; then
    pass "sudo -n -l permits all asdcontrol forms used by omarchy-brightness-display-apple"
  fi
fi

echo "== DRM connectors and DDC nodes"
int_total=0 ext_total=0 ext_conn=0 ext_ddc=0
shopt -s nullglob
for p in "$sys"/class/drm/card*-*; do
  [ -r "$p/status" ] || continue
  cname=${p##*/}
  conn=${cname#card*-}
  st=$(cat "$p/status" 2>/dev/null || echo unknown)
  ddc_state="no"
  [ -e "$p/ddc" ] && ddc_state="yes"
  case "$conn" in
    eDP-*|LVDS-*|DSI-*)
      int_total=$((int_total + 1))
      info "internal connector $cname status=$st ddc=$ddc_state"
      ;;
    *)
      ext_total=$((ext_total + 1))
      [ "$st" = "connected" ] && ext_conn=$((ext_conn + 1))
      [ "$ddc_state" = "yes" ] && ext_ddc=$((ext_ddc + 1))
      if [ "$st" = "connected" ]; then
        info "external connector $cname status=$st ddc=$ddc_state"
      fi
      ;;
  esac
done
shopt -u nullglob
info "DRM summary: $int_total internal, $ext_total external ($ext_conn connected, $ext_ddc with ddc symlink)"

echo "== USB hiddev and live Apple display probe (read-only)"
hiddevs=()
shopt -s nullglob
for p in "$dev"/usb/hiddev* "$dev"/hiddev*; do
  if [ -n "${K114S_DEV:-}" ]; then
    [ -e "$p" ] && hiddevs+=("$p")
  else
    [ -c "$p" ] && hiddevs+=("$p")
  fi
done
shopt -u nullglob

apple_dev=""
if [ "${#hiddevs[@]}" -eq 0 ]; then
  info "no $dev/usb/hiddev* or $dev/hiddev* present (no Apple USB HID display attached)"
elif [ -z "$asd_bin" ] || ! have sudo; then
  skip "hiddev node(s) present (${#hiddevs[@]}) but asdcontrol or sudo is missing"
else
  info "found ${#hiddevs[@]} hiddev node(s)"
  detect_out=$(timeout -k 5 10 sudo -n "$asd_bin" --detect "${hiddevs[@]}" 2>/dev/null || true)
  apple_dev=$(awk -F: -v dev="$dev" '
    (index($1, dev "/usb/hiddev") == 1 || index($1, dev "/hiddev") == 1 || $1 ~ /^\/dev\/(usb\/)?hiddev[0-9]+$/) &&
    $2 ~ /SUPPORTED/ && $2 !~ /UNSUPPORTED/ {
      print $1; exit
    }
  ' <<<"$detect_out")
  if [ -n "$apple_dev" ]; then
    pass "asdcontrol --detect matched Apple display at $apple_dev"
    read_out=$(timeout -k 5 10 sudo -n "$asd_bin" "$apple_dev" 2>/dev/null || true)
    pct=$(awk -F= '/BRIGHTNESS=/{ if ($2 ~ /^[0-9]+$/) { print int($2 * 100 / 60000); found=1; exit } } END { exit !found }' <<<"$read_out" || true)
    if [ -n "$pct" ]; then
      pass "asdcontrol read brightness on $apple_dev: ${pct}%"
    else
      bad "asdcontrol failed to read BRIGHTNESS from $apple_dev"
    fi
  else
    info "hiddev node(s) present, none matched a supported Apple display"
  fi
fi

echo "== Hyprland monitor match (read-only)"
apple_mon_name=""
if ! have hyprctl || ! have jq; then
  skip "Hyprland monitor check (hyprctl or jq not available)"
else
  mon_json=$(timeout -k 5 5 hyprctl monitors -j 2>/dev/null || true)
  if [ -z "$mon_json" ] || ! jq -e 'type == "array"' >/dev/null 2>&1 <<<"$mon_json"; then
    skip "Hyprland monitor check (hyprctl monitors -j unavailable outside active session)"
  else
    ext_apple_seen=0
    while IFS=$'\x1f' read -r mname mmake mmodel mfocused mdisabled; do
      [ -n "$mname" ] || continue
      info "monitor $mname make=${mmake:-none} model=${mmodel:-none} focused=$mfocused disabled=$mdisabled"
      case "$mname" in
        eDP-*|LVDS-*|DSI-*) continue ;;
      esac
      [ "$mdisabled" = "true" ] && continue
      if have omarchy-hyprland-monitor-focused-apple && timeout -k 5 5 omarchy-hyprland-monitor-focused-apple "$mname" >/dev/null 2>&1; then
        pass "omarchy-hyprland-monitor-focused-apple matched $mname (model=$mmodel)"
        apple_mon_name=$mname
        ext_apple_seen=1
      elif grep -qi 'apple' <<<"$mmake"; then
        bad "external Apple monitor $mname (model=$mmodel) did NOT match omarchy-hyprland-monitor-focused-apple"
        ext_apple_seen=1
      else
        if compgen -G "$sys/class/drm/card*-$mname/ddc" >/dev/null 2>&1; then
          info "external monitor $mname is non-Apple with a ddc symlink (routes via DDC when enabled)"
        else
          info "external monitor $mname is non-Apple without a ddc symlink (skipped by displays.conf)"
        fi
      fi
    done < <(jq -r '.[] | [.name // "", .make // "", .model // "", ((.focused // false) | tostring), ((.disabled // false) | tostring)] | join("\u001f")' <<<"$mon_json")

    if [ "$ext_apple_seen" -eq 0 ]; then
      info "no external Apple monitor currently active in Hyprland"
    fi
    if [ -n "$apple_mon_name" ] && [ -z "$apple_dev" ]; then
      bad "Hyprland sees Apple external display $apple_mon_name but asdcontrol found no Apple hiddev device"
    fi
  fi
fi

echo "== done: $([ "$fail" -eq 0 ] && echo "no FAIL" || echo "at least one FAIL")"
exit "$fail"
