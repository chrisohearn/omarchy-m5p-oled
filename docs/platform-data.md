# omarchy-mac platform data for the K114s

> **Note (2026-12-09):** `patches/omarchy/0003-omarchy-mac-k114s-display-cutout.patch` was retired on
> 2026-12-09 after `omarchy-mac 0.2.13-1+` shipped the `eDP` 3024×1986 (`top: 96`) display cutout
> natively. Only patch `0004` remains active for `omarchy-mac`; references to `0003` below are
> retained as historical bring-up notes.

What the Apple Silicon platform package (`omarchy-mac`, which owns `/usr/share/omarchy-platform/`,
`omarchy-audio-asahi-mic-map` and the Asahi audio rules) does not know about this Mac, and the local
overlay that adds it. Issues #18, #75, #39 and #40. Evidence labels: **agent-run** (run or read on this Mac,
2026-11-15, read-only), **replica** (a made-up root, no hardware), **upstream-reported**, **derived**
(computed from the others, not measured), **not proven**.

Nothing here is installed. The active `omarchy-mac` overlay is patch `0004` in `patches/omarchy/` (`0003` was retired on 2026-12-09 once `omarchy-mac 0.2.13-1+` shipped the cutout natively), put on and kept on
by the existing `omarchy-patches-install` (see [omarchy-patches.md](omarchy-patches.md)); the installer, the
update hook and the applier now accept files that `omarchy-mac` installed, as well as `omarchy` and
`omarchy-dev`. Tests: `bash tests/test-platform-data.sh` (replica; runs against `/usr` or `K114S_PD_ROOT` when installed and falls back to `patches/omarchy/0004-*.base` offline/in CI, covering post-`#229` `asahi-audio-no-suspend.conf` compatibility, three-way merge, K-board rules, and K114 mic UCMs) and `bash tests/hardware/test-platform-data-check.sh` (replica of `k114s-platform-data-check.sh` across Stage A and Stage B fixtures).

## The display notch (#18)

omarchy-mac's `display-cutouts.json` gives the bar a floor at least as tall as the notch. An entry matches a
connector-name prefix and an exact mode (4 px of slack), and `top` is physical rows.

- **agent-run:** this Mac's screen is the boot framebuffer, 3024x1986 on `simpledrm`, `asahi,show-notch`
  present. Hyprland calls it `Unknown-1` at scale 2. None of the four shipped entries match.
- **agent-run, not available:** the ADT carries no panel node and no notch height. `/product` has
  `partially-occluded-display = 1` (there is a notch) and `/arm-io/disp0` has `dot-pitch-float` = 254.6 ppi
  (agent-run; matches the figure joshuaswarren derived for the K114c, and the K116s's; a pixel density is not a notch measurement). `display-timing-info` is timing, not geometry. So the height cannot be read; it is
  derived.
- **derived:** `top = 96`. This is the shown-minus-hidden band and probably overstates the floor against omarchy-mac's `top` convention (64 for the 14-inch M1). The K116s has the same pixel density and a 96-pixel notch (**upstream-reported**,
  docs/r3-display-gpu.md: 3472x2266 with the notch shown, 3472x2170 with it hidden: 2266 - 2170 = 96), and
  the K114s and K116s are "identical node for node". The other plausible model (the M1-era 64 rows plus the
  22 extra rows of 1986 over 1964, i.e. 86) agrees with the K116s only by coincidence of its 32 extra rows;
  a floor too small leaves a sliver of window beside the camera, one too big only makes the bar thicker, so
  the larger one is used. **Not measured.**
- Patch 0003 adds `{eDP, 3024, 1986, 96}` (the line for upstream) and `{Unknown-1, 3024, 1986, 96}` (local
  only: the name the boot framebuffer has now; delete it when the panel is `eDP-1`, which the r3a
  internal-panel patch or the DCP hand-off gives). **replica** (the shell's own `BarModel.js`): 48 logical
  px at scale 2, the 14-inch M1 entry unchanged, no floor on an external monitor or a rotated panel.
- **The `shell.toml` workaround in the issue does not work** (**replica**): `[bar] notch-height` only
  replaces the derived value on a screen an entry already matches. With no entry the floor stays 0. That is
  why the entry is needed, and why it carries both names.
- **Native DCP mode: unknown.** A K114s that hands the panel over may come up at 3024x1986 (notch shown;
  the same entry covers it) or at a mode with the notch hidden (1986 - 96 = 1890 by the same arithmetic,
  a guess). A hidden-notch mode needs no entry (**replica**: no floor). Do not add 3024x1890 on a guess.
  After the DCP boot, `k114s-platform-data-check.sh` prints the real mode and whether an entry matches.

## The microphone and the device names (#75, #39)

**agent-run (file read):** on Stage A (`r3k` Backup), the K114s cards are `AppleK114` (the jack) and
`AppleK114HPAI` (before `aurora-silicon/linux#5132`) or `AppleK114Mic` (from `#5132` onwards); the filter-chain
nodes (`linux/audio/share/mic.json`) are `effect_output.k114-mic` (mono source) and `audio_effect.k114-mic`
(its capture side). On promoted Stage B Main (`r3m.spk-1`), `speakerguardd-v2` owns the loudspeaker and
built-in microphone graphs (`sgv2.voicing.k114` and `sgv2.mic.k114`), while disabling WirePlumber's raw
`hw:AppleK114,1`/`2` and `hw:AppleK114Mic,0` ALSA nodes via its generated rules (`60-sgv2-*` / `61-sgv2-mic-*`)
and leaving the 3.5 mm jack PCM (`hw:AppleK114,0`) on the UCM/WirePlumber/PipeWire naming and no-suspend rules.
omarchy-mac matches `jNNN` names:

| Where | Pattern (before) | Effect on K114 nodes | Patch 0004 |
| --- | --- | --- | --- |
| `omarchy-audio-asahi-mic-map`, `DSP` | `effect_output\.j[0-9]+-mic` | not found on Stage A: no stereo `omarchy_asahi_mic`; stereo clients get MONO (`sgv2.mic.k114` on Stage B is untouched) | `[jk]` |
| `audio.json` `replaced` | `effect_output\.j[0-9]+-mic` | Stage A mono node stays listed next to `omarchy_asahi_mic` | `[jk]` |
| `audio.json` `hidden` | `audio_effect\.j[0-9]+-mic` | Stage A raw capture node stays in the device list | `[jk]` |
| `asahi-device-names.conf` | `^effect_output\.j[0-9]+-mic$` | no `"MacBook Microphone (Mono)"` name from this rule (`mic.json` names it too) | `[jk]` |
| `asahi-audio-no-suspend.conf` | `hw:AppleJ[0-9][0-9][0-9],[01]` | jack sink (`hw:AppleK114,0`) suspends when idle: a pop (upstream `#229` adds a 5 s `hw:AppleJ604,1` exception after this rule; `0004` still applies cleanly and keeps `hw:AppleK114,0` at `0`) | `Apple[JK]...` |

Two of these are already covered locally and the patch makes omarchy-mac say the same: `mic.json` names itself
`"MacBook Microphone (Mono)"`, and `linux/audio/wireplumber/82-k114-audio.conf` keeps `hw:AppleK114,0` open and
disables `hw:AppleK114,1`/`2` and `hw:AppleK114Mic,1` (a **replica** check in `tests/test-platform-data.sh`
asserts the two rules agree). Smallest fix chosen: option (c) with a local copy; option (a), naming the K114
nodes `j114`, would have worked with no patch but names a board that does not exist and changes names the tests
and the rules here already use.

**Left alone in local `0004`:** the mapper's `ARRAY` regex (`AppleJ...HPAI`), which only decides whether to
repair a missing asahi-audio graph in `/usr/share/wireplumber/wireplumber.conf.d` (where the K114 rules do not
live, and Stage B uses `sgv2.mic.k114`). Upstream `omacom/omarchy-mac-pkgs#157` review feedback asks to fold in
`#260`'s `Apple[JK]` `ARRAY` widening for upstream asahi-audio K-series users (`AppleK114HPAI`/`AOP`).
**replica:** the mapper's `find_dsp`, `AudioNodesModel.js` (and Python full-name fallback), rule files parsed
via `spa-json-dump` (or strict Python SPA-JSON parser in CI), and `alsaucm` virtual cards for `AppleK114HPAI`
and `AppleK114Mic`.

## The headset-mic rule (#40)

`asahi-headset-mic.conf` lowers `priority.session` of `alsa_input.platform-sound.HiFi__Headset__source`.
**replica:** `alsaucm` on a virtual card made from this repository's `macaudio-k114.conf` and the packaged
CS42L84 jack verb (with `${CardId}` set to `AppleK114`, which a card-less `alsaucm` cannot supply) lists the
devices `Headphones` and `Headset`, the Headset capture is `hw:AppleK114,0`, and the card's device-tree node
is `/sound`, so PipeWire's name for it is `alsa_input.platform-sound.HiFi__Headset__source` (verb, device and
direction as the ACP builds them; the composition is a replica of that rule, not observed). The rule matches
it, matches nothing else, and the rename rules match the same two names. **Not done:** a WirePlumber
dry-run on a fake node (a private WirePlumber needs a session and a device; the check on the real node is in
`k114s-platform-data-check.sh` after the sound boot). Whether the headset buttons and the jack control work is
**not proven** (docs/r3-audio-kernel.md).

## Install and undo (owner, when ready; changes the system)

```
sudo bash linux/omarchy-patches-install          # applies active patches (0001, 0002, 0004, ...; 0003 retired) and adds omarchy-mac to the hook
sudo bash linux/omarchy-patches-install --undo
```
Needs GNU `patch`. Patch `0004` (and retired `0003`) changes only files `omarchy-mac` installed. Not run here. (Historical note while `0003` was active: delete the
`Unknown-1` line and refresh once the panel is `eDP-1`.)

## Owner at the Mac

`bash tests/hardware/k114s-platform-data-check.sh` is read-only, exits non-zero on `BAD` findings, and
adapts automatically to Stage B Main (`r3m.spk`, `sgv2.voicing.k114` / `sgv2.mic.k114`) or Stage A Backup
(`r3k`, `effect_output.k114-mic` / `omarchy_asahi_mic`). Display: look at the notch against the bar; report
the bar's height and whether windows peek out. Audio (with wired headphones or a TRRS headset plugged): verify
`Headphones` (`alsa_output.platform-sound.HiFi__Headphones__sink`) with `session.suspend-timeout-seconds` `0`,
`Headset Microphone` (`alsa_input.platform-sound.HiFi__Headset__source`) with `priority.session` `1`, Stage B
`sgv2.voicing.k114` / `sgv2.mic.k114` (or Stage A `effect_output.k114-mic` / `omarchy_asahi_mic`), listen for
any pop at headphone playback start/stop, and check panel device names and headset record/unplug/replug
behavior.

## Upstream PR: omacom/omarchy-mac-pkgs#157

Submitted `2026-11-17`, rebased `2026-11-25` (`134` package tests ok; the `eDP` 3024×1986 `top: 96` notch
cutout from retired `0003` already shipped natively in `omarchy-mac 0.2.13-1+`).

On `2026-12-07` (`CHANGES_REQUESTED`), maintainer `scottjones` requested two updates before CI approval and merge:

1. Drop the `asahi-audio-no-suspend.conf` (`AppleJ` -> `Apple[JK]`) hunk from `#157` unless K114 speaker/jack
   power/pop evidence is supplied (`omacom/omarchy-mac-pkgs#229` measured ~257 mW idle power on J604 and
   restored the 5-second idle suspend on `hw:AppleJ604,1`). Locally, `0004` + `82-k114-audio.conf` continue to
   keep jack `hw:AppleK114,0` at `session.suspend-timeout-seconds = 0` while `hw:AppleK114,1` is disabled on
   K114s by `speakerguardd-v2` / `82-k114-audio.conf` (and `0004` applies cleanly onto post-`#229`
   `asahi-audio-no-suspend.conf`).
2. Widen `ARRAY` in `omarchy-mac/bin/omarchy-audio-asahi-mic-map` to `Apple[JK][0-9]+(?:HPAI|AOP)` and add
   K-series card/rule assertions to `omarchy-mac/test/mic-test.sh` (folding in `omacom/omarchy-mac-pkgs#260`,
   crediting `@joshuaswarren`), and rebase onto current `main` (which carries `#229` and `#235`). Note: upstream
   kernels from `aurora-silicon/linux#5132` also introduce `AppleK114Mic` alongside `AppleK114HPAI`; Stage B
   uses `sgv2.mic.k114` on top of `speakerguardd-v2`.

Local `patches/omarchy/0004-omarchy-mac-k-board-audio-names.patch` remains active on `omarchy-mac 0.2.13-4`
and is kept rebased-compatible with `omarchy-mac` `main`.

## Display audio nodes in the ADT (#42)

**agent-run (read-only):** `dp-audio0..4` are power, clock and reset nodes only, with no `reg`. The display
ADMACs are `admac,t6050` at `0x48a140000` and `dispext0..3` at `0x2b2140000`, `0x392140000`, `0x302140000` and
`0x306140000`. The pinned kernel base already carries the matching dpaudio and display-ADMAC nodes for the K boards (docs/r3-audio-dp.md).

