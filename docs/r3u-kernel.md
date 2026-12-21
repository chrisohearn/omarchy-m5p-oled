# r3u.spk on the K114s: rolled back (2026-12-20)

**Do not use `r3u.spk`.** It passed every automated boot check, then reset itself three times under real desktop
load, and was rolled back. **Main** is [r3s.spk](r3s-kernel.md) (`linux-k114s-r3b 7.3.0.r3s.spk-1`,
`7.3.0-17.v272-31-k114s-r3s-spk-ARCH`) and **Backup** is [r3r.spk](r3r-kernel.md) (`linux-k114s 7.3.0.r3r.spk-1`).

`r3u.spk` is `linux-k114s-r3b 7.3.0.r3u.spk-1` (`7.3.0-17.v272-33-k114s-r3u-spk-ARCH`) on Aurora Linux
`db05e9c6e162`. It followed [r3t.spk](r3t-kernel.md), which had already been rolled back after self-reboots.

## Evidence

- `agent-run`: the one-shot Backup trial passed 43/43 checks (`trial/result.commit`) and the ordinary Main boot passed
  43/43 checks (`promoted/result.commit`).
- `agent-run` (journal checks): after promotion, `r3u.spk` hard-reset three times in 15 minutes of active desktop and
  agent load, at `2026-12-20 18:21:29`, `18:32:31` and `18:34:34` MST. Boots `-2`, `-1` and `0` each logged
  `system.journal` and `user-1000.journal` as `corrupted or uncleanly shut down`. This is the `r3t.spk` regression
  again.
- `owner-observed`: the earlier `r3t.spk` failure was an input freeze followed by a reboot.

The regression is reported as [aurora-silicon/linux #7199](https://github.com/aurora-silicon/linux/issues/7199).

## Why r3u did not fix r3t

The upstream pull requests expected to help (`#7083`, `#7105`, `#7160`, `#7085`, `#7039`) changed `drm/aurora`. The
running kernel does not use that module: it builds the driver in as `CONFIG_DRM_ASAHI=y`, whose runtime module name is
`aurora`. `r3u` also kept the whole `r3s`..`r3t` delta, including G17 render batching
(`2c6047e462b310cbf39d11d9843c64a93e91d09b`), alongside ongoing upstream GPU, IOMMU, PCI and display fixes.

## Rollback (agent-run)

1. Escaped the crashing kernel with a Limine one-shot (`boot-once.sh arm Omarchy/linux-k114s`) onto the proven Backup
   `r3s.spk`. No ESP package was touched while running on the crashing kernel.
2. Ran `owner-session-r3u-spk/rollback.sh --both` from `r3s.spk`: 0 pacman errors, 3 boot-file checks unchanged,
   `boot.sha256` PASS, P9 PASS, `v2=1` and `selfcheck` PASS. The Wave 2A desktop packages were preserved.
3. Booted ordinary Main `r3s.spk` and verified it: 0 unclean markers, stock `Hyprland 0.57.2` with `hyprbars` at
   `3024x1986@120Hz`, Zink Vulkan 1.4, Tailscale 443->3773, Bluetooth on, 0 failed units.

## Standing rule

- Do **not** re-promote `r3t.spk` or `r3u.spk`.
- Any future post-`r3s` kernel needs an active-use soak on Backup before Main promotion. 43/43 automated boot checks
  passed on `r3u.spk` right before it crashed under real load, so the checks alone are not enough.
