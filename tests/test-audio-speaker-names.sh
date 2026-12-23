#!/bin/bash
# Replica test for #36 (speaker DSP graph and PipeWire speaker node names). Nothing here is hardware
# proof, nothing is installed, no root and no sound device: it reads files in this repository.
#
#   bash tests/test-audio-speaker-names.sh
#
# What it pins (details and evidence labels in docs/r3-audio-speaker-graph.md):
#   1. audio.json (omarchy-mac's public base, patches/omarchy/0004-*.base, plus patch 0004) hides the
#      asahi-audio speaker nodes of M1/M2 Macs (RawSpeakers, j<N>/mini/studio-convolver) and shows the
#      K114s's live default sink, sgv2.voicing.k114 (the sink speakerguardd v2 makes);
#   2. a speaker graph named in the asahi-audio way for a K board (effect_output.k114-convolver) would
#      NOT be hidden, because the pattern says j<N> only: the reason this repository ships no such graph;
#   3. no file of linux/audio, nor its installer, ships or mentions a speaker graph, convolver or raw
#      speaker node: the loudspeaker DSP on this Mac is speakerguardd v2's, derived from the Mac's own AID49
#      tuning, and a second graph in series would be a second, unprotected DSP.
#   K114S_NODE_LIST=FILE (one PipeWire node.name per line, e.g. from `pw-dump` on the Mac) adds a
#   note per name: hidden or shown by the patched audio.json. Notes, never failures.
# Tools: python3, GNU patch (a missing tool skips the step that needs it).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d "${TMPDIR:-/tmp}/k114sn.XXXXXX") || exit 1; trap 'rm -rf "$W"' EXIT
pass=0; fail=0; skip=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
sk() { echo "skip $1"; skip=$((skip+1)); }

base=$here/patches/omarchy/0004-omarchy-mac-k-board-audio-names.base
patchf=$here/patches/omarchy/0004-omarchy-mac-k-board-audio-names.patch
aj=share/omarchy-platform/audio.json
[ -f "$base/$aj" ] && [ -f "$patchf" ] || { no "audio.json: the pinned base or patch 0004 is missing"; if [ -n "${K114S_NODE_LIST:-}" ] && [ -n "$patched" ]; then
  python3 -I - "$patched" "$K114S_NODE_LIST" <<'EOF3'
import json, re, sys
pats = json.load(open(sys.argv[1])).get("hidden", [])
for n in (l.strip() for l in open(sys.argv[2])):
    if n: print("note %-50s %s" % (n, "hidden" if any(re.fullmatch(p, n) for p in pats) else "shown"))
EOF3
fi

echo "audio speaker-name tests: $pass passed, $fail failed, $skip skipped"; exit 1; }

# --- 1. and 2. audio.json against speaker node names ------------------------------------------------------
mkdir -p "$W/patched"; cp -r "$base/." "$W/patched/"
if command -v patch >/dev/null && patch -s -p1 -d "$W/patched" --no-backup-if-mismatch < "$patchf" >/dev/null 2>&1; then
  patched=$W/patched/$aj
else
  patched=; sk "audio.json: GNU patch is missing or patch 0004 does not apply: the patched file is not checked"
fi
python3 -I - "$base/$aj" "$patched" > "$W/out" 2>&1 <<'EOF2' || true
import json, re, sys
# The shell's AudioNodesModel.js reads "hidden" as whole-name patterns: ^(?:pattern)$.
def hides(path, name):
    return any(re.fullmatch(p, name) for p in json.load(open(path)).get("hidden", []))
def check(what, cond): print(("ok   " if cond else "FAIL ") + "audio.json: " + what)
files = [("unpatched", sys.argv[1])] + ([("patched", sys.argv[2])] if sys.argv[2] else [])
for label, f in files:
    for n in ("alsa_output.platform-sound.RawSpeakers", "effect_output.j314-convolver",
              "effect_output.j416-convolver", "effect_output.mini-convolver", "effect_output.studio-convolver"):
        check("%s, the M1/M2 speaker node %s is hidden" % (label, n), hides(f, n))
    check("%s, the K114s's live default sink sgv2.voicing.k114 is shown (no pattern matches it)" % label,
          not hides(f, "sgv2.voicing.k114"))
    for n in ("effect_output.k114-convolver", "effect_output.k114s-convolver"):
        check("%s, a K-board node %s would be LISTED, not hidden: the convolver pattern is j<N> only" % (label, n),
              not hides(f, n))
EOF2
if grep -q '^ok' "$W/out"; then
  while IFS= read -r l; do case "$l" in ok\ *) ok "${l#ok   }" ;; FAIL\ *) no "${l#FAIL }" ;; esac; done < "$W/out"
else
  no "audio.json: the name checks did not run"; sed 's/^/     /' "$W/out" | head -5
fi

# --- 3. no speaker graph in the user-space files ----------------------------------------------------------
if grep -rnEi 'RawSpeakers|convolver|crossover|bankstown|speaker[-_]?graph|SectionDevice\."Speaker' \
     "$here/linux/audio" --include='*.conf' --include='*.json' --include='install-audio.sh' > "$W/spk" 2>/dev/null; then
  no "speakers: a user-space file or the installer names a speaker graph, convolver or raw speaker node"; sed 's/^/     /' "$W/spk"
else
  ok "speakers: no file of linux/audio and not its installer names a speaker graph, convolver or raw speaker node"
fi
[ -z "$(find "$here/linux/audio" \( -iname '*speaker*.json' -o -iname '*convolver*' -o -iname '*crossover*' \) -not -name 'speaker-readiness.sh')" ] &&
  ok "speakers: no speaker graph file is shipped" || no "speakers: a speaker graph file is shipped"

if [ -n "${K114S_NODE_LIST:-}" ] && [ -n "$patched" ]; then
  python3 -I - "$patched" "$K114S_NODE_LIST" <<'EOF3'
import json, re, sys
pats = json.load(open(sys.argv[1])).get("hidden", [])
for n in (l.strip() for l in open(sys.argv[2])):
    if n: print("note %-50s %s" % (n, "hidden" if any(re.fullmatch(p, n) for p in pats) else "shown"))
EOF3
fi

echo "audio speaker-name tests: $pass passed, $fail failed, $skip skipped"
[ "$fail" = 0 ]
