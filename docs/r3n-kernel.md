# r3n.spk kernel candidate (promoted Stage B Main, 2026-12-12)

`r3n.spk` rebases the promoted Stage B K114s kernel series onto Aurora Silicon Linux `main` at
[`b81fad6814df`](https://github.com/aurora-silicon/linux/commit/b81fad6814df7cfda6497d5c48f3eeb16badb6d9)
(283 commits ahead of `38bfb6b2bd37`).

- **Pinned tree & release:** `4a2d42f0fdbdb70f44d4504db28bfe6b1a05b8c9`, `localversion.10-pkgrel`
  `-17.v272-26-k114s-r3n-spk`, kernel release `7.3.0-17.v272-26-k114s-r3n-spk-ARCH`.
- **Series ([`r3n-spk.series`](../patches/linux/r3n-spk.series)):**
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`,
     removes `GD25UF64E` (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and deletes
     `nvram` and `flash@0` from `arch/arm64/boot/dts/apple/t6050-k114s.dts` while keeping `&qspi`
     disabled.
  2. `0002-K114s-enable-v2-only-speakers.patch`: maps `apple,k114-macaudio` to
     `macaudio_j716_cfg` (`spk_v2_only = true`, without editing shared J714/J716 structs;
     tracked upstream in [`#5595`](https://github.com/aurora-silicon/linux/pull/5595)).

## Live slot layout (`2026-12-12`)

- **Main:** `linux-k114s-r3b 7.3.0.r3n.spk-1` (`7.3.0-17.v272-26-k114s-r3n-spk-ARCH`, Limine
  default `Omarchy/linux-k114s-r3b`).
- **Backup:** proven Stage B `linux-k114s 7.3.0.r3m.spk-1` (`7.3.0-17.v272-25-k114s-r3m-spk-ARCH`,
  matching Stage 2 `26e16231`).
- **Stage 2 & DTB:** `m1n1/boot-ctxr.bin` (`26e16231`, Stage-B DTB `d7602874`).
- **Graphics stack (Mesa Train 2):** `mesa-aurora`, `vulkan-aurora`, and
  `mesa-aurora-fex-guest` `1:27.0.0_devel.20261211.242281.b55088aa4ee-1` (`zink Vulkan 1.4(Apple
  M5 Pro (G17S B1) (AURORA_BOREALIS))`, `4.6 (Core Profile) Mesa 27.0.0-devel (git-b55088aa4e)`,
  `OpenGL ES 3.2 Mesa 27.0.0-devel (git-b55088aa4e)`).
- **Audio stack & holds:** 7 installed Aurora `pipewire 1:1.6.11-2.5` packages
  (`gst-plugin-pipewire`, `libpipewire`, `pipewire`, `pipewire-alsa`, `pipewire-audio`,
  `pipewire-jack`, `pipewire-pulse`, providing `pipewire-speaker-graph>=3`) remain pinned with
  `alsa-card-profiles` in `/usr/local/lib/omarchy-k114s/holds.list` and `/etc/pacman.conf`;
  legacy `speakersafetyd` and `speakerguardd` stay masked while `speakerguardd-v2 1.0.0alpha.2-24`
  enforces live v2 protection (`wiring cbba18ec53f0a442`, `AID49` tuning `8599c34b8d09`).
- **Rollback archives:** `~/.local/state/k114s-recovery/owner-session-r3n-spk`,
  `~/.local/state/k114s-recovery/nightly-20261212-mesa`,
  `~/.local/state/k114s-recovery/owner-session-r3m-spk`, and
  `~/.local/state/k114s-recovery/stage-b-20261209-promotion`.

## Packaging & initramfs checks

- `Image`: 55,495,168 bytes (`linux-k114s-r3b-7.3.0.r3n.spk-1-aarch64.pkg.tar.xz`: 1,974 modules,
  46 DTBs).
- Both Backup and Main UKI initramfs sections (`/boot/efi/EFI/Linux/omarchy_linux-k114s.efi` and
  `/boot/efi/EFI/Linux/omarchy_linux-k114s-r3b.efi`, 89 `.ko` modules each) verified clean of
  `appledrm` and `dcp_fabric_core` via `lsinitcpio` and `p9.sh`.

## Artifacts

| Artifact | SHA-256 |
| --- | --- |
| Main (`linux-k114s-r3b-7.3.0.r3n.spk-1-aarch64.pkg.tar.xz`) | `43ab020c1e358dd6d1f1f84597b674e20b17b23cbbb5d45c02142ce5d689ad21` |
| Backup candidate (`linux-k114s-7.3.0.r3n.spk-1-aarch64.pkg.tar.xz`) | `c5f00b32a38c41e32fec0879363cb3b07714ba1e5c34bfdb2f476b7f58fa8c00` |
| Image | `ec9944217afa534337ba9100c53fb5c1fdef70294a3ad4597afdecf564987dc5` |
| Config | `6fdef20767eccd5b65362e1740716c41111ab89d229854632fba205eb9f1a27b` |
| Packaged `t6050-k114s.dtb` | `df741fdc1ef3e8a784061cc746d3ad82959a491adcc46596de7e8d935c4afba6` |
| Promoted Main UKI (`omarchy_linux-k114s-r3b.efi`) | `89fde2d12d9a6a766a57a77488e4b725fd1cadeaf4463d9cb249da658a2c27a2` |

## Live boot verification (`2026-12-12`)

- **Mesa Train 2 reboot (`2026-12-12 02:16:11` MST, on `r3m.spk-1`):** `eglinfo -B` confirmed
  `Mesa 27.0.0-devel (git-b55088aa4e)` / `zink Vulkan 1.4(Apple M5 Pro (G17S B1) (AURORA_BOREALIS))`,
  `0` GPU/DRM faults, `eDP-1` `3024x1986@120Hz` (`XRGB2101010`), `p9.sh` passed,
  `speakerguardd-gate` returned `v2=1`, `speakerguardd-selfcheck verify` passed, Tailscale `443`
  `/` -> `http://127.0.0.1:3773`, Bluetooth `Powered: yes`, `0` failed units.
- **Backup one-shot trial (`2026-12-12 02:24:56` MST):** `uname -r` =
  `7.3.0-17.v272-26-k114s-r3n-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `LoaderEntryOneShot` consumed cleanly, `speakerguardd-gate explain --wait 0` returned `v2=1`,
  `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` passed,
  `sgv2.voicing.k114`/`sgv2.mic.k114` active with legacy `speakersafetyd`/`speakerguardd` masked,
  7 installed Aurora `pipewire 1:1.6.11-2.5` packages + `IgnorePkg` holds intact, `eDP-1`
  `3024x1986@120Hz`, 10-nit brightness floor logged in `dmesg`, `eglinfo -B` Mesa `27.0.0-devel` /
  Zink G17S with `0` GPU/DRM faults, QSPI `/proc/device-tree/soc/spi@505110000/status` `disabled`,
  `0` failed system/user units, Tailscale `443` `/` -> `http://127.0.0.1:3773`, Bluetooth
  `Powered: yes`, `isp_2226_02XX.dat` intact, `0` Plymouth coredumps.
- **Ordinary Main boot (`2026-12-12 02:32:49` MST):** `uname -r` =
  `7.3.0-17.v272-26-k114s-r3n-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `k114s-boot status` shows Main `7.3.0-17.v272-26-k114s-r3n-spk-ARCH <- running now`, Backup
  `7.3.0-17.v272-25-k114s-r3m-spk-ARCH`, `Next boot: Main (no test boot pending)`, Stage 2
  `26e16231`, `p9.sh` passed (`ESP free: 114827264`), `speakerguardd-gate` `v2=1`,
  `speakerguardd-selfcheck verify` passed (`AppleK114: v2 interface only`,
  `wiring cbba18ec53f0a442`, `AID49` `8599c34b8d09`, 512-frame quantum / 0 xruns, 3 mics at
  48000 Hz), `sgv2.voicing.k114`/`sgv2.mic.k114` defaults active, `eDP-1` `3024x1986@120Hz`
  (`XRGB2101010`), 10-nit floor logged, `eglinfo -B` (GBM + Wayland) confirmed
  `Mesa 27.0.0-devel (git-b55088aa4e)` / Zink G17S with `0` GPU/DRM faults, QSPI
  `/proc/device-tree/soc/spi@505110000/status` `disabled`, `0` failed system/user units,
  Tailscale `443` `/` -> `http://127.0.0.1:3773`, Bluetooth `Powered: yes`,
  `k114s-panel-off --check` exited `0`, `checkupdates` clean at `2026-12-12T09:38:17Z` (`exit 2`).
