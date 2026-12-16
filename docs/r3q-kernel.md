# r3q.spk kernel (promoted Stage B Main, 2026-12-16)

`r3q.spk` rebases the Stage B K114s kernel onto Aurora Silicon Linux `main` at
[`ddc6c4e2ae29`](https://github.com/aurora-silicon/linux/commit/ddc6c4e2ae29fb3219b95cb6861aa13b5605d544)
(1,444 commits ahead of `r3p`'s base [`fdd6cec08843`](https://github.com/aurora-silicon/linux/commit/fdd6cec08843210c3d6ad31358c17c5b83c58d7c)).
That base carries Chris's merged speaker PR [`#5595`](https://github.com/aurora-silicon/linux/pull/5595) (`f9d2ffb40346`)
and closes external-display `apple-sio` issue [`#6270`](https://github.com/aurora-silicon/linux/issues/6270).

- **Pinned tree & release:** `6913e18e6ccb514ab584b1d966410e23202169fd`, `localversion.10-pkgrel`
  `-17.v272-29-k114s-r3q-spk`, kernel release `7.3.0-17.v272-29-k114s-r3q-spk-ARCH`.
- **Series ([`r3q-spk.series`](../patches/linux/r3q-spk.series)):** reduced to a single carried patch:
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`, removes `GD25UF64E`
     (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and deletes `nvram` and `flash@0` from
     `arch/arm64/boot/dts/apple/t6050-k114s.dts` while keeping `&qspi` disabled.
  2. Carried speaker patch `0002-K114s-enable-v2-only-speakers.patch` is dropped because `#5595` merged upstream
     (`sound/soc/apple/macaudio.c` maps `apple,k114-macaudio` to `macaudio_j716_cfg` with `.spk_v2_only = true`).
     `PKGBUILD` asserts `sound/soc/apple/macaudio.c` has zero diff from upstream `base`.

## What changed upstream relevant to K114s

- **Speakers upstream (`#5595`):** `apple,k114-macaudio` now ships upstream with v2-only protection (`macaudio_j716_cfg`).
- **External-display audio (`#6270`):** upstream `drivers/dma/apple-sio.c` fixes the non-deep-sleep probe failure (verified live on `r3q` Backup trial and promoted Main: `apple-sio` probe failures
  dropped from 1 on `r3p` to 0).
- **DCP routine syslog demotion (`#6541`):** [`42ca78bcd37f`](https://github.com/aurora-silicon/linux/commit/42ca78bcd37f3b58c8b683b219d2619e4582e7b9)
  demoted `dcp.c`'s `"panel peak luminance %u nits (ADT)"` message to `dev_dbg`, which compiles out when
  `CONFIG_DYNAMIC_DEBUG` is disabled. [`check-package.sh`](../packaging/linux-k114s/check-package.sh) checks `r3q`
  for `EDRPotentialHeadroom`, `"panel peak luminance %u nits"`, and absence of `fw27_panel_edr_max_nits`, while
  [`PKGBUILD`](../packaging/linux-k114s/PKGBUILD) verifies `"panel peak luminance %u nits (ADT)"` in `dcp.c`.
- **Stage 2 SEP handoff (`#6536`):** adds measured-boot `/chosen/aurora,sep-handoff` support, kept inert under the
  proven Aura `v1.0.0b21` Stage 2 (`c30439d9`). Do not move to Aura `v1.0.0b22` on Touch ID K114s until upstream resolves
  the `linux#6536` Touch ID regression documented in the `v1.0.0b22` release notes.

## Config

The proven `r3p` `.config` plus `kmake olddefconfig`, with two delta symbols (`scripts/diffconfig`):
- `-PTDUMP y` (no longer selected after `#6524` direct ptwalk)
- `+APPLE_PMP_T8103 m`

Unchanged and checked: `# CONFIG_APPLE_SOC_SLEEP is not set`, `CONFIG_ARM64_16K_PAGES=y`, `CONFIG_DRM_ASAHI=y`,
`CONFIG_DRM_APPLE=m`, `CONFIG_DRM_APPLE_FABRIC_CORE=m`, `CONFIG_CAPTURE_PRIVACY=y`,
`CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE=1`, `CONFIG_CAPTURE_PRIVACY_STYLE_AUTO=y`, `CONFIG_NTSYNC=m`,
`CONFIG_SPI_APPLE_QSPI=m`, `CONFIG_APPLE_PMP=m`, `CONFIG_APPLE_PMC=y`, `CONFIG_APPLE_CLPC=y`.

## Packaged DTB diff vs r3p

Compared against `r3p`'s compiled `t6050-k114s.dtb` (noting live hardware boots the Stage 2 DTB until a separate
Stage 2 refresh):
- Both speaker-amp I2C buses (`codec@38` / `codec@3b`, `ti,sn012776`) gain `clock-frequency = <0x5b8d8>`.
- `auss` drops `apple,always-on`; unused I2C power controllers/nodes clean up `power-domains` / `clocks` / `status`.
- `aic-timebase@280580000` moves to `status = "okay"`.
- `spi@505118000` (`qspi`) stays `status = "disabled"` with no `flash@0` child and no `/aliases/nvram`;
  `dtb-gate.py --opp template` passes with 14 entries across `operating-points-v2`, `apple,afr-opp`, and `apple,cs-opp`.

## Offline gates (agent-run, 2026-12-16)

- `validate-config.py --k114s-release 7.3.0-17.v272-29-k114s-r3q-spk-ARCH --image`: 388 requirements, 0 not met.
- `dtb-gate.py --opp template`: `DTB-GATE: PASS` (no `nvram` alias/label, no `jedec,spi-nor`, QSPI disabled with no child).
- `k114s-qemu-smoke shell`: `PASS` (`7.3.0-17.v272-29-k114s-r3q-spk-ARCH`).
- `check-package.sh`: all 4 package checks passed with 0 skips (`r3q.spk` against `linux-k114s-r3b` and `linux-aurora`,
  `r3q.spk-main` against `linux-k114s` and `linux-aurora`); 1,976 modules with matching vermagic, `depmod -a -e`
  clean, 46 DTBs, zero NVRAM or SPI NOR entries, identical `vmlinuz`, `.config`, and `t6050-k114s.dtb` across both packages.

## Artifacts

| Artifact | Size (bytes) | SHA-256 |
| --- | ---: | --- |
| Main slot (`linux-k114s-r3b-7.3.0.r3q.spk-1-aarch64.pkg.tar.xz`) | 33,565,136 | `96f602a94bde03c4cb6fcec487e25a38147e50df22faf7890b57ab208a883cda` |
| Backup slot (`linux-k114s-7.3.0.r3q.spk-1-aarch64.pkg.tar.xz`) | 33,561,672 | `96974e14deee1ad561c8fbb9ca33e5181a6778d5e3e37dc4330ff42bc127d6d0` |
| `Image` | 55,626,240 | `f8832e3e051fcd057efa4f353b95ea788f25949a006abe1c1883671e4b912bbf` |
| Config | — | `2d178cbcde5d83d285aadab7d2dbe12d283edcf5393cd963bf45f3d4374c388a` |
| Packaged `t6050-k114s.dtb` | — | `f504b5a52ed0c4a4036cd001a3890a150d2afdf34f35c287060baaaf4f51320f` |

## Live promotion (owner-attended, 2026-12-16)

- **Mesa first, on `r3p` Main** (boot `1e64320e-97f3-4dda-9bcf-69b2f5a7be78`): official signed Omarchy Edge `mesa-aurora`,
  `vulkan-aurora` and `mesa-aurora-fex-guest` `1:27.0.0_devel.20261215.243611.3373905f2dc-1` verified (G17S Zink/Vulkan
  rendering, `es2gears_wayland`, `vkgears`, 120 Hz, `aurora-fex-mesa` commit `3373905f2dcbc2378a8e9ac0353d646be876d999`,
  0 GPU/DRM faults). `mesa-aurora`, `vulkan-aurora`, `mesa-aurora-fex-guest`, `asahi-fwextract` and `asahi-scripts` were
  removed from the live `/usr/local/lib/omarchy-k114s/holds.list` and the legacy `/etc/pacman.conf` `IgnorePkg`, so
  official Edge Mesa updates normally.
- **One-shot Backup trial** (boot `390ea9ee-d37d-4009-8b8f-e7ea699f6bcb`): `linux-k114s 7.3.0.r3q.spk-1` booted via
  `k114s-boot-once arm Omarchy/linux-k114s` on Stage 2 `b21` (`c30439d9`). The one-shot was consumed; `apple_sep`
  restored 1 enrolled Touch ID identity and passed unlock preflight; `apple-sio probe: 0`, `PMP refused-aux: 0`; speaker
  protection (`v2=1`, `sgv2.voicing.k114`, `sgv2.mic.k114`), camera (`apple-isp`), QSPI disabled, privacy mode 1,
  `ntsync`, 120 Hz, Zink/Vulkan and `p9-trial.sh` passed.
- **Promoted Main** (boot `8c239c48-4260-4929-9eaa-7b8c879650a5`): one transaction promoted
  `linux-k114s-r3b 7.3.0.r3q.spk-1` to Main and rotated `linux-k114s 7.3.0.r3p.spk-1` to Backup, updated the live `p9.sh`
  and `/etc/omarchy-mac-boot/owner-boot-chain`, and kept Stage 2 `m1n1/boot-ctxr.bin` (`c30439d9`, Aura `1.0.0b21` +
  `r3p` DTB `4a481d02`). Every `postboot-check.sh` gate passed: 0 failed system/user units, Bluetooth powered, Wi-Fi,
  SSH, Tailscale 443->3773, Touch ID (`apple_sep` restored 1 enrolled identity and passed unlock preflight),
  `apple-sio probe: 0`, `PMP refused-aux: 0`, `plymouth dumps: 0`, 0 GPU/DRM faults, 0 kernel Oops/WARNING/BUG, and
  `p9.sh` PASS (177 MB ESP free).
- **Rollback kits:** `~/.local/state/k114s-recovery/owner-session-r3q-spk/`, `nightly-20261216-mesa/` and
  `owner-session-r3p-spk/`.
- **Separate follow-ups:** `k114s-bt-address@hci0.service` (#523) detached `hci0` until its failure latch skipped it on
  Reboot 3. The switch to the official signed Omarchy `aura 1.0.0b21.r69` + `r3q` DTB Stage 2 is deferred to its own test
  round (still skipping Aura `v1.0.0b22` because of the `linux#6536` Touch ID warning).
