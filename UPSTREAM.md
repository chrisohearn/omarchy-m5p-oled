# Reporting upstream

Results and fixes for this model go back to the projects they belong to, through each project's
normal public channel, from the owner's GitHub account.

## What is sent

1. **Hardware confirmations** for Mac17,13 / `apple,k114s` / board-id 0x14 when this machine
   actually shows a capability. Each says what was tested, the date, the exact kernel, loader,
   device tree and firmware revisions, the steps, the result and the limits.
2. **Minimal fixes** with their source, dependencies, why the K114s needs them, the tests run and
   the hardware status. A fix that only passed software tests is offered as hardware-untested.
3. **Regressions or failures** met when applying upstream changes to the K114s, with our own
   local changes named.

## Rules

- Evidence is labelled: owner-observed (seen or photographed by the owner), agent-run (a command
  run by the AI agent on the machine or a build host), or emulator/replica. One machine is not an
  independent reproduction.
- Nothing is claimed to work on the Mac because it compiled or booted in QEMU.
- Read the destination's contributing rules, templates and AI policy first. Prefer the existing
  thread. One canonical report per result, with a cross-link only where needed.
- Before sending, check the registry below and the destination for an earlier report of the same
  result. After sending, read the post back and record its URL.
- Original authors keep their authorship. No `Signed-off-by`, `Tested-by` or legal assent is
  written on anyone's behalf. A CLA or DCO that needs the owner is the owner's action.
- Never included: Apple firmware, tickets or calibration, MAC addresses, network names, serial
  numbers, credentials, backups, unredacted logs or photos.
- Posts written by the AI agent say so.

## States

`candidate` → `built/tested` → `hardware-confirmed` → `submitted` → `acknowledged` → `merged`.
The registry is `ledger/outgoing.json`.

## Candidates

| Item | Destination | Depends on | State |
| --- | --- | --- | --- |
| K114s boots: NVMe root, keyboard, boot framebuffer; trackpad fails as on K116s; board-id 0x14 gives the N1 platform ID `0x00146050` | aurora-silicon/linux, the M5 MacBook Pro hardware discussion | nothing further | **submitted** 2026-11-14: [discussion 142 comment](https://github.com/aurora-silicon/linux/discussions/142#discussioncomment-19618807) |
| HID product 0x0361 for the Trackpad26 gate of #1830 | aurora-silicon/linux | the r1a kernel moving the pointer on this Mac | candidate |
| K114s trackpad works with #1568 (product 0x0361) | aurora-silicon/linux #1568 | nothing further | **submitted** 2026-11-14: [#1568 comment](https://github.com/aurora-silicon/linux/pull/1568#issuecomment-6885700857) |
| K114s N1, USB-C and SMC device tree sections | aurora-silicon/linux | Wi-Fi associating and a USB device enumerating on this Mac | candidate |
| `apple,k114s` admission in the installer build | betizzel/omarchy-m5 | the r2 boot | candidate |
| K114s `AID49` v2 speaker confirmation and board requirements | `aurora-silicon/speakerguardd #188` (#174 closed for J813; `#376`/`#377` merged into `speakerguardd-v2 1.0.0alpha.2-24`) | `alarm-aurora#633` merged at `821e4ccd4061` with green signed testing snapshots ([runs/49087208026](https://github.com/aurora-silicon/alarm-aurora/actions/runs/49087208026), `2026-12-13`); [#188](https://github.com/aurora-silicon/speakerguardd/issues/188) held for owner review | **hardware-confirmed** (Stage B `r3o.spk-1` Main `v2=1`, self-check PASS, owner-heard stereo playback; [#188](https://github.com/aurora-silicon/speakerguardd/issues/188) held) |
| K114s 10-nit panel brightness floor (`apple,min-brightness = <10>`) | `aurora-silicon/linux #3181` | none (carried natively in `38bfb6b2bd37` / `r3m.spk-1` / `r3n.spk-1` / `r3o.spk-1`) | **merged** 2026-12-11 (`ae95d771c491`; retired local panel floor patch in `r3m.spk-1`): [#3181](https://github.com/aurora-silicon/linux/pull/3181), [K114s hardware row](https://github.com/aurora-silicon/linux/pull/3181#issuecomment-7606532867) |
| K114s v2-only speaker protection (`apple,k114-macaudio` -> `&macaudio_j716_cfg`) | `aurora-silicon/linux #5595` | owner DCO (`git commit --amend -s`), `Tested:`/`Risk:` PR text, and K114s row comment at new head | **submitted** 2026-12-11 (2026-12-13 readback: still OPEN at `506e928f` on `f47b2bce56fe`, verified unchanged in `r3o.spk-1`; `DjDeveloperr` [review](https://github.com/aurora-silicon/linux/pull/5595#issuecomment-7607831269)): [#5595](https://github.com/aurora-silicon/linux/pull/5595) |
| K-board microphone names, `audio.json` hints, and mapper regexes (#75) | `omacom/omarchy-mac-pkgs #157` | drop no-suspend hunk (or add K114 evidence), widen `ARRAY` / `mic-test.sh` (`#260`), rebase onto `main` (`#229`/`#235`) | **submitted** 2026-11-17 (rebased 2026-11-25; changes requested 2026-12-07 by `scottjones`): [#157](https://github.com/omacom/omarchy-mac-pkgs/pull/157) |
