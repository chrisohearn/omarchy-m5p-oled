# Nightly rollout: the K114s on the latest upstream code, unattended

Owner's decision (T3 decision grill, 2026-11-24): "Tonight, then nightly". Each night an agent brings the Mac to the
newest upstream code, using the same reviewed, one-boot trial path as the manual rounds. It promotes what passes and
reports in the morning. This runbook is what that agent follows. The scheduled task points here; when the process
changes, change this file through a PR.

## Standing rules (every run)

- **Stage B v2-only speaker protection stays active.** Never remove or bypass `speakerguardd-v2` protection (`params.bin`,
  `provision.json`, `speaker-qualification`), never unmask legacy `speakersafetyd` or `speakerguardd`, and keep the 8
  Aurora `pipewire 1:1.6.11-2.5` (`pipewire-speaker-graph>=3`) packages pinned in `holds.list`. Verify `speakerguardd-gate`
  (`v2=1`) and `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` on Stage B boots, and run
  `linux/audio/speaker-readiness.sh` only on Stage A trees.
- **Never print disk-unlock details** (Limine `cmdline:` lines), MAC addresses or serial numbers.
- **Never write the SPI NOR or NVRAM.** Never change a guard except through a PR the owner approved.
- **No private data in this repository.** Run `build/check-publishable.sh` and the deny-list scan (counts only) before
  every push or post.
- **Reboots:** only through a gate script that refuses while a `cew-*` user unit is
  active, re-checks just before rebooting, and keeps the way back (a Limine one-shot for kernels, `aura-try` for Stage 2).
  The standing approval is the owner's "Reboot when ready, tell me" (2026-11-24). Nightly runs are unattended, so
  "tell me" means the morning report.
- **Window:** start at 09:00Z, which is 02:00 at the Mac. Reboot only while the session is idle (`loginctl`
  `IdleHint=yes`) or the lid is closed. If the owner is active, build and stage, but leave the reboots for the next
  night, and say so in the report.
- **After every boot:** check that `tailscale serve status --json` shows 443 `/` proxying to `http://127.0.0.1:3773`,
  read-only, for Grokbot (`T3 Orchestrator`). If it doesn't, report it to `T3 Ops inbox` (`omarchy-pc`) and don't fix it.
- **Keep runs fast and lean.** Merge ready repo PRs on green CI alone (no separate AI review gates, no SQLite ledger row,
  and no Jarvis routing; global rules in `home-repo#499`). Hardware and package safety gates stay strict.
- Use `mktemp` for temp files. Keep anything needed after a reboot in `~/k114s-build` or `~/.local/state`; the scratchpad
  is wiped on reboot.

## Kernel state

Since 2026-11-26: r3g is Main (`linux-k114s-r3b 7.3.0.r3g-1`) and r3f is Backup (`linux-k114s 7.3.0.r3f-1`). P9's
slot pins were changed with the promotion (the old guard is kept in the promotion kit's rollback set). The Limine menu's
`Kernel version` comments still name the previous versions (r3f on Main, r3e1 on Backup) because the promotion
rendered the menu from its saved copy, so `k114s-boot` notes a mismatch; the entries, hashes and default are correct.
Leave the comments to Limine's own tools: the config may be hash-enrolled, so never hand-edit `limine.conf`. See the
[r3g promotion record](r3g-kernel.md).

Since 2026-11-30: `linux-k114s-r3b 7.3.0.r3g.pr3461-1` is Main (r3g plus aurora-silicon/linux #3458 and #3461, the N1
Bluetooth SCO/headset support) and `linux-k114s 7.3.0.r3g-1` is Backup; r3f is retired. P9 pins both. The promotion kit
`~/.local/state/k114s-recovery/owner-session-pr3461-promotion` keeps the previous slot pair and P9 for rollback. When
#3458 and #3461 merge upstream, the next kernel takes them from main instead of as carried patches.

Since 2026-11-30 (evening): `linux-k114s-r3b 7.3.0.r3h-1` is Main (aurora-silicon/linux `main` `f3fd30f44208`, which
contains #3458 and #3461, plus `patches/linux/r3h.series`; [r3h-kernel.md](r3h-kernel.md)) and `linux-k114s
7.3.0.r3g.pr3461-1` is Backup; r3g is retired. The one-shot Backup trial and the promotion each passed all 26 probes
against the r3g.pr3461 baseline. P9 pins both slots. The configured Stage 2 is `m1n1/boot-ctxr.bin` (`f31a9b27`,
Aura v1.0.0b18). The kits `~/.local/state/k114s-recovery/owner-session-r3h` and `owner-session-r3h-promotion` keep
the previous slot pair and P9 for rollback.

Promoted Stage B (`2026-12-09`): `linux-k114s-r3b 7.3.0.r3k.spk-1` (`7.3.0-17.v272-23-k114s-r3k-spk-ARCH`,
`aurora-silicon/linux` `main` `f0e5ba150b9c` plus `patches/linux/r3k-spk.series`, carrying Stage B v2-only speaker
protection via `macaudio_j716_cfg` and `#3181`'s 10-nit floor; [r3k-kernel.md](r3k-kernel.md)) is Main, and Stage A `r3k`
(`linux-k114s 7.3.0.r3k-1`) is Backup. Configured Stage 2 is `m1n1/boot-ctxr.bin` (`26e16231`, Stage-B DTB `d7602874`).
The 8 Aurora `pipewire 1:1.6.11-2.5` packages are pinned in `holds.list`, and `speakerguardd-v2 1.0.0alpha.2-24`
protects `sgv2.voicing.k114` / `sgv2.mic.k114`. `~/.local/state/k114s-recovery/stage-b-20261209-promotion` keeps the
prior Stage A Main/Backup packages, Stage 2 `b3ecc0b1`, `limine.conf`, `p9.sh`, and `holds.list` for rollback.

Promoted Stage B (`2026-12-10`): `linux-k114s-r3b 7.3.0.r3l.spk-1` (`7.3.0-17.v272-24-k114s-r3l-spk-ARCH`,
`aurora-silicon/linux` `main` `f47b2bce56fe` plus `patches/linux/r3l-spk.series`; [r3l-kernel.md](r3l-kernel.md)) is now
**Main**, and proven Stage B `r3k.spk` (`linux-k114s 7.3.0.r3k.spk-1`) is rotated into **Backup** (both slots run
Stage B matching Stage 2 `26e16231` / DTB `d7602874`, while Stage A `r3k-1` stays archived for rollback).
`~/.local/state/k114s-recovery/owner-session-r3l-spk` and `stage-b-20261209-promotion` keep the rollback sets.

Promoted Stage B (`2026-12-11`): `linux-k114s-r3b 7.3.0.r3m.spk-1` (`7.3.0-17.v272-25-k114s-r3m-spk-ARCH`,
`aurora-silicon/linux` `main` `38bfb6b2bd37` carrying merged `#3181` at `ae95d771c491`, plus the 2-patch
`patches/linux/r3m-spk.series`; [r3m-kernel.md](r3m-kernel.md)) is now **Main**, and proven Stage B `r3l.spk`
(`linux-k114s 7.3.0.r3l.spk-1`, `7.3.0-17.v272-24-k114s-r3l-spk-ARCH`) is rotated into **Backup** (matching Stage 2
`26e16231` / DTB `d7602874`). `~/.local/state/k114s-recovery/owner-session-r3m-spk`, `owner-session-r3l-spk`, and
`stage-b-20261209-promotion` keep the rollback sets. Use PID-1 transient timers (`systemd-run --on-active=...`) rather
than background `nohup ... &` subshells for unattended scheduled reboots so tool-session teardown cannot cancel them.

Promoted Stage B (`2026-12-12`): `linux-k114s-r3b 7.3.0.r3n.spk-1` (`7.3.0-17.v272-26-k114s-r3n-spk-ARCH`,
`aurora-silicon/linux` `main` `b81fad6814df` + 2-patch `patches/linux/r3n-spk.series`; [r3n-kernel.md](r3n-kernel.md))
is now **Main**, and proven Stage B `r3m.spk` (`linux-k114s 7.3.0.r3m.spk-1`, `7.3.0-17.v272-25-k114s-r3m-spk-ARCH`)
is rotated into **Backup** (matching Stage 2 `26e16231` / DTB `d7602874`). Mesa Train 2
(`1:27.0.0_devel.20261211.242281.b55088aa4ee-1`) is verified on Zink/G17S. `~/.local/state/k114s-recovery/owner-session-r3n-spk`,
`nightly-20261212-mesa`, `owner-session-r3m-spk`, and `stage-b-20261209-promotion` keep the rollback sets.

Promoted Stage B (`2026-12-13`): `linux-k114s-r3b 7.3.0.r3o.spk-1` (`7.3.0-17.v272-27-k114s-r3o-spk-ARCH`,
`aurora-silicon/linux` `main` `c703963fe2fe` + 2-patch `patches/linux/r3o-spk.series`; [r3o-kernel.md](r3o-kernel.md))
is now **Main**, and proven Stage B `r3n.spk` (`linux-k114s 7.3.0.r3n.spk-1`, `7.3.0-17.v272-26-k114s-r3n-spk-ARCH`)
is rotated into **Backup** (matching Stage 2 `26e16231` / DTB `d7602874`). `mesa-aurora` / `vulkan-aurora`
`1:27.0.0_devel.20261211.242281.b55088aa4ee-2` is verified on Zink/G17S, and PMP/PMC/CLPC live DT & drivers verified
(`apple,static-voters` `0 1 3`). `~/.local/state/k114s-recovery/owner-session-r3o-spk`, `nightly-20261213-mesa`,
`owner-session-r3n-spk`, and `stage-b-20261209-promotion` keep the rollback sets.

Promoted Stage B (`2026-12-14`, owner-attended): `linux-k114s-r3b 7.3.0.r3p.spk-1` (`7.3.0-17.v272-28-k114s-r3p-spk-ARCH`,
`aurora-silicon/linux` `main` `fdd6cec08843` + `patches/linux/r3p-spk.series`, strict capture-privacy mode 1 and
`NTSYNC=m`; [r3p-kernel.md](r3p-kernel.md)) is **Main**, and proven `r3o.spk` (`linux-k114s 7.3.0.r3o.spk-1`) is
**Backup**, on Stage 2 `26e16231` / DTB `d7602874`. `omarchy-mac-boot 20261213-1` is installed. The Aura b21 + r3p-tree
Stage 2 test file is staged (`m1n1/boot-ctxr-b21-r3p-20261214.bin`, [stage2-b21.md](stage2-b21.md)) and must only be
armed with the owner at the Mac. `~/.local/state/k114s-recovery/owner-session-r3p-spk` and `owner-session-r3o-spk` keep
the rollback sets.

Promoted Stage B (`2026-12-16`, owner-attended): `linux-k114s-r3b 7.3.0.r3q.spk-1` (`7.3.0-17.v272-29-k114s-r3q-spk-ARCH`;
[r3q-kernel.md](r3q-kernel.md)) is **Main**, and proven `r3p.spk` (`linux-k114s 7.3.0.r3p.spk-1`) is **Backup**, on
Stage 2 `c30439d9` (Aura `v1.0.0b21` + `r3p` DTB `4a481d02`, skipping `v1.0.0b22` because of the `linux#6536` Touch ID
regression). Official signed Omarchy Edge Mesa (`1:27.0.0_devel.20261215.243611.3373905f2dc-1`) is verified and no longer
held. `~/.local/state/k114s-recovery/owner-session-r3q-spk`, `nightly-20261216-mesa` and `owner-session-r3p-spk` keep the
rollback sets.

Staged Stage B (2026-12-17, unarmed). [r3r.spk](r3r-kernel.md) (`linux-k114s 7.3.0.r3r.spk-1`) replaces r3p in
**Backup**. **Main** remains `linux-k114s-r3b 7.3.0.r3q.spk-1` and is the next boot. P9 passed. Stage 2 remains
`c30439d9`. The rollback set is in `~/.local/state/k114s-recovery/owner-session-r3r-spk/rollback`.

Promoted Stage B (`2026-12-18`, owner-attended): `linux-k114s-r3b 7.3.0.r3r.spk-1` is **Main** and `linux-k114s
7.3.0.r3q.spk-1` is **Backup** ([r3r-kernel.md](r3r-kernel.md)). Stage 2 is `8c26139f`: official signed `aura
1.0.0b21.3-1` plus the `r3r` DTB, with the loader override retired and `b22` still guarded
([stage2-b21.md](stage2-b21.md)). Edge Mesa is `bd50f401232-1`. The PR #525 Bluetooth fix is cold-boot verified on both
slots.

Promoted Stage B (2026-12-19). [r3s.spk](r3s-kernel.md) is **Main** (`linux-k114s-r3b 7.3.0.r3s.spk-1`,
`7.3.0-17.v272-31-k114s-r3s-spk-ARCH`). **Backup** is `linux-k114s 7.3.0.r3r.spk-1`. The base is Aurora Linux
`44e5d71a3b36` plus the single NOR write protection patch in [r3s-spk.series](../patches/linux/r3s-spk.series).
The one-shot Backup trial and ordinary Main boot each passed 41 checks. P9 pins both slots and no one-shot remains.
Stage 2 stayed at `8c26139f` (signed Aura `1.0.0b21.3-1`, r3r DTB `aa4590f3`). Edge Mesa is `72990c0f68f-2`.
The original r3r Main and r3q Backup are saved in `~/.local/state/k114s-recovery/owner-session-r3s-spk/rollback`.

Promoted Stage B (2026-12-20). [r3t.spk](r3t-kernel.md) is **Main** (`linux-k114s-r3b 7.3.0.r3t.spk-1`,
`7.3.0-17.v272-32-k114s-r3t-spk-ARCH`) and r3s is **Backup** (`linux-k114s 7.3.0.r3s.spk-1`). The base is Aurora Linux
`9e644d8c8d06` plus the same single NOR write protection patch. The one-shot Backup trial and ordinary Main boot each
passed 41 checks. Stage 2 stayed at `8c26139f`. Edge Mesa (`mesa-aurora`, `vulkan-aurora`, `mesa-aurora-fex-guest`)
is `1:27.0.0_devel.20261220.243657.d3ab9bb2a08-1`, installed through a guarded ordinary reboot with automatic rollback
(`nightly-20261220-mesa`). The r3s Main and r3r Backup are saved in `owner-session-r3t-spk/rollback`.

Promoted Stage B (2026-12-20), then rolled back. [r3u.spk](r3u-kernel.md) was promoted and then hard-reset three
times under desktop load, so it was rolled back (`agent-run`, see [r3u-kernel.md](r3u-kernel.md)). The live baseline is
**Main** `linux-k114s-r3b 7.3.0.r3s.spk-1` (`7.3.0-17.v272-31-k114s-r3s-spk-ARCH`) and **Backup** `linux-k114s
7.3.0.r3r.spk-1` (`7.3.0-17.v272-30-k114s-r3r-spk-ARCH`). Stage 2 is `m1n1/boot-ctxr.bin` `8c26139f`. Userland: stock
signed `hyprland 0.57.2-24` with `omarchy-hyprland-titlebars 0.7.4-13`, `omarchy-mac 0.2.14-4`,
`limine-snapper-sync 1.33.2-1`, `limine-mkinitcpio-hook 1.41.0-3` (held; adopted with local hooks preserved, `agent-run`), `omarchy-dev` / `omarchy-settings-dev 4.6.0.r9538.g88171d0-1`, `mesa-aurora
1:27.0.0_devel.20261220.243657.d3ab9bb2a08-2`, and Aurora `pipewire 1:1.6.11-2.5` (8 pinned).

The reset is reported upstream as [aurora-silicon/linux #7199](https://github.com/aurora-silicon/linux/issues/7199).

**Guard:** do not re-promote `r3t.spk` or `r3u.spk`, and do not promote any future post-`r3s` kernel unattended. It
needs an active-use soak on Backup first, because `r3u.spk` passed 43/43 automated checks and still crashed under real
load.

**Gate for every kernel candidate after r3g.pr3461** (r3h and later): do not trial or promote a candidate unless its
tree contains aurora-silicon/linux #3458 and #3461, either as carried patches or because its `main` base already has
them. Without them the AirPods (HFP) microphone is lost. r3h (`docs/r3h-kernel.md`) now carries #3458 and #3461: it
was rebuilt on a `main` that includes both. The earlier r3h build on `e070a17ceb8d` carries neither and must not be
trialed.

After each boot, check that the bar's Bluetooth indicator matches `bluetoothctl show | grep -E '^\s*Powered:'`. Never
print the unfiltered output, which includes the controller address (see docs/r3-bluetooth-audio.md).

## Steps

1. **Packages.** From a fresh checkout of the nightly runbook, create a temporary file with `mktemp` and keep its path
   as `update_proof`. Run `tools/k114s-edge-update-check preflight > "$update_proof"` before `omarchy update -y`.
   Preflight uses a private pacman database. It verifies the planned Edge archives against the repository digests and
   trusted signatures, then applies the Omarchy patches in a disposable root. If a patch conflicts, refresh or retire
   it through the [existing patch workflow](omarchy-patches.md#refreshing-without-asking-owners-standing-rule), then rerun
   preflight. If preflight still fails, skip the package update and report the reason.

   Run `omarchy update -y` as soon as preflight passes. Use `tools/k114s-edge-update-check report "$update_proof"` after
   it returns. The report compares the installed package versions and manifests with preflight, runs P9, and prints the
   verified Main, Backup and Stage 2 state and whether the new root snapshot has a Limine menu entry. Omarchy refreshes
   its own package lists, so Edge can publish another build in the interval between the two commands. A mismatched build
   or a failed P9 holds reboots. Diagnose it, qualify the installed build and rerun verification before proceeding. On
   greetd, P9 uses the greeter's packaged Lua overlay and checks its effective DCP colour setting. The overlay
   is qualified against the signed settings archive separately from the command patches. Use
   `preflight --current` for the installed build when it is still available from Edge. If it has been superseded, verify
   the live patch set and P9, and qualify the replacement before the next update. Remove the temporary proof file at the
   end of the package step. Then check:
   - Verify that `checkupdates` lists no packages after `omarchy update -y`. Record the UTC timestamp and result. This records the package state at that time.
   - If a later `checkupdates` run lists packages, record its timestamp and list separately. It does not turn the earlier empty result into a failure. Run the package step again in the next nightly window.
   - `#262` is closed after passing Plymouth boot checks; still confirm `coredumpctl list | grep -i plymouth` shows no new dumps;
   - run `linux/plymouth-k114s-status` and rebuild the local Plymouth package when Arch Linux ARM ships a newer release, per [Plymouth on K114s](plymouth-k114s.md) (a `plymouth` line in the pre-update `checkupdates` means the update will replace the local build; record it in the report);
   - `sudo -n /usr/local/lib/omarchy-k114s/omarchy-patches-apply` shows active patches in place (or superseded cutouts already skipped by `k114s-edge-update-check`), or refresh any that
     don't fit, as PR #248 did;
   - the speaker gate passes and `systemctl --failed` is empty;
   - `/lib/firmware/apple/isp_2226_02XX.dat` is present. If it is gone, re-carve it as `docs/r3-camera.md` describes.
2. **Upstream deltas** against what is running:
   - aurora-silicon/linux `main` (the base in the newest `patches/linux/r3*.series` header);
   - aurora-silicon/mesa `aurora-wip` (the installed `mesa-aurora` version names the commit);
   - aurora-silicon/aura `main`, against the configured loader Aura `1.0.0b21.3-1` (`1.0.0b21-gb31fa7f6`, Stage 2 `8c26139f`; skipping
     `v1.0.0b22` on Touch ID Macs until `linux#6536` is resolved);
   - omacom/omarchy-mac-pkgs, and the omacom/omarchy-pkgs `pkgbuilds/` for the packages we install.

   Pick out the changes that touch the T6050, K114/K116, M5, G17 or AGX3 hardware, or code our series uses. If nothing
   relevant changed, skip steps 3 to 7 for the update and say so in the report, but still run step 8.
3. **Kernel** (when relevant). Rebase the current series onto the new `main`:
   - drop what main now carries and re-cut what conflicts, as `docs/r3e-kernel.md` sections 1 and 2 describe (Stage A `r3j`/`r3k` carry only the NOR write gates and speaker-off patches, while promoted Stage B `r3k.spk`/`r3l.spk` carry NOR write gates, v2-only speakers, and `#3181`'s 10-nit floor in `patches/linux/r3l-spk.series` — upstream main now carries camera no-light/centered indicator, #2694 EDR, and #3105 brightness floor);
   - build with a new release name, and package it into the **Backup** slot (whichever of `linux-k114s` and
     `linux-k114s-r3b` is not Main);
   - add the PKGBUILD and `check-package.sh` cases, then run `validate-config.py`, the QEMU smoke test and
     `check-package.sh` against both other kernels;
   - open a PR, and merge it on green CI alone.
4. **Mesa** (when relevant). Prefer the official signed Omarchy Edge `mesa-aurora`, `vulkan-aurora` and
   `mesa-aurora-fex-guest`, which are no longer held in the live `holds.list` or `pacman.conf`. Build locally only if Edge
   lags behind a required fix: build `mesa-aurora` and `vulkan-aurora` at the new `aurora-wip`, as the
   `~/k114s-build/build/mesa-*` builds did. `meson test` must show 0 failures.
5. **Loader** (when Aura has relevant changes and `main` builds as an ESP Stage 2; aura#509 and #511). Build Aura `main`
   with the Omarchy logo. Do not apply the old K114s camera-row patch (`patches/aura/camera-b15/0001`): it is obsolete,
   because Aura b18 and later read the T6050 ISP id from the ADT. Assemble a Stage 2 test file with the pinned tree and
   the configured trailer, and check that the same recipe rebuilds the configured file byte for byte.
6. **Kits.** Copy the newest kits in `~/.local/state/k114s-recovery/`:
   - `owner-session-r3l-spk` and `stage-b-20261209-promotion` (latest Stage B promotion/rollback kits alongside `owner-session-r3h` one-shot Backup trial and `owner-session-r3h-promotion` slot move, P9 by atomic rename, postboot comparison) for a kernel. They carry the hardening from the 2026-11-30
     reviews: update locks before any reboot or transaction, exact menu acceptance (only the rebuilt entry's `path:` hash
     and `Kernel version:` comment may change), an atomic check receipt, and space guards on every restore path;
   - `owner-session-mesa2` for packages;
   - `owner-session-camera` for a Stage 2 (arm, gate, check, promote);
   - `owner-session-macboot-adopt`, `owner-session-aura-b17-adopt`, and `stage-b-20261209-promotion` for promoting or rolling back an `omarchy-mac-boot` or Stage 2
     update (re-evaluated, then promoted with automatic rollback).

   Update every hash, version and slot name. Verify every kit offline (`sha256sum -c`, `pacman-key --verify` where
   signed, `check-package.sh`, `validate-config.py`, and QEMU smoke for kernels) before staging or arming.
7. **Trials, one at a time.** After each boot, run the kit's check. Promote only on PASS. Record any failing
   gates, file an issue, and leave the promoted state as it was.
   The panel mode (height, notch shown or hidden) follows upstream's default and is recorded as INFO only: it never
   fails a check, blocks a promotion or triggers a rollback (owner, 2026-12-01). The 120 Hz probe stays a gate.
   1. packages (Mesa): a guarded ordinary reboot with automatic rollback;
   2. kernel: stage into Backup from an ordinary boot, then a one-shot trial, then promote;
   3. Stage 2: prepare the `aura-try` trial and boot it with the owner at the Mac. A spent trial falls back on
      the next start. The K114s trial watchdog did not arm in the observed test, so the owner may have to hold
      the power button and start again. [Observed Stage 2 trial](r3d-stage2.md)
8. **One upstream PR head per night** (owner's decision, 2026-11-25: "Fold into nightly"). Our draft upstream PRs need a
   hardware result from a boot of their exact head before they leave draft. As of 2026-12-09: `linux-k114s-nvram-2026-11-25`
   (#3103), `linux-k114-macaudio-jack-2026-11-25` (#3104), `linux-k114s-brightness-floor-2026-11-25` (#3105, merged
   2026-12-01), #2009 (merged 2026-12-05), and #2285 (merged 2026-12-07) are merged; `linux-2115-sep-dt-rework-2026-11-25`
   (#2115, closed 2026-12-05) and `aura-k114s-camera-row-2026-11-25` (aura#515, closed 2026-11-29) are closed. The sole
   remaining open draft PR awaiting an attended hardware result is `linux-k114s-min-brightness-2026-11-26`
   ([aurora-silicon/linux#3181](https://github.com/aurora-silicon/linux/pull/3181), forward-merged onto `main` at
   `acd4229d3126`).

   **The nightly run prepares; the boot is attended.** A PR head that hangs before userspace is not recovered by the
   Limine one-shot or `aura-try` alone: someone has to hold the power button (the loader's trial watchdog does not arm
   on this Mac, `docs/r3-integration.md`). So each night take the oldest PR that has no head result yet, prepare it, and
   ask in the morning report for an attended window; boot it only while the owner is at the Mac and says go:
   - **Kernel PRs** (#3104, #3105): build the head as upstream would (a kernel from the PR branch with this Mac's config),
     keeping the K114s patches the head needs to boot and naming each one in the result, and package it into the
     **Backup** slot through a stage kit whose rollback set holds the current Backup package, image and `limine.conf`.
     Boot it once by a Limine one-shot under the same gates as step 7.
   - **Device-tree PRs** (#3103, #2115): the tree comes from the Stage 2, not the kernel package, so build a Stage 2 test
     file whose tree is the K114s board file at the PR head (with the includes the head needs) and boot it once by
     `aura-try`, with the running kernel. The upstream board file has no Wi-Fi node, so the trial boot has no network
     and the agent cannot reach it: the kit must reboot back to Main by itself once its check unit has written the
     result (as the #3103 kit did). The #2115 kit on 2026-11-25 did not, and the Mac sat on the trial boot until the
     owner rebooted it. On such a trial boot (a PR tree with no Wi-Fi node) the after-boot Tailscale check is
     recorded as "no network, expected" and the coordinator is not messaged (owner's rule, 2026-11-26); the check on
     the boot back to Main stays strict.
   - **Loader PRs** (aura#515): a Stage 2 test file built from the PR head, booted once by `aura-try`.
   - **Never promote a PR-head build**: Main and the configured Stage 2 stay as they were, and the next boot returns to
     them.
   - **Put the known-good Backup back from Main**: after the result is recorded, first return to an ordinary boot of
     Main (the one-shot is spent; reboot through the ordinary-reboot gate if needed), then reinstall the saved Backup
     package from Main, restore Main's image and block as the stage kits do, and check that P9 holds with the original
     Backup pin before any other boot. A PR-head build never stays installed past its window.
   - run the checks that PR's text says are open (its "Not yet" list) and the kit's usual gates;
   - post the result on the PR as a hardware row for that head SHA, following the destination's rules (no AI
     attribution in aurora-silicon repos). Mark the PR ready only when the row covers everything its "Not yet" list asked
     for;
   - record the post in `ledger/outgoing.json`.

   Ensure v2-only speaker protection holds (`speakerguardd-gate explain --wait 0`, `speakerguardd-selfcheck verify`,
   active `speakerguardd-v2` units) on Stage B kernels/DTs, and run `speaker-readiness.sh` on Stage A trials.
9. **Docs.** Update the status lines of the docs that changed (kernel, Stage 2, camera, matrix rows) through a docs PR.
10. **Report** in the morning to the **K114s bring-up thread**, and post to **T3 Ops inbox** (`omarchy-pc`) only for
    blockers, escalations, or new owner decisions (never routine completions or informational closeouts per
    `home-repo/AGENTS.md`). List concisely what was promoted or staged, what was tried and failed (with the failing
    gates), what was skipped and why, what is new upstream, and anything that needs the owner.
11. **Verify and settle.** Run final live hardware/unit safety checks (`speakerguardd-gate explain --wait 0`,
    `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin`, `p9.sh`, `systemctl --failed`,
    `systemctl --user --failed`, filtered `k114s-boot status`) and settle this thread when done (`t3_thread_organize` `settle`).

## Way back

Each kit keeps its rollback set under `/var/lib/k114s-recovery/<kit>/`:
- **kernel:** the previous image, `limine.conf` and the package;
- **Stage 2:** the previous `boot-ctxr.bin`, loader override and pinned trees, in `promote-before/`;
- **packages:** the signed or previous local builds.

The Backup kernel entry and the macOS repair tool (`docs/k114s-boot.md`) remain the last resort.
