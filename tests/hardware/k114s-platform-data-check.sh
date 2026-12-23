#!/bin/bash
# OWNER AT THE MAC. Read-only report on the sound devices as PipeWire shows them (docs/platform-data.md): the
# speaker sink, the built-in microphone and, with a headset plugged in, the name, no-suspend rule and input
# priority of the 3.5 mm jack. No root, nothing written, nothing played.
#   tests/hardware/k114s-platform-data-check.sh
# Prints "ok", "BAD", "info" and "TODO" lines. A TODO is for you to do by eye or ear; the script cannot.
# Exit status: 1 if any line is BAD.
set -u
cards=$(cat "${K114S_PROC_ASOUND_CARDS:-/proc/asound/cards}" 2>/dev/null)   # the variable is for the test
nbad=0 has_card=0
if [[ $cards == *AppleK114* ]]; then
  has_card=1
  echo "ok    sound cards: $(grep -o 'AppleK114[A-Za-z]*' <<<"$cards" | sort -u | paste -sd' ')"
else
  echo "info  no AppleK114 sound card here, so missing devices are not counted as BAD"
fi

while IFS= read -r line; do
  [[ $line != BAD* ]] || nbad=$((nbad + 1))
  echo "$line"
done < <(pw-dump 2>/dev/null | python3 -I -c "$(cat <<'PY'
import json, sys

missing = "BAD " if sys.argv[1] == "1" else "info"
try:
    objects = json.load(sys.stdin)
except ValueError:
    print(f"{missing}  no PipeWire graph from pw-dump")
    sys.exit()
nodes = {}
for obj in objects:
    props = (obj.get("info") or {}).get("props") or {}
    if str(obj.get("type", "")).endswith(":Node") and props.get("node.name"):
        nodes[props["node.name"]] = props

for name, what in (("sgv2.voicing.k114", "speaker sink"), ("sgv2.mic.k114", "built-in microphone")):
    if name in nodes:
        print(f"ok    {what} {name}, shown as {nodes[name].get('node.description')!r}")
    else:
        print(f"{missing}  no {what} {name}")

for name, want in (
    ("alsa_output.platform-sound.HiFi__Headphones__sink",
     {"node.description": "Headphones", "session.suspend-timeout-seconds": "0"}),
    ("alsa_input.platform-sound.HiFi__Headset__source",
     {"node.description": "Headset Microphone", "priority.session": "1"}),
):
    if name not in nodes:
        print(f"info  {name} is not present: plug in a headset and run this again")
        continue
    for key, value in want.items():
        got = nodes[name].get(key)
        if str(got) == value:
            print(f"ok    {name}: {key} is {value!r}")
        else:
            print(f"BAD   {name}: {key} is {got!r}, expected {value!r}")
PY
)" "$has_card")

if command -v pactl >/dev/null 2>&1; then
  echo "info  default source: $(pactl get-default-source 2>/dev/null)   default sink: $(pactl get-default-sink 2>/dev/null)"
fi

cat <<'TODO'
TODO  HEADSET: plug in a headset with a microphone, record 5 s (pw-record --target alsa_input.platform-sound.HiFi__Headset__source FILE), unplug, replug. After unplugging, the default input must go back to sgv2.mic.k114. Press each headset button once and note what happens.
TODO  POP: play something through the headphones, stop it, start it again. Do not raise the volume. A pop at a start or stop means the no-suspend rule did not hold.
TODO  PANEL NAMES: open the Omarchy audio panel. Expected: Headphones, Headset Microphone, one built-in microphone and one speaker sink; no raw devices (RawMics, RawSpeakers, sgv2.mic.raw.k114).
TODO

((nbad == 0))
