#!/bin/bash
# What only the owner can check on the K114s, one step at a time. Run it at the Mac, inside the desktop session.
#
#   bash tests/hardware/k114s-owner-session.sh [--section look|plug|restart] [--dry-run]
#
#   look      watch the screen, touch it, try an app
#   plug      needs a USB device, a monitor, a headset or an access point
#   restart   needs a restart or a night: only listed here, do them yourself
#   --dry-run   print every step and command; run nothing, ask nothing, write nothing
#   --self-test the same as tests/hardware/test-owner-session.sh
#
# Every step is something nobody has seen work on this Mac yet. Delete a step once it has an answer, and write the
# answer on the page the step names. Enter does a step, s skips it, q quits. Then say how it went: p pass, f fail,
# o observed (neither; use the note), s skip. The summary is saved after every step, so quitting loses nothing.
#
# The script never sleeps or restarts the Mac, plays sound, pairs a device, or touches NVRAM or macOS.
# Its folder, ~/.local/state/k114s-owner-session, is private. Addresses, serial numbers, network names, UUIDs, hashes,
# home folders, and the host and user names are taken out of what it saves. Read the summary once before you post it.
set -u
cd "$(dirname "$0")/../.." || exit 2
umask 077

dry=0 only=""
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry=1 ;;
    --self-test) exec bash tests/hardware/test-owner-session.sh ;;
    --section) shift; only=${1:-}
      case $only in look|plug|restart) ;; *) echo "--section needs look, plug or restart" >&2; exit 2 ;; esac ;;
    -h|--help) sed -n '2,/^set -u/{/^#/s/^# \{0,1\}//p}' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

redact() {
  local h u v; h=$(hostname 2>/dev/null); u=$(id -un 2>/dev/null)
  local -a lit=()
  # Host and user names match only as whole words outside paths, so /usr/lib/omarchy-mac/ survives. The rule runs
  # twice so that two names in a row (the owner and group columns of ls -l) both match.
  for v in "$h" "$u"; do [ "${#v}" -ge 3 ] && { v=$(printf %s "$v" | sed 's/[][\.*^$/|]/\\&/g')
    lit+=(-e "s/(^|[^[:alnum:]_.\/-])$v([^[:alnum:]_\/-]|$)/\1REDACTED\2/gI" -e "s/(^|[^[:alnum:]_.\/-])$v([^[:alnum:]_\/-]|$)/\1REDACTED\2/gI"
      -e "s#(/var/(lib|spool|mail|cache)|/srv)/$v([^[:alnum:]_.-]|$)#\1/USER\3#gI"); }; done
  sed -E \
    -e 's/([0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}/XX:XX:XX:XX:XX:XX/g' \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/EMAIL/g' \
    -e 's/\b([0-9]{1,3}\.){3}[0-9]{1,3}\b/x.x.x.x/g' \
    -e 's/\b([0-9a-f]{1,4}:){7}[0-9a-f]{1,4}\b/IPV6/gI' \
    -e 's/(^|[^[:alnum:]_:])([0-9a-f]{1,4}(:[0-9a-f]{1,4})*)?::([0-9a-f]{1,4}(:[0-9a-f]{1,4})*)?/\1IPV6/gI' \
    -e 's/\b[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\b/UUID/g' \
    -e 's/\b[0-9a-fA-F]{32,}\b/HASH/g' \
    -e 's#(/home|/Users)/[^/ ]+#\1/USER#g' \
    -e 's/(serial|ssid)[^:=]*[:=] *.*/\1 REDACTED/I' \
    -e 's/(serial|ssid)[[:space:]].*/\1 REDACTED/I' \
    -e 's/(Connected network)[[:space:]].*/\1 REDACTED/I' \
    -e 's/[A-Za-z0-9_.-]*([Cc]alib|[Tt]uning)[A-Za-z0-9_.-]*\.(bin|dat|plist)/CALFILE/g' \
    "${lit[@]}"
}

LOG=/dev/null SUMMARY=""
if [ "$dry" = 0 ]; then
  state=${K114S_OWNER_STATE:-$HOME/.local/state/k114s-owner-session}
  mkdir -p "$state" && chmod 700 "$state" || { echo "cannot create $state" >&2; exit 2; }
  stamp=$(date +%Y%m%d-%H%M%S)
  LOG=$state/session-$stamp.log SUMMARY=$state/summary-$stamp.md
  : >"$LOG" || exit 2
fi
exec 3>&1

results="" active=1
summary() { printf '## K114s owner session %s\n\nKernel: %s\n\n%s' "$stamp" "$(uname -r)" "$results" | redact; }
record() { # RESULT TITLE [NOTE]
  echo "$1: $2${3:+ ($3)}" | redact >>"$LOG"
  [ "$dry" = 1 ] && return
  results+="- $1: $2${3:+ ($3)}"$'\n'
  summary >"$SUMMARY"
}
finish() {
  [ "$dry" = 1 ] && exit 0
  echo; summary | tee "$SUMMARY"
  echo; echo "Saved: $SUMMARY (everything the commands printed: $LOG)"
  exit "${1:-0}"
}
trap 'echo; echo "interrupted"; finish 130' INT HUP TERM

section() { # NAME TEXT
  active=1; [ -z "$only" ] || [ "$only" = "$1" ] || { active=0; return; }
  echo; echo "=== $1: $2"
}
ask() { # PROMPT ANSWERS ; end of input counts as q
  while :; do
    read -r -p "$1" ans || { ans=q; return; }
    ans=${ans,,}; ans=${ans:-enter}
    case " $2 " in *" $ans "*) return ;; esac
    echo "    choose one of: $2"
  done
}
step() { # TITLE WHAT-TO-DO [COMMAND...]
  local title=$1 what=$2 a miss="" note="" rc; shift 2
  [ "$active" = 1 ] || return 0
  echo; echo "--- $title"; echo "    $what"
  [ $# = 0 ] || echo "    command: $*"
  for a in "$@"; do case $a in tests/*) [ -e "$a" ] || miss=$a ;; esac; done
  [ "$dry" = 1 ] || [ $# = 0 ] || command -v "$1" >/dev/null || miss=$1
  if [ -n "$miss" ]; then echo "    MISSING: $miss"; record MISSING "$title" "$miss"; return 0; fi
  [ "$dry" = 0 ] || return 0
  ask "    [Enter] do it, [s]kip, [q]uit: " "enter s q"
  case $ans in s) record SKIP "$title"; return 0 ;; q) finish ;; esac
  if [ $# -gt 0 ]; then
    echo "\$ $*" | redact >>"$LOG"
    "$@" 2>&1 | tee -a /dev/fd/3 | redact >>"$LOG"; rc=${PIPESTATUS[0]}
    echo "    exit status $rc" | tee -a "$LOG"
  fi
  ask "    result: [p]ass, [f]ail, [o]bserved, [s]kip: " "p f o s q"
  [ "$ans" = q ] && { record SKIP "$title" "quit before a result"; finish; }
  read -r -p "    one-line note (optional): " note || note=""
  case $ans in p) a=PASS ;; f) a=FAIL ;; o) a=OBSERVED ;; s) a=SKIP ;; esac
  record "$a" "$title" "$note"
}
listed() { # TITLE WHAT-TO-DO
  [ "$active" = 1 ] || return 0
  echo; echo "--- $1"; echo "    $2"; record "TO DO" "$1"
}

hw=tests/hardware
[ "$dry" = 1 ] && echo "Dry run: nothing is run, asked or written."

section look "at the screen, with your hands (about 20 minutes)"
step "Panel report" "Expect no BAD line." \
  sudo bash $hw/k114s-display-check.sh --hypr
step "Refresh rate that follows the picture" "In another terminal run: hyprctl eval 'hl.config({ misc = { vrr = 1 } })'. Play a dark film scene at 24 or 30 frames a second for a minute and look for flicker. Then run the same command with vrr = 0. If the panel goes black and stays black, restart the Mac. See docs/r3-vrr.md."
step "Touchscreen, driver" "Keep your hands off the screen while it counts. See docs/r3-touchscreen.md." \
  sudo bash $hw/k114s-touch-check.sh
step "Touchscreen, fingers" "For 30 seconds touch the four corners, drag, and use two and three fingers. TOUCH_DOWN lines should follow them." \
  sudo timeout 30 libinput debug-events
step "Camera picture" "Look for the green square under the notch while it runs, then at the saved picture. See docs/r3-camera.md." \
  bash $hw/k114s-camera-check.sh --capture
step "Camera in a call" "Make a video call both ways for a few minutes. The green square must show for as long as the camera is on."
step "WebGL page in Chromium" "Open https://get.webgl.org in an ordinary window. The cube must turn, with no message that the GPU process crashed. See docs/chromium-gpu.md."
step "Protected film" "Play something from a streaming service in Chromium. Is there a picture, or only black? See docs/r3-widevine.md."
step "Vulkan window" "Needs the package vulkan-tools. A cube must turn smoothly; close its window to go on. See docs/vulkan-clients.md." \
  vkcube
step "OpenCL" "First install it: sudo pacman -S opencl-aurora clinfo. The list must name rusticl with an Apple M5 device. See docs/opencl-rusticl.md." \
  clinfo -l
step "Steam" "Start Steam from the app launcher, sign in and start one small game. See docs/steam-fex-muvm.md."
step "Video decoding above 1080p" "Optional. The hardware and the software picture must be equal for each format. See docs/r3-avd-decode.md." \
  env AVD_SIZE=3840x2160 bash $hw/k114s-avd-decode-test.sh
step "Trackpad click strength" "Optional: docs/click-strength.md says how to change it. Does the click feel different?"

section plug "with a device, a monitor, a headset or an access point (about 30 minutes)"
step "USB ports" "Leave the charger on MagSafe. Plug a flash drive or keyboard into a port, turn the plug over, then try the next port. Each time the device must be listed as OK. See docs/r3-usb.md." \
  bash tests/k114s-usb-check.sh --watch 180
step "Charging on the left-back port" "Move the charger there (the left port nearest the hinge), then go on. The macsmc-ac line must say 1." \
  bash -c 'grep . /sys/class/power_supply/*/online'
step "SD card" "Put in a card you can lose. It must show up as mmcblk0; then copy a file to it and back." \
  lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS
step "USB-C monitor" "Try the left-front and the right port, in both plug directions. Picture, resolution, and after unplugging the laptop panel still works. See docs/r3-external-display.md." \
  hyprctl monitors
step "HDMI monitor" "Plug it in first. Expect no BAD line, and a picture." \
  bash $hw/k114s-hdmi-check.sh
step "Sound through a monitor" "With a monitor that has speakers: pick it as the output in the audio panel and play something." \
  wpctl status
step "Apple display brightness" "Only with a Studio Display or Pro Display XDR on USB-C: click on it, then press the brightness keys. It must follow, and the laptop panel must not. See docs/r3-external-display.md."
step "Wired headset" "Plug it in first. Then do the lines marked TODO. See docs/platform-data.md." \
  bash $hw/k114s-platform-data-check.sh
step "USB4 or Thunderbolt device" "Plug it in first. A device must be listed under thunderbolt devices. See docs/r3-usb.md." \
  bash $hw/k114s-usb4-check.sh
step "Wi-Fi on 6 GHz" "First join a 6 GHz network from the Wi-Fi menu. Expect PASS. See docs/wifi-n1.md." \
  bash $hw/k114s-wifi-check.sh 6ghz

section restart "needs a restart or a night: not run here"
listed "A night asleep on battery" "Read /sys/class/power_supply/macsmc-battery/capacity, sleep for a few hours, read it again. See docs/r3-lid-sleep-battery.md."
listed "Waiting in the boot menu" "Plug in a USB keyboard, then run: systemctl reboot --boot-loader-menu=0. See docs/esp-space.md."
listed "Touch ID in macOS" "At the next macOS start, check that your fingerprint still unlocks it. See docs/r3-touchid.md."

finish
