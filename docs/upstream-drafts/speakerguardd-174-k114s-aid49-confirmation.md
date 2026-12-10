# Draft, not posted: K114s (Mac17,13) AID49 confirmation for aurora-silicon/speakerguardd #174

Destination: the LSID tester thread, issue #174 (or a new comment on #376/#377, whichever the maintainers prefer).
Written by an AI agent for the owner to review; the owner decides whether and where to post. Replaces the earlier
idea of a K114c-comparison report on #178: #178 (the K114c `k114.conf`) is a different Mac and daemon, and #219 superseded it.

---

Hardware confirmation for MacBook Pro 14-inch OLED, M5 Pro (`Mac17,13`, `apple,k114s`, board-id 0x14, T6050).
Written by an AI agent from the owner's machine. One machine, so not an independent reproduction.

**This Mac's own Apple device tree** (agent-run, read once, read-only; no payload printed):

- `/product/audio` `acoustic-id` = 49 (`AID49`); `speaker-thiele-small` present (138 bytes); speaker assembly ID 0 (`valid-speaker-ids` 0 and 3).
- Six `audio-control,sn012776` amplifiers, in this order: left woofer 1 (0x38, i2c1), right woofer 1 (0x3b, i2c3), left woofer 2 (0x39, i2c1), right woofer 2 (0x3c, i2c3), left tweeter (0x3a, i2c1), right tweeter (0x3d, i2c3).
- `speaker-config`: six 4-byte rows, V sense at slot 4N and I at 4N+2 (the same rows as the K116s commit `8f5a2223fd3a`).
- Order and V/I slots differ from the K114c draft in #178 (woofer, woofer, tweeter, tweeter, woofer, woofer; V on odd channels). We did not test that draft.

**Result with speakerguardd `main` at `81029924` (#376 + #377)**, packaged as `speakerguardd-v2 1.0.0alpha.2-24`, kernel
`7.3.0-17.v272-23-k114s-r3k-spk` (a K114s tree that maps `apple,k114-macaudio` to the J716 config, so only the `CAP_SYS_ADMIN` protection interface exists):

- `aurora-speaker-upgrade collect` read-only from Apple's macOS 27.2 restore image (`26B8125`), `AID49`: `aurora-speaker-tuning validate` 0 errors; `voicing-check` +0.037 / -0.164 dB.
- `speakerguardd-gate explain`: `v2=1`. `speakerguardd-selfcheck verify`: PASS (kernel, hardware, voicing, graph, microphone). Offline `wiring.py describe` on the K114s DTB: 6 amplifiers, 12 sense ports, `6ch-vi`.
- Owner-observed: stereo speaker playback works. 0 amplifier faults, 0 xruns in the check window. Legacy `speakersafetyd` and `speakerguardd` masked.

**Not claimed:** long-session thermal behaviour; whether LSID parity holds beyond the recorded `AID49` playback rows on this unit (the
earlier `macos 26B8125` provisioning run flagged the LSID companion refusal); loudness or sound-quality tuning; any other K114 or K116 unit. The
silent macOS-side LSID tester has not been run on this Mac.

Private (not attached): the tuning bundle, parameter blob, raw dump, serial numbers.
