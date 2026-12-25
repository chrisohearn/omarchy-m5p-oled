# Updates on Omarchy's Edge channel

The Mac follows Omarchy's Edge channel and updates every day. Edge does not build for this Mac, though: some of its
packages would replace the kernel, the loader or the firmware with versions that cannot start it. This page says what
stops that, which packages are held back and why, and how to let one through. The nightly procedure is in
[nightly-rollout.md](nightly-rollout.md).

## Why holding packages is not simple

`IgnorePkg` in `/etc/pacman.conf` keeps a package out of ordinary upgrades. That is all it does:

- **Omarchy replaces the file.** A channel refresh (`omarchy-refresh-pacman`) copies a template over
  `/etc/pacman.conf`, without our lines, and then runs `pacman -Syyuu --noconfirm`, which also *downgrades*.
- **It does not cover installs by name.** pacman asks, and `--noconfirm` answers yes.
- **It does not cover removals.** `omarchy update` removes every package that is marked "installed as a dependency" and
  that nothing needs. So both kernels, `aura`, `limine` and `speakerguardd-v2` must stay marked as explicitly installed
  (`sudo pacman -D --asexplicit NAME`); `pacman -Qtdq` should print nothing.

This happened on 2026-11-14, before the guards were in place. A channel switch downgraded eight packages, and their hooks
wrote a Stage 2 without a K114s device tree. The Mac kept running, but its next start would have failed. It was put back
from the root snapshot taken at the installation. What stayed from that day:

- The guards must exist before the first start of a new install, not after it.
- A line in a file that a template replaces is not a hold.
- Keep the archive of every held package you replace.
- Never put package files back with `rsync --files-from`. It also copied 190 files of 35 other packages. Install a
  package archive with pacman.

## What guards the Mac

| Guard | What it does |
| --- | --- |
| `holds.list` and [`apply-holds`](../linux/apply-holds), in `/usr/local/lib/omarchy-k114s/` | writes `IgnorePkg` and `NoUpgrade` into `/etc/pacman.conf`. Omarchy's `pre-refresh-pacman` user hook runs it after the template is copied and before the upgrade starts. In `holds.list`, write one plain package name per line, with nothing after it |
| [`00-k114s-hold-guard.hook`](../linux/00-k114s-hold-guard.hook) | stops a transaction that would change or remove the packages it names. To allow one on purpose, create `/etc/omarchy-k114s/allow-coupled-update` and delete it afterwards |
| `00-k114s-aura-qualification.hook`, only on the Mac | stops every change of `aura` |
| [`01-k114s-esp-space.hook`](../linux/01-k114s-esp-space.hook) | stops every transaction when the EFI partition has less than 95,000,000 bytes free ([esp-space.md](esp-space.md)) |
| `00-` and `02-k114s-vendor-firmware.hook` | keep the firmware copy off the EFI partition ([esp-space.md](esp-space.md)) |
| `03-k114s-omarchy-patches.hook` | puts our fixes back into Omarchy's scripts ([omarchy-patches.md](omarchy-patches.md)) |
| `/etc/omarchy-mac-boot/owner-boot-chain` | tells Omarchy that the owner builds the boot chain. Its boot check then warns instead of failing, and it does not rebuild the boot images after a snapshot restore |

The hooks are in `/etc/pacman.d/hooks/`, which a channel refresh leaves alone. `k114s-edge-check`, also in
`/usr/local/lib/omarchy-k114s/`, shows what the next update would change without changing anything.

## What is held, and why

A hold ends when the channel's own version works on this Mac ([the owner's decision](../UPSTREAM.md)). This table gives the
reasons; the list that counts is the one on the Mac (`apply-holds --show`).

| Package | Why it is held |
| --- | --- |
| `linux-aurora` | not built for this Mac. The installed 7.3.0.aurora17.v272-4 also holds the modules of the old repair kernel |
| `aura`, `uboot-aurora` | either one makes a new Stage 2, and that needs an attended trial. Aura b22 breaks Touch ID with these kernels; b23 and later carry the fix; b23.3 passed its trial, and the Mac waits for Edge to ship b23.x ([k114s-boot.md](k114s-boot.md#aura-b233-trials)) |
| `omarchy-mac-boot` | `20261219-1` rebuilds the boot images of both kernels at once, adds 2 new and 6 repeated kernel options, and its hook 98 removes `x-systemd.growfs`. Try it on Backup first |
| `limine` | hook 81 of `12.12.0-1` replaces the one boot loader both kernels use. The proof that a one-time boot request is really erased was made before the installed `12.11.3-1`. Needs the owner there, a new measurement (the self-test in [k114s-boot.md](k114s-boot.md#try-a-kernel-once)) and an external keyboard |
| `limine-mkinitcpio-hook` | a new version can overwrite a hook we changed and then build an image for the wrong kernel. See [Limine hook overrides](#limine-hook-overrides) |
| `limine-snapper-sync` | its settings keep snapshot images off the EFI partition: the 85 % limit and `EXCLUDE_SNAPSHOT_TYPES="single, pre, post"`. Check both after an update |
| `omarchy-mac` | our patch `0004` changes its files, and its notch hook must stay out (below) |
| `omarchy-aurora-firmware` | Wi-Fi, camera and other firmware that the early boot loads |
| `aurora-audio`, `alsa-ucm-conf-aurora` | belong together; upgrade both at once |
| eight Aurora `pipewire` packages, `1:1.6.11-2.5` | carry the speaker protection graph (`pipewire-speaker-graph>=3`), which other builds lack |
| `speakerguardd-v2` | the speaker protection itself |

Versions waiting behind a hold are in `held_back` in [pins/sources.json](../pins/sources.json). Archives that were examined,
by SHA-256:

- `omarchy-mac-boot 20261219-1`, not adopted: `3bea0f7560936f76eb4805b13f5cf0301827325aebdc8c29c152e2b16e370ddc`
- `limine 12.12.0-1`, not adopted: `4d664724f3f465fe9cc38b778e736eb553822ebdedb87d5b82d56dd2a0e0a4d5`
- `limine-mkinitcpio-hook 1.41.0-3`, in use: `081ea6d539af0935f761dd75ee714bdc02d7b71be13bda6c09b9587f3fb7402a`
- `limine-snapper-sync 1.33.3-1`, in use: `3754c4d32b5f4a9657c95686e11a4c08bc21b0bd562462b8113a58e4816378db`
- `omarchy-mac 0.2.14-5`, in use: `a6c1f1a79042e5276761b3e71a3537d43e6d93c143130e139afbb4de7c688e97`

`linux-aurora 7.3.0.aurora22-1`, checked 2026-12-24, stays held: it includes `t6050-k114s.dtb`, but that tree still
exposes the QSPI/SPI NOR flash and the `nvram` alias, and its kernel has `CAPTURE_PRIVACY_DEFAULT_MODE=0` and
`APPLE_SOC_SLEEP=y`.

Not held: Mesa, Hyprland, its titlebars, `omarchy-dev` and `omarchy-settings-dev`. Do not take Mesa from `alarm-aurora`
testing: its version number sorts above every Edge build, so Edge updates would never arrive again.

## Letting a held package through

1. Save the installed package's archive and its files in `/etc` and on the EFI partition that the new one touches.
2. Check the new archive's signature, and read its install script and hooks. If it rebuilds boot images or replaces a
   loader, try it on Backup first, with the owner there.
3. Create `/etc/omarchy-k114s/allow-coupled-update` if the hold guard names the package. Install only this package, by
   name, and delete the marker.
4. Run P9 ([k114s-boot.md](k114s-boot.md#what-p9-checks)) before any restart, and check the speakers as in
   [nightly-rollout.md](nightly-rollout.md#standing-rules).

### Limine hook overrides

Two hooks in `/etc/pacman.d/hooks/` differ from what `limine-mkinitcpio-hook` ships, so that only `linux-k114s` and
`linux-k114s-r3b` get a boot image:

- [`90-mkinitcpio-install.hook`](../linux/90-mkinitcpio-install.hook) replaces the package's own file. It must keep
  `limine-apple-gate --not-mac`, and `pacman-conf NoUpgrade` must list its path; `apply-holds` writes that line.
- [`90-mkinitcpio-apple-install.hook`](../linux/90-mkinitcpio-apple-install.hook) hides the package's file of the same name
  in `/usr/share/libalpm/hooks/`. It calls `/usr/local/lib/omarchy-k114s/k114s-uki-install`, a script that is only on the
  Mac and must be executable.

Nothing installs these two; copy them by hand with mode `0644`. Before a new version, save both. Afterwards compare both
with this repository, and read the new `.pacnew` file for added `Target` lines: copy those over, and keep our `Exec` lines.
To go back, restore both files together with the old package.

## December 24, 2026 adoption

`limine-snapper-sync 1.33.3-1` and `omarchy-mac 0.2.14-5` were let through. The latter pulled in `opencl-aurora` at Mesa's
`d3ab9bb2a08-3` ([OpenCL](opencl-rusticl.md)). The old packages are in the rollback kit `edge-holds-20261224`, in
`~/.local/state/k114s-recovery/`.

## December 14, 2026 adoption

Settings made by hand on the Mac. An update, a channel refresh or a new install can lose them, and nothing puts them back.

- **Notch hook.** `/etc/pacman.conf` needs this line under `[options]`, outside the block that `apply-holds` writes:
  `NoExtract = usr/share/libalpm/hooks/91-omarchy-mac-notch-initramfs.hook`. That hook of `omarchy-mac` would rebuild both
  boot images and the boot loader for a setting these kernels do not have. **A channel refresh removes the line**; add it
  again and check with `pacman-conf NoExtract`. Check then as well that `pacman-conf IgnorePkg` still lists the holds.
- **SSH after a restart.** Tailscale reports ready about six seconds before its address exists, so `sshd` could not listen
  on it. `/etc/systemd/system/sshd.service.d/20-omarchy-tailnet.conf` makes it wait:

      [Service]
      ExecStartPre=-/usr/bin/timeout 30 /usr/bin/tailscale wait

- **Bluetooth headsets.** [`20-k114s-noplugin.conf`](../linux/bluetooth/20-k114s-noplugin.conf) in
  `/etc/systemd/system/bluetooth.service.d/` starts `bluetoothd --noplugin=hfp,bap`, so that WirePlumber can use the headset
  microphone.
- **Sound names.** `MacBook Pro Microphones.conf` and `MacBook Pro K114.conf`, under `/usr/share/alsa/ucm2/conf.d/`,
  belong to no package. They must win over the general `aop_audio.conf` of `alsa-ucm-conf-aurora`.
- **Video.** 10-bit H.264 in FFmpeg needs `LIBVA_V4L2_H264_HIGH10=ffmpeg`, set in `environment.d`, until
  [libva-v4l2_request #25](https://github.com/omacom/libva-v4l2_request/issues/25) is fixed.
