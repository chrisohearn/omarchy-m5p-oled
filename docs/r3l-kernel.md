# r3l.spk kernel candidate (promoted Stage B Main, 2026-12-10)

`r3l.spk` rebases the promoted Stage B K114s kernel series onto Aurora Silicon Linux `main` at
[`f47b2bce56fe`](https://github.com/aurora-silicon/linux/commit/f47b2bce56fe53c3bcbc980b7ccb6f1836b2c719)
(carrying upstream `#3458`, `#3461`, `#3385`, `#5550`, `#5548`, `#3704`, `#5569`, and `#5558`).

- **Pinned tree & release:** `a656d2a6bf3134dedbf355bcda4c2da675696409`, `localversion.10-pkgrel`
  `-17.v272-24-k114s-r3l-spk`, kernel release `7.3.0-17.v272-24-k114s-r3l-spk-ARCH`.
- **Series ([`r3l-spk.series`](../patches/linux/r3l-spk.series)):**
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`,
     removes `GD25UF64E` (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and deletes
     `nvram` and `flash@0` from `arch/arm64/boot/dts/apple/t6050-k114s.dts` while keeping `&qspi`
     disabled.
  2. `0002-K114s-enable-v2-only-speakers-and-10-nit-panel-floor.patch`: maps
     `apple,k114-macaudio` to `macaudio_j716_cfg` (`spk_v2_only = true`, without editing shared
     J714/J716 structs) and sets `apple,min-brightness = <10>` on `&panel` (`#3181`).

## Live slot layout (`2026-12-10`)

- **Main:** `linux-k114s-r3b 7.3.0.r3l.spk-1` (`7.3.0-17.v272-24-k114s-r3l-spk-ARCH`, Limine
  default `Omarchy/linux-k114s-r3b`).
- **Backup:** proven Stage B `linux-k114s 7.3.0.r3k.spk-1` (`7.3.0-17.v272-23-k114s-r3k-spk-ARCH`,
  matching Stage 2 `26e16231`; prior Stage A `r3k-1` kept in rollback).
- **Stage 2 & DTB:** `m1n1/boot-ctxr.bin` (`26e16231`, Stage-B DTB `d7602874`).
- **Audio stack & holds:** 8 Aurora `pipewire 1:1.6.11-2.5` packages (`alsa-card-profiles`,
  `gst-plugin-pipewire`, `libpipewire`, `pipewire`, `pipewire-alsa`, `pipewire-audio`,
  `pipewire-jack`, `pipewire-pulse`, providing `pipewire-speaker-graph>=3`) remain pinned in
  `/usr/local/lib/omarchy-k114s/holds.list` and `/etc/pacman.conf`; `wireplumber`/`libwireplumber`
  `0.5.21-1` updated cleanly; legacy `speakersafetyd` and `speakerguardd` stay masked while
  `speakerguardd-v2 1.0.0alpha.2-24` enforces live v2 protection (`wiring cbba18ec53f0a442`,
  `AID49` tuning `8599c34b8d09`).
- **Rollback archives:** `~/.local/state/k114s-recovery/owner-session-r3l-spk` and
  `~/.local/state/k114s-recovery/stage-b-20261209-promotion`.

## Offline checks

| Check | Result |
| --- | --- |
| `python3 tools/asahi/qspi-nvram-tests.py` & `aop-capture-activity-tests.py` | Passed. |
| `olddefconfig` + `build/validate-config.py` | Passed: 385 requirements, 0 not met, `# CONFIG_APPLE_SOC_SLEEP is not set`. |
| `K114S_LABEL=K114S-R3L-SPK kmake Image modules dtbs` | Exited 0 (`Image` 55,495,168 bytes). |
| `dtc` inspection (`t6050-k114s.dtb`) | Clean: 0 `nvram` / `jedec,spi-nor` nodes; `apple,min-brightness = <0x0a>`. |
| `k114s-qemu-smoke shell` | `PASS (shell, 7.3.0-17.v272-24-k114s-r3l-spk-ARCH)`. |
| `makepkg` + `check-package.sh` (Backup & Main vs `linux-aurora` and peer K114s slot) | All 4 runs passed (`check-package: all passed`, 1,974 modules, 46 DTBs). |

## Artifacts

| Artifact | SHA-256 |
| --- | --- |
| Main (`linux-k114s-r3b-7.3.0.r3l.spk-1-aarch64.pkg.tar.xz`) | `c7670d8fa8f05063529156ca5e7bdaf436e989c2ea0e79c2dee7e755afe63fe1` |
| Backup candidate (`linux-k114s-7.3.0.r3l.spk-1-aarch64.pkg.tar.xz`) | `0fa0d6ee2a5c8f509f1d7afd5ade8df20afcbb4afedc607fd298feb9a8813966` |
| Image | `95d054080af3cd26f09fe7d8ee58b511550178c283227018001f9801472256bd` |
| Config | `6fdef20767eccd5b65362e1740716c41111ab89d229854632fba205eb9f1a27b` |
| Packaged `t6050-k114s.dtb` | `d7602874173abcb69b31a175493748009bf9e2a512e975f30546e1c25158cf3c` |

## Live boot verification (`2026-12-10`)

- **Backup one-shot trial (`2026-12-10 17:43:22` MST):** `uname -r` =
  `7.3.0-17.v272-24-k114s-r3l-spk-ARCH`, `/proc/device-tree/chosen/aurora,trial` absent,
  `LoaderEntryOneShot` consumed cleanly, `speakerguardd-gate explain --wait 0` returned `v2=1`,
  `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` passed
  (kernel/hardware/voicing/graph/mic), `sgv2.voicing.k114`/`sgv2.mic.k114` active, `eDP-1`
  `3024x1986@120Hz`, 10-nit brightness floor logged in `dmesg`, QSPI `spi@505110000` disabled,
  `0` failed system/user units, Tailscale `443` `/` -> `http://127.0.0.1:3773`, Bluetooth
  `Powered: yes`, `isp_2226_02XX.dat` intact, `0` Plymouth coredumps.
- **Ordinary Main boot (`2026-12-10 17:46:53` MST):** `uname -r` =
  `7.3.0-17.v272-24-k114s-r3l-spk-ARCH`, `aurora,trial` absent, `k114s-boot status` shows Main
  `7.3.0-17.v272-24-k114s-r3l-spk-ARCH <- running now`, Backup `7.3.0-17.v272-23-k114s-r3k-spk-ARCH`,
  `Next boot: Main (no test boot pending)`, Stage 2 `26e16231`, `p9.sh` passed
  (`ESP free: 114896896`), `speakerguardd-gate` `v2=1`, `speakerguardd-selfcheck verify` passed,
  `sgv2.voicing.k114`/`sgv2.mic.k114` defaults active, `eDP-1` `3024x1986@120Hz`, 10-nit floor
  logged, QSPI `spi@505110000` disabled, `0` failed system/user units, Tailscale `443` `/` ->
  `http://127.0.0.1:3773`, Bluetooth `Powered: yes`, `k114s-panel-off --check` exited `0`.
