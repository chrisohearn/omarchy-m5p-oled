# The K114s kernels

The Mac keeps two kernels installed at all times. **Main** is the one it boots. **Backup** is an older, proven one
that can be booted once, or put back, when Main misbehaves. Both are built from
[aurora-silicon/linux](https://github.com/aurora-silicon/linux) plus one patch from this repository.

How to build one: [kernel-build.md](kernel-build.md). How to try one and make it Main:
[nightly-rollout.md](nightly-rollout.md). How the Mac boots, and what Stage 2 holds: [k114s-boot.md](k114s-boot.md).

## What is installed

Read from the Mac on 2026-12-23 (agent-run): Main was running and no other boot was queued. The hashes below are the
ones recorded when each kernel was built and installed.

| | Main | Backup |
| --- | --- | --- |
| Name | r3s.spk | r3r.spk |
| Package | `linux-k114s-r3b 7.3.0.r3s.spk-1` | `linux-k114s 7.3.0.r3r.spk-1` |
| `uname -r` | `7.3.0-17.v272-31-k114s-r3s-spk-ARCH` | `7.3.0-17.v272-30-k114s-r3r-spk-ARCH` |
| Limine entry | `Omarchy/linux-k114s-r3b` | `Omarchy/linux-k114s` |
| Upstream commit | `44e5d71a3b36945aa0cfe2252f82f8f80db5a9ab` | `83a914b881b8eeebb464d0ae30cf2f1c600230af` |
| Source tree after the patch | `356aa48574941e9dc88a0448a72b3a41cf744943` | `676f4ad31391c70bfc1184e7046a926f196dea98` |
| Patch list | [r3s-spk.series](../patches/linux/r3s-spk.series) | [r3r-spk.series](../patches/linux/r3r-spk.series) |

SHA-256 of the files:

| File | Main | Backup |
| --- | --- | --- |
| Package | `0b4a7a27c77e436c9a6048bd0fe95762d49c2252f0c356a93656dd760b247a11` (33,663,512 bytes) | `c6af2f15c1769ff23fbf307eca3acfc75e3ae6d45ba16cd2d447a75c9477a487` (33,586,024 bytes) |
| Kernel image | `1fe12ef6ecfee6b21cbd3d3541200e753dfab6c7913b9653e033c06d71681ef6` | `b9d0a3156a838bd260127d1d80a53eef2c129c2499c545dbf3cde0ca41dea99f` |
| Configuration | `81552b353035eff49725edae5990acf3f8c58b607cdcb33c11e12bcca27e9dcd` | `2d178cbcde5d83d285aadab7d2dbe12d283edcf5393cd963bf45f3d4374c388a` |
| Packaged `t6050-k114s.dtb` | `b2f652d3c3759a5b5eeb30a8669762b01875a8a0b4830962d219b9f8f0b5b546` | `aa4590f3050d3590aeacedca2135201e0741f23549476d2fa831677e33e423a9` |

The two package names are two slots, not two kinds of kernel. The same kernel can be packaged for either slot, so a
kernel is tried in the Backup slot first and then packaged again for Main. The `r3b` in a package name is only the
slot's old name. `.spk` means the speakers work, behind the speakerguardd v2 protection.

Way back: the newest rollback sets on the Mac are `owner-session-r3s-spk` (kernel), `stage2-b21.3-20261218`
(Stage 2), `nightly-20261220-mesa` (packages) and `owner-session-macboot-adopt` (omarchy-mac-boot), all in
`~/.local/state/k114s-recovery/`. These names come from the rollout records and were not looked up again.

## Hard lessons

- **Passing the boot checks is not enough.** r3t.spk and r3u.spk passed all 41 and 43 automated checks and then reset
  the Mac by themselves under normal desktop use. Never make either one Main again. Every kernel newer than r3s needs
  a soak on Backup under real use, and only the owner makes it Main. Reported as
  [linux #7199](https://github.com/aurora-silicon/linux/issues/7199); which upstream change causes it is not known.
- **If a kernel crashes, leave it first.** Boot Backup once, then roll back from there. Change no package and no boot
  file while the crashing kernel is running.
- **The device tree in use comes from Stage 2, not from the kernel package.** A new kernel can need something the
  running tree does not have: r3k could not be tried until Stage 2 carried `apple,machine-kind`.
- **Keep the boot flash closed.** `0001-K114s-keep-the-boot-NOR-write-gates.patch` stops Linux from writing the chip
  that holds the boot settings (SPI NOR and NVRAM). Every kernel must carry it, and
  `git patch-id --stable` must keep saying `f82b823f9bc3…` after a rebase. Never write that flash.
- **The graphics driver is built in as `CONFIG_DRM_ASAHI=y`.** It calls itself `aurora` when running, but it is not
  the separate `DRM_AURORA` driver. Upstream fixes to `drm/aurora` do not reach these kernels.
- **`make olddefconfig` can pick a bad default without a word.** It once set `CAPTURE_PRIVACY_DEFAULT_MODE=0`; the
  owner wants the strict mode, 1. Always run `build/validate-config.py --k114s-release` on the result. It also holds
  the other fixed choices: `APPLE_SOC_SLEEP` off, `DRM_APPLE` and `DRM_APPLE_FABRIC_CORE` as modules.
- **The display modules stay out of the early boot image.** `appledrm` and `dcp_fabric_core` must not be in the
  initramfs of either kernel.
- **The EFI partition holds two kernel images, not three.** See [esp-space.md](esp-space.md).
- **Leave `M1N1_UPDATE_DISABLED=1` in `/etc/default/update-m1n1`.** Without it `update-m1n1` takes the device trees of
  the highest-numbered kernel, rewrites `m1n1/boot.bin` and needs about 20 MB spare on the EFI partition.
- **Do not set `display=` in `/etc/m1n1.conf`.** It would make the loader switch the panel's mode with code nobody has
  checked on this chip. It cannot set the brightness either.
- **Aura b22 and these kernels do not go together.** Never use Aura b22 with a kernel that contains linux #6536, and
  both installed kernels do. b23 and later carry the fix (aura #897) but need an attended one-boot trial with a
  Touch ID check.
- **A failed trial boot does not recover by itself.** The loader's watchdog does not arm on this Mac, so a hang needs
  a long press on the power button. Try a new Stage 2, or a kernel from an open pull request, only with the owner there.

## History

Every kernel this Mac has had, by the base commit in aurora-silicon/linux. The first ones also carried betizzel's
shared M5 patches. "Main" is the date it became the default.

| Kernel | Base | Main | What it was |
| --- | --- | --- | --- |
| r3a | `a34d26c2` | 2026-11-15 | First own kernel, with GPU desktop |
| r3b, up to r3b.c4 | `a5ebec5fd092` | 2026-11-16 | Moved to the shared M5 patches |
| r3c | `677be395b9d2` | 2026-11-17 | Light sensor |
| r3c-upstream | `677be395b9d2` | 2026-11-18 | r3c plus upstream fixes for Wi-Fi recovery and the backlight |
| r3d | `0bbe021a28bd` | 2026-11-24 | 93 patches, among them open upstream work on sleep and display |
| r3e, r3e1 | `c3369f4855e9` | 2026-11-24 | First on upstream `main`; r3e1 added the small camera indicator |
| r3f | `4abf0f83c290` | 2026-11-24 | Upstream's own panel HDR limit |
| r3g | `2094ccb2a036` | 2026-11-26 | Rebase |
| r3g.pr3461 | `2094ccb2a036` | 2026-11-30 | Added AirPods microphone support (#3458, #3461) |
| r3h | `f3fd30f44208` | 2026-11-30 | Rebase; that work now upstream |
| r3i | `85cde3ca97c8` | never | Source only, never booted |
| r3j | `c5ae4a8583a9` | never | Built for a trial, not promoted; two patches left |
| r3k | `f0e5ba150b9c` | never | Backup from 2026-12-09, speakers off |
| r3k.spk | `f0e5ba150b9c` | 2026-12-09 | First with working, protected speakers |
| r3l.spk | `f47b2bce56fe` | 2026-12-10 | Rebase |
| r3m.spk | `38bfb6b2bd37` | 2026-12-11 | Rebase |
| r3n.spk | `b81fad6814df` | 2026-12-12 | Rebase |
| r3o.spk | `c703963fe2fe` | 2026-12-13 | Rebase |
| r3p.spk | `fdd6cec08843` | 2026-12-14 | Strict capture privacy, NTSYNC |
| r3q.spk | `ddc6c4e2ae29` | 2026-12-16 | Speaker patch now upstream (#5595), one local patch left |
| r3r.spk | `83a914b881b8` | 2026-12-18 | **Now Backup** |
| r3s.spk | `44e5d71a3b36` | 2026-12-19 | **Now Main** |
| r3t.spk | `9e644d8c8d06` | 2026-12-20 | Rolled back the same day: input froze, then the Mac rebooted |
| r3u.spk | `db05e9c6e162` | 2026-12-20 | Rolled back the same day: three hard resets in 15 minutes of desktop use |

The full build and test diary of each kernel is in the git history up to commit `9ca10dd`, as `docs/r3X-kernel.md`.
