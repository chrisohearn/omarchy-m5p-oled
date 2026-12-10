#!/bin/bash
# K114s touchscreen ("kiwi") read-only status check (issue #48). See docs/r3-touchscreen.md.
#
#   k114s-touch-check.sh [SECONDS]    no root needed except for dmesg; default idle window 5 s
#
# Reports: the kiwi node in the live device tree and its firmware-name, the firmware files under
# /lib/firmware/apple (size and sha256 only; never contents), whether hid_apple_mtp_kiwi is loaded,
# the kiwi lines in the kernel log, the "Apple MTP touch screen" input device, and how far the
# dockchannel interrupt count moves over the idle window (the touch frames stream whether or not
# anything touches the panel). It writes nothing and loads nothing. To check finger events, run
# `sudo libinput debug-events --show-keycodes` yourself and touch the screen.
# Exit 0: the input device exists. Exit 1: it does not. Evidence label: owner-observed when run on the Mac.
# Test hooks (tests/hardware/test-touch-check.sh only): K114S_DT, K114S_FW_DIR, K114S_MOD, K114S_DMESG,
# K114S_PROC_INPUT, K114S_PROC_IRQ, K114S_NO_SLEEP.
set -u
dt=${K114S_DT:-/proc/device-tree}
fwdir=${K114S_FW_DIR:-/lib/firmware/apple}
mod=${K114S_MOD:-/sys/module/hid_apple_mtp_kiwi}
proc_in=${K114S_PROC_INPUT:-/proc/bus/input/devices}
proc_irq=${K114S_PROC_IRQ:-/proc/interrupts}
secs=${1:-5}
[[ $secs =~ ^[0-9]{1,3}$ ]] || { echo "usage: $0 [SECONDS]" >&2; exit 2; }

echo "kernel: $(uname -r)"

node=$(find "$dt" -type d -name 'kiwi*' 2>/dev/null | head -1)
if [[ -z $node ]]; then
  echo "device tree: no kiwi node (this tree does not describe the touchscreen)"
else
  st=$(tr -d '\0' <"$node/status" 2>/dev/null); fwn=$(tr -d '\0' <"$node/firmware-name" 2>/dev/null)
  echo "device tree: kiwi status=${st:-okay (no status property)} firmware-name=${fwn:-none}"
fi

shopt -s nullglob
fws=("$fwdir"/tpkiwifw-*.bin)
if (( ${#fws[@]} == 0 )); then
  echo "firmware: no $fwdir/tpkiwifw-*.bin (the interface cannot start without the file named in the device tree)"
else
  for f in "${fws[@]}"; do
    echo "firmware: $(basename "$f") $(stat -c %s "$f") bytes sha256 $(sha256sum "$f" | cut -d' ' -f1)"
  done
fi

if [[ -d $mod ]]; then echo "driver: hid_apple_mtp_kiwi loaded"; else echo "driver: hid_apple_mtp_kiwi NOT loaded"; fi

if [[ -n ${K114S_DMESG:-} ]]; then log=$(cat "$K114S_DMESG"); else log=$(dmesg 2>/dev/null); fi
if [[ -z $log ]]; then
  echo "kernel log: not readable (run with sudo to see the kiwi lines)"
else
  kl=$(grep -i 'kiwi' <<<"$log" | tail -8)
  if [[ -n $kl ]]; then echo "kernel log (kiwi, last 8):"; sed 's/^/  /' <<<"$kl"; else echo "kernel log: no kiwi line"; fi
fi

touch_dev=$(awk 'BEGIN{RS="";FS="\n"} /Apple MTP touch ?screen/ {print}' "$proc_in" 2>/dev/null)
rc=1
if [[ -n $touch_dev ]]; then
  echo "input: Apple MTP touch screen present"; rc=0
  grep -o 'event[0-9]*' <<<"$touch_dev" | head -1 | sed 's/^/  handler: /'
else
  echo "input: no Apple MTP touch screen device"
fi

irq_total() { awk '/dockchannel/ { for (i=2; i<=NF && $i ~ /^[0-9]+$/; i++) s+=$i } END { print s+0 }' "$proc_irq" 2>/dev/null; }
a=$(irq_total); [[ -n ${K114S_NO_SLEEP:-} ]] || sleep "$secs"; b=$(irq_total)
echo "dockchannel interrupts over ${secs} s at idle: $((b - a)) (do not touch the screen; a steady count means the touch frames stream)"
exit $rc
