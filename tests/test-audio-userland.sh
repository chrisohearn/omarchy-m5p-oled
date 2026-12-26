#!/bin/bash
# The sound files in linux/audio: what the WirePlumber rules do to the loudspeaker, headphone and
# microphone devices, and where the installer puts the speaker guard. Fake folders only; nothing is played.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
A=$PWD/linux/audio
W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok() { # WHAT COMMAND...
  local what=$1; shift
  if "$@" > "$W/out" 2>&1; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $what"; sed 's/^/     /' "$W/out"; fi
}

# --- the WirePlumber rules --------------------------------------------------------------------------------
cat > "$W/rules.py" <<'EOF2'
import re, sys

def parse(text):
    """The relaxed JSON of PipeWire: key = value, no commas, # comments."""
    tokens = re.findall(r'"[^"]*"|[\[\]{}=]|[^\s\[\]{}=,"]+', re.sub(r'(?m)^\s*#.*$', '', text))
    def value():
        t = tokens.pop(0)
        if t == '[':
            out = []
            while tokens[0] != ']': out.append(value())
            tokens.pop(0); return out
        if t == '{':
            out = pairs('}'); tokens.pop(0); return out
        return t[1:-1] if t[0] == '"' else {'true': True, 'false': False}.get(t, t)
    def pairs(end=None):
        out = {}
        while tokens and tokens[0] != end:
            key = tokens.pop(0)
            assert tokens.pop(0) == '=', key
            assert key not in out, key
            out[key] = value()
        return out
    return pairs()

conf = parse(open(sys.argv[1]).read())
rules = conf['monitor.alsa.rules']

def hit(want, have):
    return bool(re.search(want[1:], have)) if want.startswith('~') else want == have

def props(**device):
    """What the rules set on a device or node with these properties."""
    device = {k.replace('_', '.'): v for k, v in device.items()}
    out = {}
    for rule in rules:
        if any(all(k in device and hit(v, device[k]) for k, v in m.items()) for m in rule['matches']):
            out.update(rule['actions']['update-props'])
    return out

bad = 0
def check(what, cond):
    global bad
    if not cond: bad += 1; print(what)

check('the file does more than set rules, such as add a sound filter', set(conf) == {'monitor.alsa.rules'})
card = dict(device_name='alsa_card.platform-sound', api_alsa_card_name='MacBook Pro K114')
check('the K114 card may still get a pro-audio profile, which opens the raw speaker PCMs',
      props(**card).get('api.acp.disable-pro-audio') is True)
check('the pro-audio rule also hits another card',
      props(**{**card, 'api_alsa_card_name': 'USB Audio'}) == {})
for n in '12':
    check(f'raw PCM {n} (loudspeakers) may become a node of a card profile',
          props(api_alsa_path=f'hw:AppleK114,{n}').get('node.disabled') is True)
    check(f'raw PCM {n} (loudspeakers) may become a pro-audio node',
          props(alsa_id='AppleK114', alsa_device=n).get('node.disabled') is True)
jack = props(api_alsa_path='hw:AppleK114,0', alsa_id='AppleK114', alsa_device='0', media_class='Audio/Sink')
check('the headphone output is not only kept open', jack == {'session.suspend-timeout-seconds': '0'})
check('the headset microphone is changed',
      props(api_alsa_path='hw:AppleK114,0', alsa_id='AppleK114', alsa_device='0', media_class='Audio/Source') == {})
check('the low-power microphone may become a node',
      props(api_alsa_path='hw:AppleK114Mic,1').get('node.disabled') is True)
sys.exit(bad > 0)
EOF2
ok "WirePlumber rules" python3 -I "$W/rules.py" "$A/wireplumber/82-k114-audio.conf"
grep -v 'disable-pro-audio' "$A/wireplumber/82-k114-audio.conf" > "$W/weak.conf"
ok "WirePlumber rules: a copy without the pro-audio rule is caught" \
  sh -c '! python3 -I "$1" "$2"' sh "$W/rules.py" "$W/weak.conf"

# A k114.conf from another model would arm the old speaker daemon on this Mac.
ok "linux/audio ships no speaker profile and no udev rule" \
  sh -c 'test -z "$(find "$1" -name k114.conf -o -name "*.rules")"' sh "$A"

# --- the installer in a fake root -------------------------------------------------------------------------
# The fake root looks like the Mac today: a device tree with loudspeakers and the owner's marker.
R=$W/root; T=$R/proc/device-tree; M=$R/etc/omarchy-k114s/speaker-qualification
mkdir -p "$T/sound/dai-link@0" "$T/sound/dai-link@1" "$T/speaker" "$T/aop-audio" "$(dirname "$M")"
printf 'apple,k114-macaudio\0apple,macaudio\0' > "$T/sound/compatible"
printf 'Speaker\0' > "$T/sound/dai-link@1/link-name"
printf 'ti,sn012776\0' > "$T/speaker/compatible"
printf 'cout\0cin\0spkr\0sense\0' > "$T/aop-audio/dma-names"
printf 'apple,k114s\0apple,t6050\0' > "$W/k114s"; printf 'apple,j714s\0apple,t6050\0' > "$W/j714s"
inst() { K114S_ROOT="$R" K114S_DT_COMPATIBLE="$W/${MAC:-k114s}" bash "$A/install-audio.sh" "$@"; }
refused() { ! "$@"; }
MAC=j714s ok "installer: refuses another Mac" refused inst
ok "installer: wrote nothing on another Mac" test ! -e "$R/etc/systemd"
ok "installer: --check fails before an install" refused inst --check
ok "installer: says that the loudspeakers stay off without the owner's marker" sh -c 'grep -q "loudspeakers stay off"' < <(inst 2>&1)
ok "installer: never creates the owner's marker" test ! -e "$M"
: > "$M"
ok "installer: runs on a Mac with loudspeakers" inst
ok "installer: puts no condition on WirePlumber, which would end all sound" test ! -e "$R/etc/systemd/user/wireplumber.service.d"
guards=$(cd "$R" && find . -name 99-k114s-speaker-guard.conf | LC_ALL=C sort)
ok "installer: guards every unit that can drive the loudspeakers" diff - <(cat <<'EOF2'
./etc/systemd/system/aurora-speaker-upgrade.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2-provision.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2-seat.path.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2-seat.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2-selfcheck.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2-sleep.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2-switchtest.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd-v2.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakerguardd.service.d/99-k114s-speaker-guard.conf
./etc/systemd/system/speakersafetyd.service.d/99-k114s-speaker-guard.conf
./etc/systemd/user/speakerguardd-v2-graph.service.d/99-k114s-speaker-guard.conf
./etc/systemd/user/speakerguardd-v2-session.service.d/99-k114s-speaker-guard.conf
EOF2
) <<< "$guards"
ok "the guard asks for the owner's marker" \
  grep -qx 'ConditionPathExists=/etc/omarchy-k114s/speaker-qualification' "$A/systemd/99-k114s-speaker-guard.conf"
ok "installer: puts the WirePlumber rules in place" \
  cmp "$A/wireplumber/82-k114-audio.conf" "$R/etc/wireplumber/wireplumber.conf.d/82-k114-audio.conf"
ok "installer: --check passes after an install" inst --check
G=$R/etc/systemd/system/speakerguardd-v2.service.d/99-k114s-speaker-guard.conf
echo >> "$G"
ok "installer: --check notices a changed guard" refused inst --check
ok "installer: a second run" inst
ok "installer: repairs a changed guard" cmp "$A/systemd/99-k114s-speaker-guard.conf" "$G"
rm "$G"
ok "installer: --check notices a missing guard" refused inst --check

echo "sound files: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
