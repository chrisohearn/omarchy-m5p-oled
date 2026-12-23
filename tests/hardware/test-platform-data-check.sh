#!/bin/bash
# Software test of k114s-platform-data-check.sh with made-up PipeWire graphs and stand-ins for pw-dump and pactl.
set -u
S=$(cd "$(dirname "$0")" && pwd)/k114s-platform-data-check.sh
W=$(mktemp -d) || exit 1
trap 'rm -rf "$W"' EXIT
pass=0; fail=0
mkdir "$W/bin"
printf '#!/bin/sh\n[ -z "$FAKE_GRAPH" ] || cat "$FAKE_GRAPH"\n' >"$W/bin/pw-dump"
printf '#!/bin/sh\necho sgv2.k114\n' >"$W/bin/pactl"
chmod +x "$W"/bin/*
printf ' 0 [AppleK114     ]: AppleK114 - MacBook Pro K114\n 1 [AppleK114Mic  ]: aop_audio - MacBook Pro Microphones\n' >"$W/cards"

node() { printf '{"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"%s"%s}}}\n' "$1" "${2:+,$2}"; }
graph() { # NODE... -> a pw-dump file
  local IFS=,; echo "[$*]" >"$W/graph"; echo "$W/graph"
}
check() { # NAME WANT-EXIT CARDS GRAPH PATTERN...
  local name=$1 want=$2 out rc pat
  out=$(K114S_PROC_ASOUND_CARDS=$3 FAKE_GRAPH=$4 PATH="$W/bin:$PATH" bash "$S" 2>&1); rc=$?; shift 4
  for pat in "$@"; do
    grep -qE "$pat" <<<"$out" || { echo "FAIL $name: no line matches /$pat/"; echo "$out"; fail=$((fail+1)); return; }
  done
  [ $rc = "$want" ] || { echo "FAIL $name: exit $rc, want $want"; echo "$out"; fail=$((fail+1)); return; }
  pass=$((pass+1))
}

speakers=$(node sgv2.voicing.k114 '"node.description":"MacBook Pro Speakers"')
mic=$(node sgv2.mic.k114 '"node.description":"MacBook Pro Microphone"')
out=alsa_output.platform-sound.HiFi__Headphones__sink
in=alsa_input.platform-sound.HiFi__Headset__source
hp() { node $out "\"node.description\":\"$1\"${2:+,\"session.suspend-timeout-seconds\":$2}"; }
hs() { node $in "\"node.description\":\"$1\",\"priority.session\":$2"; }

check "headset plugged in, all right" 0 "$W/cards" \
  "$(graph "$speakers" "$mic" "$(hp Headphones 0)" "$(hs 'Headset Microphone' 1)")" \
  "^ok .*sgv2.voicing.k114" "^ok .*sgv2.mic.k114" "^ok .*$out.*Headphones" "^ok .*$out.*suspend-timeout-seconds" \
  "^ok .*$in.*Headset Microphone" "^ok .*$in.*priority.session"
check "nothing plugged in" 0 "$W/cards" "$(graph "$speakers" "$mic")" "^info .*$out" "^info .*$in"
check "wrong headphone name" 1 "$W/cards" "$(graph "$speakers" "$mic" "$(hp 'MacBook Pro K114 Headphones' 0)")" "^BAD .*$out.*K114 Headphones"
check "wrong headset name" 1 "$W/cards" "$(graph "$speakers" "$mic" "$(hs 'Built-in Audio' 1)")" "^BAD .*$in.*Built-in Audio"
check "jack suspends after 5 s" 1 "$W/cards" "$(graph "$speakers" "$mic" "$(hp Headphones 5)")" "^BAD .*$out.*suspend-timeout-seconds.*5"
check "suspend rule missing" 1 "$W/cards" "$(graph "$speakers" "$mic" "$(hp Headphones)")" "^BAD .*$out.*suspend-timeout-seconds.*None"
check "headset outranks the built-in microphone" 1 "$W/cards" "$(graph "$speakers" "$mic" "$(hs 'Headset Microphone' 2000)")" "^BAD .*$in.*priority.session.*2000"
check "built-in microphone missing" 1 "$W/cards" "$(graph "$speakers")" "^BAD .*sgv2.mic.k114"
check "speaker sink missing" 1 "$W/cards" "$(graph "$mic")" "^BAD .*sgv2.voicing.k114"
check "sound card but no PipeWire graph" 1 "$W/cards" "" "^BAD .*PipeWire"
check "not this Mac" 0 /dev/null "" "^info .*AppleK114" "^info .*PipeWire"

echo "platform-data-check test: $pass passed, $fail failed"
[ $fail = 0 ]
