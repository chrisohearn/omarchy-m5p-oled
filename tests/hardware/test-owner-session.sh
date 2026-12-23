#!/bin/bash
# Checks k114s-owner-session.sh without hardware: what it hides, what it may run, and that a session is always saved.
set -u
cd "$(dirname "$0")/../.." || exit 1
s=tests/hardware/k114s-owner-session.sh
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
bad=0 n=0
check() { # NAME COMMAND...
  local name=$1; shift; n=$((n + 1))
  "$@" || { echo "FAIL $name"; bad=1; }
}
lacks() { ! grep -qiF -- "$1" <<<"$2"; }

# The redactor. Values that look private are put together from pieces, so that this file can be published.
eval "$(sed -n '/^redact() {/,/^}/p' "$s")"
hostname() { echo testhost; }; id() { echo testuser; }
mac=$(printf '%s:%s:%s:%s:%s:%s' aa 0b 1c 2d 3e 4f) ip=$(printf '%s.%s.%s.%s' 192 168 1 77)
mail=$(printf '%s@%s.%s' someone example com) home=$(printf '/%s/%s/x' home alice)
out=$(printf '%s\n' "dev $mac ip $ip mail $mail path $home" 'Serial Number: C02ABC' 'SSID: MyNet' \
  'id 3f2504e0-4f89-11d3-9a0c-0305e82c3301' 'ID_SERIAL_SHORT=SN77Z' 'Serial Number (system): SYS55' \
  'inet6 fe80::a8bb:ccff:fedd:eeff' 'ssid HomeNet5' '  Connected network   CafeNet' 'iSerial 3 USB9Q' \
  'Serial C02XYZ  Rev 2' 'testhost testhost end' '1 testuser testuser 12 x' 'TESTHOST up' '/var/lib/testuser/x' | redact)
for leak in "$mac" "$ip" "$mail" alice C02ABC MyNet 3f2504e0 SN77Z SYS55 a8bb HomeNet5 CafeNet USB9Q C02XYZ testhost testuser; do
  check "the redactor lets through a value like ${leak:0:4}" lacks "$leak" "$out"
done
kept='/usr/lib/omarchy-mac/x and /usr/lib/testhost/x at 10:15:30'
check "the redactor changes an ordinary line" [ "$(redact <<<"$kept")" = "$kept" ]
unset -f hostname id

# Stand-ins for every program a step may start. Each writes down that it was called.
mkdir "$t/bin"
for c in sudo bash hyprctl vkcube clinfo wpctl lsblk env; do
  printf '#!%s\necho "%s $*" >>"%s/calls"\necho "address %s"\n' "$BASH" "$c" "$t" "$mac" >"$t/bin/$c"
done
rm "$t/bin/clinfo"
chmod +x "$t/bin/"*
run() { # STATE ARGS... ; answers on stdin
  local state=$1; shift
  PATH=$t/bin:/usr/bin:/bin K114S_OWNER_STATE=$state "$BASH" "$s" "$@" 2>&1
}

out=$(run "$t/dry" --dry-run </dev/null)
check "a dry run fails" [ $? = 0 ]
check "a dry run starts a program" [ ! -e "$t/calls" ]
check "a dry run writes files" [ ! -e "$t/dry" ]
check "a dry run shows no commands" grep -q '^    command: ' <<<"$out"
check "a step names a missing script" lacks MISSING "$out"
for f in $(grep -oE '(docs|tests)/[A-Za-z0-9/_-]+\.(md|sh|py)' <<<"$out" | sort -u); do check "no such file: $f" [ -e "$f" ]; done
bans='suspend|hibernate|reboot|poweroff|shutdown|rtcwake|nvram|bless|pw-play|aplay|paplay|speaker-test|bluetoothctl'
check "a step runs a command that sleeps, restarts, plays or pairs" lacks x "$(grep '^    command: ' <<<"$out" | grep -E "$bans" | sed 's/^/x/')"
out=$(run "$t/dry" --dry-run --section restart </dev/null)
check "--section shows other sections" lacks 'USB ports' "$out"

# A session: pass the first step with a note, skip the second, fail the third, quit at the fourth.
out=$(printf '\np\nnote %s\ns\n\nf\n\nq\n' "$ip" | run "$t/s1")
check "quitting fails" [ $? = 0 ]
sum=$(cat "$t"/s1/summary-*.md)
check "the summary lacks a pass" grep -qx -- '- PASS: Panel report (note x.x.x.x)' <<<"$sum"
check "the summary lacks a skip" grep -qx -- '- SKIP: Refresh rate that follows the picture' <<<"$sum"
check "the summary lacks a failure" grep -qx -- '- FAIL: Touchscreen, driver' <<<"$sum"
check "the summary has a step nobody did" lacks 'Camera' "$sum"
check "the log lacks what a command printed" grep -q 'address XX:XX:XX:XX:XX:XX' "$t"/s1/session-*.log
check "a private value reached a file" lacks x "$(cat "$t"/s1/* | grep -F -e "$mac" -e "$ip" | sed 's/^/x/')"
check "others can read the folder" [ "$(stat -c %a "$t/s1")" = 700 ]
check "others can read a file" [ "$(stat -c %a "$t"/s1/* | sort -u)" = 600 ]

# clinfo has no stand-in: the step says so and goes on.
out=$(yes s | run "$t/s2" --section look)
check "a missing program is not reported" grep -qx -- '- MISSING: OpenCL (clinfo)' "$t"/s2/summary-*.md

# Ctrl-C and a closed terminal go through the same trap as this signal.
mkfifo "$t/answers"
run "$t/s3" <"$t/answers" >"$t/s3.out" & pid=$!
exec 4>"$t/answers"
printf '\no\n\n' >&4
for _ in $(seq 100); do grep -qs OBSERVED "$t"/s3/summary-*.md && break; sleep 0.1; done
pkill -TERM -P "$pid" -f "$s" 2>/dev/null || kill -TERM "$pid"
wait "$pid"; rc=$?
exec 4>&-
check "an interrupted session ends with $rc, not 130" [ "$rc" = 130 ]
check "an interrupted session is not saved" grep -qx -- '- OBSERVED: Panel report' "$t"/s3/summary-*.md

[ "$bad" = 0 ] && echo "owner-session test: $n checks passed"
exit "$bad"
