#!/bin/bash
# Software test of k114s-touch-check.sh against fake /proc, /sys and firmware trees (no root, no hardware).
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
fail=0
ok() { :; }
bad() { echo "FAIL $1"; fail=1; }
S="$here/k114s-touch-check.sh"
export K114S_NO_SLEEP=1 K114S_DT=$t/dt K114S_FW_DIR=$t/fw K114S_MOD=$t/mod K114S_DMESG=$t/dmesg \
       K114S_PROC_INPUT=$t/input K114S_PROC_IRQ=$t/irq
mkdir -p "$t/dt" "$t/fw"; : >"$t/dmesg"; : >"$t/input"; : >"$t/irq"

out=$("$S" 2>&1); rc=$?
[[ $rc -eq 1 && $out == *"no kiwi node"* && $out == *"no $t/fw/tpkiwifw-*.bin"* && $out == *"NOT loaded"* && $out == *"no Apple MTP touch screen"* ]] \
  && ok "empty system: every part reported missing, exit 1" || bad "empty: $out"

mkdir -p "$t/dt/soc/kiwi" "$t/mod"
printf 'okay\0' >"$t/dt/soc/kiwi/status"; printf 'apple/tpkiwifw-k114s.bin\0' >"$t/dt/soc/kiwi/firmware-name"
printf 'abc' >"$t/fw/tpkiwifw-k114s.bin"
printf '[ 1.0] kiwi: Kiwi interface ready with status:0\n[ 2.0] other\n' >"$t/dmesg"
printf 'N: Name="Apple MTP touch screen"\nH: Handlers=mouse2 event7\n\nN: Name="Apple MTP multi-touch"\nH: Handlers=event1\n' >"$t/input"
printf ' 90: 100 0 AIC dockchannel-mtp\n' >"$t/irq"
out=$("$S" 2>&1); rc=$?
[[ $rc -eq 0 ]] && ok "device present: exit 0" || bad "exit $rc: $out"
[[ $out == *"status=okay firmware-name=apple/tpkiwifw-k114s.bin"* ]] && ok "kiwi node and firmware-name read" || bad "node: $out"
[[ $out == *"tpkiwifw-k114s.bin 3 bytes sha256 ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"* ]] && ok "firmware size and sha256 only" || bad "fw: $out"
[[ $out == *"hid_apple_mtp_kiwi loaded"* && $out == *"Kiwi interface ready with status:0"* && $out != *"other"* ]] && ok "driver and kiwi log line" || bad "driver/log: $out"
[[ $out == *"handler: event7"* ]] && ok "touch handler named, not the trackpad's" || bad "handler: $out"
[[ $out == *"interrupts over 5 s at idle: 0"* ]] && ok "idle IRQ window reported" || bad "irq: $out"

"$S" x >/dev/null 2>&1; [[ $? -eq 2 ]] && ok "bad seconds refused" || bad "bad seconds accepted"
[[ $fail = 0 ]] && echo "touch-check test: 8 checks passed"
exit $fail
