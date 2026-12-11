#!/bin/bash
# Hardware-free replica test for tests/hardware/k114s-platform-data-check.sh.
# Exercises Stage A healthy/failing fixtures, Stage B Main healthy/unplugged-jack fixtures, and
# headless/missing-display-file safety using fake roots and stubbed hyprctl/pw-dump/pactl.
#
#   bash tests/hardware/test-platform-data-check.sh
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
S="$here/tests/hardware/k114s-platform-data-check.sh"
W=$(mktemp -d "${TMPDIR:-/tmp}/k114pdc.XXXXXX"); trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }

bash -n "$S" && ok "syntax: k114s-platform-data-check.sh parses" || no "syntax: bash -n failed"

base=$here/patches/omarchy/0004-omarchy-mac-k-board-audio-names.base
patchf=$here/patches/omarchy/0004-omarchy-mac-k-board-audio-names.patch

mk_pd_root() { # NAME [patched|unpatched] [with_82]
  local r=$W/$1 mode=${2:-patched} with82=${3:-1}
  rm -rf "$r"; mkdir -p "$r/usr" "$r/etc/wireplumber/wireplumber.conf.d" "$r/usr/share/omarchy-platform"
  cp -r "$base/." "$r/usr/"
  if [ "$mode" = patched ]; then
    patch -s -p1 -d "$r/usr" -F0 --no-backup-if-mismatch < "$patchf"
  fi
  if [ "$with82" = 1 ]; then
    cp "$here/linux/audio/wireplumber/82-k114-audio.conf" "$r/etc/wireplumber/wireplumber.conf.d/"
  fi
  cat > "$r/usr/share/omarchy-platform/display-cutouts.json" <<'JSON'
{
  "panels": [
    { "connector": "eDP", "width": 3024, "height": 1986, "top": 96 }
  ]
}
JSON
  echo "$r"
}

mkdir -p "$W/bin"
cat > "$W/bin/hyprctl" <<'SH'
#!/bin/sh
if [ -n "${FAKE_HYPR_JSON:-}" ]; then
  cat "$FAKE_HYPR_JSON"
fi
SH
cat > "$W/bin/pw-dump" <<'SH'
#!/bin/sh
if [ -n "${FAKE_PW_JSON:-}" ]; then
  cat "$FAKE_PW_JSON"
fi
SH
cat > "$W/bin/pactl" <<'SH'
#!/bin/sh
case "$1" in
  get-default-source) echo "${FAKE_DEF_SRC:-omarchy_asahi_mic}" ;;
  get-default-sink) echo "${FAKE_DEF_SNK:-alsa_output.platform-sound.HiFi__Headphones__sink}" ;;
esac
SH
chmod +x "$W/bin/hyprctl" "$W/bin/pw-dump" "$W/bin/pactl"

cat > "$W/hypr.json" <<'JSON'
[{"name":"eDP-1","width":3024,"height":1986,"scale":2.0,"reserved":[0,48,0,0]}]
JSON

printf ' 0 [AppleK114     ]: AppleK114 - MacBook Pro K114\n 1 [AppleK114HPAI ]: aop_audio - MacBook Pro K114 HPAI\n' > "$W/cards_a"
printf ' 0 [AppleK114     ]: AppleK114 - MacBook Pro K114\n 1 [AppleK114Mic  ]: aop_audio - MacBook Pro Microphones\n' > "$W/cards_b"

run_check() { # ROOT CARDS PW_JSON HYPR_JSON DEF_SRC DEF_SNK
  local rc=0
  K114S_PD_ROOT=$1 \
  K114S_PROC_ASOUND_CARDS=$2 \
  FAKE_PW_JSON=$3 \
  FAKE_HYPR_JSON=$4 \
  FAKE_DEF_SRC=${5:-omarchy_asahi_mic} \
  FAKE_DEF_SNK=${6:-alsa_output.platform-sound.HiFi__Headphones__sink} \
  PATH="$W/bin:$PATH" bash "$S" > "$W/out" 2>&1 || rc=$?
  echo "$rc"
}

# 1. Stage A healthy fixture
r_good=$(mk_pd_root good patched 1)
cat > "$W/pw_a_good.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"effect_output.k114-mic","node.description":"MacBook Microphone (Mono)"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"omarchy_asahi_mic","node.description":"MacBook Microphone"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"audio_effect.k114-mic","node.description":"Raw Mic Capture"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_output.platform-sound.HiFi__Headphones__sink","node.description":"Headphones","session.suspend-timeout-seconds":0}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_input.platform-sound.HiFi__Headset__source","node.description":"Headset Microphone","priority.session":1}}}
]
JSON
rc=$(run_check "$r_good" "$W/cards_a" "$W/pw_a_good.json" "$W/hypr.json")
if [ "$rc" = 0 ] && ! grep -q '^BAD ' "$W/out" &&
   grep -q "ok    node alsa_output.platform-sound.HiFi__Headphones__sink (description 'Headphones')" "$W/out" &&
   grep -q "ok    node alsa_output.platform-sound.HiFi__Headphones__sink has session.suspend-timeout-seconds 0" "$W/out" &&
   grep -q "ok    node alsa_input.platform-sound.HiFi__Headset__source has priority.session 1" "$W/out"; then
  ok "stage-a good: exits 0 with 0 BAD lines and verifies descriptions, suspend timeout, and headset priority"
else
  no "stage-a good: exit=$rc"; cat "$W/out"
fi

# 2. Stage A wrong descriptions
cat > "$W/pw_bad_desc.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"effect_output.k114-mic","node.description":"Wrong Mono Mic"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"omarchy_asahi_mic","node.description":"MacBook Microphone"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_output.platform-sound.HiFi__Headphones__sink","node.description":"MacBook Pro K114 Headphones","session.suspend-timeout-seconds":0}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_input.platform-sound.HiFi__Headset__source","node.description":"Headset Microphone","priority.session":1}}}
]
JSON
rc=$(run_check "$r_good" "$W/cards_a" "$W/pw_bad_desc.json" "$W/hypr.json")
if [ "$rc" = 1 ] &&
   grep -q "^BAD   node effect_output.k114-mic description" "$W/out" &&
   grep -q "^BAD   node alsa_output.platform-sound.HiFi__Headphones__sink description" "$W/out"; then
  ok "stage-a bad description: exits 1 and flags both wrong descriptions"
else
  no "stage-a bad description: exit=$rc"; cat "$W/out"
fi

# 3. Stage A bad suspend timeout (5 and unset)
cat > "$W/pw_bad_susp5.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"effect_output.k114-mic","node.description":"MacBook Microphone (Mono)"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"omarchy_asahi_mic","node.description":"MacBook Microphone"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_output.platform-sound.HiFi__Headphones__sink","node.description":"Headphones","session.suspend-timeout-seconds":5}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_input.platform-sound.HiFi__Headset__source","node.description":"Headset Microphone","priority.session":1}}}
]
JSON
rc=$(run_check "$r_good" "$W/cards_a" "$W/pw_bad_susp5.json" "$W/hypr.json")
if [ "$rc" = 1 ] && grep -q "^BAD   node alsa_output.platform-sound.HiFi__Headphones__sink session.suspend-timeout-seconds is 5, expected 0" "$W/out"; then
  ok "stage-a bad suspend=5: exits 1 and flags session.suspend-timeout-seconds"
else
  no "stage-a bad suspend=5: exit=$rc"; cat "$W/out"
fi

cat > "$W/pw_bad_susp_none.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"effect_output.k114-mic","node.description":"MacBook Microphone (Mono)"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"omarchy_asahi_mic","node.description":"MacBook Microphone"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_output.platform-sound.HiFi__Headphones__sink","node.description":"Headphones"}}}
]
JSON
rc=$(run_check "$r_good" "$W/cards_a" "$W/pw_bad_susp_none.json" "$W/hypr.json")
if [ "$rc" = 1 ] && grep -q "^BAD   node alsa_output.platform-sound.HiFi__Headphones__sink session.suspend-timeout-seconds is None, expected 0" "$W/out"; then
  ok "stage-a unset suspend: exits 1 and flags missing session.suspend-timeout-seconds"
else
  no "stage-a unset suspend: exit=$rc"; cat "$W/out"
fi

# 4. Stage A bad headset priority
cat > "$W/pw_bad_prio.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"effect_output.k114-mic","node.description":"MacBook Microphone (Mono)"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"omarchy_asahi_mic","node.description":"MacBook Microphone"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_output.platform-sound.HiFi__Headphones__sink","node.description":"Headphones","session.suspend-timeout-seconds":0}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_input.platform-sound.HiFi__Headset__source","node.description":"Headset Microphone","priority.session":2000}}}
]
JSON
rc=$(run_check "$r_good" "$W/cards_a" "$W/pw_bad_prio.json" "$W/hypr.json")
if [ "$rc" = 1 ] && grep -q "^BAD   node alsa_input.platform-sound.HiFi__Headset__source priority.session is 2000, expected 1" "$W/out"; then
  ok "stage-a bad priority: exits 1 and flags wrong priority.session"
else
  no "stage-a bad priority: exit=$rc"; cat "$W/out"
fi

# 5. Unpatched omarchy-mac files and missing 82-k114-audio.conf
r_unpatched=$(mk_pd_root unpatched unpatched 0)
rc=$(run_check "$r_unpatched" "$W/cards_a" "$W/pw_a_good.json" "$W/hypr.json")
if [ "$rc" = 1 ] &&
   grep -q "^BAD   rule .*asahi-device-names.conf matches jNNN only" "$W/out" &&
   grep -q "^BAD   rule .*audio.json matches jNNN only" "$W/out" &&
   grep -q "^BAD   mapper .*omarchy-audio-asahi-mic-map matches jNNN only" "$W/out" &&
   grep -q "^BAD   no-suspend rule .*asahi-audio-no-suspend.conf matches AppleJ only" "$W/out"; then
  ok "unpatched rules: exits 1 and flags unpatched device-names, audio.json, mapper, and no-suspend"
else
  no "unpatched rules: exit=$rc"; cat "$W/out"
fi

# 6. Stage B Main healthy fixture (sgv2.voicing.k114 + sgv2.mic.k114 + plugged jack)
cat > "$W/pw_b_good.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"sgv2.voicing.k114","node.description":"MacBook Pro Speakers"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"sgv2.mic.k114","node.description":"MacBook Pro Microphone"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_output.platform-sound.HiFi__Headphones__sink","node.description":"Headphones","session.suspend-timeout-seconds":0}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_input.platform-sound.HiFi__Headset__source","node.description":"Headset Microphone","priority.session":1}}}
]
JSON
rc=$(run_check "$r_good" "$W/cards_b" "$W/pw_b_good.json" "$W/hypr.json" sgv2.mic.k114 sgv2.voicing.k114)
if [ "$rc" = 0 ] && ! grep -q '^BAD ' "$W/out" &&
   grep -q "ok    node sgv2.voicing.k114 (Stage B speaker sink" "$W/out" &&
   grep -q "ok    node sgv2.mic.k114 (Stage B mic source" "$W/out" &&
   ! grep -q "no node effect_output.k114-mic" "$W/out" &&
   ! grep -q "there is no protection data" "$W/out"; then
  ok "stage-b good: exits 0 with 0 BAD lines, skips Stage A mic expectation, and updates panel TODOs"
else
  no "stage-b good: exit=$rc"; cat "$W/out"
fi

# 7. Stage B Main unplugged-jack fixture + headless (no Hyprland / no cutouts file)
cat > "$W/pw_b_unplugged.json" <<'JSON'
[
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"sgv2.voicing.k114","node.description":"MacBook Pro Speakers"}}},
  {"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"sgv2.mic.k114","node.description":"MacBook Pro Microphone"}}}
]
JSON
rm -f "$r_good/usr/share/omarchy-platform/display-cutouts.json"
rc=$(run_check "$r_good" "$W/cards_b" "$W/pw_b_unplugged.json" "" sgv2.mic.k114 sgv2.voicing.k114)
if [ "$rc" = 0 ] && ! grep -q '^BAD ' "$W/out" &&
   grep -q "info  no Hyprland monitor output available here" "$W/out" &&
   grep -q "info  headphone sink alsa_output.platform-sound.HiFi__Headphones__sink is not present yet" "$W/out" &&
   grep -q "info  headset source alsa_input.platform-sound.HiFi__Headset__source is not present yet" "$W/out"; then
  ok "stage-b unplugged & headless: exits 0 cleanly with clear info prompts"
else
  no "stage-b unplugged & headless: exit=$rc"; cat "$W/out"
fi

echo "platform-data-check tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
