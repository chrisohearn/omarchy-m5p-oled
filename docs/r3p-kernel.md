# r3p.spk kernel (promoted Stage B Main, 2026-12-14)

`r3p.spk` rebases the Stage B K114s kernel series onto Aurora Silicon Linux `main` at
[`fdd6cec08843`](https://github.com/aurora-silicon/linux/commit/fdd6cec08843210c3d6ad31358c17c5b83c58d7c)
(1,092 commits, 274 first-parent merges, ahead of r3o's base `c703963fe2fe`). That base contains #3458 and #3461,
as the nightly runbook's gate requires.

- **Pinned tree & release:** `e0e76a8b1667b951c857757de340e768aea8e97f`, `localversion.10-pkgrel`
  `-17.v272-28-k114s-r3p-spk`, kernel release `7.3.0-17.v272-28-k114s-r3p-spk-ARCH`.
- **Series ([`r3p-spk.series`](../patches/linux/r3p-spk.series)):** the two r3o patches, carried forward unchanged
  apart from the board-file hunk's position (4 lines up):
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`, removes `GD25UF64E`
     (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and deletes `nvram` and `flash@0` from
     `arch/arm64/boot/dts/apple/t6050-k114s.dts` while keeping `&qspi` disabled.
  2. `0002-K114s-enable-v2-only-speakers.patch`: maps `apple,k114-macaudio` to `macaudio_j716_cfg`
     (`spk_v2_only = true`, without editing shared J714/J716 structs; tracked upstream in
     [`#5595`](https://github.com/aurora-silicon/linux/pull/5595)).

## What changed upstream that this Mac uses

- **Capture privacy indicator ([#5295](https://github.com/aurora-silicon/linux/pull/5295)):** adds
  `CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE`, whose Kconfig default is `0` (off). A config carried forward with
  `olddefconfig` would take that silently. The owner chose upstream's strict mode `1`, so
  [`k114s-required.config`](../patches/linux/config/k114s-required.config) now requires `CONFIG_CAPTURE_PRIVACY=y`
  and `CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE=1`, and `validate-config.py` enforces them.
- **Camera indicator link moved:** `apple,camera-indicator = <&dcp>;` now lives in `t6050-isp.dtsi`, not the board
  file. The r3p PKGBUILD guard checks it there, checks that the board file includes `t6050-isp.dtsi`, and checks in
  the built DTB that the `isp` node's `apple,camera-indicator` is the `dcp` node's phandle. Older candidates keep
  their original board-file check.
- **G17S GPU operating points ([#6120](https://github.com/aurora-silicon/linux/pull/6120)):** the board file
  includes `t6050-g17s-gpu-opp.dtsi`, so the K114s DTB now has an `opp-table-gpu` (r3o's had none). Its entries are
  zero placeholders that the loader fills. The r3p guard requires both the include and the node.

## Config

The r3o `.config` plus `olddefconfig`, with exactly four resolved changes: `CONFIG_NTSYNC=m` (fixes the boot-time
`Failed to find module 'ntsync'` from `/etc/modules-load.d/ntsync.conf`), `CONFIG_CAPTURE_PRIVACY=y`,
`CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE=1` and `CONFIG_CAPTURE_PRIVACY_STYLE_AUTO=y`. Unchanged and checked:
`# CONFIG_APPLE_SOC_SLEEP is not set`, 16K pages, `APPLE_PMP=m`, `APPLE_PMC=y`, `APPLE_CLPC=y`,
`SPI_APPLE_QSPI=m`, and `DRM_APPLE` / `DRM_APPLE_FABRIC_CORE` exactly `m` (built-in would break the early-boot
display guard).

Both the build and package checks pass the kernel release to `validate-config.py --k114s-release`.
The known r3g through r3o packages retain their original 385 requirements. r3p and unrecognized releases
use all 388, including both capture privacy settings and NTSYNC. Passing the fragments directly still checks
every line. To check a saved image, use the release from its module directory, regardless of the active slot.

```sh
python3 build/validate-config.py --k114s-release "$release" --image "$image" "$config"
```

## Offline gates (agent-run, 2026-12-14)

- `validate-config.py`: 388 requirements, 0 not met.
- `check-package.sh`: both packages passed against the other installed kernels (`linux-k114s` r3n,
  `linux-k114s-r3b` r3o, and `linux-aurora`); 1,975 modules with the release vermagic, `depmod -a -e` clean, 46
  DTBs, no `nvram` or `jedec,spi-nor` in the packaged K114s DTB.
- `k114s-qemu-smoke shell` (emulator): PASS.
- Packaged `t6050-k114s.dtb`: QSPI `spi@505118000` `status = "disabled"`, `isp@580000000`
  `apple,camera-indicator` pointing at the `dcp` node, `opp-table-gpu` present.
- `Image`: 55,560,704 bytes, identical in both packages, as are the config and the DTB.

## Artifacts

| Artifact | SHA-256 |
| --- | --- |
| Main slot (`linux-k114s-r3b-7.3.0.r3p.spk-1-aarch64.pkg.tar.xz`) | `6b3d48bf00fcb179b733d5ae80dab1f6feb5d151be7c2b5f4be1ca9c1039d2a9` |
| Backup slot (`linux-k114s-7.3.0.r3p.spk-1-aarch64.pkg.tar.xz`) | `265a7b2096c577e8da4c1e2bd4b2b46311abd0482a13e207c8c056456e8cfec3` |
| Image | `f92e7c59e4830bb0cd576a68e18c1f06e7446eece364e9955ef5dd75798ecd2e` |
| Config | `70647efb281084696a9e84b502e36999ccbc293c041d0663d95a5abe76f82ef6` |
| Packaged `t6050-k114s.dtb` | `4a481d025d6abd1845137711a90e07c3d97fce89afc4bea5cfaf90c61ece7745` |

## Live slot layout and boot verification (agent-run, 2026-12-14)

- **Backup one-shot trial (`00:45Z`):** `linux-k114s 7.3.0.r3p.spk-1` staged into Backup (Stage 2 rebuilt by hook 96
  to the same `26e16231`), armed with `k114s-boot-once arm Omarchy/linux-k114s`. All gates in
  `owner-session-r3p-spk/postboot-check.sh` passed: `aurora,trial` absent, `speakerguardd-gate` `v2=1`,
  `speakerguardd-selfcheck verify`, `sgv2.voicing.k114` / `sgv2.mic.k114` defaults, QSPI disabled with no flash child or
  `nvram` alias, `capture_privacy` `mode=1`, `ntsync` loaded, `eDP-1` 120 Hz, Zink renders with 0 GPU/DRM faults,
  0 failed system/user units, sshd up with 0 failed starts (the new `tailscale wait`), Tailscale 443 -> `3773`,
  Bluetooth powered, `wlan0` up, P9.
- **Promotion (`00:53Z`):** one transaction installed `linux-k114s-r3b 7.3.0.r3p.spk-1` (**Main**), put proven
  `linux-k114s 7.3.0.r3o.spk-1` back as **Backup**, and installed `omarchy-mac-boot 20261213-1` (Retina Plymouth text,
  under `allow-coupled-update`). P9's slot pins and `/etc/omarchy-mac-boot/owner-boot-chain` were updated. Stage 2 stays
  `26e16231` / DTB `d7602874`.
- **Ordinary Main boot (`00:55Z`):** every gate above passed again. 0 Plymouth coredumps; the owner reported the
  new password screen looked right. The PMP "refused auxiliary buffer" count and the `apple-sio` probe error
  (`CONFIG_APPLE_SOC_SLEEP` off) are tracked separately.
- **Rollback:** `~/.local/state/k114s-recovery/owner-session-r3p-spk` (pre-trial UKIs, `limine.conf`, P9,
  owner marker, holds, the r3n package and the installed `omarchy-mac-boot 20261206-1` files), with the r3o packages in
  `owner-session-r3o-spk`.

## Not yet done

The Aura b21 + r3p-tree Stage 2 trial ([stage2-b21.md](stage2-b21.md)) is staged on the ESP but not armed. It waits for an
attended window.
