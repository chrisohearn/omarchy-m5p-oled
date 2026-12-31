#!/bin/bash
# Hardware-free replica test of linux/bluetooth/: a fake btmgmt, a fake sysfs and a device-tree address
# made up at run time (no address is written in this file).
set -u
cd "$(dirname "$0")/../.." || exit 1; L=$PWD/linux
BASE=$(mktemp -d) || exit 1; trap 'rm -rf "$BASE"' EXIT
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
B=$L/bluetooth

cat > "$BASE/btmgmt" <<'FAKE'
#!/bin/bash
# state in $FAKE: addr powered index, appear (info calls before the controller shows), reject, renumber,
# up_auto_off (up but unpowered, as at boot), stuck (power on has no effect), gone (controller hidden)
[[ $1 == --index ]] || exit 2
idx=$2; shift 2
echo "$idx $*" >> "$FAKE/log"
[[ ! -e $FAKE/gone ]] || { echo "Index list with 0 items"; exit 0; }
[[ $idx == $(<"$FAKE/index") ]] || { echo "Invalid Index"; exit 0; }
case "$1 ${2:-}" in
  "info ")
    n=$(<"$FAKE/appear")
    if (( n > 0 )); then echo $((n - 1)) > "$FAKE/appear"; exit 0; fi
    p=; [[ $(<"$FAKE/powered") == 1 ]] && p="powered "
    printf 'hci%s:\tPrimary controller\n\taddr %s version 17 manufacturer 76\n' "$idx" "$(<"$FAKE/addr")"
    printf '\tsupported settings: powered bondable\n\tcurrent settings: %sbondable le\n' "$p" ;;
  "power off") echo 0 > "$FAKE/powered" ;;
  "power on") [[ -e $FAKE/stuck ]] || { echo 1 > "$FAKE/powered"; rm -f "$FAKE/up_auto_off"; } ;;
  "public-addr "*)
    [[ ! -e $FAKE/up_auto_off ]] || { : > "$FAKE/gone"; echo "Index list with 0 items"; exit 0; }
    [[ $(<"$FAKE/powered") == 0 && ! -e $FAKE/reject ]] || { echo "Set Public Address failed"; exit 0; }
    echo "$2" > "$FAKE/addr"
    if [[ -e $FAKE/renumber ]]; then echo 1 > "$FAKE/index"; mv "$FAKE/sys/hci$idx" "$FAKE/sys/hci1"; fi ;;
esac
FAKE
chmod +x "$BASE/btmgmt"

mac() { local IFS=:; local a="$*"; echo "${a^^}"; }
byte() { printf '%02x' "$1"; }
# random factory address, unicast and universally administered; raw is the device-tree (reversed) order
rnd=($(od -An -N6 -tx1 /dev/urandom))
rnd[0]=$(byte $(( 16#${rnd[0]} & 0xfc )))
rnd[5]=$(byte $(( 16#${rnd[5]} | 1 )))   # never all zero
factory=$(mac "${rnd[@]}")
linux_addr=$(mac "$(byte $(( 16#${rnd[0]} | 2 )))" "${rnd[@]:1}")

setup() { # setup BYTE...: a fresh fake machine whose factory address is these six bytes, network order
  F=$(mktemp -d "$BASE/fake.XXXXXX")
  local dev=$F/sys/hci0/device i esc=
  mkdir -p "$dev/of_node" "$F/latch"
  ln -s ../../drivers/btcentauri_t6050 "$dev/driver"
  for i in 5 4 3 2 1 0; do esc+="\\x${@:i+1:1}"; done
  printf "$esc" > "$dev/of_node/local-bd-address"
  mac "$@" > "$F/addr"; echo 1 > "$F/powered"; echo 0 > "$F/index"; echo 0 > "$F/appear"; : > "$F/log"
}
run() { out=$(FAKE=$F SYSFS_BT_ROOT=$F/sys BTMGMT_BIN=$BASE/btmgmt LATCH_DIR=$F/latch UNAME_R=test-kernel WAIT_TIMEOUT_S=${wait_s:-3} bash "$B/k114s-bt-address" "$@" 2>&1); rc=$?; }
calls() { grep -c -- " $1" "$F/log"; }
latch() { test -e "$F/latch/bt-address-failed-test-kernel"; echo $?; }

setup "${rnd[@]}"; run hci0
ok "derivation: exit" "$rc" 0
ok "derivation: locally-administered address, other bytes kept" "$(<"$F/addr")" "$linux_addr"
seq_of() { sed -n -E 's/^0 (power on|power off|public-addr).*/\1/p' "$F/log" | paste -sd,; }
ok "powered: on, off, public-addr, on" "$(seq_of)" "power on,power off,public-addr,power on"
ok "powered: adapter left powered" "$(<"$F/powered")" 1
ok "no latch on success" "$(latch)" 1
: > "$F/log"; run hci0
ok "already applied: exit" "$rc" 0
ok "already applied: only reads" "$(grep -c -v ' info$' "$F/log")" 0

setup "${rnd[@]}"; echo 0 > "$F/powered"; run
ok "discovery without a name, unpowered" "$rc $(<"$F/addr")" "0 $linux_addr"
ok "unpowered: on, off, public-addr" "$(seq_of)" "power on,power off,public-addr"

setup "${rnd[@]}"; echo 0 > "$F/powered"; : > "$F/up_auto_off"; run hci0
ok "boot auto-off window: exit, address set" "$rc $(<"$F/addr")" "0 $linux_addr"
ok "boot auto-off window: controller still listed" "$(test -e "$F/gone"; echo $?)" 1
ok "boot auto-off window: power left off" "$(<"$F/powered")" 0

setup "${rnd[@]}"; echo 0 > "$F/powered"; : > "$F/stuck"; run hci0
ok "would not power on: exit 0, factory address kept" "$rc $(<"$F/addr") $(calls public-addr)" "0 $factory 0"
ok "would not power on: no latch" "$(latch)" 1

setup 00 00 00 00 00 00; run hci0
ok "zero address: skipped" "$rc $(wc -l < "$F/log" | tr -d ' ')" "0 0"
setup ff ff ff ff ff ff; run hci0
ok "broadcast address: skipped" "$rc $(wc -l < "$F/log" | tr -d ' ')" "0 0"
setup "$(byte $(( 16#${rnd[0]} | 2 )))" "${rnd[@]:1}"; run hci0
ok "already locally administered: skipped" "$rc $(wc -l < "$F/log" | tr -d ' ')" "0 0"

setup "${rnd[@]}"; mac "${rnd[@]:0:5}" "$(byte $(( 16#${rnd[5]} ^ 2 )))" > "$F/addr"; run hci0
ok "unexpected current address: left alone" "$rc $(calls public-addr)" "0 0"

setup "${rnd[@]}"; ln -sfn ../../drivers/btusb "$F/sys/hci0/device/driver"; run hci0
ok "another driver: skipped" "$rc $(wc -l < "$F/log" | tr -d ' ')" "0 0"

setup "${rnd[@]}"; echo 2 > "$F/appear"; run hci0
ok "delayed appearance: waited, then set" "$rc $(<"$F/addr")" "0 $linux_addr"

setup "${rnd[@]}"; : > "$F/renumber"; run hci0
ok "index changes after public-addr: rediscovered" "$rc $(latch)" "0 1"

setup "${rnd[@]}"; : > "$F/reject"; wait_s=1 run hci0   # this case waits out the whole limit
ok "read-back failure: exit" "$rc" 1
ok "read-back failure: per-kernel latch" "$(latch)" 0
ok "read-back failure: factory address and power kept" "$(<"$F/addr") $(<"$F/powered")" "$factory 1"

# the shipped files agree with each other
rule=$B/71-k114s-bt-address.rules
unit=$B/k114s-bt-address@.service
conf=$B/20-k114s-noplugin.conf
ok "rule starts the unit" "$(grep -Fc 'ENV{SYSTEMD_WANTS}+="k114s-bt-address@%k.service"' "$rule")" 1
ok "rule matches only the host controller" "$(grep '^ACTION=="add"' "$rule" | grep -Fc 'ENV{DEVTYPE}=="host"')" 1
if command -v udevadm >/dev/null; then
  udevadm verify "$rule" >/dev/null
  ok "udevadm verifies the rule" "$?" 0
fi
ok "unit runs before bluetoothd" "$(grep -Fxc 'Before=bluetooth.service' "$unit")" 1
ok "unit is latched per kernel" "$(grep -Fxc 'ConditionPathExists=!/var/lib/omarchy-k114s/bt-address-failed-%v' "$unit")" 1
ok "unit waits for the controller" "$(grep -Fxc 'ExecCondition=/usr/bin/udevadm wait --timeout=5 /sys/class/bluetooth/%i' "$unit")" 1
ok "drop-in keeps the installer marker" "$(head -n 1 "$conf" | grep -c '^# K114s')" 1
ok "bluetoothd pulls in the address unit" "$(grep -Fxc 'Wants=k114s-bt-address@hci0.service' "$conf")" 1
ok "bluetoothd waits for the address unit" "$(grep -Fxc 'After=k114s-bt-address@hci0.service' "$conf")" 1
ok "bluetoothd skips HFP and BAP" "$(grep -Fxc 'ExecStart=/usr/lib/bluetooth/bluetoothd --noplugin=hfp,bap' "$conf")" 1

# install, refresh and undo on a throwaway root
R=$BASE/root; printf 'apple,k114s\0' > "$BASE/compatible"
dropin=$R/etc/systemd/system/bluetooth.service.d/20-k114s-noplugin.conf
inst() { out=$(K114S_ROOT=$R K114S_DT_COMPATIBLE=$BASE/compatible bash "$B/k114s-bluetooth-install" "$@" 2>&1); rc=$?; }
inst; inst
ok "install twice: exit" "$rc" 0
ok "install: helper executable" "$(test -x "$R/usr/local/lib/omarchy-k114s/k114s-bt-address"; echo $?)" 0
ok "install: rule, unit, drop-in" "$(cd "$R/etc" && ls udev/rules.d/71-k114s-bt-address.rules systemd/system/k114s-bt-address@.service systemd/system/bluetooth.service.d/20-k114s-noplugin.conf | wc -l | tr -d ' ')" 3
inst --undo
ok "undo: nothing left" "$rc $(find "$R" -type f | wc -l | tr -d ' ')" "0 0"
echo "a local drop-in" > "$dropin"; inst; inst; inst --undo
ok "undo restores a replaced local drop-in" "$(<"$dropin")" "a local drop-in"
printf 'apple,j714s\0' > "$BASE/compatible"; inst
ok "refused on another Mac" "$rc" 1
echo "bluetooth address: $pass passed, $fail failed"; [ "$fail" = 0 ]
