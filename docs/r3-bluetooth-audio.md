# Bluetooth audio on the K114s (issue #41)

Parity target: Asahi M1/M2 Bluetooth audio (A2DP and HFP through bluez and PipeWire).

## Separate Linux Bluetooth address (`linux/bluetooth/`)

macOS and Linux share the controller's factory address. A headset keeps one link key per address, so iCloud
MagicPairing on the macOS side overwrites the AirPods key that Linux made. Linux therefore uses its own address:
the factory one with the locally-administered bit set, derived at boot from the device tree and stored nowhere.

    sudo bash linux/bluetooth/k114s-bluetooth-install          # takes effect when the controller next appears (next boot)
    sudo bash linux/bluetooth/k114s-bluetooth-install --undo   # factory address again from the next boot

A udev rule starts `k114s-bt-address@hciN.service` before `bluetoothd`; it sets the address with
`btmgmt public-addr` and reads it back. If the read-back fails, the factory address stays in use and
`/var/lib/omarchy-k114s/bt-address-failed-<kernel release>` stops further attempts on that kernel (delete it to
retry). After the first change, devices paired under the factory address have to be paired again.

At boot the kernel keeps `hci0` up for 2 s (`HCI_AUTO_OFF`) while `btmgmt info` reports it unpowered.
`btmgmt public-addr` sent in that window returns early in the kernel without setting the address, and `hci0`
stays hidden until reboot. The helper therefore always powers the controller on, checks that it reads back as
powered, and powers it off before `public-addr`; it then restores the earlier power state.

The installer also installs `bluetooth.service.d/20-k114s-noplugin.conf` (`bluetoothd --noplugin=hfp,bap`: BlueZ's
own Hands-Free plugin takes the RFCOMM channel WirePlumber registers, and this kernel has no ISO sockets for LE
Audio). `--undo` removes that drop-in too, or restores the file it replaced.

`bash tests/hardware/k114s-bluetooth-check.sh` checks the address (read-only). The installer and helper are tested
without hardware by `bash tests/linux/test-bt-address.sh` (replica). The earlier check of the `btmgmt
public-addr` step on this Mac (agent-run) covered only the live path, after a power-off. The boot-window sequence
above (PR #525) was verified on cold boots of both `r3r.spk` and `r3q.spk` on 2026-12-18:
`k114s-bt-address@hci0.service` exited 0 in about 1 s, the separate locally-administered Linux address was active,
`Powered: yes`, with 0 latches.

## Which microphone to use with AirPods

- Preferred: the Pods 64 kHz microphone source, `pods_input.a3063`.
- Fallback: keep the AirPods on A2DP and use the built-in MacBook microphone, with
  `wpctl settings --save bluetooth.autoswitch-to-headset-profile false`.

This replaces the autoswitch setup adopted on 2026-11-30, described below.

## HFP microphone verified on 2026-11-30

On the [r3g.pr3461 Backup boot](r3g-pr3461-kernel.md), the AirPods Pro
activated the `headset-head-unit-msbc` profile and exposed a Bluetooth
microphone. `hci0` reported wideband speech. An 8-second capture had
128,000 frames at 16 kHz and RMS −24 dBFS. In a separate 14-second clip,
the owner spoke and heard his voice replayed through the AirPods. PipeWire
logged zero Bluetooth audio transport failures. A2DP AAC resumed after the
profile was restored, and Wi-Fi stayed associated. The test used one reboot
because driver removal cannot reset N1 for a new probe. [Upstream hardware row](https://github.com/aurora-silicon/linux/pull/3461#issuecomment-7290265969)

Adopted on 2026-11-30: r3g.pr3461 is Main and r3g is Backup. Its first ordinary Main boot passed every r3g
comparison. WirePlumber's `bluetooth.autoswitch-to-headset-profile` is now on (saved with `wpctl settings --save`),
and the AirPods mic (`bluez_input.74:...`) is the default input, so an app that opens the mic, such as a Teams call in
Chrome, switches the AirPods to the headset profile, and they return to A2DP stereo 4 s after the mic closes
(`bluetooth.autoswitch-restore-timeout`). Verified on Main: a 6 s capture switched the profile automatically, recorded
at -31 dBFS with 0 transport failures, and Teams then used the AirPods mic. Without the AirPods, the default input falls
back to MacBook Microphone. Call-length stability, CVSD, LE Audio and Bluetooth across suspend remain untested.

Known side effect: the patched driver brings `hci0` up about 2 s after the Omarchy shell starts (7.8 s against 5.6 s on
the first r3g.pr3461 boot). On that boot the bar's Bluetooth indicator showed off while BlueZ reported Powered: yes;
`omarchy restart shell` fixed it. Check the indicator on the next boot; if it recurs, it is the shell's
`Bluetooth.defaultAdapter` not following an adapter that appears after start.

## State on the r3a kernel (agent-run, read-only, 2026-11-15)

| Check | Result |
|---|---|
| Kernel | 7.3.0-17.v272-4-k114s-r3a-ARCH |
| Controller | hci0 bound to `btcentauri_t6050` (with `apple_centauri_t6050`), powered, not rfkill-blocked |
| RFCOMM | `CONFIG_BT_RFCOMM=m`, `rfcomm.ko` loaded at bluetoothd start; kernel log "RFCOMM ver 1.11" |
| bluetoothd journal | no `RFCOMM server failed` or `Protocol not supported` (the old kernel logged both) |
| bluez UUIDs | A2DP sink and source, Hands-Free, Hands-Free AG, AVRCP; Headset (HSP) is not advertised (bluez 5.88 with HFP native; not a fault) |
| Stack | bluez 5.88, pipewire 1.6.11, wireplumber 0.5.19; `libspa-bluez5` has SBC, AAC, aptX, LDAC, Opus, LC3 and the HFP mSBC, CVSD, LC3 codec plugins |
| A2DP endpoints | SBC, AAC, aptX, aptX HD, LDAC, Opus registered with bluetoothd |
| Paired devices | none |

Not done offline: `btvirt` (a virtual controller) is not packaged on this system, so profile enumeration against a
virtual peer was not run. WirePlumber's default A2DP codec priority was not checked either (pending; the codec plugins above are installed, the order they are chosen in is unverified). Whether the controller reports mSBC (eSCO) capability shows only once a headset connects.

The normal r3c boot also passed the read-only precheck. RFCOMM loaded, and BlueZ advertised A2DP and HFP.
No headset was paired when checked, so playback and microphone tests are pending.

## Original r3a/r3c test plan

1. Run `bash tests/hardware/k114s-bt-audio-check.sh --no-save` (read-only; expect 0 BAD).
2. Put a headset in pairing mode. In `bluetoothctl`: `scan on`, `pair <address>`, `trust <address>`, `connect <address>`.
3. `bash tests/hardware/k114s-bt-audio-check.sh --listen`: play music 60 s over A2DP, run a download beside it, note dropouts.
4. Hands-free: `pactl set-card-profile <card> headset-head-unit`, record or call, note whether the mic works.
5. Paste the report into the issue.

This script is separate from `k114s-r3a-audio-check.sh` because that one stops at its speaker tripwires on the
GPU-tree Stage 2, where no sound tree is present. Bluetooth audio does not use the speaker path.

This was the original acceptance plan. The 2026-11-30 trial verified the HFP microphone and A2DP profile restoration. Still open for #41: step 3, 60 s of attended A2DP listening with a download running and any dropouts noted, has not been recorded.
