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

## Running on 2026-12-20

The [rollback](docs/r3u-kernel.md) restored [r3s.spk](docs/r3s-kernel.md) Main and
[r3r.spk](docs/r3r-kernel.md) Backup. Both `r3t.spk` and `r3u.spk` reset under desktop load
after passing boot checks. Keep both out of Main. Future kernels need active use on Backup first.

The [Edge update record](docs/edge-update-path.md) covers stock `hyprland 0.57.2-24`,
`omarchy-hyprland-titlebars 0.7.4-13`, `omarchy-mac 0.2.14-4` and `limine-snapper-sync 1.33.2-1`
(agent-run). `limine-mkinitcpio-hook 1.41.0-3` was adopted live (agent-run) with both local hooks preserved; the package stays held.
The `r3t.spk` / `r3u.spk` reset is reported as [aurora-silicon/linux #7199](https://github.com/aurora-silicon/linux/issues/7199).
[Source pins](pins/sources.json) separate the installed revisions from upstream branch tips and the
original image. Track Aurora Linux on `main` and Mesa on `aurora-wip`. Mac package work goes to
[omarchy-mac-pkgs](https://github.com/omacom/omarchy-mac-pkgs) after the
[omarchy-mac archive](https://github.com/omacom/omarchy-mac).

## Candidates

| Item | Destination | Depends on | State |
| --- | --- | --- | --- |
| K114s boots: NVMe root, keyboard, boot framebuffer; trackpad fails as on K116s; board-id 0x14 gives the N1 platform ID `0x00146050` | aurora-silicon/linux, the M5 MacBook Pro hardware discussion | nothing further | **submitted** 2026-11-14: [discussion 142 comment](https://github.com/aurora-silicon/linux/discussions/142#discussioncomment-19618807) |
| K114s trackpad (product 0x0361) | [aurora-silicon/linux #1568](https://github.com/aurora-silicon/linux/pull/1568) | The separate [r1a product gate](docs/r3b-kernel.md) for #1830 was superseded | [Hardware report](https://github.com/aurora-silicon/linux/pull/1568#issuecomment-6885700857) submitted 2026-11-14. Driver **merged** 2026-11-20 (`f44bf7a`) |
| K114s N1, USB-C and SMC device tree sections | aurora-silicon/linux | [SMC readings and physical port checks](docs/matrix.md) tracked separately | N1 and USB-C support **merged** upstream in [#3337](https://github.com/aurora-silicon/linux/pull/3337) and [#3598](https://github.com/aurora-silicon/linux/pull/3598) |
| `apple,k114s` admission in developer builds | [betizzel/omarchy-m5 #13](https://github.com/betizzel/omarchy-m5/pull/13) | experimental [board notes](https://github.com/betizzel/omarchy-m5/blob/main/docs/boards/k114s.md) | **merged** 2026-11-15 (`a46d36c`) |
| K114s `AID49` v2 speaker confirmation | [aurora-silicon/speakerguardd #188](https://github.com/aurora-silicon/speakerguardd/issues/188) | Issue open for audible and acoustic confirmation. Follow-up held for owner review | **hardware-confirmed** on `r3o.spk-1` (owner-observed stereo playback). Signed `speakerguardd-v2 1.0.0alpha.2-27` [adopted December 14](docs/edge-update-path.md#december-14-2026-adoption) |
| K114s 10-nit panel brightness floor (`apple,min-brightness = <10>`) | `aurora-silicon/linux #3181` | none (carried natively in `38bfb6b2bd37` / `r3m.spk-1` / `r3n.spk-1` / `r3o.spk-1`) | **merged** 2026-12-11 (`ae95d771c491`; retired local panel floor patch in `r3m.spk-1`): [#3181](https://github.com/aurora-silicon/linux/pull/3181), [K114s hardware row](https://github.com/aurora-silicon/linux/pull/3181#issuecomment-7606532867) |
| K114s v2-only speaker protection (`apple,k114-macaudio` → `macaudio_j716_cfg`) | [aurora-silicon/linux #5595](https://github.com/aurora-silicon/linux/pull/5595) | [Hardware row](https://github.com/aurora-silicon/linux/pull/5595#issuecomment-7718614591) at `83028afdd6ea` | **merged** 2026-12-15 UTC ([`f9d2ffb40346`](https://github.com/aurora-silicon/linux/commit/f9d2ffb403465a9a3c15851cec8b1ada1f697bce)). [r3q.spk](docs/r3q-kernel.md) retired the local patch. Both r3s boots passed the gate and self-check (agent-run, no playback test) |
| T6050 `apple-sio` probe with SoC sleep disabled | [aurora-silicon/linux #6270](https://github.com/aurora-silicon/linux/issues/6270) | External display audio remains untested | Fix [#6334](https://github.com/aurora-silicon/linux/pull/6334) **merged** 2026-12-15. Zero probe failures on r3q and r3s (agent-run) |
| K-board microphone names, `audio.json` hints and mapper rules (#75) | [omacom/omarchy-mac-pkgs #157](https://github.com/omacom/omarchy-mac-pkgs/pull/157) | Resolve conflicts with `main` and finish review | **submitted** 2026-11-17, still open. Rebased on #320 at `c9429e1` with WirePlumber and mapper tests; 2026-12-20 rebase head `dc788274eb46` (MERGEABLE, 3 test suites passed). Local patch `0004` follows `omarchy-mac 0.2.14-4` |
| K114s `r3s`→`r3t`/`r3u` spontaneous hard reset under desktop load | [aurora-silicon/linux #7199](https://github.com/aurora-silicon/linux/issues/7199) | Root cause unknown; [rollback record](docs/r3u-kernel.md) | **submitted** 2026-12-20. Both kernels rolled back to r3s (agent-run, owner-observed on r3t) |
| Account fixes | [omacom/omarchy #21248](https://github.com/omacom/omarchy/pull/21248) | Review | **submitted**, rebased on `quattro` at `85a4fba4bf54` (MERGEABLE, account tests passed, agent-run) |
