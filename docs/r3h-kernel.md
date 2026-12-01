# r3h kernel candidate

r3h rebases the K114s r3g patch series onto Aurora Silicon's Linux `main` at
[`f3fd30f44208`](https://github.com/aurora-silicon/linux/commit/f3fd30f44208b4054d5600cededbab8a2c90ef94)
(2026-11-30, the merge of #3649). The 27-patch series produces source tree
`754be4665d09010bfd8bce0ae30b1be536991ac8`.

The base carries aurora-silicon/linux [#3458](https://github.com/aurora-silicon/linux/pull/3458)
(centauri Wi-Fi statistics, merged as `625fd0f15687`) and
[#3461](https://github.com/aurora-silicon/linux/pull/3461) (btcentauri SCO and HFP headset audio, head
`0042866636a6`, merged as `b158a197adc9`). Both are ancestors of the r3h tree, so r3h meets the gate in
[nightly-rollout.md](nightly-rollout.md): it carries #3458 and #3461 and keeps the AirPods (HFP) microphone.
The `PKGBUILD` checks both by commit ancestry.

**Main since 2026-11-30.** r3h was trialed in the Backup slot (`linux-k114s 7.3.0.r3h-1`, one-shot boot: all 26
probes passed against the r3g.pr3461 baseline, including Wi-Fi, Bluetooth with SCO wideband, 120 Hz panel, Touch ID,
the speakers-off gate, QSPI read-only and Tailscale 443) and then promoted: Main is `linux-k114s-r3b 7.3.0.r3h-1`,
Backup is `linux-k114s 7.3.0.r3g.pr3461-1`. The first promoted boot passed the same comparison and P9.

An earlier r3h build on base `e070a17ceb8d` (34 patches, tree `9e74dda851ec`) predated #3458 and #3461.
That build is superseded and must not be trialed.

## Patch disposition

r3h keeps 26 of the earlier r3h's 34 patches and adds one K114s patch, the speaker revert below.

Upstream now carries eight of the earlier patches, so r3h drops them:

| Earlier r3h patch | Upstream |
| --- | --- |
| 0002 refuse panel brightness once the display processor crashed | `1e5eebd9656d` |
| 0010 J714s HDMI port | #3498 (`529fabddbcf6`) describes the T6050 MacBook Pro HDMI port its own way. The K114s boots its own tree, so this J714s-only change never reached it. |
| 0012 dockchannel-hid Report Size clamp | `d4b57f3332d6` |
| 0013 dockchannel-hid short-report padding | `ccf90dc84ec2`, then `3a408344e12b` |
| 0016 internal panel without a known gamut | `128023ecf2f7` |
| 0026 shared T6050 camera | `63f9b860c981` |
| 0028 media engines on every board | `88d188d9e642` |
| 0029 second AVE and JPEG DART window | `93af6fdc9d68` |

These kept patches needed adapting:

- **0008, AVE 27.2.** Upstream now admits the K114s 27.2 encoder build (`26B8125`, CRC `1e27a926`). r3h
  keeps the local probe-only `26B123` entry beside it.
- **0018 and 0021, other boards' GPU and AOP.** These were merged with upstream's media and Max-die
  includes for the J714c, J873s and K116c. The J714s keeps upstream's own AOP block. Neither change
  touches the K114s tree.
- **0020, deep sleep at `.prepare`.** The refusal follows upstream's new early return for a cold-stopped
  display.
- **0023, Neural Engine.** `T6050_ANE` sits beside upstream's new USB4 router defines in
  `t6050-k114s.dts`.
- **0026, boot NOR write gates.** Upstream `715ef4b79569` moved the K boards' NVRAM partition, now
  writable, into the shared `t6050-k114-k116.dtsi`. The K114s tree deletes that flash, its partition and
  the `nvram` alias, and keeps the QSPI controller disabled. This is the same result its r3f, r3g and
  earlier r3h trees had.
- **0027, speakers off (new).** Upstream `20e759f912ac` gave `apple,k114-macaudio` the J714
  configuration (speakers enabled, safe level 15) and gave the K114s tree the six SN012776 amps and a
  "Speaker" link. r3h carries the revert that commit names as its way back. The K114 profile again has
  speakers disabled and a safe level of zero, and the KUnit case checks that the jack-only admission
  refuses a speaker link. Later upstream J716 and J704 speaker work is kept.

The kept local patch 0007 (`fw27_panel_vrr`, default off) also masks upstream's new default
`vrr_capable` on the firmware 27 panel (`8a885a706e8d`), so VRR stays off by default as on r3g.

## K114s policies

- The camera does not describe or drive a light (`apple,camera-light-undescribed`, `light_ctrl`).
- The camera indicator is a 32-pixel square under the notch.
- The K114s tree has no SPI NOR device or NVRAM partition. The QSPI driver defaults to read-only, has
  no K114s write row, and its part table does not list the GD25UF64E. The candidate never writes SPI
  NOR or NVRAM.
- Apple SoC deep sleep is compiled out (`# CONFIG_APPLE_SOC_SLEEP is not set`).
- The kernel uses upstream's panel EDR value, with no 500-nit cap by default.
- The K114 sound profile keeps the speakers off.

The `PKGBUILD` checks each of these against the source tree, the compiled K114s DTB and the
configuration.

## Upstream changes since r3g that reach the K114s

Beyond #3458 and #3461, the new base admits the K114s 27.2 encoder firmware for hardware encode
(`df3607c3ac9d`). Its kernel tree also describes the HDMI port (`529fabddbcf6`) and the left USB4 routers
(`433f36f347b9`, `426355f66d47`).

The K114s boots the Stage 2 tree built from `dts/`, not the packaged DTB, so kernel-tree DT changes reach
it only through that tree.

## Reproduce the build

Start with a clean Linux source worktree at `f3fd30f44208`. Apply `patches/linux/r3h.series`, then
build with the native K114s toolchain.

```bash
	source "$HOME/k114s-build/env.sh"
	repo="$PWD"
	base=f3fd30f44208b4054d5600cededbab8a2c90ef94
	src="$B/src/r3h-repro"
	out="$B/out/r3h-repro"
	git -C "$B/src/linux.git" fetch origin main
	git -C "$B/src/linux.git" worktree add --detach "$src" "$base"
	mapfile -t series < <(sed '/^#/d; /^$/d' "$repo/patches/linux/r3h.series")
	for index in "${!series[@]}"; do
		series[$index]="$repo/patches/linux/r3h/${series[index]}"
	done
	git -C "$src" am "${series[@]}"
	printf -- '-17.v272-19-k114s-r3h' > "$src/localversion.10-pkgrel"
	mkdir -p "$out"
	cp "$B/out/r3g/.config" "$out/.config"
	cd "$src"
	kmake O="$out" olddefconfig
	python3 "$repo/build/validate-config.py" "$out/.config" \
		"$repo/patches/linux/config/k114s-required.config" \
		"$repo/patches/linux/config/k114s-r3.config"
	K114S_LABEL=K114S-R3H kmake O="$out" Image modules dtbs
```

The `linux-k114s` `PKGBUILD` pins the base, the source tree, both PRs and the release string. To
package the finished build, run `K114S_CAND=r3h makepkg -f --nodeps --skipinteg` with
`K114S_SRC="$src"` and `K114S_OUT="$out"`. Run `check-package.sh` once against `linux-aurora` and once
against the installed slot whose release differs from r3h: before the promotion that was `linux-k114s-r3b`
(r3g.pr3461); now that r3h is Main, use `linux-k114s` (r3g.pr3461), because the checker refuses a comparison
package with the same release.

## Build checks

| Check | Result |
| --- | --- |
| Series replay with plain `git am` on `f3fd30f44208` | Passed. Tree `754be4665d09010bfd8bce0ae30b1be536991ac8`. |
| #3458 and #3461 ancestry | Passed. `625fd0f15687`, `b158a197adc9` and `0042866636a6` are ancestors. |
| `olddefconfig` from r3g config | Passed. It enabled one new upstream symbol, `CONFIG_APPLE_SEP_HDCP_INTERFACE=y`. |
| `build/validate-config.py` | Passed. 385 requirements met, 0 unmet, and 21 requested modules were built in. |
| Kernel build (`Image modules dtbs`) | Passed. Release `7.3.0-17.v272-19-k114s-r3h-ARCH`, 1,973 modules. No compiler warning is in a file the series touches. |
| `PKGBUILD` r3h guards | Passed: the pinned base, tree, #3458 and #3461, the configuration and every K114s policy check. |
| QEMU shell smoke | Passed for `7.3.0-17.v272-19-k114s-r3h-ARCH`. |
| QEMU all-module smoke | Harness passed. 1,966 modules loaded; the same seven modules failed under QEMU as on prior candidates: `tcrypt`, `ipmi_si`, `cppc_cpufreq`, `sun50i-cpufreq-nvmem`, `stratix10-soc`, `apple-pmp-j613-hwmon`, and `xen-pciback`. |
| macaudio KUnit (arm64 QEMU, built-in macaudio) | 90 of 90 passed, including `apple-speaker-admission`. A mutation that admits the K114 profile (`enable_speakers = true`, `spk_v2_only = true`) fails that case. |
| QSPI NVRAM policy tests | 37 passed, 0 failed. |
| Camera helper userspace tests (`tests/hardware/test-camera-check.sh`) | Passed. |
| `check-package.sh` against `linux-aurora` | Passed. 1,973 modules have the candidate vermagic; `depmod -a -e` found no unresolved symbols or file collisions. |
| `check-package.sh` against `linux-k114s-r3b` | Passed with the same module, symbol, DTB and collision checks. |

The package's K114s DTB has the QSPI controller disabled and no SPI NOR device, NVRAM partition or
`nvram` alias. It has no SN012776 amps, and its `apple,k114-macaudio` card has only the headphone jack
link. The package checks decompiled the archived DTB and confirmed the NOR absences.

## Build record

Build environment: Clang 23.1.3 and Rust 1.98.1. The package is
`linux-k114s-7.3.0.r3h-1-aarch64.pkg.tar.xz` (32,771,544 bytes).

| Item | Value |
| --- | --- |
| Package SHA-256 | `cc81e8e5278ba438ef0cd0369c50aa64cc8b7e12e1e0a667fa3a44afa497d6e6` |
| Image SHA-256 | `35cb4593ead74e0a59499949b2a790f3209ddb3d69c0b5abee1cd32c68be99e8` |
| Config SHA-256 | `93a8ef057f2875f3a36d4b56b21ce8512aa024661499d5f67e421511ff9c1056` |
| Packaged K114s DTB SHA-256 | `626ebcab3ccbd346f60e137e8b090a7e1620d3f945c1db0d748e6fbff8a2cbf8` |

The Backup-slot trial, the hardware comparisons, P9 and the promotion are done (2026-11-30, see the top of this
page). Rollback copies of the previous slot pair and P9 stay in `owner-session-r3h-promotion`.
