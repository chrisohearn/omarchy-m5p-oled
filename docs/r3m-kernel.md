# r3m.spk kernel candidate (promoted Stage B Main, 2026-12-11)

`r3m.spk` rebases the promoted Stage B K114s kernel series onto Aurora Silicon Linux `main` at
[`38bfb6b2bd37`](https://github.com/aurora-silicon/linux/commit/38bfb6b2bd3762d3524abd68f20247e12650d38d)
(137 commits ahead of `f47b2bce56fe`, carrying upstream
[`#3181`](https://github.com/aurora-silicon/linux/pull/3181) merged at `ae95d771c491`).

- **Pinned tree & release:** `169e1344fcae6a741cb5d46f7d32ec5559dd71c4`, `localversion.10-pkgrel`
  `-17.v272-25-k114s-r3m-spk`, kernel release `7.3.0-17.v272-25-k114s-r3m-spk-ARCH`.
- **Series ([`r3m-spk.series`](../patches/linux/r3m-spk.series)):**
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`,
     removes `GD25UF64E` (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and deletes
     `nvram` and `flash@0` from `arch/arm64/boot/dts/apple/t6050-k114s.dts` while keeping `&qspi`
     disabled.
  2. `0002-K114s-enable-v2-only-speakers.patch`: maps `apple,k114-macaudio` to
     `macaudio_j716_cfg` (`spk_v2_only = true`, without editing shared J714/J716 structs;
     tracked upstream in [`#5595`](https://github.com/aurora-silicon/linux/pull/5595)).
  - *Retired from local series:* `apple,min-brightness = <10>` on `&panel` (`#3181` merged into
    `aurora-silicon/linux` `main` at `ae95d771c491`).

## Live slot layout (`2026-12-11`)

- **Main:** `linux-k114s-r3b 7.3.0.r3m.spk-1` (`7.3.0-17.v272-25-k114s-r3m-spk-ARCH`, Limine
  default `Omarchy/linux-k114s-r3b`).
- **Backup:** proven Stage B `linux-k114s 7.3.0.r3l.spk-1` (`7.3.0-17.v272-24-k114s-r3l-spk-ARCH`,
  matching Stage 2 `26e16231`; earlier Stage B `r3k.spk-1` and Stage A `r3k-1` kept in rollback).
- **Stage 2 & DTB:** `m1n1/boot-ctxr.bin` (`26e16231`, Stage-B DTB `d7602874`).
- **Audio stack & holds:** 7 installed Aurora `pipewire 1:1.6.11-2.5` packages
  (`gst-plugin-pipewire`, `libpipewire`, `pipewire`, `pipewire-alsa`, `pipewire-audio`,
  `pipewire-jack`, `pipewire-pulse`, providing `pipewire-speaker-graph>=3`) remain pinned with
  `alsa-card-profiles` in `/usr/local/lib/omarchy-k114s/holds.list` and `/etc/pacman.conf`;
  legacy `speakersafetyd` and `speakerguardd` stay masked while `speakerguardd-v2 1.0.0alpha.2-24`
  enforces live v2 protection (`wiring cbba18ec53f0a442`, `AID49` tuning `8599c34b8d09`).
- **Rollback archives:** `~/.local/state/k114s-recovery/owner-session-r3m-spk`,
  `~/.local/state/k114s-recovery/owner-session-r3l-spk`, and
  `~/.local/state/k114s-recovery/stage-b-20261209-promotion`.

## Packaging & initramfs checks

- `Image`: 55,495,168 bytes (`linux-k114s-r3b-7.3.0.r3m.spk-1-aarch64.pkg.tar.xz`: 1,974 modules,
  46 DTBs).
- Both Backup and Main UKI initramfs sections (`/boot/efi/EFI/Linux/omarchy_linux-k114s.efi` and
  `/boot/efi/EFI/Linux/omarchy_linux-k114s-r3b.efi`) verified clean of `appledrm` and
  `dcp_fabric_core` via `lsinitcpio` and `p9.sh`.

## Artifacts

| Artifact | SHA-256 |
| --- | --- |
| Main (`linux-k114s-r3b-7.3.0.r3m.spk-1-aarch64.pkg.tar.xz`) | `b2a344166d3934127b0b5be6f4defe291a5ebc33aefa9d8d1b4860abffb50642` |
| Backup candidate (`linux-k114s-7.3.0.r3m.spk-1-aarch64.pkg.tar.xz`) | `942c220d4a1e5e50626928ea7e0b8c34d6fe07c4f9c3fa316289ece871978bd9` |
| Image | `2c3b665edc3bb14890ef26a86bdb0f4fd6b483b220608f7a0d727eb1be7af641` |
| Config | `6fdef20767eccd5b65362e1740716c41111ab89d229854632fba205eb9f1a27b` |
| Packaged `t6050-k114s.dtb` | `d7602874173abcb69b31a175493748009bf9e2a512e975f30546e1c25158cf3c` |
| Promoted Main UKI (`omarchy_linux-k114s-r3b.efi`) | `9af850ff20f0672375929be001c3885728caa3d3418cb189733c4369aaaded10` |

## Live boot verification (`2026-12-11`)

- **Backup one-shot trial (`2026-12-11 02:22:46` MST):** `uname -r` =
  `7.3.0-17.v272-25-k114s-r3m-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `LoaderEntryOneShot` consumed cleanly, `speakerguardd-gate explain --wait 0` returned `v2=1`,
  `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` passed
  (kernel/hardware/voicing/graph/mic), `sgv2.voicing.k114`/`sgv2.mic.k114` active with legacy
  `speakersafetyd`/`speakerguardd` masked, 7 installed Aurora `pipewire 1:1.6.11-2.5` packages +
  `IgnorePkg` holds intact, `eDP-1` `3024x1986@120Hz`, 10-nit brightness floor logged in `dmesg`,
  QSPI `/proc/device-tree/soc/spi@505110000/status` `disabled`, `0` failed system/user units,
  Tailscale `443` `/` -> `http://127.0.0.1:3773`, Bluetooth `Powered: yes`, `isp_2226_02XX.dat`
  intact, `0` Plymouth coredumps.
- **Ordinary Main boot (`2026-12-11 02:31:20` MST):** `uname -r` =
  `7.3.0-17.v272-25-k114s-r3m-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `k114s-boot status` shows Main `7.3.0-17.v272-25-k114s-r3m-spk-ARCH <- running now`, Backup
  `7.3.0-17.v272-24-k114s-r3l-spk-ARCH`, `Next boot: Main (no test boot pending)`, Stage 2
  `26e16231`, `p9.sh` passed (`ESP free: 114831360`), `speakerguardd-gate` `v2=1`,
  `speakerguardd-selfcheck verify` passed, `sgv2.voicing.k114`/`sgv2.mic.k114` defaults active,
  `eDP-1` `3024x1986@120Hz`, 10-nit floor logged, QSPI `/proc/device-tree/soc/spi@505110000/status`
  `disabled`, `0` failed system/user units, Tailscale `443` `/` -> `http://127.0.0.1:3773`,
  Bluetooth `Powered: yes`, `k114s-panel-off --check` exited `0`, `checkupdates` clean at
  `2026-12-11T09:33:20Z` (`exit 2`).
