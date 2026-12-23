#!/bin/bash
# Software test of k114s-bt-audio-check.sh with a made-up controller and headset. Proves the script's logic only.
set -u
S=$(cd "$(dirname "$0")" && pwd)/k114s-bt-audio-check.sh
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
fail=0; ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; fail=1; }
address='([0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}'
kernel=7.3.0-17.v272-31-k114s-r3s-spk-ARCH
mkdir "$t/bin" "$t/home"

# The factory address starts with 00, so Linux's own starts with 02. Built from parts: no address literal in the repo.
rest=11:22:33:44:55
hci=$t/sys/class/bluetooth/hci0/device; mkdir -p "$hci/of_node" "$t/sys/module/rfcomm"
ln -s ../../drivers/btcentauri_t6050 "$hci/driver"
printf '\x55\x44\x33\x22\x11\x00' >"$hci/of_node/local-bd-address"

# Every tool the script asks is a stand-in. The real pactl would also write a PulseAudio cookie into HOME.
stub() { printf '#!/bin/bash\n%s\n' "$2" >"$t/bin/$1"; chmod +x "$t/bin/$1"; }
stub uname 'echo "$FAKE_KERNEL"'
stub btmgmt 'printf "hci0:\tPrimary controller\n\taddr %s version 17 manufacturer 76\n" "$FAKE_ADDR"'
stub systemctl '[[ $* != *bluetooth* || -z ${FAKE_BLUETOOTHD_DOWN:-} ]]'
stub journalctl 'echo "bluetoothd: ${FAKE_JOURNAL:-started}"'
stub rfkill 'echo "Soft blocked: no"'
stub wpctl ''
stub iw ''
stub bluetoothctl 'case $1 in
  show) echo "Powered: yes"; for u in 0000110b 0000110a 0000111e 0000111f 0000110e; do echo "UUID: x ($u-0000)"; done ;;
  devices) echo "Device $FAKE_ADDR Secret Headset" ;;
esac'
stub pactl 'cat <<C
Card #1
	Name: bluez_card.${FAKE_ADDR//:/_}
	Properties:
		device.alias = "Secret Headset"
		api.bluez5.address = "$FAKE_ADDR"
	Profiles:
		a2dp-sink: High Fidelity Playback (A2DP Sink)
		headset-head-unit: Headset Head Unit (HSP/HFP)
	Active Profile: a2dp-sink
C'

check() { # NAME WANT-EXIT PATTERN [NAME=VALUE...]: runs the report with the healthy machine changed as given
  local name=$1 want=$2 pattern=$3; shift 3
  out=$(env K114S_SYSFS="$t/sys" FAKE_KERNEL=$kernel FAKE_ADDR=02:$rest HOME="$t/home" PATH="$t/bin:$PATH" "$@" \
    timeout 60 setsid bash "$S" --no-save </dev/null 2>&1); rc=$?
  if [ $rc = "$want" ] && grep -qE "$pattern" <<<"$out" && grep -q '^== done' <<<"$out"; then ok "$name"
  else bad "$name (exit $rc)"; echo "$out"; fi
}

check "a healthy machine has no BAD line" 0 "^ok      hci0 uses Linux's own address"
grep -q 'a2dp-sink' <<<"$out" && grep -q 'Active Profile' <<<"$out" && ok "headset profiles are listed" || bad "headset profiles missing"
grep -qE "Secret|$address" <<<"$out" && bad "headset name or an address printed" || ok "no headset name and no address printed"
[ -z "$(ls -A "$t/home")" ] && ok "--no-save writes nothing into HOME" || bad "--no-save wrote into HOME: $(ls -A "$t/home")"
check "the factory address is BAD" 1 "^BAD     hci0 does not use Linux's own address" FAKE_ADDR=00:$rest
check "an unreadable address is unknown, not ok" 0 "^unknown btmgmt gave no address" FAKE_ADDR=
check "another kernel is BAD" 1 '^BAD     kernel is 7.3.0-arch1' FAKE_KERNEL=7.3.0-arch1
check "a stopped bluetoothd is BAD" 1 '^BAD     bluetoothd not running' FAKE_BLUETOOTHD_DOWN=1
check "an RFCOMM failure is BAD" 1 '^BAD     bluetoothd reports an RFCOMM failure' FAKE_JOURNAL='RFCOMM server failed'

HOME=$t/home PATH="$t/bin:$PATH" bash "$S" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok "unknown flag refused" || bad "unknown flag accepted"
re=$(grep -m1 -o "sed -u -E '[^']*'" "$S" | sed "s/^sed -u -E '//; s/'\$//"); r=0
for sep in : _ -; do s=$(echo "x 02${sep}${rest//:/$sep} y" | sed -E "$re"); [ "$s" = 'x XX:XX:XX:XX:XX:XX y' ] || r=1; done
[ $r = 0 ] && ok "redaction covers three separators" || bad "redaction"

[ $fail = 0 ] && echo "bt-audio-check test: passed" || echo "bt-audio-check test: FAILED"
exit $fail
