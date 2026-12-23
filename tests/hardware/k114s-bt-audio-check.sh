#!/bin/bash
# Bluetooth check for the K114s: driver, Linux's own address, audio profiles. READ-ONLY: it pairs nothing,
# changes no setting, plays nothing and needs no root. See docs/r3-bluetooth-audio.md.
#
#   bash tests/hardware/k114s-bt-audio-check.sh [--listen] [--no-save]
#     (no flags)  the read-only report
#     --listen    after you pair a headset yourself, also asks what you hear: music, music while Wi-Fi is busy,
#                 and the headset microphone (prompts on the terminal)
#     --no-save   do not write the report to ~/k114s-bt-check-DATE.txt
# Device addresses (colon, underscore and dash forms) are replaced by XX:XX:XX:XX:XX:XX and a device's own name is
# dropped, so the report can be published. Lines: ok / BAD / info / ASK (needs your ears) / unknown.
listen=0; save=1
for a in "$@"; do
  case $a in --listen) listen=1 ;; --no-save) save=0 ;;
    *) echo "usage: k114s-bt-audio-check.sh [--listen] [--no-save]" >&2; exit 2 ;; esac
done
if [ $save = 1 ]; then
  out=$HOME/k114s-bt-check-$(date +%Y%m%d-%H%M%S).txt
  exec > >(sed -u -E 's/([0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}/XX:XX:XX:XX:XX:XX/g' | tee "$out") 2>&1
else
  exec > >(sed -u -E 's/([0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}/XX:XX:XX:XX:XX:XX/g') 2>&1
fi
nbad=0; ok() { echo "ok      $*"; }; bad() { echo "BAD     $*"; nbad=$((nbad+1)); }; info() { echo "info    $*"; }
unk() { echo "unknown $*"; }; ask() { echo "ASK     $*"; }; have() { command -v "$1" >/dev/null 2>&1; }
pause() { printf '\n>>> %s\n    Press Enter when done (Ctrl-C stops the script; nothing needs undoing).\n' "$1" >/dev/tty; read -r _ </dev/tty; }
cards() { pactl list cards 2>/dev/null | awk '/^Card/ {c=0} /bluez/ {c=1} c && /a2dp|headset-head-unit|handsfree|Active Profile/' | sed 's/^[[:space:]]*/info    profile: /' | head -16; }

SYS=${K114S_SYSFS:-/sys}   # for the test
echo "== K114s Bluetooth audio check, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
rel=$(uname -r)
case $rel in
  *k114s-r3[a-z]*-ARCH) ok "running kernel $rel" ;;
  *) bad "kernel is $rel, not a K114s r3 kernel" ;;
esac
[ -d "$SYS/class/bluetooth/hci0" ] && ok "hci0 present" || bad "no hci0"
drv=$(basename "$(readlink "$SYS/class/bluetooth/hci0/device/driver" 2>/dev/null)" 2>/dev/null)
[ "$drv" = btcentauri_t6050 ] && ok "hci0 is bound to btcentauri_t6050" || bad "hci0 driver is ${drv:-none}, expected btcentauri_t6050"
# Linux's own address is the factory one with the locally-administered bit set (linux/bluetooth/k114s-bt-address).
# The device tree holds the factory address, least significant byte first.
read -r -a raw <<<"$(od -An -v -tx1 "$SYS/class/bluetooth/hci0/device/of_node/local-bd-address" 2>/dev/null)"
if (( ${#raw[@]} == 6 )) && have btmgmt; then
  want=$(printf '%02x:%s:%s:%s:%s:%s' $(( (16#${raw[5]} & 0xfc) | 0x02 )) "${raw[4]}" "${raw[3]}" "${raw[2]}" "${raw[1]}" "${raw[0]}")
  got=$(timeout 5 btmgmt --index 0 info </dev/null 2>&1 | sed -n -E 's/^[[:space:]]*addr ([0-9A-Fa-f:]{17}) .*/\1/p' | head -n 1)
  if [ -z "$got" ]; then unk "btmgmt gave no address for hci0"
  elif [ "${got,,}" = "$want" ]; then ok "hci0 uses Linux's own address"
  else bad "hci0 does not use Linux's own address (sudo bash linux/bluetooth/k114s-bluetooth-install, then reboot)"; fi
else unk "Linux's own address not checked (no local-bd-address in the device tree, or no btmgmt)"; fi
rfkill list bluetooth 2>/dev/null | grep -q 'blocked: yes' && bad "Bluetooth is blocked in rfkill" || ok "Bluetooth is not blocked in rfkill"
[ -d "$SYS/module/rfcomm" ] && ok "module rfcomm loaded" || bad "module rfcomm not loaded (bluetoothd loads it at start; hands-free needs it)"
bt() { timeout 5 bluetoothctl "$@"; }  # bounded: bluetoothctl waits forever when bluetoothd is down
if have bluetoothctl && ! systemctl is-active --quiet bluetooth 2>/dev/null; then bad "bluetoothd not running (systemctl is-active bluetooth)"
elif have bluetoothctl; then
  show=$(bt show 2>/dev/null)
  grep -q 'Powered: yes' <<<"$show" && ok "controller powered" || bad "controller not powered"
  for pair in "0000110b:A2DP sink" "0000110a:A2DP source" "0000111e:Hands-Free (HFP)" "0000111f:Hands-Free gateway (HFP AG)" "0000110e:AVRCP"; do
    grep -qi "UUID:.*(${pair%%:*}" <<<"$show" && ok "bluez advertises ${pair#*:}" || bad "bluez does not advertise ${pair#*:}"
  done
  info "paired devices: $(bt devices Paired 2>/dev/null | wc -l)"
else unk "bluetoothctl not installed"; fi
if journalctl -b -u bluetooth --no-pager -n 1 >/dev/null 2>&1; then
  journalctl -b -u bluetooth --no-pager 2>/dev/null | grep -qiE 'RFCOMM server failed|Protocol not supported' \
    && bad "bluetoothd reports an RFCOMM failure this boot" || ok "no RFCOMM failure in this boot's bluetoothd journal"
else unk "bluetoothd journal not readable (add yourself to systemd-journal)"; fi
if have wpctl; then
  systemctl --user is-active wireplumber >/dev/null 2>&1 && ok "wireplumber running" || bad "wireplumber not running"
fi
cards
iw=$(have iw && iw dev 2>/dev/null | awk '/Interface/ {print $2; exit}')
[ -n "$iw" ] && info "Wi-Fi link: $(iw dev "$iw" link 2>/dev/null | grep -E 'signal|tx bitrate|rx bitrate' | tr -s ' \t' ' ' | tr '\n' ';')"

if [ $listen = 1 ]; then
  echo "== attended (owner-observed)"
  [ "$(bt devices Paired 2>/dev/null | wc -l)" = 0 ] && \
    pause "No device is paired. Put the headset in pairing mode; in another terminal: bluetoothctl, then scan on, pair <address>, trust <address>, connect <address>. This script never pairs."
  cards
  ask "Play music over Bluetooth (A2DP) for 60 s. Any dropouts, stutter or crackle?"
  gw=$(ip route show default 2>/dev/null | awk '/default/ {print $3; exit}')
  [ -n "$gw" ] && { pause "A 20 s ping to the router runs now; run a download too and listen for dropouts."; ping -c 20 -i 1 "$gw" 2>&1 | tail -2 | sed 's/^/info    ping: /'; }
  ask "Headset microphone: record or call with it. Did the card switch to a headset-head-unit profile, and is the sound clean?"
fi
echo "== done: $nbad BAD line(s)"
[ "$nbad" = 0 ]
