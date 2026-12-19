# r3s.spk on the K114s (2026-12-19)

**Main** is `linux-k114s-r3b 7.3.0.r3s.spk-1` (`7.3.0-17.v272-31-k114s-r3s-spk-ARCH`).
**Backup** is [r3r.spk](r3r-kernel.md), `linux-k114s 7.3.0.r3r.spk-1`
(`7.3.0-17.v272-30-k114s-r3r-spk-ARCH`). The one-shot Backup trial and the ordinary
Main boot each passed 41 checks. Main remains the default with no one-shot pending.

## Source and build

[The packaging change](https://github.com/chrisohearn/omarchy-m5p-oled/pull/531) pins
[Aurora Linux 44e5d71a3b36](https://github.com/aurora-silicon/linux/commit/44e5d71a3b36945aa0cfe2252f82f8f80db5a9ab),
650 commits past [r3r](r3r-kernel.md). The first scan covered 648 through `5044f9f6d323`.
The final build includes two more commits for HDMI recovery after sleep (#6954).

- T6050 Wi-Fi now retries an unauthenticated join (#5657). RTKit acknowledges each PMP
  CoreAnalytics event (#5650). Other changes cover the DisplayPort AUX driver (#6708),
  the ISP link to the neural engine (#6816), audio device-tree references (#6876)
  and cleanup on SIO probe failure (#6908).
- The M5 GPU gating work (#6586) targets `DRM_AURORA`. This build still uses `DRM_ASAHI=y`.
  The secondary cluster change (#6624) requires Apple SoC sleep, which remains disabled.
- The [series](../patches/linux/r3s-spk.series) keeps the single NOR write protection patch.
  Its stable patch ID matches r3r. QSPI stays disabled and read-only, with no flash child,
  NVRAM alias or GD25UF64E write permission. The headset work (#3458 and #3461) and K114
  v2-only protection (#5595) come from upstream. The unmodified upstream `macaudio.c`
  still uses `macaudio_j716_cfg` with `.spk_v2_only = true`.

The patched tree is `356aa48574941e9dc88a0448a72b3a41cf744943`. Set `localversion.10-pkgrel`
to `-17.v272-31-k114s-r3s-spk`. Run `olddefconfig` on the r3r configuration. It adds
`APPLE_MCC_PMU=y`, `COMMON_CLK_APPLE_PMGR=y`, `DRM_APPLE_DPTX_AUX=m`,
`DRM_APPLE_DPTX_AUX_CORE=m` and the disabled `DRM_AURORA` option. Capture privacy stays
in mode 1 with the automatic indicator. NTSYNC remains a module.
Use `K114S_CAND=r3s.spk` for Backup and `K114S_CAND=r3s.spk-main` for Main.

## Offline checks

The configuration passed all 388 requirements. The kernel booted to a shell in QEMU.
All 44 in-memory NOR checks passed. Each package passed `check-package.sh` against
`linux-aurora` and the other slot without skips. All 1,978 modules matched the release,
`depmod` found no unresolved symbols, and the package contained the expected 46 device trees.
The two packages contained the same kernel. All 2,040 comparable files matched, including
the modules, configuration and device trees. Fakeroot reported an unrecognized payload
in each build. All 2,594 entries in each archive were verified as root-owned.

| Artifact | SHA-256 |
| --- | --- |
| Main package (33,663,512 bytes) | `0b4a7a27c77e436c9a6048bd0fe95762d49c2252f0c356a93656dd760b247a11` |
| Backup trial package (33,664,792 bytes) | `f51aaf7ef8d866c410d7ce1e7af13565a1a07449b8b642f99c6d481c7e7d9ad5` |
| Image | `1fe12ef6ecfee6b21cbd3d3541200e753dfab6c7913b9653e033c06d71681ef6` |
| Configuration | `81552b353035eff49725edae5990acf3f8c58b607cdcb33c11e12bcca27e9dcd` |
| Packaged K114s device tree | `b2f652d3c3759a5b5eeb30a8669762b01875a8a0b4830962d219b9f8f0b5b546` |

## Recovery and staging

The private `~/.local/state/k114s-recovery/owner-session-r3s-spk` kit retains the
original r3r Main and r3q Backup packages, both boot images, the menu, P9 and the boot
record. Offline checks covered the kit hashes, the signed Aura archive, installed files,
package plans in both directions and a byte-for-byte round trip of the menu. Staging
rebuilt only Backup. All 2,041 files checked against its archive matched. Main stayed
the default.

## Agent-run hardware checks

The one-shot boot selected `linux-k114s 7.3.0.r3s.spk-1` in Backup. The request cleared
in both stores, leaving r3r Main as the next boot. The kit verified the trial receipt
against that boot and its check results before rotating the slots.

After promotion, all 2,041 checked files in r3s Main and 2,039 in r3r Backup matched
their respective packages. The kit verified both boot images and checked that only
the two hashes and kernel versions had changed in the menu. It updated the P9 slot
pins and boot record. The next ordinary boot selected r3s Main. Both reboots used
a four-second systemd timer owned by PID 1. At both reboot gates the login session
was idle, the battery was full and the installer units were inactive.

### Results on both boots

- [Stage 2](stage2-b21.md) kept the same hash, `8c26139f`. It still uses signed Aura
  `1.0.0b21.3-1` with the r3r device tree `aa4590f3`. The r3s device tree stayed in the
  kernel package. P9 passed. Touch ID restored the enrolled identity and passed the
  unlock preflight. The camera driver had a video node.
- The internal panel ran at 120 Hz and reported 3024×1986. Zink and Vulkan drew frames
  on G17S. Edge Mesa and Vulkan were `1:27.0.0_devel.20261218.243651.72990c0f68f-2`.
  Both FEX manifests matched `72990c0f68f2adebd98cd7fbf2adb1342a69c92b`.
- Wi-Fi was up. The Bluetooth indicator matched the powered controller. Tailscale Serve
  routed HTTPS on port 443 at `/` to `http://127.0.0.1:3773`.
- Both speaker protection services ran. The gate reported `v2=1` and the parameter
  selfcheck passed. All eight PipeWire holds remained in place. The output volume
  read zero after each check. Playback, camera capture, an external monitor, suspend
  and headset calls were outside this test.
- Both boots had zero failed system or user units and no GPU faults, kernel warnings
  or `apple-sio` probe failures at the time of the checks. The Keeper sign-in failure
  seen before the trial was absent on both boots.

### First hour on Main

On the preceding r3r boot, the power management processor (PMP) logged 14 refused
auxiliary buffer requests. Six appeared at 30 minutes, six more at 45 minutes and
two at 60 minutes. On r3s Main the kernel log had zero refusals at all three checks
and zero errors acknowledging CoreAnalytics events. Both system and user services
still had zero failures after an hour.

This matches the expected effect of [the RTKit fix](https://github.com/aurora-silicon/linux/pull/5650).
The log did not expose successful acknowledgments, so it cannot establish how many
events the firmware sent.
