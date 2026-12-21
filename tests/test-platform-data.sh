#!/bin/bash
# Replica tests for the omarchy-mac overlay (patches/omarchy/0004): the microphone mapper and
# audio.json, the device names, the no-suspend rule and the headset-mic rule, plus verification of
# upstream display-cutouts.json when installed against the K114s names this repository's own files
# produce. Nothing here is hardware proof, nothing is installed, and no root is needed: when
# omarchy-mac is installed under K114S_PD_ROOT (or /usr), those packaged files are tested;
# otherwise the pinned public base (patches/omarchy/0004-*.base) is used so the audio replica suite
# runs offline and in CI.
#
#   bash tests/test-platform-data.sh
#   K114S_PD_ROOT=/some/root bash tests/test-platform-data.sh
#
# Tools: python3, GNU patch, git (optional tools: node, spa-json-dump, alsaucm; steps whose
# system files or optional tools are absent fall back or skip without failing).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
R=${K114S_PD_ROOT:-}
W=$(mktemp -d "${TMPDIR:-/tmp}/k114pd.XXXXXX"); trap 'rm -rf "$W"' EXIT
pass=0; fail=0; skip=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
sk() { echo "skip $1"; skip=$((skip+1)); }
is() { if [ "$2" = "$3" ]; then ok "$1"; else no "$1: got '$2', want '$3'"; fi; }

PATCH0004="$here/patches/omarchy/0004-omarchy-mac-k-board-audio-names.patch"
BASE_OM="$here/patches/omarchy/0004-omarchy-mac-k-board-audio-names.base"
F=(share/omarchy-platform/audio.json bin/omarchy-audio-asahi-mic-map
   share/pipewire/pipewire.conf.d/asahi-device-names.conf share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf
   share/wireplumber/scripts/node/omarchy-asahi-mic.lua)
CUTOUTS=share/omarchy-platform/display-cutouts.json

command -v patch >/dev/null || { sk "GNU patch is not installed"; echo "platform-data tests: $pass passed, $fail failed, $skip skipped"; exit 0; }
command -v python3 >/dev/null || { sk "python3 is not installed"; echo "platform-data tests: $pass passed, $fail failed, $skip skipped"; exit 0; }

if [ -n "$R" ]; then
  for f in "${F[@]}"; do
    [ -f "$R/usr/$f" ] || { sk "the omarchy-mac file $R/usr/$f is not present: nothing to patch"; echo "platform-data tests: $pass passed, $fail failed, $skip skipped"; exit 0; }
  done
  SRC_OM="$R/usr"
else
  have_host=1
  for f in "${F[@]}"; do
    [ -f "/usr/$f" ] || { have_host=0; break; }
  done
  if [ "$have_host" = 1 ]; then
    if patch -p1 -d /usr -F0 -N --dry-run < "$PATCH0004" >/dev/null 2>&1; then
      SRC_OM=/usr
    elif patch -p1 -d /usr -F0 -R --dry-run < "$PATCH0004" >/dev/null 2>&1; then
      for f in "${F[@]}"; do
        mkdir -p "$W/unpatched/$(dirname "$f")"
        cp -p "/usr/$f" "$W/unpatched/$f"
      done
      patch -p1 -d "$W/unpatched" -F0 -s -f --no-backup-if-mismatch -R < "$PATCH0004"
      SRC_OM="$W/unpatched"
    else
      SRC_OM="$BASE_OM"
    fi
  else
    SRC_OM="$BASE_OM"
  fi
fi

# --- 1. the real patch and base, through the real installer, in fake roots ---------------------------------------
mkroot() { # NAME [NO_SUSPEND_FILE]: a fake root holding the packaged files and omarchy-mac's database record
  local r=$W/$1 ns=${2:-} f d
  d=$r/var/lib/pacman/local/omarchy-mac-0.2.3-2; mkdir -p "$d"
  for f in "${F[@]}"; do
    mkdir -p "$r/usr/$(dirname "$f")"
    if [ -n "$ns" ] && [ "$f" = share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf ]; then
      cp -p "$ns" "$r/usr/$f"
    else
      cp -p "$SRC_OM/$f" "$r/usr/$f"
    fi
    echo "./usr/$f time=1.0 size=1 sha256digest=$(sha256sum "$r/usr/$f" | cut -c1-64)"
  done | gzip > "$d/mtree"
  echo "$r"
}

orig=$(mkroot orig); root=$(mkroot patched)
mkdir -p "$W/src"
cp "$here"/patches/omarchy/0004-*.patch "$W/src/"
cp -r "$here"/patches/omarchy/0004-*.base "$W/src/"

out=$(K114S_ROOT=$root K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" 2>&1) && rc=0 || rc=$?
is "overlay: the installer accepts patch 0004 and its .base for omarchy-mac's files" "$rc:$(grep -c ': applied' <<<"$out")" "0:1"
[ "$rc" = 0 ] || { echo "$out" | sed 's/^/     /'; echo "platform-data tests: $pass passed, $fail failed, $skip skipped"; exit 1; }
is "overlay: no .orig or .rej left behind" "$(find "$root/usr" \( -name '*.orig' -o -name '*.rej' \) | wc -l | tr -d ' ')" 0
out=$(K114S_ROOT=$root bash "$root/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1)
is "overlay: a second run finds patch 0004 in place" "$(grep -c 'in place' <<<"$out")" 1
K114S_ROOT=$root K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" --undo >/dev/null 2>&1 || true
is "overlay: --undo gives back the packaged files byte for byte" \
  "$(cd "$root/usr" && sha256sum "${F[@]}" | cut -c1-64 | tr '\n' ' ')" "$(cd "$orig/usr" && sha256sum "${F[@]}" | cut -c1-64 | tr '\n' ' ')"
K114S_ROOT=$root K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" >/dev/null 2>&1   # patched again for the checks below
P=$root/usr; O=$orig/usr

# Post-#229 upstream asahi-audio-no-suspend.conf (restores 5-second idle suspend on AppleJ604,1), as
# omarchy-mac 0.2.14-4 ships it (with the M4 "sound-jack" node-name match).
cat > "$W/ns-229.conf" <<'EOF'
# Keep the Apple Silicon speaker and headphone outputs open between streams.
# PipeWire suspends an idle sink after five seconds, which powers down the
# speaker amplifiers; reopening powers them back up with an audible pop on
# every start and stop of playback.
# Matched by ALSA path because 99-asahi.conf renames the speaker node and hides
# it behind the per-model filter chain. Device 1 is the speaker array and
# device 0 the headphone jack on most AppleJ models (on J604, PCM 0 is
# route-only and the headphone jack is the separate AppleJack card); capture
# nodes still suspend.
# A jack that is a card of its own (the M4 MacBooks, the device tree's
# "sound-jack") is matched by node name instead: its ALSA path is the card index
# where no UCM profile names the card (hw:2 on a J614s), and its outputs are
# named alsa_output.platform-sound-jack.* with or without one.
#
# Exception: on the 14-inch MacBook Pro (M4, J604 / Mac16,1), the TAS2764
# speaker amplifiers carry apple,deferred-shutdown (delaying software shutdown
# by 150 ms so the AOP speaker bus clock finishes cleanly without TDM clock
# faults). Live suspend/resume testing on J604 verified no pop and zero
# amplifier faults while letting the speaker PCM close when idle, so restore
# the normal five-second idle suspend timeout on AppleJ604 while leaving other
# Macs at 0 until tested.
monitor.alsa.rules = [
  {
    matches = [
      { api.alsa.path = "~hw:AppleJ[0-9][0-9][0-9],[01]", media.class = "Audio/Sink" }
      { node.name = "~^alsa_output[.]platform-sound-jack[.]", media.class = "Audio/Sink" }
    ]
    actions = {
      update-props = {
        session.suspend-timeout-seconds = 0
      }
    }
  }
  {
    matches = [
      { api.alsa.path = "hw:AppleJ604,1", media.class = "Audio/Sink" }
    ]
    actions = {
      update-props = {
        session.suspend-timeout-seconds = 5
      }
    }
  }
]
EOF
orig229=$(mkroot orig229 "$W/ns-229.conf"); root229=$(mkroot patched229 "$W/ns-229.conf")
out=$(K114S_ROOT=$root229 K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" 2>&1) && rc=0 || rc=$?
is "overlay (#229): patch 0004 applies cleanly onto post-#229 asahi-audio-no-suspend.conf" "$rc:$(grep -c ': applied$' <<<"$out")" "0:1"
out=$(K114S_ROOT=$root229 bash "$root229/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1)
is "overlay (#229): second run reports in place" "$(grep -c 'in place' <<<"$out")" 1
K114S_ROOT=$root229 K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" --undo >/dev/null 2>&1 || true
is "overlay (#229): --undo restores post-#229 files byte for byte" \
  "$(cd "$root229/usr" && sha256sum "${F[@]}" | cut -c1-64 | tr '\n' ' ')" "$(cd "$orig229/usr" && sha256sum "${F[@]}" | cut -c1-64 | tr '\n' ' ')"
K114S_ROOT=$root229 K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" >/dev/null 2>&1
P229_NS="$root229/usr/share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf"

if command -v git >/dev/null; then
  sed 's/^monitor.alsa.rules = \[/monitor.alsa.rules = [\n  # nearby upstream comment/' "$W/ns-229.conf" > "$W/ns-229-near.conf"
  orig229m=$(mkroot orig229m "$W/ns-229-near.conf"); root229m=$(mkroot patched229m "$W/ns-229-near.conf")
  out=$(K114S_ROOT=$root229m K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" 2>&1) && rc=0 || rc=$?
  is "overlay (#229 nearby edit): patch 0004 applies via three-way merge" "$rc:$(grep -c 'applied by a three-way merge' <<<"$out")" "0:1"
  out=$(K114S_ROOT=$root229m bash "$root229m/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1)
  is "overlay (#229 nearby edit): second run reports in place (merged)" "$(grep -c 'in place (merged' <<<"$out")" 1
  K114S_ROOT=$root229m K114S_OMARCHY_PATCHES_SRC=$W/src bash "$here/linux/omarchy-patches-install" --undo >/dev/null 2>&1 || true
  is "overlay (#229 nearby edit): --undo restores byte for byte" \
    "$(cd "$root229m/usr" && sha256sum "${F[@]}" | cut -c1-64 | tr '\n' ' ')" "$(cd "$orig229m/usr" && sha256sum "${F[@]}" | cut -c1-64 | tr '\n' ' ')"
else
  sk "overlay (#229 nearby edit): git is not installed for three-way merge test"
fi

# --- the K114s names, from this repository's own files ---------------------------------------------------------
dtsi="$here/dts/t6050-k114s-sound.dtsi"
model=$(sed -n 's/^[[:space:]]*model = "\([^"]*\)".*/\1/p' "$dtsi" | head -1)
chassis=$(sed -n 's/^[[:space:]]*apple,chassis-name = "\([^"]*\)".*/\1/p' "$dtsi" | head -1)
card_id="Apple${model##* }"                                    # AppleK114
mic_hpai="Apple${chassis}HPAI"                                  # AppleK114HPAI
mic_std="Apple${chassis}Mic"                                    # AppleK114Mic (#5132)
mic_dsp=$(sed -n 's/.*"node.name": *"\(effect_output[^"]*\)".*/\1/p' "$here/linux/audio/share/mic.json")
mic_cap=$(sed -n 's/.*"node.name": *"\(audio_effect[^"]*\)".*/\1/p' "$here/linux/audio/share/mic.json")
mic_desc=$(sed -n 's/.*"node.description": *"\([^"]*\)".*/\1/p' "$here/linux/audio/share/mic.json" | head -1)
[ "$card_id" = AppleK114 ] && [ "$mic_hpai" = AppleK114HPAI ] && [ "$mic_std" = AppleK114Mic ] &&
  [ "$mic_dsp" = effect_output.k114-mic ] && [ "$mic_cap" = audio_effect.k114-mic ] &&
  [ "$mic_desc" = "MacBook Microphone (Mono)" ] &&
  ok "names: cards $card_id, $mic_hpai, $mic_std, filter nodes $mic_dsp and $mic_cap ('$mic_desc')" ||
  no "names: got '$card_id' '$mic_hpai' '$mic_std' '$mic_dsp' '$mic_cap' '$mic_desc'"
grep -qE '^[[:space:]]*sound \{' "$dtsi" && grep -q 'SectionUseCase\."HiFi"' "$here/linux/audio/ucm2/macaudio-k114.conf" &&
  grep -q 'File "/conf.d/macaudio/cs42l84/HiFi-jack.conf"' "$here/linux/audio/ucm2/macaudio-k114.conf" &&
  grep -q 'File "/conf.d/aop_audio/k114/HiFi.conf"' "$here/linux/audio/ucm2/aop_audio-k114-hpai.conf" &&
  grep -q 'File "/conf.d/aop_audio/k114/HiFi.conf"' "$here/linux/audio/ucm2/aop_audio-k114-mic.conf" &&
  grep -q 'CapturePCM "hw:\${CardId},0"' "$here/linux/audio/ucm2/aop_audio-k114-HiFi.conf" &&
  ok "ucm-repo: /sound node and K114 jack/mic UCM profiles point to cs42l84 HiFi-jack and aop_audio k114 HiFi" ||
  no "ucm-repo: missing /sound node or expected UCM include/CapturePCM"

# --- 2. the upstream display cutout (the shell's own BarModel.js, when it is installed) -------------------------
if [ -f "$R/usr/$CUTOUTS" ]; then
  bm=$R/usr/share/omarchy/shell/plugins/bar/BarModel.js
  if [ -f "$bm" ] && command -v node >/dev/null; then
    cat > "$W/bar.js" <<'EOF'
const B = require(process.argv[2]), fs = require("fs");
const p = B.parseCutouts(fs.readFileSync(process.argv[3], "utf8"));
const floor = (c, w, h, scale, mode, cal, name) => B.notchFloor(c, "top", name || "eDP-1", w / scale, h / scale, scale, mode, cal || 0);
const k114 = { width: 3024, height: 1986, transform: 0 };
const out = [];
out.push(["upstream display-cutouts.json gives the K114s mode a 48 logical px floor at scale 2 (96 rows)", floor(p, 3024, 1986, 2, k114) === 48]);
out.push(["before Hyprland reports a mode (logical size times Qt's ratio)", floor(p, 3024, 1986, 2, null) === 48]);
out.push(["a calibrated [bar] notch-height replaces the derived one on the matching eDP panel", floor(p, 3024, 1986, 2, k114, 44) === 44]);
out.push(["the 14-inch M1 entry is untouched (3024x1964: 32 logical px)", floor(p, 3024, 1964, 2, { width: 3024, height: 1964, transform: 0 }) === 32]);
out.push(["a mode with the notch hidden (3024x1890, a guess) matches no entry: no floor", floor(p, 3024, 1890, 2, { width: 3024, height: 1890, transform: 0 }) === 0]);
out.push(["an external monitor on DP-1 never gets the floor", B.notchFloor(p, "top", "DP-1", 1512, 993, 2, k114, 0) === 0]);
out.push(["a rotated panel has no floor at the top", floor(p, 3024, 1986, 2, { width: 3024, height: 1986, transform: 1 }) === 0]);
for (const [what, good] of out) console.log((good ? "ok   " : "FAIL ") + "display: " + what);
EOF
    while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done \
      < <(node "$W/bar.js" "$bm" "$R/usr/$CUTOUTS" 2>&1 || echo "FAIL display: the test script failed")
  else
    sk "display: node or the shell's BarModel.js is not available here"
  fi
  python3 -I - "$R/usr/$CUTOUTS" <<'EOF' && ok "display: the cutout file is valid JSON and every entry has a top below its height" || no "display: the cutout file is malformed"
import json, sys
for e in json.load(open(sys.argv[1]))["panels"]:
    assert e["connector"] and 0 < e["top"] < e["height"], e
EOF
else
  sk "display: $R/usr/$CUTOUTS is not present here"
fi

# --- 3. the microphone mapper, audio.json, the names, the no-suspend rule ---------------------------------------
python3 -I - "$O/bin/omarchy-audio-asahi-mic-map" "$P/bin/omarchy-audio-asahi-mic-map" "$mic_dsp" > "$W/map.out" 2>&1 <<'EOF' || true
import importlib.machinery, importlib.util, sys
def load(path, name):
    spec = importlib.util.spec_from_loader(name, importlib.machinery.SourceFileLoader(name, path))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
o, p, k = load(sys.argv[1], "mo"), load(sys.argv[2], "mp"), sys.argv[3]
src = lambda *names: [{"name": n} for n in names]
def check(what, cond): print(("ok   " if cond else "FAIL ") + "mapper: " + what)
check("unpatched, %s is not found: the source would stay MONO" % k, o.find_dsp(src("alsa_input.x", k)) is None)
check("patched, %s is found" % k, p.find_dsp(src("alsa_input.x", k)) == k)
check("patched, effect_output.k116-mic is found", p.find_dsp(src("effect_output.k116-mic")) == "effect_output.k116-mic")
check("patched, a jNNN mic is still found", p.find_dsp(src("effect_output.j314-mic")) == "effect_output.j314-mic")
check("patched, non-JK, monitor, capture, and Stage B sgv2.mic.k114 are not taken for the DSP",
      p.find_dsp(src("alsa_input.platform-sound.RawMics", "audio_effect.k114-mic", "effect_output.k114-convolver",
                     "effect_output.mini-mic", "effect_output.x114-mic", "effect_output.k114-mic.monitor", "sgv2.mic.k114")) is None)
EOF
while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done < "$W/map.out"
grep -q '^ok' "$W/map.out" || { no "mapper: the checks did not run"; sed 's/^/     /' "$W/map.out" | head -5; }

# WirePlumber's in-daemon loopback (omarchy-mac 0.2.14-4+) picks the DSP source by its own Lua pattern.
LUA=share/wireplumber/scripts/node/omarchy-asahi-mic.lua
if command -v lua >/dev/null; then
  luac -p "$P/$LUA" && ok "lua mapper: the patched script parses" || no "lua mapper: the patched script does not parse"
  lua_pat() { sed -n 's/.*name:match ("\(\^effect_output[^"]*\)").*/\1/p' "$1" | head -1; }
  cat > "$W/m.lua" <<'EOF'
local o, p, k = arg[1], arg[2], arg[3]
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. "lua mapper: " .. what) end
check("unpatched, " .. k .. " is not taken for the DSP", k:match(o) == nil)
check("patched, " .. k .. " and effect_output.k116-mic are taken for the DSP", k:match(p) ~= nil and ("effect_output.k116-mic"):match(p) ~= nil)
check("patched, a jNNN mic is still taken", ("effect_output.j314-mic"):match(p) ~= nil)
local others = { "audio_effect.k114-mic", "effect_output.k114-convolver", "effect_output.mini-mic",
  "effect_output.x114-mic", "effect_output.k114-mic.monitor", "sgv2.mic.k114" }
local none = true
for _, n in ipairs(others) do if n:match(p) then none = false end end
check("patched, non-JK, monitor, capture, and Stage B sgv2.mic.k114 are not taken", none)
EOF
  while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done \
    < <(lua "$W/m.lua" "$(lua_pat "$O/$LUA")" "$(lua_pat "$P/$LUA")" "$mic_dsp" 2>&1 || echo "FAIL lua mapper: the test script failed")
else
  grep -Fq 'name:match ("^effect_output%.[jk]%d+%-mic$")' "$P/$LUA" &&
    ok "lua mapper: the patched pattern is [jk] (lua is not installed: text check only)" ||
    no "lua mapper: the patched pattern is not [jk]"
fi

# Whole-name audio.json replica test (runs everywhere, matching AudioNodesModel.js full-name semantics).
python3 -I - "$O/share/omarchy-platform/audio.json" "$P/share/omarchy-platform/audio.json" "$mic_dsp" "$mic_cap" > "$W/aj.out" 2>&1 <<'EOF' || true
import json, re, sys
o, p = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
dsp, cap = sys.argv[3:5]
def hides(hints, name, present):
    if any(re.fullmatch(pat, name) for pat in hints.get("hidden", [])):
        return True
    for r in hints.get("replaced", []):
        if re.fullmatch(r["node"], name) and r["by"] in present:
            return True
    return False
def check(what, cond): print(("ok   " if cond else "FAIL ") + "audio.json: " + what)
all_nodes = [dsp, cap, "omarchy_asahi_mic", "alsa_input.platform-sound.RawMics", "alsa_input.platform-sound.HiFi__Headset__source", "sgv2.voicing.k114", "sgv2.mic.k114"]
check("unpatched, raw capture %s stays shown" % cap, not hides(o, cap, all_nodes))
check("unpatched, mono %s stays listed next to omarchy_asahi_mic" % dsp, not hides(o, dsp, all_nodes))
check("patched, raw capture %s and k116 are hidden" % cap, hides(p, cap, all_nodes) and hides(p, "audio_effect.k116-mic", ["audio_effect.k116-mic"]))
check("patched, mono %s and k116 are replaced when omarchy_asahi_mic exists" % dsp,
      hides(p, dsp, all_nodes) and hides(p, "effect_output.k116-mic", ["effect_output.k116-mic", "omarchy_asahi_mic"]))
check("patched, mono %s stays shown when omarchy_asahi_mic is absent" % dsp, not hides(p, dsp, [dsp, cap]))
check("patched, non-JK x114 nodes stay untouched", not hides(p, "audio_effect.x114-mic", all_nodes) and not hides(p, "effect_output.x114-mic", ["effect_output.x114-mic", "omarchy_asahi_mic"]))
check("patched, j314 mic is still handled", hides(p, "audio_effect.j314-mic", all_nodes) and hides(p, "effect_output.j314-mic", ["effect_output.j314-mic", "omarchy_asahi_mic"]))
check("patched, RawMics is hidden while omarchy_asahi_mic, headset, and Stage B sgv2.* stay shown",
      hides(p, "alsa_input.platform-sound.RawMics", all_nodes)
      and not hides(p, "omarchy_asahi_mic", all_nodes)
      and not hides(p, "alsa_input.platform-sound.HiFi__Headset__source", all_nodes)
      and not hides(p, "sgv2.voicing.k114", all_nodes)
      and not hides(p, "sgv2.mic.k114", all_nodes))
EOF
while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done < "$W/aj.out"
grep -q '^ok' "$W/aj.out" || { no "audio.json: the Python checks did not run"; sed 's/^/     /' "$W/aj.out" | head -5; }

am=$R/usr/share/omarchy/shell/Commons/AudioNodesModel.js
if [ -f "$am" ] && command -v node >/dev/null; then
  cat > "$W/audio.js" <<'EOF'
const A = require(process.argv[2]), fs = require("fs");
const hints = f => A.parsePlatformAudio(fs.readFileSync(f, "utf8"));
const [o, p] = [hints(process.argv[3]), hints(process.argv[4])], dsp = process.argv[5], cap = process.argv[6];
const all = [dsp, cap, "effect_output.k116-mic", "audio_effect.k116-mic", "effect_output.x114-mic", "audio_effect.x114-mic", "omarchy_asahi_mic", "alsa_input.platform-sound.RawMics", "alsa_input.platform-sound.HiFi__Headset__source", "sgv2.voicing.k114", "sgv2.mic.k114"];
const out = [];
out.push(["shell: unpatched, the raw capture node " + cap + " stays in the device list", !A.platformHidesNode(cap, o, all)]);
out.push(["shell: unpatched, the mono " + dsp + " stays listed next to the stereo source", !A.platformHidesNode(dsp, o, all)]);
out.push(["shell: patched, " + cap + " and k116 capture are hidden", A.platformHidesNode(cap, p, all) && A.platformHidesNode("audio_effect.k116-mic", p, all)]);
out.push(["shell: patched, " + dsp + " and k116 are replaced by omarchy_asahi_mic once that exists", A.platformHidesNode(dsp, p, all) && A.platformHidesNode("effect_output.k116-mic", p, all)]);
out.push(["shell: patched, " + dsp + " stays listed while the stereo source does not exist (no dead end)", !A.platformHidesNode(dsp, p, [dsp, cap])]);
out.push(["shell: patched, x114 negative, stereo source, headset mic, and Stage B sgv2.* stay listed", !A.platformHidesNode("effect_output.x114-mic", p, all) && !A.platformHidesNode("audio_effect.x114-mic", p, all) && !A.platformHidesNode("omarchy_asahi_mic", p, all) && !A.platformHidesNode("alsa_input.platform-sound.HiFi__Headset__source", p, all) && !A.platformHidesNode("sgv2.voicing.k114", p, all) && !A.platformHidesNode("sgv2.mic.k114", p, all)]);
out.push(["shell: patched, the raw array RawMics is hidden (it was, with or without the patch)", A.platformHidesNode("alsa_input.platform-sound.RawMics", p, all)]);
out.push(["shell: patched, a jNNN mic is still handled", A.platformHidesNode("audio_effect.j314-mic", p, all) && A.platformHidesNode("effect_output.j314-mic", p, ["effect_output.j314-mic", "omarchy_asahi_mic"])]);
for (const [what, good] of out) console.log((good ? "ok   " : "FAIL ") + "audio.json: " + what);
EOF
  while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done \
    < <(node "$W/audio.js" "$am" "$O/share/omarchy-platform/audio.json" "$P/share/omarchy-platform/audio.json" "$mic_dsp" "$mic_cap" 2>&1 || echo "FAIL audio.json: the test script failed")
else
  sk "audio.json: node or the shell's AudioNodesModel.js is not available here"
fi

# Rules: parsed by spa-json-dump when present, or a strict Python SPA-JSON parser in CI; "~" is an unanchored regex search.
parse_spa() {
  if command -v spa-json-dump >/dev/null; then
    spa-json-dump "$1" > "$2"
  else
    python3 -I - "$1" "$2" <<'PY'
import json, re, sys
from pathlib import Path
text = Path(sys.argv[1]).read_text(encoding="utf-8")
TOKEN_RE = re.compile(
    r'\s+|\#[^\n]*|(?P<lbrace>\{)|(?P<rbrace>\})|(?P<lbrack>\[)|(?P<rbrack>\])|(?P<eq>[=:])|(?P<comma>,)|(?P<string>"(?:\\.|[^"\\])*")|(?P<bare>[^\s#\{\}\[\]=:,]+)',
    re.VERBOSE,
)
tokens, pos = [], 0
while pos < len(text):
    m = TOKEN_RE.match(text, pos)
    if not m:
        raise AssertionError(f"unexpected SPA-JSON syntax at {pos}: {text[pos:pos+30]!r}")
    pos = m.end()
    if m.lastgroup:
        tokens.append((m.lastgroup, m.group(m.lastgroup)))
idx = 0
def peek(): return tokens[idx] if idx < len(tokens) else (None, None)
def take(exp=None):
    global idx
    k, v = peek()
    if exp and k != exp:
        raise AssertionError(f"expected {exp}, got {k} ({v!r}) at token {idx}")
    idx += 1
    return k, v
def parse_val():
    k, v = peek()
    if k == "lbrace": return parse_obj()
    if k == "lbrack": return parse_arr()
    if k == "string":
        take("string")
        return json.loads(v)
    if k == "bare":
        take("bare")
        if v == "true": return True
        if v == "false": return False
        if re.fullmatch(r"-?[0-9]+", v): return int(v)
        return v
    raise AssertionError(f"unexpected token {k} ({v!r})")
def parse_arr():
    take("lbrack")
    items = []
    while True:
        while peek()[0] == "comma": take("comma")
        if peek()[0] == "rbrack":
            take("rbrack")
            return items
        items.append(parse_val())
def parse_obj(top=False):
    if not top: take("lbrace")
    obj = {}
    while True:
        while peek()[0] == "comma": take("comma")
        k, v = peek()
        if top and k is None: return obj
        if not top and k == "rbrace":
            take("rbrace")
            return obj
        if k == "string":
            take("string"); key = json.loads(v)
        elif k == "bare":
            take("bare"); key = v
        else:
            raise AssertionError(f"expected key, got {k} ({v!r})")
        take("eq")
        obj[key] = parse_val()
doc = parse_obj(top=True)
assert idx == len(tokens), "trailing SPA-JSON tokens"
Path(sys.argv[2]).write_text(json.dumps(doc), encoding="utf-8")
PY
  fi
}

command -v spa-json-dump >/dev/null || sk "rules: spa-json-dump is not installed here (using Python SPA-JSON parser for rule matching)"
parse_ok=1
parse_spa "$O/share/pipewire/pipewire.conf.d/asahi-device-names.conf" "$W/names-o.json" &&
parse_spa "$P/share/pipewire/pipewire.conf.d/asahi-device-names.conf" "$W/names.json" &&
parse_spa "$O/share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf" "$W/ns-o.json" &&
parse_spa "$P/share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf" "$W/ns-p.json" &&
parse_spa "$P229_NS" "$W/ns-p229.json" &&
parse_spa "$here/linux/audio/wireplumber/82-k114-audio.conf" "$W/82.json" || parse_ok=0
if [ -f "$R/usr/share/wireplumber/wireplumber.conf.d/asahi-headset-mic.conf" ]; then
  parse_spa "$R/usr/share/wireplumber/wireplumber.conf.d/asahi-headset-mic.conf" "$W/hs.json" || parse_ok=0
fi
[ "$parse_ok" = 1 ] && ok "rules: all PipeWire and WirePlumber rule files parse cleanly" || no "rules: a rule file does not parse"

python3 -I - "$W" "$card_id" "$mic_dsp" "$mic_cap" "$mic_desc" "$mic_hpai" "$mic_std" > "$W/rules.out" 2>&1 <<'EOF' || true
import json, re, sys
w, card, dsp, cap, mdesc, mhpai, mstd = sys.argv[1:8]
L = lambda n: json.load(open("%s/%s.json" % (w, n)))
def hit(value, pattern): return bool(re.search(pattern[1:], str(value))) if str(pattern).startswith("~") else str(value) == str(pattern)
def match(matches, props):  # a rule matches when any entry of matches has every key matching
    return any(all(k in props and hit(props[k], v) for k, v in m.items()) for m in matches)
def eval_rules(rule_list, initial_props):
    props = dict(initial_props)
    for r in rule_list:
        if match(r["matches"], props):
            props.update(r.get("actions", {}).get("update-props", {}))
    return props
def acts(rule): return rule["actions"].get("update-props", {})
def check(what, cond): print(("ok   " if cond else "FAIL ") + what)

names_o = L("names-o")["node.rules"]
names = L("names")["node.rules"]
desc = lambda rules, n: [acts(r)["node.description"] for r in rules if match(r["matches"], {"node.name": n})]

check("names: unpatched misses %s" % dsp, desc(names_o, dsp) == [])
check("names: patched names %s and k116 '%s' (matches mic.json)" % (dsp, mdesc),
      desc(names, dsp) == [mdesc] and desc(names, "effect_output.k116-mic") == [mdesc])
check("names: a jNNN mic is still named '%s'" % mdesc, desc(names, "effect_output.j314-mic") == [mdesc])
check("names: the capture side %s, x114, monitor, omarchy_asahi_mic, and Stage B sgv2.* are not renamed" % cap,
      all(desc(names, n) == [] for n in (cap, "effect_output.x114-mic", "effect_output.k114-mic.monitor", "omarchy_asahi_mic", "sgv2.voicing.k114", "sgv2.mic.k114")))
check("names: the headphone and headset nodes the jack verb makes are named",
      desc(names, "alsa_output.platform-sound.HiFi__Headphones__sink") == ["Headphones"]
      and desc(names, "alsa_input.platform-sound.HiFi__Headset__source") == ["Headset Microphone"])

sink = {"api.alsa.path": "hw:%s,0" % card, "media.class": "Audio/Sink"}
k116_sink = {"api.alsa.path": "hw:AppleK116,0", "media.class": "Audio/Sink"}
j314_sink = {"api.alsa.path": "hw:AppleJ314,0", "media.class": "Audio/Sink"}
j604_spk = {"api.alsa.path": "hw:AppleJ604,1", "media.class": "Audio/Sink"}
x114_sink = {"api.alsa.path": "hw:AppleX114,0", "media.class": "Audio/Sink"}
src = {"api.alsa.path": "hw:%s,0" % card, "media.class": "Audio/Source"}
mic_hpai_src = {"api.alsa.path": "hw:%s,0" % mhpai, "media.class": "Audio/Source"}
mic_std_src = {"api.alsa.path": "hw:%s,0" % mstd, "media.class": "Audio/Source"}
mic_lpai_src = {"api.alsa.path": "hw:%s,1" % mstd, "media.class": "Audio/Source"}

ns_o = L("ns-o")["monitor.alsa.rules"]
ns_p = L("ns-p")["monitor.alsa.rules"]
ns_p229 = L("ns-p229")["monitor.alsa.rules"]

check("no-suspend: unpatched, the packaged rule misses hw:%s,0" % card, "session.suspend-timeout-seconds" not in eval_rules(ns_o, sink))
check("no-suspend: patched, the packaged rule keeps hw:%s,0, AppleK116,0 and J-boards at 0" % card,
      eval_rules(ns_p, sink).get("session.suspend-timeout-seconds") == 0
      and eval_rules(ns_p, k116_sink).get("session.suspend-timeout-seconds") == 0
      and eval_rules(ns_p, j314_sink).get("session.suspend-timeout-seconds") == 0)
check("no-suspend: patched, capture nodes, mic cards (%s/%s) and non-JK AppleX114 stay untouched" % (mhpai, mstd),
      all("session.suspend-timeout-seconds" not in eval_rules(ns_p, p) for p in (src, mic_hpai_src, mic_std_src, mic_lpai_src, x114_sink)))
check("no-suspend (#229): patched post-#229 keeps hw:AppleK114,0/K116/J314 at 0 and restores hw:AppleJ604,1 to 5",
      eval_rules(ns_p229, sink).get("session.suspend-timeout-seconds") == 0
      and eval_rules(ns_p229, k116_sink).get("session.suspend-timeout-seconds") == 0
      and eval_rules(ns_p229, j314_sink).get("session.suspend-timeout-seconds") == 0
      and eval_rules(ns_p229, j604_spk).get("session.suspend-timeout-seconds") == 5
      and all("session.suspend-timeout-seconds" not in eval_rules(ns_p229, p) for p in (src, mic_hpai_src, mic_std_src, x114_sink)))

r82 = L("82")["monitor.alsa.rules"]
check("no-suspend: 82-k114-audio.conf agrees on hw:%s,0 (0 s) and keeps capture suspending" % card,
      eval_rules(r82, sink).get("session.suspend-timeout-seconds") == 0
      and all("session.suspend-timeout-seconds" not in eval_rules(r82, p) for p in (src, mic_hpai_src, mic_std_src)))
check("no-suspend: 82-k114-audio.conf disables unused hw:%s,1/2 and hw:%s,1 PCMs" % (card, mstd),
      all(eval_rules(r82, {"api.alsa.path": p}).get("node.disabled") is True
          for p in ("hw:%s,1" % card, "hw:%s,2" % card, "hw:%s,1" % mstd)))
EOF
while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done < "$W/rules.out"
grep -q '^ok' "$W/rules.out" || { no "rules: the checks did not run"; sed 's/^/     /' "$W/rules.out" | head -5; }

# --- 4. UCM virtual-card verification for K114 mic cards and (when packaged) jack verb -------------------------
ucm_conf=$R/usr/share/alsa/ucm2/ucm.conf
if command -v alsaucm >/dev/null && [ -f "$ucm_conf" ]; then
  U=$W/ucm2; mkdir -p "$U/conf.virt.d" "$U/conf.d/aop_audio/k114"
  cp "$ucm_conf" "$U/"; cp -r "$R/usr/share/alsa/ucm2/lib" "$U/" 2>/dev/null || true
  for pair in "k114hpai:$mic_hpai:aop_audio-k114-hpai.conf" "k114stdmic:$mic_std:aop_audio-k114-mic.conf"; do
    IFS=: read -r vname cid cfile <<<"$pair"
    sed "s/\${CardId}/$cid/g" "$here/linux/audio/ucm2/aop_audio-k114-HiFi.conf" > "$U/conf.d/aop_audio/k114/HiFi.conf"
    cp "$here/linux/audio/ucm2/$cfile" "$U/conf.virt.d/$vname.conf"
    mdevs=$(ALSA_CONFIG_UCM2=$U alsaucm -c "$vname" list _devices/HiFi 2>/dev/null | sed -n 's/^ *[0-9]*: //p' | grep -v ' ' || true)
    mpcm=$(ALSA_CONFIG_UCM2=$U alsaucm -c "$vname" get CapturePCM/Mic/HiFi 2>/dev/null || true)
    [ "$mdevs" = Mic ] && grep -qE "(=|_ucm[0-9]+\.)hw:$cid,0$" <<<"$mpcm" &&
      ok "ucm ($cid): virtual card lists device Mic on hw:$cid,0" ||
      no "ucm ($cid): got devs='$mdevs' pcm='$mpcm', want 'Mic' and 'hw:$cid,0'"
  done

  ucm=$R/usr/share/alsa/ucm2/conf.d/macaudio/cs42l84/HiFi-jack.conf
  if [ -f "$ucm" ] && [ -f "$W/hs.json" ]; then
    # alsaucm opens a virtual card (conf.virt.d) with no sound hardware. ${CardId} is not defined without a
    # card, so the verb file is copied with the K114s card id put in. The verb is the one the packaged jack
    # profile includes; the card file is this repository's.
    mkdir -p "$U/conf.d/macaudio/cs42l84"
    # Since alsa-ucm-conf-aurora 10.aurora5 the verb tests ControlExists 'Speaker Playback Mux', which a virtual
    # card cannot answer: take the branch a K114 card (which has that mux) takes.
    sed -e "s/\${CardId}/$card_id/g" -e 's/^\([[:space:]]*\)Type ControlExists$/\1Type String\n\1String1 "k114"\n\1String2 "k114"/' \
      -e "/^[[:space:]]*Control \"name='Speaker Playback Mux'\"$/d" "$ucm" > "$U/conf.d/macaudio/cs42l84/HiFi-jack.conf"
    cp "$here/linux/audio/ucm2/macaudio-k114.conf" "$U/conf.virt.d/k114jack.conf"
    devs=$(ALSA_CONFIG_UCM2=$U alsaucm -c k114jack list _devices/HiFi 2>/dev/null | sed -n 's/^ *[0-9]*: //p' | grep -v ' ' || true)
    # The ACP names a UCM node alsa_<output|input>.<card device name>.<verb>__<device>__<sink|source>; the card's
    # device name is platform-<DT node name> (the K114s card node is /sound).
    grep -qE '^	sound \{' "$dtsi" && node_name=sound || node_name=
    is "headset: the jack verb has the devices Headphones and Headset" "$(echo $devs)" "Headphones Headset"
    is "headset: the card's device tree node is /sound (so the card is platform-sound)" "$node_name" sound
    src_name="alsa_input.platform-$node_name.HiFi__Headset__source"
    snk_name="alsa_output.platform-$node_name.HiFi__Headphones__sink"
    ALSA_CONFIG_UCM2=$U alsaucm -c k114jack get CapturePCM/Headset/HiFi 2>/dev/null | grep -q "hw:$card_id,0" &&
      ok "headset: the Headset capture is PCM 0 of $card_id" || no "headset: the Headset capture is not hw:$card_id,0"
    python3 -I - "$W/hs.json" "$W/names.json" "$src_name" "$snk_name" > "$W/hs.out" 2>&1 <<'EOF' || true
import json, sys
hs, names = json.load(open(sys.argv[1]))["monitor.alsa.rules"], json.load(open(sys.argv[2]))["node.rules"]
src, snk = sys.argv[3:5]
def check(what, cond): print(("ok   " if cond else "FAIL ") + "headset: " + what)
m = [r for r in hs if {"node.name": src} in r["matches"]]
check("asahi-headset-mic.conf matches the node name the K114s jack verb makes (%s)" % src, len(m) == 1 and m[0]["actions"]["update-props"] == {"priority.session": 1})
check("it does not match the headphone sink or a name with another card", not any({"node.name": n} in r["matches"] for r in hs for n in (snk, "alsa_input.platform-sound.RawMics")))
check("the device-names rules match the same two node names", any({"node.name": src} in r["matches"] for r in names) and any({"node.name": snk} in r["matches"] for r in names))
EOF
    while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done < "$W/hs.out"
    grep -q '^ok' "$W/hs.out" || { no "headset: the checks did not run"; sed 's/^/     /' "$W/hs.out" | head -5; }
  else
    sk "headset: alsa-ucm-conf-aurora's HiFi-jack.conf or asahi-headset-mic.conf is not available here"
  fi
else
  sk "ucm: alsaucm or /usr/share/alsa/ucm2/ucm.conf is not available here"
fi

echo "platform-data tests: $pass passed, $fail failed, $skip skipped"
[ "$fail" = 0 ]
