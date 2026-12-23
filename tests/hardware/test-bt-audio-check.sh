#!/bin/bash
# Software test of k114s-bt-audio-check.sh: finishes without a tty, never prompts, writes nothing under HOME
# with --no-save, prints no address-shaped string, refuses bad arguments. Proves the script's logic only.
set -u
S=$(cd "$(dirname "$0")" && pwd)/k114s-bt-audio-check.sh
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
fail=0; ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; fail=1; }
address='([0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}'
mkdir "$t/bin" "$t/home"
b=AA; m="$b:$b:$b:$b:$b:$b"  # built at run time so no address literal sits in the repo

# A connected headset. pactl must be a stand-in: the real one writes a PulseAudio cookie into HOME.
cat >"$t/bin/pactl" <<F
#!/bin/bash
cat <<'C'
Card #1
	Name: bluez_card.${m//:/_}
	Properties:
		device.alias = "Secret Headset"
		api.bluez5.address = "$m"
	Profiles:
		a2dp-sink: High Fidelity Playback (A2DP Sink)
		headset-head-unit: Headset Head Unit (HSP/HFP)
	Active Profile: a2dp-sink
C
F
cat >"$t/bin/uname" <<'F'
#!/bin/bash
printf '%s\n' "$TEST_RELEASE"
F
chmod +x "$t"/bin/*
run() { # KERNEL-RELEASE ARGS... -> $out, $rc
  out=$(TEST_RELEASE=$1 HOME=$t/home PATH="$t/bin:$PATH" timeout 60 setsid bash "$S" "${@:2}" </dev/null 2>&1); rc=$?
}

run any --bogus; [ $rc = 2 ] && ok "unknown flag refused" || bad "unknown flag: exit $rc"

for release in 7.3.0-17.v272-18-k114s-r3c-ARCH 7.3.0-17.v272-31-k114s-r3s-spk-ARCH; do
  run $release --no-save
  grep -Fxq "ok      running kernel $release" <<<"$out" && ok "$release accepted" || bad "$release rejected: $out"
done
run 7.3.0-arch1 --no-save
[ $rc = 1 ] && grep -q '^BAD .*kernel is 7.3.0-arch1' <<<"$out" && ok "another kernel is BAD" || bad "another kernel: exit $rc"

run 7.3.0-17.v272-31-k114s-r3s-spk-ARCH --no-save
[ $rc != 124 ] && ok "finishes without a tty (exit $rc)" || bad "hung"
grep -q '^== done' <<<"$out" && ok "reaches its summary" || bad "no summary"
[ -z "$(ls -A "$t/home")" ] && ok "--no-save leaves HOME empty" || bad "--no-save wrote into HOME: $(ls -A "$t/home")"
grep -q 'a2dp-sink' <<<"$out" && grep -q 'Active Profile' <<<"$out" && ok "headset profiles listed" || bad "headset profiles missing"
grep -qE "Secret|$address" <<<"$out" && bad "headset name or address printed" || ok "headset name and address absent"

re=$(grep -m1 -o "sed -u -E '[^']*'" "$S" | sed "s/^sed -u -E '//; s/'\$//"); r=0
for sep in : _ -; do s=$(echo "x AA${sep}bb${sep}CC${sep}01${sep}02${sep}03 y" | sed -E "$re"); [ "$s" = 'x XX:XX:XX:XX:XX:XX y' ] || r=1; done
[ $r = 0 ] && ok "redaction covers three separators" || bad "redaction"

[ $fail = 0 ] && echo "bt-audio-check test: passed" || echo "bt-audio-check test: FAILED"
exit $fail
