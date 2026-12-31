# The K114s kernels

The Mac keeps two kernels installed at all times. **Main** is the one it boots. **Backup** is the other one: it can be
booted once, or put back, when Main misbehaves, and it is where a newer kernel soaks under real use before it may become
Main. Both are built from
[aurora-silicon/linux](https://github.com/aurora-silicon/linux) plus one patch from this repository.

How to build one: [kernel-build.md](kernel-build.md). How to try one and make it Main:
[nightly-rollout.md](nightly-rollout.md). How the Mac boots, and what Stage 2 holds: [k114s-boot.md](k114s-boot.md).

## What is installed

Read from the Mac on the evening of 2026-12-24 (agent-run): Main was running and the default, and no other boot was queued.
The two kernel images were hashed again that evening; the other hashes are the ones recorded when each kernel was built.

| | Main | Backup |
| --- | --- | --- |
| Name | r3s.spk | r3r.spk |
| Package | `linux-k114s-r3b 7.3.0.r3s.spk-1` | `linux-k114s 7.3.0.r3r.spk-1` |
| `uname -r` | `7.3.0-17.v272-31-k114s-r3s-spk-ARCH` | `7.3.0-17.v272-30-k114s-r3r-spk-ARCH` |
| Limine entry | `Omarchy/linux-k114s-r3b` | `Omarchy/linux-k114s` |
| Upstream commit | `44e5d71a3b36945aa0cfe2252f82f8f80db5a9ab` | `83a914b881b8eeebb464d0ae30cf2f1c600230af` |
| Source tree after the patch | `356aa48574941e9dc88a0448a72b3a41cf744943` | `676f4ad31391c70bfc1184e7046a926f196dea98` |
| Our patch | [boot flash write protection](../patches/linux/0001-K114s-keep-the-boot-NOR-write-gates.patch) | the same |

SHA-256 of the files:

| File | Main | Backup |
| --- | --- | --- |
| Package | `0b4a7a27c77e436c9a6048bd0fe95762d49c2252f0c356a93656dd760b247a11` (33,663,512 bytes) | `c6af2f15c1769ff23fbf307eca3acfc75e3ae6d45ba16cd2d447a75c9477a487` (33,586,024 bytes) |
| Kernel image | `1fe12ef6ecfee6b21cbd3d3541200e753dfab6c7913b9653e033c06d71681ef6` | `b9d0a3156a838bd260127d1d80a53eef2c129c2499c545dbf3cde0ca41dea99f` |
| Configuration | `81552b353035eff49725edae5990acf3f8c58b607cdcb33c11e12bcca27e9dcd` | `2d178cbcde5d83d285aadab7d2dbe12d283edcf5393cd963bf45f3d4374c388a` |
| Packaged `t6050-k114s.dtb` | `b2f652d3c3759a5b5eeb30a8669762b01875a8a0b4830962d219b9f8f0b5b546` | `aa4590f3050d3590aeacedca2135201e0741f23549476d2fa831677e33e423a9` |

Stage 2 carries the tree of the r3r.spk build (`aa4590f3…`), for both kernels. The two package names are two
slots, not two kinds of kernel. The same kernel can be packaged for either slot, so a kernel is tried in the Backup
slot first and then packaged again for Main. The `r3b` in a package name is only the slot's old name. `.spk` means the
speakers work, behind the speakerguardd v2 protection.

Way back: the newest recovery kits on the Mac, all in `~/.local/state/k114s-recovery/`:

| Kit | For going back to |
| --- | --- |
| `omarchy-mac-0.2.14-8-20261231` | `omarchy-mac 0.2.14-5`, signed package in `rollback/` |
| `edge-update-r10131-20261231` | both boot images and `limine.conf` from before that update, in `before/`; restore all three together |
| `omarchy-mac-boot-20261231` | `omarchy-mac-boot 20261219-1`, with both boot images |
| `limine-hook-1.41.2-20261230` | `limine-mkinitcpio-hook 1.41.0-3`, with both boot images |
| `stage2-b23.3-20261224` | Stage 2 with Aura b21.3 |
| `limine-12.12.0-20261224` | the boot loader Limine 12.11.3 |
| `omarchy-mac-boot-20261219` | `omarchy-mac-boot 20261213-1`, with both boot images |
| `libfprint-swap-20261224` | `libfprint-aurora 1.94.100-1` and the older `aurora-sep` |
| `edge-holds-20261224` | `limine-snapper-sync 1.33.2-1` and `omarchy-mac 0.2.14-4` |
| `edge-cleanup-20261224` | the old hold list, the menu file, and patches `0006` and `0010` |
| `owner-session-r3v-spk` | already used: it put r3r.spk back into Backup on 2026-12-24 |
| `owner-session-r3s-spk`, `nightly-20261220-mesa` | the older Main kernel, the older Mesa |

## The crash in newer kernels

Every kernel built from upstream `main` after r3s has taken the Mac down in normal desktop use, after passing all its boot checks:

| Kernel | Boot checks | Then |
| --- | --- | --- |
| r3t.spk | 41 of 41 | input froze, then the Mac reset |
| r3u.spk | 43 of 43 | three resets in 15 minutes |
| r3v.spk, Linux 7.4.0 | 45 of 45 on Aura b21.3, 38 of 38 on b23.3 | locked hard after 46 minutes of active load, 17:27 to 18:13 on the Mac's clock (CST) on 2026-12-24 |

r3v showed the pattern of [linux #7199](https://github.com/aurora-silicon/linux/issues/7199). The owner forced a restart, and the
Mac came back on Main by itself. Backup then went back to r3r.spk. That start was also the trial of Aura b23.3, but r3t and r3u
crashed on b21.3, so the loader does not explain the pattern.

**Best suspect, not proven: a kernel stack overflow in the graphics driver.**
[linux #6268](https://github.com/aurora-silicon/linux/pull/6268) came into `main` between r3s and r3t. It lets the driver hand over up
to four drawing jobs at a time, and that made one function, `drain()`, use more of the kernel's 32 KiB stack. Read with
`llvm-objdump` from our own compiled kernels on 2026-12-25 (agent-run; no r3u build was kept):

| Stack used by | r3s.spk, works | r3t.spk, fails | r3v.spk, fails | r3w.spk, not tried |
| --- | ---: | ---: | ---: | ---: |
| `drain()`, compiled into `rt_sub_thunk` | 800 B | 1,808 B | 1,808 B | 864 B |
| `Vacated::drop()` | 1,760 B | 1,760 B | 1,760 B | 16 B |
| `rearm_compute` | 9,616 B | not read | 9,632 B | 5,712 B |
| The call chain that #7757 describes, of 32,768 B | 32,752 B | not read | 33,840 B | gone |
| Deepest chain of direct calls found | 35,392 B | not read | 36,608 B | 27,616 B |

The 1,008 bytes that `drain()` gained are exactly what the open [linux #7757](https://github.com/aurora-silicon/linux/pull/7757)
describes: on an M5 Pro under heavy computing work, a chain of calls that holds both functions runs past the end of the stack. By our
count that chain is 1,072 bytes too long in r3v, and in r3s it fits with 16 bytes to spare. The fix moves the big parts into
functions of their own, which the deep chain does not hold all at once: `drain_batch` (1,056 B), `own_frame` (16 B) and
`return_backing` (1,760 B).

- **How sure the sums are.** The chains are read from the compiled driver, not measured while it runs. They count only direct calls
  inside the driver, plus 704 bytes for the kernel worker, a figure taken from #7757. For r3w that leaves 5,152 bytes free. The
  author of #7757 is more careful and gets 29,376 bytes; trust that one.
- **What speaks against it.** On paper the deepest chain is too long in r3s as well, by 2,624 bytes, and r3s works. That chain is
  only taken when there is memory to hand back, and nobody has seen it happen.
- **What is missing** is a trace from this Mac: our crashes came under desktop load, and nothing recorded yet shows that they are
  this overflow.

**Next experiment, on Backup only: r3w.spk.** Linux 7.4.0 (`7fae326c912d`, as in r3v) with our boot flash patch and #7757
(`0c4db902d7fd`), and nothing else changed. `MAX_LOAN_BATCH` stays at 4, so that the result says something about #7757 alone. **It was
built offline on 2026-12-25. It is not installed and has never started on the Mac; on 2026-12-31 the owner chose to wait until #7757 is
merged before it soaks on Backup.** If it survives a real soak, the overflow is the likely cause; if it does not, look elsewhere.

| r3w.spk | |
| --- | --- |
| Package | `linux-k114s 7.4.0.r3w.spk-1`, for the Backup slot only |
| `uname -r` | `7.4.0-17.v272-35-k114s-r3w-spk-ARCH` |
| Source tree after both patches | `7f5a12e726ed900cc8683570eb96a8eb619784df` |
| SHA-256 of the package | `adb27482e4114e5cf61496549169dd8b5a3f406384579551bee33d8b141c8e54` (34,284,812 bytes) |
| of the kernel image | `bd72a2e000702a5526ee57e6976264d4fcdd177bb788ee7e94b9c81e9e9d93c5` |
| of the configuration, the same as r3v's | `fab02604eda60f651cf13085a0e692b440499780878d1820b54faa7efe417b09` |
| of `t6050-k114s.dtb`, the same as r3v's | `dc3816ef39b6d25a555601a5351d7a4383943d118d4584151c5abf516cff6096` |

It passed all 391 configuration checks and the package check against `linux-aurora` and `linux-k114s-r3b` (agent-run), and it starts
in QEMU (emulator). Of the graphics driver's 824 tests that need no hardware, 803 pass as they are. The other 21,
`g17-reload-tests`, do not link with this Mac's compiler settings, and neither do they on the unpatched r3v. With the compiler's stack
protector switched off for that test only, all 21 pass.

## Hard lessons

- **Passing the boot checks is not enough.** r3t.spk, r3u.spk and r3v.spk passed them all and
  [crashed in use](#the-crash-in-newer-kernels). Never install one of them again. Every kernel newer than r3s needs
  a soak on Backup under real use, and only the owner makes it Main.
- **If a kernel crashes, leave it first.** Start the other kernel, then roll back from there. Change no package and no
  boot file while the crashing kernel is running.
- **The device tree in use comes from Stage 2, not from the kernel package.** A new kernel can need something the
  running tree does not have: r3k could not be tried until Stage 2 carried `apple,machine-kind`.
- **Keep the boot flash closed.** Our one patch stops Linux from writing the chip
  that holds the boot settings (SPI NOR and NVRAM). Every kernel must carry it, and
  `git patch-id --stable` must keep saying `46760aa3fae0…` after a rebase. Never write that flash.
- **The graphics driver is built in as `CONFIG_DRM_ASAHI=y`.** It calls itself `aurora` when running, but it is not
  the separate `DRM_AURORA` driver. Upstream fixes to `drm/aurora` do not reach these kernels.
- **`make olddefconfig` can pick a bad default without a word.** It once set `CAPTURE_PRIVACY_DEFAULT_MODE=0`; the
  owner wants the strict mode, 1. Always run `build/validate-config.py --k114s-release` on the result. It also holds
  the other fixed choices: `APPLE_SOC_SLEEP` off, `DRM_APPLE` and `DRM_APPLE_FABRIC_CORE` as modules.
- **The EFI partition holds two kernel images, not three.** See [esp-space.md](esp-space.md).
- **Leave `M1N1_UPDATE_DISABLED=1` in `/etc/default/update-m1n1`.** Without it `update-m1n1` takes the device trees of
  the highest-numbered kernel, rewrites `m1n1/boot.bin` and needs about 20 MB spare on the EFI partition.
- **Do not set `display=` in `/etc/m1n1.conf`.** It would make the loader switch the panel's mode with code nobody has
  checked on this chip. It cannot set the brightness either.
- **Aura b22 and these kernels do not go together.** Never use Aura b22 with a kernel that contains linux #6536, and
  both installed kernels do. b23 and later carry the fix (aura #897). Stage 2 uses b23.3 since 2026-12-24.
- **A failed trial boot does not recover by itself.** The loader's watchdog does not arm on this Mac, so a hang needs
  a long press on the power button. Try a new Stage 2, or a kernel from an open pull request, only with the owner there.

## History

Every kernel built for this Mac, by the base commit in aurora-silicon/linux. The first ones also carried betizzel's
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
| r3v.spk | `7fae326c912d` | never | Linux 7.4.0. In Backup for some hours on 2026-12-24, then taken out: [locked hard](#the-crash-in-newer-kernels) |
| r3w.spk | `7fae326c912d` | never | r3v plus the open #7757. Built on 2026-12-25, [never installed or started](#the-crash-in-newer-kernels) |

The build and test diary of each kernel is in git history: `git show 9ca10dd:docs/r3s-kernel.md`, and so on.
