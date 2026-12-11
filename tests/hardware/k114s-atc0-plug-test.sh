#!/bin/bash
# Owner test for the left-back USB-C port (ATC0), issue #72. Read-only, no root.
#
#   tests/hardware/k114s-atc0-plug-test.sh [--status | SECONDS]   default 90
#
# On promoted Stage B (d7602874, Aura 1.0.0b18+, r3k+ Main) ATC0 is enabled on ordinary boots.
# --status checks whether the left-back port is present, checks whether Aura exported port 0's
# PHY tunables (apple,tunable-auspll), and prints the current sysfs port report once without
# waiting. With SECONDS (default 90), it also watches all USB-C ports while you plug a USB device
# (a flash drive, keyboard or USB Ethernet adapter; not a charger, not another computer) into the
# LEFT-BACK port (nearest the hinge on the left side), unplug, flip the plug over, and plug in
# again. Prints no serial numbers or hardware addresses.
# Exit 0: no fault seen, 1: port NOT-PROBED/NO-HOST/HOST-EMPTY, 2: ATC0 not booted or bad args.
set -u
sys=${K114S_SYSFS:-/sys}
if [ -n "${K114S_DT+x}" ]; then
  dt=$K114S_DT
elif [ -n "${K114S_SYSFS:-}" ]; then
  dt=""
else
  dt=/proc/device-tree
fi
here=$(cd "$(dirname "$0")" && pwd)

case "${1:-}" in
  -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  --status) dur=0 ;;
  "") dur=90 ;;
  *)
    if [[ "$1" =~ ^[0-9]{1,4}$ ]]; then
      dur=$1
    else
      echo "usage: $0 [--status | SECONDS]" >&2
      exit 2
    fi
    ;;
esac
if [ "$#" -gt 1 ]; then
  echo "usage: $0 [--status | SECONDS]" >&2
  exit 2
fi

found=0
for d in "$sys"/bus/spmi/devices/*; do
  [ -r "$d/of_node/connector/label" ] || continue
  [ "$(tr -d '\0' < "$d/of_node/connector/label")" = "USB-C Left-back" ] && found=1
done
if [ $found = 0 ]; then
  echo "NOT-BOOTED: no 'USB-C Left-back' connector in this tree. The running device tree does not enable ATC0."
  echo "Nothing to test. See docs/r3-usb-atc0.md (needs Stage-B DTB d7602874 / r3k+ with Aura 1.0.0b18+)."
  exit 2
fi

if [ -n "$dt" ] && [ -d "$dt/soc@200000000/phy@2a3000000" ]; then
  shopt -s nullglob
  tunables=("$dt/soc@200000000/phy@2a3000000"/apple,tunable-*)
  shopt -u nullglob
  if [ -e "$dt/soc@200000000/phy@2a3000000/apple,tunable-auspll" ]; then
    echo "ATC0 PHY tables: ${#tunables[@]} apple,tunable-* properties (Aura exported ATC0 tunables)"
  else
    echo "ATC0 PHY tables: ${#tunables[@]} apple,tunable-* properties, no apple,tunable-auspll (Aura withheld port 0: debug boot or pre-aura#574 Stage 2)"
  fi
fi

if [ "$dur" -eq 0 ]; then
  echo "ATC0 tree is running (status check)."
else
  echo "ATC0 tree is running. Plug a device into the LEFT-BACK port now ($dur s)."
fi
echo "uname: $(uname -r)"
args=()
[ -n "${K114S_SYSFS:-}" ] && args+=(--no-journal)
[ "$dur" -gt 0 ] && args+=(--watch "$dur")
exec "$here/../k114s-usb-check.sh" "${args[@]}"
