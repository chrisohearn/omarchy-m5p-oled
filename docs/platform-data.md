# Names and rules Omarchy keeps for each Mac

The package `omarchy-mac` holds what Omarchy has to know about each Mac model: the size of the notch, the names of the sound
devices, and a few rules for them. It knows the notch of this Mac since 0.2.8. Its sound rules were written for `J` boards,
and this Mac is a `K` board, so [patch `0004`](../patches/omarchy/0004-omarchy-mac-k-board-audio-names.patch) widens them. The
patch is installed ([omarchy-patches.md](omarchy-patches.md)).

## What the patch changes

| File of `omarchy-mac` | Without the patch |
| --- | --- |
| `asahi-audio-no-suspend.conf` | the headphone output closes when nothing plays, which makes a pop. `82-k114-audio.conf` sets the same thing |
| `asahi-device-names.conf`, `audio.json` | no readable name for the older microphone filter, and its raw input shows up in the device list |
| `omarchy-audio-asahi-mic-map`, `omarchy-asahi-mic.lua` | no stereo version of the older microphone filter |

Only the first row matters today. The last two are for the microphone filter `effect_output.k114-mic`, which
`speakerguardd-v2` has replaced with its own microphone, `sgv2.mic.k114` ([r3-audio.md](r3-audio.md)). They do no harm.

Upstream's version of the patch ([omarchy-mac-pkgs #157](https://github.com/omacom/omarchy-mac-pkgs/pull/157)) has the last two rows
but, at the reviewer's request, not the headphone rule. Once `omarchy-mac` ships it, all of `0004` can go, as long as
`82-k114-audio.conf` stays: that file already keeps the headphone output open (compared in the files on 2026-12-29, not by ear).

## Check it

    bash tests/hardware/k114s-platform-data-check.sh

It only reads, and exits with 1 if a line says `BAD`. It looks for the speaker output `sgv2.voicing.k114` and the microphone
`sgv2.mic.k114`. With a headset plugged in it also checks the two devices of the jack:

| Device | Shown as | Rule |
| --- | --- | --- |
| `alsa_output.platform-sound.HiFi__Headphones__sink` | Headphones | never closes (`session.suspend-timeout-seconds` is 0) |
| `alsa_input.platform-sound.HiFi__Headset__source` | Headset Microphone | is not picked by itself while another microphone is there (`priority.session` is 1) |

**Still open (owner):** nobody has run it with a headset plugged in. Plug one in, volume low, run it, and do the lines it
marks `TODO`: record a few seconds, press each button of the headset, listen for a pop, and look at the names in the sound
panel. `tests/test-platform-data.sh` tests the patch and the names without the Mac.
