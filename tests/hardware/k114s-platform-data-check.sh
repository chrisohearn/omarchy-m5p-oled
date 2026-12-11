#!/bin/bash
# OWNER AT THE MAC. Read-only report for the omarchy-mac overlay (patches/omarchy/0004;
# upstream display-cutouts.json; docs/platform-data.md). No root, nothing written, nothing played,
# no hardware state changed.
#   tests/hardware/k114s-platform-data-check.sh
# Prints "ok", "BAD", "info" and "TODO" lines. A TODO is for you to do by eye or ear; the script cannot.
set -u
R=${K114S_PD_ROOT:-}
CARDS_FILE=${K114S_PROC_ASOUND_CARDS:-/proc/asound/cards}
nbad=0
ok() { echo "ok    $*"; }
bad() { echo "BAD   $*"; nbad=$((nbad+1)); }
info() { echo "info  $*"; }
todo() { echo "TODO  $*"; }

echo "== display: the notch floor"
cutouts="$R/usr/share/omarchy-platform/display-cutouts.json"
mode=""
if command -v hyprctl >/dev/null 2>&1; then
  hjson=$(hyprctl monitors -j 2>/dev/null || true)
  if [ -n "$hjson" ]; then
    mode=$(python3 -I -c 'import json,sys
try:
    ms=json.loads(sys.stdin.read())
except Exception:
    sys.exit(0)
if not ms: sys.exit(0)
edp=[m for m in ms if str(m.get("name","")).startswith("eDP")]
m=edp[0] if edp else ms[0]
print(m.get("name",""), m.get("width",0), m.get("height",0), m.get("scale",1), m.get("reserved"))' <<<"$hjson" 2>/dev/null || true)
  fi
fi
if [ -z "$mode" ]; then
  info "no Hyprland monitor output available here"
else
  info "internal panel: name mode(WxH) scale reserved = $mode"
  read -r name w h scale _ <<<"$mode"
  case $name in eDP*) ;; *) info "no eDP monitor from Hyprland (an unconverted boot framebuffer is named Unknown-1)" ;; esac
  if [ -f "$cutouts" ]; then
    if python3 -I -c 'import json,sys
n,w,h,f=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]
sys.exit(0 if any(n.startswith(p.get("connector","\0")) and abs(p["width"]-w)<=4 and abs(p["height"]-h)<=4 for p in json.load(open(f))["panels"]) else 1)' "$name" "$w" "$h" "$cutouts"; then
      ok "display-cutouts.json has an entry for ${w}x${h}"
    else
      case $name in
        eDP*) bad "no display-cutouts.json entry for ${w}x${h}: the bar has no notch floor (the DCP mode differs from 3024x1986; if the notch is hidden in this mode, no entry is right)" ;;
        *) info "no display-cutouts.json entry for ${name} ${w}x${h} (upstream display-cutouts.json covers eDP)" ;;
      esac
    fi
    grep -q '"height": 1986' "$cutouts" && info "installed entry: $(grep '"height": 1986' "$cutouts" | tr -s ' ')"
  else
    info "display-cutouts.json is not present at $cutouts"
  fi
fi
todo "MEASURE THE NOTCH. With the bar showing, look at the top edge: does any window or bar content peek out above or beside the camera notch, or is the bar much taller than the notch? The entry's top (96 rows = 48 logical px at scale 2) is derived, not measured. Take a photo or grim screenshot, count the bar's logical px, and report 'bar N px, notch Y mm wide'. To try a different value without a package: sudo editing is NOT needed, set [bar] notch-height = <logical px> in ~/.config/omarchy/shell.toml (it replaces the derived value only where an entry matches)."

echo "== audio: names and rules (Stage B Main r3m.spk or Stage A Backup r3k)"
cards=$(cat "$CARDS_FILE" 2>/dev/null || true)
has_k114_card=0
case $cards in
  *AppleK114*)
    has_k114_card=1
    ok "card present: $(grep -o 'AppleK114[A-Za-z]*' <<<"$cards" | sort -u | tr '\n' ' ')"
    ;;
  *)
    info "no AppleK114 card yet: the audio checks below say what to expect"
    ;;
esac

names_f="$R/usr/share/pipewire/pipewire.conf.d/asahi-device-names.conf"
if [ -f "$names_f" ]; then
  if grep -qF 'effect_output\\.[jk][0-9]+-mic' "$names_f"; then
    ok "rule $names_f covers K-board mic names ([jk])"
  elif grep -qF 'effect_output\\.j[0-9]+-mic' "$names_f"; then
    bad "rule $names_f matches jNNN only (patch 0004 missing)"
  else
    info "rule $names_f has an unexpected mic pattern"
  fi
else
  info "rule $names_f is not present"
fi

aj_f="$R/usr/share/omarchy-platform/audio.json"
if [ -f "$aj_f" ]; then
  if grep -qF 'audio_effect\\.[jk][0-9]+-mic' "$aj_f" && grep -qF 'effect_output\\.[jk][0-9]+-mic' "$aj_f"; then
    ok "rule $aj_f covers K-board mic nodes ([jk])"
  elif grep -qF 'j[0-9]+-mic' "$aj_f"; then
    bad "rule $aj_f matches jNNN only (patch 0004 missing)"
  else
    info "rule $aj_f has an unexpected mic pattern"
  fi
else
  info "rule $aj_f is not present"
fi

map_f="$R/usr/bin/omarchy-audio-asahi-mic-map"
if [ -f "$map_f" ]; then
  if grep -qF 'effect_output\.[jk][0-9]+-mic' "$map_f"; then
    ok "mapper $map_f covers K-board mic DSP ([jk])"
  elif grep -qF 'effect_output\.j[0-9]+-mic' "$map_f"; then
    bad "mapper $map_f matches jNNN only (patch 0004 missing)"
  else
    info "mapper $map_f has an unexpected DSP pattern"
  fi
else
  info "mapper $map_f is not present"
fi

ns_f="$R/usr/share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf"
k82_f="$R/etc/wireplumber/wireplumber.conf.d/82-k114-audio.conf"
ns_covers=0; k82_covers=0
if [ -f "$ns_f" ] && grep -qE 'Apple\[JK\]\[0-9\]\[0-9\]\[0-9\],\[01\]|AppleK114' "$ns_f"; then ns_covers=1; fi
if [ -f "$k82_f" ] && grep -qF 'hw:AppleK114,0' "$k82_f"; then k82_covers=1; fi
if [ "$ns_covers" = 1 ] || [ "$k82_covers" = 1 ]; then
  covered_by=""
  [ "$ns_covers" = 1 ] && covered_by="$ns_f"
  [ "$k82_covers" = 1 ] && covered_by="${covered_by:+$covered_by and }$k82_f"
  ok "no-suspend rules cover hw:AppleK114,0 via $covered_by"
elif [ -f "$ns_f" ]; then
  bad "no-suspend rule $ns_f matches AppleJ only and $k82_f does not cover hw:AppleK114,0"
else
  info "no-suspend rule files ($ns_f, $k82_f) are not present"
fi

pw_json=$(pw-dump 2>/dev/null || true)
stage_b=0
if [ -n "$pw_json" ]; then
  while IFS=$'\t' read -r tag msg; do
    case "$tag" in
      OK) ok "$msg" ;;
      BAD) bad "$msg" ;;
      INFO) info "$msg" ;;
      STATE) [ "$msg" = "stage_b=1" ] && stage_b=1 ;;
    esac
  done < <(python3 -I -c '
import json, sys

has_card = sys.argv[1] == "1"
try:
    objs = json.loads(sys.stdin.read())
except Exception as exc:
    print(f"INFO\tfailed to parse pw-dump output: {exc}")
    sys.exit(0)

nodes = {}
for obj in objs:
    info = obj.get("info")
    if not isinstance(info, dict) or not str(obj.get("type", "")).endswith(":Node"):
        continue
    props = info.get("props", {})
    if isinstance(props, dict) and props.get("node.name"):
        nodes[props["node.name"]] = props

stage_b = ("sgv2.voicing.k114" in nodes) or ("sgv2.mic.k114" in nodes)
print(f"STATE\tstage_b={1 if stage_b else 0}")

if "sgv2.voicing.k114" in nodes:
    desc = nodes["sgv2.voicing.k114"].get("node.description", "")
    print(f"OK\tnode sgv2.voicing.k114 (Stage B speaker sink; description {desc!r})")
if "sgv2.mic.k114" in nodes:
    desc = nodes["sgv2.mic.k114"].get("node.description", "")
    print(f"OK\tnode sgv2.mic.k114 (Stage B mic source; description {desc!r})")
    print("INFO\tStage B speakerguardd-v2 owns the built-in mic graph (effect_output.k114-mic and omarchy_asahi_mic are Stage A only)")
else:
    if "effect_output.k114-mic" in nodes:
        desc = nodes["effect_output.k114-mic"].get("node.description")
        if desc == "MacBook Microphone (Mono)":
            print("OK\tnode effect_output.k114-mic (description '\''MacBook Microphone (Mono)'\'')")
        else:
            print(f"BAD\tnode effect_output.k114-mic description is {desc!r}, expected '\''MacBook Microphone (Mono)'\''")
    else:
        tag = "BAD" if has_card else "INFO"
        print(f"{tag}\tno node effect_output.k114-mic (expected on Stage A: description '\''MacBook Microphone (Mono)'\'')")

    if "omarchy_asahi_mic" in nodes:
        desc = nodes["omarchy_asahi_mic"].get("node.description")
        if desc == "MacBook Microphone":
            print("OK\tnode omarchy_asahi_mic (description '\''MacBook Microphone'\'')")
        else:
            print(f"BAD\tnode omarchy_asahi_mic description is {desc!r}, expected '\''MacBook Microphone'\''")
    else:
        tag = "BAD" if has_card else "INFO"
        print(f"{tag}\tno node omarchy_asahi_mic (expected on Stage A from omarchy-audio-asahi-mic-map, overlay 0004)")

    if "audio_effect.k114-mic" in nodes:
        print("INFO\taudio_effect.k114-mic exists (the capture side): audio.json (overlay 0004) hides it in the panel")

hp = nodes.get("alsa_output.platform-sound.HiFi__Headphones__sink")
if hp is not None:
    desc = hp.get("node.description")
    if desc == "Headphones":
        print("OK\tnode alsa_output.platform-sound.HiFi__Headphones__sink (description '\''Headphones'\'')")
    else:
        print(f"BAD\tnode alsa_output.platform-sound.HiFi__Headphones__sink description is {desc!r}, expected '\''Headphones'\''")
    susp = hp.get("session.suspend-timeout-seconds")
    if str(susp) == "0":
        print("OK\tnode alsa_output.platform-sound.HiFi__Headphones__sink has session.suspend-timeout-seconds 0")
    else:
        print(f"BAD\tnode alsa_output.platform-sound.HiFi__Headphones__sink session.suspend-timeout-seconds is {susp!r}, expected 0")
else:
    print("INFO\theadphone sink alsa_output.platform-sound.HiFi__Headphones__sink is not present yet (plug headphones to verify '\''Headphones'\'' and session.suspend-timeout-seconds 0)")

hs = nodes.get("alsa_input.platform-sound.HiFi__Headset__source")
if hs is not None:
    desc = hs.get("node.description")
    if desc == "Headset Microphone":
        print("OK\tnode alsa_input.platform-sound.HiFi__Headset__source (description '\''Headset Microphone'\'')")
    else:
        print(f"BAD\tnode alsa_input.platform-sound.HiFi__Headset__source description is {desc!r}, expected '\''Headset Microphone'\''")
    prio = hs.get("priority.session")
    if str(prio) == "1":
        print("OK\tnode alsa_input.platform-sound.HiFi__Headset__source has priority.session 1 (asahi-headset-mic.conf)")
    else:
        print(f"BAD\tnode alsa_input.platform-sound.HiFi__Headset__source priority.session is {prio!r}, expected 1")
else:
    print("INFO\theadset source alsa_input.platform-sound.HiFi__Headset__source is not present yet (plug a TRRS headset to verify '\''Headset Microphone'\'' and priority.session 1)")
' "$has_k114_card" <<<"$pw_json")
else
  info "no PipeWire graph from pw-dump"
fi

if command -v pactl >/dev/null 2>&1; then
  info "default source: $(pactl get-default-source 2>/dev/null || true)   default sink: $(pactl get-default-sink 2>/dev/null || true)"
fi

if [ "$stage_b" = 1 ]; then
  todo "HEADSET: plug a headset with a mic, record 5 s (pw-record --target alsa_input.platform-sound.HiFi__Headset__source ...), unplug, replug. After unplugging, the default input must return to sgv2.mic.k114 (Stage B built-in mic), never stay on the headset source. Press each headset button once and note what happens."
  todo "POP: play something through the headphones; stop it; start it again. Listen for a pop at each start and stop. A pop means the no-suspend rule did not hold (check 'session.suspend-timeout-seconds' on alsa_output.platform-sound.HiFi__Headphones__sink). Do not raise the volume."
  todo "PANEL NAMES: open the Omarchy audio panel. Expected names: Headphones; Headset Microphone; MacBook Pro Microphone (sgv2.mic.k114); and the Stage B speaker sink (sgv2.voicing.k114), with no raw nodes (RawMics, RawSpeakers, or sgv2.mic.raw.k114) listed."
else
  todo "HEADSET: plug a headset with a mic, record 5 s (pw-record --target <the headset source>), unplug, replug. After unplugging, the default input must be the built-in array (omarchy_asahi_mic or effect_output.k114-mic), never the headset source. Press each headset button once and note what happens."
  todo "POP: play something through the headphones; stop it; start it again. Listen for a pop at each start and stop. A pop means the no-suspend rule did not hold (check 'session.suspend-timeout-seconds' on alsa_output.platform-sound.HiFi__Headphones__sink). Do not raise the volume."
  todo "PANEL NAMES: open the Omarchy audio panel. Expected names: Headphones; Headset Microphone; MacBook Microphone (Mono) or the stereo source; no 'Raw Mic Device' and no 'audio_effect.k114-mic' row. NEVER enable or test the loudspeakers without Stage B speakerguardd-v2 protection."
fi

[ "$nbad" -eq 0 ]
