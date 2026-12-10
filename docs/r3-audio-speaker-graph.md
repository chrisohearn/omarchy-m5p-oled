# Speaker DSP graph and speaker node names (#36)

Written 2026-12-10. Evidence labels: **agent-run** (a command run today), **replica** (run on files in
this repository, no hardware), **read** (taken from a repository document), **owner-observed**.

## Answer

**No speaker graph or UCM speaker device is drafted, on purpose.** Issue #36 was written while the
speakers were blocked on protection. That blocker is gone, and with it the reason for a separate graph:

- Stage B is promoted on Main (`r3k.spk`, 2026-12-09, [r3-audio.md](r3-audio.md), [r3k-kernel.md](r3k-kernel.md)).
  Speaker protection and the speaker DSP are `speakerguardd-v2`'s, with Aurora's
  `pipewire-speaker-graph>=3`, built from **this Mac's own** `AID49` tuning (read): the bundle is
  collected and validated (`8599c34b8d09`), `voicing-check` against Apple's attestation is
  `+0.037 / -0.164 dB`, and `speakerguardd-selfcheck verify` passes the graph check.
- That is the item "derive crossover and high-pass from this Mac's own macOS DSP entry", done by the
  tool that owns it, from the same source, and checked against what macOS does. A hand-derived
  asahi-audio-style graph would be a second DSP in series with it: double filtering, and a path that
  runs outside the protection (`lsm2` and LSID limit excursion; a static high-pass is not that).
- The J714 graph in the image stays out (another enclosure), as before.

So the issue's offline checklist resolves as: derive corners (done by v2, not re-derived here);
draft graph and UCM device (not drafted: it would be a second graph, and
[r3-audio.md](r3-audio.md) lists a UCM speaker device as "not shipped, on purpose"); replica test of
node names against `audio.json` (done, below).

## Node names against omarchy-mac's `audio.json`

`audio.json` (omarchy-mac, with patch 0004) hides `alsa_output.platform-sound.RawSpeakers` and
`effect_output.(j[0-9]+|mini|studio)-convolver`, so an M1/M2 Mac lists one speaker sink.

| Node | Hidden by `audio.json`? | Meaning on the K114s |
| --- | --- | --- |
| `alsa_output.platform-sound.RawSpeakers`, `effect_output.j<N>-convolver`, `-mini-`, `-studio-` | hidden (replica) | the M1/M2 names; the K114s does not use them |
| `sgv2.voicing.k114` | **shown** (replica) | the live default sink since 2026-12-09 (read): the one speaker sink the user should see, so the K114s matches the M1/M2 outcome (one DSP sink shown) |
| `effect_output.k114-convolver` (an asahi-audio-style K name) | **listed, not hidden** (replica) | would show as a second device: the pattern is `j<N>` only. This is the reason not to ship such a graph without an `audio.json` patch |

**Not determined from here:** the name of the *raw* speaker node that `speakerguardd-v2` leaves behind its
sink. This run was on a PC, not the Mac, so `pw-dump` could not be read. If that node is listed next to
`sgv2.voicing.k114`, the fix is an `audio.json` `hidden` entry, which belongs in patch 0004's upstream
PR (`omacom/omarchy-mac-pkgs#157`), not in a local graph. Check it on the Mac, read-only, nothing played:

    pw-dump | python3 -c 'import json,sys; [print(o["info"]["props"].get("node.name")) for o in json.load(sys.stdin) if o.get("type","").endswith(":Node") and o["info"]["props"].get("media.class","").startswith("Audio/")]' > nodes.txt
    K114S_NODE_LIST=nodes.txt bash tests/test-audio-speaker-names.sh

It prints `hidden` or `shown` for each live node. A raw speaker node that says `shown` is the gap.

## Test

`bash tests/test-audio-speaker-names.sh` (replica, no hardware, no root): the names above against the
pinned public `audio.json` base with and without patch 0004, and that no file of `linux/audio` or its
installer names a speaker graph, convolver or raw speaker node.

## Still the owner's

Listening was done as a whole on 2026-12-09 ("sound works!", stereo, **owner-observed**). Nobody has
recorded a bass/treble-split judgement specifically. If you want one, play music at low volume and
listen for bass coming out of the tweeters (it should not). It needs no new files.
