# Sound

The loudspeakers and the built-in microphones work, and so does the headphone jack in daily use. The owner heard
stereo from the loudspeakers on 2026-12-09.

**A wrong setting can burn the loudspeakers.** Software has to keep them within their limits, in Linux as in macOS.
Read [the rules](#rules-for-the-loudspeakers) before you change anything here.

## Who does what

| Part | Comes from | Job |
| --- | --- | --- |
| `speakerguardd-v2` | Omarchy package | Protects the loudspeakers and shapes their sound. Its output `sgv2.voicing.k114` is the one to use. It also makes the microphone `sgv2.mic.k114` out of the three built-in ones |
| `aurora-speaker-upgrade` | Omarchy package | Fetched this model's own speaker tuning from Apple's macOS 27.2 image |
| eight `pipewire` packages from Aurora | Omarchy package, held | Contain the filter the protection runs in (`pipewire-speaker-graph>=3`) |
| kernel driver | upstream | Plays only while the protection renews its permission. Without it the loudspeakers stay at the lowest step |
| `linux/audio/ucm2/` | this repo, installed by hand | Names the built-in microphone card. [Where the files go](edge-update-path.md) |
| `linux/audio/wireplumber/82-k114-audio.conf` | this repo, installed | A second lock on the raw loudspeaker devices, and no pop in the headphones |
| `linux/audio/systemd/99-k114s-speaker-guard.conf` | this repo | Lets the speaker services start only if the owner's marker file exists |

Apple calls the tuning of this model AID49. It has six drivers: four woofers and two tweeters.

## Rules for the loudspeakers

- **Play only through `speakerguardd-v2`.** Never open the raw devices (`hw:AppleK114,1` and `,2`), and never play to
  them in a test.
- **Never use the tuning, profile or calibration of another Mac.** That includes the M5 Max model, which has the same
  sound card name. Its public profile has one heat limit for all six drivers, lists them in another order and reads the
  voltage from the wrong channels. The speaker ID belongs to this one machine.
- **Never create `/usr/share/speakersafetyd/apple/k114.conf`.** That file switches the older protection service on for
  this Mac, and no right version of it exists.
- **Keep `speakersafetyd` and `speakerguardd` masked.** They are the older services.
- **Only the owner creates `/etc/omarchy-k114s/speaker-qualification`,** by hand. It says that the checks below passed
  and that he listened. No script may create it.
- **Keep the eight Aurora `pipewire` packages held.** Other builds lack the protection filter.
- **Keep the time check.** The protection has to answer every 80 ms. Never set `disable-tsched` or anything else that
  gets around it ([speakerguardd #380](https://github.com/aurora-silicon/speakerguardd/issues/380)).
- **The kernel must keep this Mac on `macaudio_j716_cfg`,** which accepts version 2 of the protection only. The older
  switch, "Speaker Volume Unlock", needs no special rights: any program could use it to remove the limit.
- **No second sound filter and no loudspeaker entry in an ALSA profile.** Either would be a way around the protection.
- **No silent self-test on a new kernel or device tree without the owner's decision.** It powers all six amplifiers
  even though you hear nothing.
- **Tuning files are Apple's.** They stay readable by root only, and never go into git or a bug report.

Stop and shut the Mac down if you hear sound from a raw device, crackling or distortion, or smell something hot.

## Check the protection

Both only read. Run them after every change of kernel, Stage 2, `pipewire` or `speakerguardd-v2`:

    cd /usr/lib/speakerguardd-v2
    sudo ./speakerguardd-gate explain --wait 0                                         # must say v2=1
    sudo ./speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin   # must pass
    systemctl is-enabled speakersafetyd speakerguardd                                  # masked, masked

`nothing plays: protection released` in the log is normal. Permission comes back when something plays. After sleep
the service checks everything again, so give it about five seconds.

`wpctl status` should list `sgv2.voicing.k114` as the output and `sgv2.mic.k114` as the microphone. Programs cannot
record the raw microphones through PipeWire. That is on purpose.

## Headphone jack

The jack is on the card `AppleK114`, device 0. Its output stays open between sounds, because closing it makes a pop.
Upstream has extra start-up settings for the jack chip of the M4 model
([linux #1895](https://github.com/aurora-silicon/linux/pull/1895)). They were read from that Mac: do not copy them here.

Open check for the owner: plug in wired headphones with a microphone, volume low. The sound settings should show the
headphones and the headset microphone, and starting or stopping a sound should not pop.

## The installer

    sudo bash linux/audio/install-audio.sh         # install, or repair after an update
    bash linux/audio/install-audio.sh --check

It puts the last two files of the table in place: the lock on all twelve services that can drive the loudspeakers, and
the WirePlumber rules. It starts and stops nothing. Log out and in afterwards. Without the owner's marker file the lock
keeps the loudspeakers off, and the installer says so.
