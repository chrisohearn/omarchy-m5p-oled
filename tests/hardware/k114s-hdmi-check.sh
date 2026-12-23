#!/bin/bash
# Read-only report on the HDMI port. Run it with nothing plugged in, then again with a monitor or TV on the port.
#   sudo bash tests/hardware/k114s-hdmi-check.sh        (root only makes the kernel log readable)
# The connector is always there on a healthy boot. Exit 1 if a line says BAD.
# Test hook: K114S_SYS replaces /sys.
set -u
sys=${K114S_SYS:-/sys}
nbad=0
ok() { echo "ok    $*"; }; bad() { echo "BAD   $*"; nbad=$((nbad + 1)); }; info() { echo "info  $*"; }
dm=$(dmesg 2>/dev/null) || { dm=$(journalctl -k -b --no-pager 2>/dev/null); info "dmesg needs root; used the kernel journal"; }
n=0
for c in "$sys"/class/drm/card*-HDMI-A-*; do
  [ -e "$c/status" ] || continue; n=$((n+1))
  ok "connector $(basename "$c"): status $(cat "$c/status"), enabled $(cat "$c/enabled" 2>/dev/null)"
  if [ "$(cat "$c/status")" = connected ]; then
    ok "modes: $(head -5 "$c/modes" 2>/dev/null | tr '\n' ' ')"
    ls "$sys"/class/sound/ 2>/dev/null | grep -qi card && info "sound cards: $(cat /proc/asound/cards 2>/dev/null | grep -i '^ *[0-9]' | tr '\n' ' ') (HDMI audio is not in this check)"
  else
    info "no monitor seen: plug one into the HDMI port and run again"
  fi
done
[ "$n" -gt 0 ] || bad "no HDMI connector in $sys/class/drm"
for f in "$sys"/class/drm/card*-eDP-1/status; do [ -e "$f" ] && info "internal panel: $(cat "$f")"; done
grep -iE 'hdmi|dcpext|dptx|atc3|dp2hdmi' <<<"$dm" | tail -20 | sed 's/^/info  dmesg: /'
while IFS= read -r l; do bad "dmesg: $l"; done < <(grep -iE '(hdmi|dcpext|dptx|atc3).*(fail|error|timeout|broken|crash)' <<<"$dm" | head -8)
info "watch the screen too: the check cannot see a picture. Note the monitor, the cable and whether it was asleep when plugged in."
echo "hdmi-check: $nbad BAD"
[ "$nbad" = 0 ]
