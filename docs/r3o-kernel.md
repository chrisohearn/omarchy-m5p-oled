# r3o.spk kernel candidate (promoted Stage B Main, 2026-12-13)

`r3o.spk` rebases the promoted Stage B K114s kernel series onto Aurora Silicon Linux `main` at
[`c703963fe2fe`](https://github.com/aurora-silicon/linux/commit/c703963fe2fea7b764c804450be0a20ef24edbf6)
(409 commits ahead of `b81fad6814df`).

- **Pinned tree & release:** `0354a6732ff2df85b3e0d3381fd1da5d342bc746`, `localversion.10-pkgrel`
  `-17.v272-27-k114s-r3o-spk`, kernel release `7.3.0-17.v272-27-k114s-r3o-spk-ARCH`.
- **Series ([`r3o-spk.series`](../patches/linux/r3o-spk.series)):**
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`,
     removes `GD25UF64E` (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and deletes
     `nvram` and `flash@0` from `arch/arm64/boot/dts/apple/t6050-k114s.dts` while keeping `&qspi`
     disabled.
  2. `0002-K114s-enable-v2-only-speakers.patch`: maps `apple,k114-macaudio` to
     `macaudio_j716_cfg` (`spk_v2_only = true`, without editing shared J714/J716 structs;
     tracked upstream in [`#5595`](https://github.com/aurora-silicon/linux/pull/5595)).

## Live slot layout (`2026-12-13`)

- **Main:** `linux-k114s-r3b 7.3.0.r3o.spk-1` (`7.3.0-17.v272-27-k114s-r3o-spk-ARCH`, Limine
  default `Omarchy/linux-k114s-r3b`).
- **Backup:** proven Stage B `linux-k114s 7.3.0.r3n.spk-1` (`7.3.0-17.v272-26-k114s-r3n-spk-ARCH`,
  matching Stage 2 `26e16231`).
- **Stage 2 & DTB:** `m1n1/boot-ctxr.bin` (`26e16231`, Stage-B DTB `d7602874`).
- **Graphics stack:** `mesa-aurora` and `vulkan-aurora`
  `1:27.0.0_devel.20261211.242281.b55088aa4ee-2` (`mesa-aurora-fex-guest`
  `1:27.0.0_devel.20261211.242281.b55088aa4ee-1`; `zink Vulkan 1.4(Apple M5 Pro (G17S B1)
  (AURORA_BOREALIS))`, `4.6 (Core Profile) Mesa 27.0.0-devel (git-b55088aa4e)`,
  `OpenGL ES 3.2 Mesa 27.0.0-devel (git-b55088aa4e)`).
- **Audio stack & holds:** 7 installed Aurora `pipewire 1:1.6.11-2.5` packages
  (`gst-plugin-pipewire`, `libpipewire`, `pipewire`, `pipewire-alsa`, `pipewire-audio`,
  `pipewire-jack`, `pipewire-pulse`, providing `pipewire-speaker-graph>=3`) remain pinned with
  `alsa-card-profiles` in `/usr/local/lib/omarchy-k114s/holds.list` and `/etc/pacman.conf`;
  legacy `speakersafetyd` and `speakerguardd` stay masked while `speakerguardd-v2 1.0.0alpha.2-24`
  enforces live v2 protection (`wiring cbba18ec53f0a442`, `AID49` tuning `8599c34b8d09`).
- **Rollback archives:** `~/.local/state/k114s-recovery/owner-session-r3o-spk`,
  `~/.local/state/k114s-recovery/nightly-20261213-mesa`,
  `~/.local/state/k114s-recovery/owner-session-r3n-spk`, and
  `~/.local/state/k114s-recovery/stage-b-20261209-promotion`.

## Packaging & initramfs checks

- `Image`: 55,495,168 bytes (`linux-k114s-r3b-7.3.0.r3o.spk-1-aarch64.pkg.tar.xz`: 1,974 modules,
  46 DTBs).
- Both Backup and Main UKI initramfs sections (`/boot/efi/EFI/Linux/omarchy_linux-k114s.efi` and
  `/boot/efi/EFI/Linux/omarchy_linux-k114s-r3b.efi`, 89 `.ko` modules each) verified clean of
  `appledrm` and `dcp_fabric_core` via `lsinitcpio` and `p9.sh`.

## Artifacts

| Artifact | SHA-256 |
| --- | --- |
| Main (`linux-k114s-r3b-7.3.0.r3o.spk-1-aarch64.pkg.tar.xz`) | `c8a613838fbc62b27b8ef068cd260efe957e4d44ca6f55a49f14441451e71f47` |
| Backup candidate (`linux-k114s-7.3.0.r3o.spk-1-aarch64.pkg.tar.xz`) | `5f452ad3dcb2bc1da1ebcfe4c3260180e9fbf8554238d869eef46f1e230f46c0` |
| Image | `5ad6e1010685021c0032bbf2ae1fc8e136a2383de632fdae1436f3871b5bfe5b` |
| Config | `6fdef20767eccd5b65362e1740716c41111ab89d229854632fba205eb9f1a27b` |
| Packaged `t6050-k114s.dtb` | `61a62837b59c6b7448192946078b3e1c3ab92e1ff4623010b2af1a4d8f49a69f` |
| Promoted Main UKI (`omarchy_linux-k114s-r3b.efi`) | `89d3810d874c7e499587107e2f29bd91b973787259461226675806e0bfa65b4a` |

## Live boot verification (`2026-12-13`)

- **Mesa `-2` reboot (`2026-12-13 02:36:57` MST, on `r3n.spk-1`):** `mesa-aurora` /
  `vulkan-aurora` `1:27.0.0_devel.20261211.242281.b55088aa4ee-2` verified on Zink/G17S.
- **Backup one-shot trial (`2026-12-13 02:44:40` MST):** `uname -r` =
  `7.3.0-17.v272-27-k114s-r3o-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `LoaderEntryOneShot` consumed cleanly (`this boot started: Omarchy.linux-k114s`),
  `speakerguardd-gate explain --wait 0` returned `v2=1`,
  `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` passed,
  `sgv2.voicing.k114`/`sgv2.mic.k114` active with legacy `speakersafetyd`/`speakerguardd` masked,
  7 installed Aurora `pipewire 1:1.6.11-2.5` packages + `alsa-card-profiles` + `IgnorePkg` holds
  intact, PMP/PMC/CLPC live DT & drivers bound (`/proc/device-tree/soc/pmp@284e00000`
  `status=okay`, `apple_pmp`, `apple-pmp-report` `PMP running (status 0x1)`,
  `power-management@286806000` `apple,static-voters` `0 1 3`, `apple-pmc`, `apple-clpc`, `0` PMP
  fallback errors), `eDP-1` `3024x1986@120Hz` (`dp3`), 10-nit brightness floor logged in
  `dmesg`, `k114s-dcp-colour --check` & `k114s-panel-off --check` passed, `eglinfo -B` (GBM +
  Wayland) Mesa `27.0.0-devel (git-b55088aa4e)` / Zink G17S with `0` GPU/DRM faults, `wlan0` up,
  SD `17a0:9755`, `0` NVMe I/O errors, AVD `/dev/video0` & `/dev/video10..18`, QSPI
  `/proc/device-tree/soc@200000000/spi@505118000` `status=disabled` with no `flash`/`nvram` child
  and no `/proc/device-tree/aliases/nvram`, `0` failed system/user units, Tailscale `443` `/` ->
  `http://127.0.0.1:3773`, Bluetooth `Powered: yes`, `isp_2226_02XX.dat` intact, `0` Plymouth
  coredumps.
- **Ordinary Main boot (`2026-12-13 02:51:59` MST):** `uname -r` =
  `7.3.0-17.v272-27-k114s-r3o-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `k114s-boot status` shows Main `7.3.0-17.v272-27-k114s-r3o-spk-ARCH <- running now`, Backup
  `7.3.0-17.v272-26-k114s-r3n-spk-ARCH`, `Next boot: Main (no test boot pending)`, Stage 2
  `26e16231`, `p9.sh` passed (`ESP free: 114823168`), `speakerguardd-gate` `v2=1`,
  `speakerguardd-selfcheck verify` passed (`AppleK114: v2 interface only`,
  `wiring cbba18ec53f0a442`, `AID49` `8599c34b8d09`, 512-frame quantum / 0 xruns, 3 mics at
  48000 Hz), PMP/PMC/CLPC live DT & drivers bound (`apple,static-voters` `0 1 3`,
  `PMP running (status 0x1)`, `0` fallback errors), `sgv2.voicing.k114`/`sgv2.mic.k114` defaults
  active, `eDP-1` `3024x1986@120Hz` (`XRGB2101010`, `dp3`), 10-nit floor logged,
  `k114s-dcp-colour --check` & `k114s-panel-off --check` passed, `eglinfo -B` (GBM + Wayland)
  confirmed `Mesa 27.0.0-devel (git-b55088aa4e)` / Zink G17S with `0` GPU/DRM faults, `wlan0`
  up, SD `17a0:9755`, `0` NVMe I/O errors, AVD `/dev/video0` & `/dev/video10..18`, QSPI
  `/proc/device-tree/soc@200000000/spi@505118000` `disabled`, `0` failed system/user units,
  Tailscale `443` `/` -> `http://127.0.0.1:3773`, Bluetooth `Powered: yes`, `isp_2226_02XX.dat`
  intact, `0` Plymouth coredumps; Step 1 `checkupdates` clean at `2026-12-13T09:15:51Z`
  (`exit 2`), later post-reboot `checkupdates` at `2026-12-13T09:54:11Z` listed 3 newly
  published updates (`omarchy-dev`/`omarchy-settings-dev` `4.6.0.r9016.g37c13fc-1`, `signed 0.3.2-7`,
  deferred to next nightly window).
