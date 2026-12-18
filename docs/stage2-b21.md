# Stage 2 trial: Aura v1.0.0b21 + the r3p tree (prepared 2026-12-14)

## Adopted official signed Aura 1.0.0b21.3-1 + r3r DTB (2026-12-18)

This replaces the `c30439d9` image and the loader override described below, which remain as the 2026-12-14/15 record.

| Part | Bytes | sha256 |
| --- | --- | --- |
| official signed Omarchy Edge package `aura 1.0.0b21.3-1` | | `fed8f2c675d99996cebd49d8ae98ef5b03ddbdc431f8d96e505de9b510c9baa6` |
| its loader `m1n1.bin` | 4,079,616 | `1529967e6bfac605af0b3019b510806557f5e8c2631a119b19a744adc9b6fe15` |
| r3r device tree | 254,801 | `aa4590f3050d3590aeacedca2135201e0741f23549476d2fa831677e33e423a9` |
| aurora12 U-Boot tail `25817df4` | 400,969 | |
| promoted Stage 2 `m1n1/boot-ctxr.bin` | 4,735,386 | `8c26139f1d9e85ab38e2dadf04fcf1a0f698b38e3cc62d804683d11c2259b4cd` |
| synchronized `m1n1/boot.bin` | 10,190,064 | `3f034428b46021d865795a4cdb47ffb99a827194cb7da3e4711e52441c1e7593` |

- **Live:** the device tree reports `1.0.0b21-gb31fa7f6`, with no `aurora,sep-handoff`.
- **Checks:** both attended trials and the promoted boot passed all 37 gates (`B21.3-CHECK`: Main `r3r` boot
  `ea892f17`, Backup `r3q` `db7f5e57`, promoted Main `r3r` `4ab6e4f3`): exact live Stage 2, MTE active, Touch ID
  (`apple_sep`, 1 enrolled identity restored, unlock preflight), all 6 `tas2764` speaker amps (`v2=1`), camera, 120 Hz,
  Zink/Vulkan, Bluetooth powered with 0 latches, Wi-Fi, SSH, Tailscale 443 to 3773, 0 failed units,
  `apple-sio probe: 0` and `p9.sh` PASS.
- **Retired:** the hand-built override `/usr/lib/asahi-boot/m1n1-ctxr.bin` and the stale
  `/etc/pacman.d/hooks/99-k114s-aura-override-watch.hook`.
- **Still guarded:** `aura` stays held (`holds.list` / `IgnorePkg`), with `00-k114s-aura-qualification.hook`
  (`98b5d29e`) and `M1N1_UPDATE_DISABLED=1`, so `v1.0.0b22` (Touch ID warning, `linux#6536`) stays blocked.
- **Rollback:** `~/.local/state/k114s-recovery/stage2-b21.3-20261218/` and
  `/var/lib/k114s-recovery/stage2-b21.3-20261218/promote-before/`. The macOS recovery pair in
  `k114s-repair/configured/` holds the proven `c30439d9` + `4a481d02` (`stage-b-b21-20261215`).

**Status: promoted 2026-12-15 (agent-run, owner at the Mac).** The configured Stage 2 is now `c30439d9` (Aura b21
`8a734aa9` + r3p tree `4a481d02`), and both pinned trees are r3p. The way back is `rollback.sh` in Linux or the macOS
repair tool (`k114s-repair/configured/` still holds `26e16231` + `d7602874`).

| Boot | Kernel | Result |
| --- | --- | --- |
| Trial, Main (02:12Z) | r3p `7.3.0-17.v272-28-k114s-r3p-spk-ARCH` | `B21-CHECK trial main: PASS (0 failed)` |
| Trial, Backup (02:32Z) | r3o `7.3.0-17.v272-27-k114s-r3o-spk-ARCH` | `B21-CHECK trial backup: PASS (0 failed)` |
| Promoted, Main (02:52Z) | r3p | `B21-CHECK promoted main: PASS (0 failed)` |

Each check covered: Stage 2 `1.0.0b21`, QSPI disabled with no flash child or nvram alias, the GPU OPP tables populated
(13 of 14 `operating-points-v2` entries, the first being the off state; `apple,afr-opp` and `apple,cs-opp` 14 of 14),
zink GL and Vulkan rendering on G17S, the ISP camera node, `speakerguardd-gate v2=1` and `selfcheck verify`, eDP at
120 Hz, 0 failed units, no Oops/WARNING/BUG, and Tailscale serve. ESP free after promotion: 104,787,968 bytes.
No trial hung. The offline check's ESP space gate double-counts files already staged, so it reported a false FAIL
on the second run; the real headroom during promotion was ~99.8 MB.

The owner chose b21 over a tree-only refresh on b18 ("we want the latest").
The kit is `~/.local/state/k114s-recovery/stage2-b21-20261214/` (README there).

## Today's configured image (verified 2026-12-14, agent-run)

| Part | Bytes | sha256 |
| --- | --- | --- |
| `m1n1/boot-ctxr.bin` (configured Stage 2) | 4,502,127 | `26e16231569dc6e6…` |
| loader: `/usr/lib/asahi-boot/m1n1.bin` (`aura 1.0.0b18.r20261203-2`, `1.0.0b18-gbddf4541`) | 3,850,240 | `8bddf13b69111304…` |
| pinned tree (`k114s-repair/k114s.dtb` and `/usr/local/lib/omarchy-k114s/k114s.dtb`) | 250,918 | `d7602874173abcb6…` |
| gzip U-Boot tail (uboot-aurora `2026.07.aurora12-1`, from `m1n1/boot.bin` `fdbfb902`) | 400,969 | `25817df46db35588…` |

There is no loader override (`m1n1-ctxr.bin`). The loader, the tree and the tail, concatenated, give `26e16231` byte for byte.
`update-boot-ctxr` run in a scratch `OMARCHY_ROOT` gives the same file. Stage 1 is `1.0.0b13-g22b71758`.
The b18 package's commit `bddf4541` is not on aurora-silicon/aura.

## The trial file

| Part | Bytes | sha256 |
| --- | --- | --- |
| Aura `v1.0.0b21` (`4dbe902be7f3`), `build/native/k114s-build-stage2` | 4,161,536 | `8a734aa9320128d4…` |
| r3p.spk-1 `t6050-k114s.dtb` | 255,700 | `4a481d025d6abd18…` |
| the same U-Boot tail | 400,969 | `25817df46db35588…` |
| **`m1n1/boot-ctxr-b21-r3p-20261214.bin`** | **4,818,205** | **`c30439d97fb2acc1…`** |

- **Build:** the repository recipe with `RELEASE=1 CHAINLOADING=1 USE_CLANG=1 ESP_STAGE2=1`, the Omarchy logos, `ARCH` unset,
  clang 23.1.3 and rustc 1.89.0. Two clean builds gave identical output.
- **Upstream download:** the `aura-1.0.0b21-stage2.zip` `aura.bin` (4,194,304 B, `cf07da21`) matches its published
  checksum. It has the same commit and flags, but was built with GCC 15.2 and rustc 1.100.1, uses the Aurora logo and is
  marked `hardware_tested=false`. It is not used: the native build keeps the Omarchy logo and the pinned toolchain.
- **Size:** the file fits Aura's 16 MiB slot.
- **Tail:** passes `gzip -t`.
- **Board:** the root `compatible` includes `apple,k114s`.
- **Not used:** aura `main` and Edge's `aura 1.0.0b20.r140.g4c41805a-1` (another source revision).
- **Hook proof:** `update-boot-ctxr` in a scratch root with override = b21 and pinned tree = r3p writes `c30439d9`. So
  promotion is the override plus both pinned trees.

### What changed b18 to b21 that this trial exercises

- **No camera patch:** b18 and later derive the T6050 ISP id from the ADT.
- **GPU operating points:** `t6050_gpu_opps()` is identical in tag b18 and tag b21. Other parts of `kboot_gpu.c` changed
  (other SoCs, the 27.2 G17S firmware row). The r3p tree is the first configured tree with the GPU's three OPP tables:
  `operating-points-v2` (14 entries, with SRAM voltages), `apple,afr-opp` and `apple,cs-opp` (14 each). This Mac's ADT has
  `perf-state-count` 14 and `perf-state-table-count` 2, and the AFR and CS tables are 1 die × 14 (agent-run, counts only).
  That is the shape Aura fills.
- **aura#714 (b19+):** Aura enables the flash of any `nvram`-labelled partition under the boot NOR controller the ADT names.
  The r3p tree has no `/aliases/nvram`, no node labelled `nvram` and no `jedec,spi-nor` node. Its QSPI controller
  (`spi@505118000`) is `disabled` and has no child (the kit's `dtb-gate.py`, agent-run).
- **New T6050 code:** display firmware pins for 27.2.1, the HDMI fixed route and `aurora,*` `/chosen` names. All of it runs
  on the trial boot.

## Trials and checks

- **Both slots:** Stage 2 is shared by Main and Backup, so the trial runs once on each before promotion. Main uses
  `aura-try` only. Backup uses a Limine one-shot to the Backup entry (`k114s-boot-once arm <entry> --with-stage2-trial`)
  and then `aura-try`. The Backup entry must be a proven kernel, not a kernel under trial.
- **The check** (`check.sh`, once per boot) requires:
  - the trial path in `/chosen/aurora,trial`, a spent `aura-try` and Stage 2 `1.0.0b21`;
  - QSPI disabled with no flash child and no `nvram` alias or label;
  - the three GPU OPP tables populated (counts only);
  - zink GL and Vulkan rendering (`es2gears_wayland`, `vkgears`) and the camera bound to `apple-isp`;
  - `speakerguardd-gate` `v2=1` and `speakerguardd-selfcheck verify`;
  - eDP at 120 Hz, 0 failed system and user units, no Oops/WARNING/BUG line, and Tailscale 443 → `127.0.0.1:3773`.

  The panel mode is INFO only.
- **Kernel changes:** a PASS counts only for the kernel release it ran on. A kernel installed into a slot after its trial
  voids that slot's PASS.

## Promotion

`promote.sh` runs under pacman's `db.lck` and makes these changes:
- installs the b21 loader as `/usr/lib/asahi-boot/m1n1-ctxr.bin`;
- writes r3p `4a481d02` to both pinned trees;
- runs `update-boot-ctxr`, which must write `c30439d9`;
- changes P9's Stage 2, tree, message and override lines only, leaving the kernel kits' slot lines alone;
- points `/etc/omarchy-mac-boot/owner-boot-chain` at the new Stage 2.

It first keeps a rollback set in `/var/lib/k114s-recovery/stage2-b21-20261214/promote-before/`. A failure after the first
write rolls back automatically.

## Kernel installs (hook 96)

`96-omarchy-j714s-boot-ctxr.hook` runs `update-boot-ctxr` on every kernel or `asahi-boot` path change. It runs even with
`M1N1_UPDATE_DISABLED=1`, which stops only `update-m1n1` (so `m1n1/boot.bin` and its tail stay as they are). It rebuilds
`m1n1/boot-ctxr.bin` as:
- the loader override, if present, else the package's `m1n1.bin`;
- then the pinned tree, the ESP copy first;
- then `boot.bin`'s U-Boot tail.

So:
- **Before promotion,** the r3p kernel install rebuilds `26e16231` (no override, `d7602874`). The trial file has its own
  name, the hook never touches it, and `aura-try` is not affected.
- **After promotion,** the same rebuild gives `c30439d9`.
- **After a rollback,** it gives `26e16231` again.

Each kit script refuses while a package transaction runs. `promote.sh` and `rollback.sh` hold `db.lck` themselves.
The kernel package does not change the pinned tree. A new `uboot-aurora` or `aura` package (both held) would change the
tail or loader: re-trial then.

## Way back

- **Linux:** `rollback.sh` returns everything to the configured state (`26e16231`, `d7602874`, no override, P9, the
  boot-chain record, `aura-try` spent).
- **macOS, if Linux does not start:** the macOS repair tool now restores the configured set kept on the ESP in
  `k114s-repair/configured/` (`boot-ctxr.bin` `26e16231` and `k114s.dtb` `d7602874`):
  - `sudo ./k114s-repair rollback stage2` restores that set when the folder exists, and never falls back to the pre-r1
    backup while it does;
  - `rollback configured` does the same and stops when the folder is absent;
  - both spend an armed `aura-try` first, then write the tree, then the Stage 2;
  - only pairs listed in the tool's `CONFIGURED_SETS` are accepted, and each Stage 2 must be exactly its listed loader,
    tree and tail.

  Then, in Linux, run `rollback.sh` to remove the override and fix P9 before any package update.
  Test: `tests/macos/test-configured-rollback.sh`. The tool also lists the b18 and b21 loaders and the aurora12 tail.
- **macOS without the tool:** a plain `cp` of `k114s-repair/configured/boot-ctxr.bin` over `m1n1/boot-ctxr.bin`, with
  `shasum -a 256` before and after (the kit README has the exact lines).

## ESP space

| When | Free |
| --- | --- |
| Before staging | 114.7 MB |
| After staging (configured set and trial file) | ~105.2 MB |
| During promotion | ~100 MB at its lowest |

The floor is 95,000,000 bytes. Removing the trial file after promotion or rollback gives back 4.8 MB.
