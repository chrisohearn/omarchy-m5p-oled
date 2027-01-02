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
| `holds.list` and [`apply-holds`](../linux/apply-holds), in `/usr/local/lib/omarchy-k114s/` | writes `IgnorePkg`, `NoUpgrade` and `NoExtract` into `/etc/pacman.conf`. Omarchy's `pre-refresh-pacman` user hook runs it after the template is copied and before the upgrade starts. `holds.list` has one package name per line; `#` starts a comment. Both K114s kernels, `linux-aurora`, `aura` and `uboot-aurora` are held even if the list does not name them |
| [`00-k114s-hold-guard.hook`](../linux/00-k114s-hold-guard.hook) | stops a transaction that would change or remove the packages it names. To allow one on purpose, create `/etc/omarchy-k114s/allow-coupled-update` and delete it afterwards |
| [`00-k114s-aura-qualification.hook`](../linux/00-k114s-aura-qualification.hook) | stops every change of `aura` |
| `99-k114s-aura-override-watch.hook`, only on the Mac | says after a change of `aura` that the b23.3 loader override still keeps the package out of Stage 2 |
| [`01-k114s-esp-space.hook`](../linux/01-k114s-esp-space.hook) | stops every transaction when the EFI partition has less than 95,000,000 bytes free ([esp-space.md](esp-space.md)) |
| `00-` and `02-k114s-vendor-firmware.hook` | keep the firmware copy off the EFI partition ([esp-space.md](esp-space.md)) |
| `03-k114s-omarchy-patches.hook` | puts our fixes back into Omarchy's scripts ([omarchy-patches.md](omarchy-patches.md)) |
| `/etc/omarchy-mac-boot/owner-boot-chain` | tells Omarchy that the owner builds the boot chain. Its boot check then warns instead of failing, and it does not rebuild the boot images after a snapshot restore |

The hooks are in `/etc/pacman.d/hooks/`, which a channel refresh leaves alone. `k114s-edge-check`, also in
`/usr/local/lib/omarchy-k114s/`, shows what the next update would change without changing anything.

`bash tools/k114s-guards-check`, from a checkout, compares the installed guard files with the ones in this repository and
checks every hold in the table below. It does not check the Mac-only override warning. Without the Mac's `holds.list`,
`apply-holds` still holds what the Mac boots, but no longer the speaker protection.

## What is held, and why

A hold ends when the channel's own version works on this Mac ([the owner's decision](../UPSTREAM.md)). This table gives the
reasons; the list that counts is the one on the Mac (`apply-holds --show`). To end a hold, take it out of both, and out of
[`k114s-guards-check`](../tools/k114s-guards-check).

| Package | Why it is held |
| --- | --- |
| `linux-aurora` | not built for this Mac. The installed 7.3.0.aurora17.v272-4 also holds the modules of the old repair kernel |
| `aura`, `uboot-aurora` | either one makes a new Stage 2, and that needs an attended trial. Aura b22 breaks Touch ID with these kernels. Stage 2 already uses b23.3 through a [loader override](k114s-boot.md#stage-2); the package stays on b21.3 until Edge ships b23.x. `uboot-aurora 2026.07.aurora13-1` (checked 2026-12-31) brings 148 commits, among them changes to the T6050 start, the caches and the choice of the EFI partition that nobody has tried here. It waits for an attended [`aura-try` trial](k114s-boot.md#try-a-stage-2-once) |
| `omarchy-mac-boot` | a new version can rebuild the boot images of both kernels at once and change the kernel options. Try it on Backup first, as on [December 30](#december-30-2026-adoption). `M1N1_UPDATE_DISABLED=1` in `/etc/default/update-m1n1` keeps its Stage 2 step ([#383](https://github.com/omacom/omarchy-mac-pkgs/pull/383)) off, so keep our file and delete its `.pacnew` |
| `limine` | its hook 81 replaces the one boot loader both kernels use. Each version needs the owner there, a trial start, and a new self-test ([k114s-boot.md](k114s-boot.md#limine)) |
| `limine-mkinitcpio-hook` | a new version can overwrite a hook we changed and then build an image for the wrong kernel. See [Limine hook overrides](#limine-hook-overrides). It also rebuilds both boot images, so install it alone and restart before the next change |
| `limine-snapper-sync` | its settings keep snapshot images off the EFI partition: the 85 % limit and `EXCLUDE_SNAPSHOT_TYPES="single, pre, post"`. Check both after an update |
| `omarchy-mac` | our patch `0004` changes its files, its notch hook must stay out (below), and its own Touch ID setup must stay off beside `aurora-sep` ([rules](r3-touchid.md#rules)). `0.2.14-8` is in use, [adopted 2026-12-31](#december-31-2026-adoption). The hold ends when `0004` and `aurora-sep` are both gone; until then each version is read first and installed by name |
| `omarchy-aurora-firmware` | Wi-Fi, camera and other firmware that the early boot loads |
| `aurora-audio`, `alsa-ucm-conf-aurora` | belong together; upgrade both at once |
| `alsa-card-profiles`, `gst-plugin-pipewire`, `libpipewire`, `pipewire`, `pipewire-alsa`, `pipewire-audio`, `pipewire-jack`, `pipewire-pulse` | the eight from Aurora, `1:1.6.11-2.5`. They carry the speaker protection graph (`pipewire-speaker-graph>=3`), which other builds lack |
| `speakerguardd-v2`, `aurora-speaker-upgrade` | the speaker protection itself, and this model's tuning for it |
| `aurora-sep`, `aurora-scripts` | our rebuild for Touch ID, and the loader's own scripts |
| `avd-fw` | nothing wrong with it, but it puts files in `/usr/lib/firmware/`, and that makes `90-mkinitcpio-install.hook` rebuild both boot images |
| `linux-k114s`, `linux-k114s-r3b` | our own kernels |

Versions waiting behind a hold are in `held_back` in [pins/sources.json](../pins/sources.json). Archives that were examined,
by SHA-256:

- `omarchy-mac-boot 20261219-1`, the way back: `3bea0f7560936f76eb4805b13f5cf0301827325aebdc8c29c152e2b16e370ddc`
- `omarchy-mac-boot 20261231-1`, in use: `febc778a35eb0f1b9d9e16834d2cba2aecad872723d6b32fac3fb665269b25bc`
- `limine 12.12.0-1`, in use: `4d664724f3f465fe9cc38b778e736eb553822ebdedb87d5b82d56dd2a0e0a4d5`
- `limine-mkinitcpio-hook 1.41.0-3`, the way back: `081ea6d539af0935f761dd75ee714bdc02d7b71be13bda6c09b9587f3fb7402a`
- `limine-mkinitcpio-hook 1.41.2-1`, in use: `0ee786db00d360088c924c9415e20dbf3a5e89e114940a1b329e6de4f442d561`
- `limine-snapper-sync 1.33.3-1`, in use: `3754c4d32b5f4a9657c95686e11a4c08bc21b0bd562462b8113a58e4816378db`
- `omarchy-mac 0.2.14-5`, the way back: `a6c1f1a79042e5276761b3e71a3537d43e6d93c143130e139afbb4de7c688e97`
- `omarchy-mac 0.2.14-8`, in use: `92c0558e63d121aef3f29ed6539308e1a00e0e4ee77e4b9cb9be9126145b10d5`
- `libfprint-git 1:1.94.100.r10.g6f9479c-7`, in use, not held: `e9f2d90886a5572d5cd0b502948af404e1faa72ec33df394894bc985bb793cd9`

`linux-aurora 7.3.0.aurora24-1`, checked 2026-12-31, stays held: it includes `t6050-k114s.dtb`, but that tree still
exposes the QSPI/SPI NOR flash and the `nvram` alias, and its kernel has `CAPTURE_PRIVACY_DEFAULT_MODE=0` and
`APPLE_SOC_SLEEP=y`. It also lacks [linux #7757](kernel.md#the-crash-in-newer-kernels).

Newly offered by Edge on 2027-01-02, and held until each is reviewed and adopted:

- `aura 1.0.0b21.3-2` ([omarchy-pkgs #7435](https://github.com/omacom/omarchy-pkgs/pull/7435)), which carries only a camera fix
  for the J614s
- `omarchy-mac 0.2.14-9` ([omarchy-pkgs #7465](https://github.com/omacom/omarchy-pkgs/pull/7465))
- `omarchy-mac-boot 20270101-1` ([omarchy-pkgs #7480](https://github.com/omacom/omarchy-pkgs/pull/7480))

Not held: Mesa, Hyprland, its titlebars, `omarchy-dev`, `omarchy-settings-dev`, `libfprint-git`, `libva-v4l2_request-avd` and
`omarchy-steam-fex`. The names `hyprland-m5`, `m1n1-aurora`, `omarchy` and `omarchy-settings` left the list on 2026-12-24, because
no such package is installed; the hold guard still stops an installation of `m1n1-aurora`. Do not take Mesa from `alarm-aurora`
testing: its version number sorts above every Edge build, so Edge updates would never arrive again.

### What still has to come from upstream

The Mac uses the official Edge package wherever one works. These are the gaps, checked on 2027-01-02:

| Here now | Goes when |
| --- | --- |
| our kernels, and the hold on `linux-aurora` | Edge's kernel keeps the boot flash closed on this Mac and has our strict capture setting (details above), and [the crash in newer kernels](kernel.md#the-crash-in-newer-kernels) is solved |
| `speakerguardd-v2` and eight Aurora `pipewire` packages | Edge has a PipeWire with the protection graph too. [omarchy-pkgs #2560](https://github.com/omacom/omarchy-pkgs/pull/2560) (merged 2026-12-28) brought only `speakerguardd-v2 1.0.0alpha.2-1`, which an owner has to choose and which is made for ordinary PipeWire. [omarchy-pkgs #7299](https://github.com/omacom/omarchy-pkgs/pull/7299) (merged 2026-12-31) moved Edge to `speakerguardd-v2 1.0.0alpha.2-2` and `aurora-speaker-upgrade 0.1-2`. Both are still below our `-27` and `-17`, so no update replaces ours |
| the Aura b23.3 loader override | Edge ships `aura` b23.x. [omarchy-pkgs #7435](https://github.com/omacom/omarchy-pkgs/pull/7435) moved Edge only to `aura 1.0.0b21.3-2`, still on b21.3 |
| `plymouth 26.134.222-3.1`, our build | the crash fix, [plymouth !519](https://gitlab.freedesktop.org/plymouth/plymouth/-/merge_requests/519) (open), is in Arch's package ([plymouth-k114s.md](plymouth-k114s.md)) |
| `aurora-sep`, our rebuild | the Touch ID setup of [omarchy-mac-pkgs #176](https://github.com/omacom/omarchy-mac-pkgs/pull/176) can take over. It is installed with `omarchy-mac 0.2.14-8`, but switched off. Still missing: a hardware report for it from a K114s, and either something in place of `aurora-sep-policy-change` or an official kernel here |
| `omarchy-brightness-auto-k114s`, a local package | [omarchy-mac-pkgs #144](https://github.com/omacom/omarchy-mac-pkgs/pull/144) or [omarchy-pkgs #2808](https://github.com/omacom/omarchy-pkgs/pull/2808) (both open) brings automatic brightness |
| Mesa `d3ab9bb2a08-4`, already Edge's own, rebuilt against `spirv-llvm-translator 23.1.5-1` ([omarchy-pkgs #7562](https://github.com/omacom/omarchy-pkgs/pull/7562)) | nothing to undo; [omacom/mesa #101](https://github.com/omacom/mesa/pull/101) (open) is the next version |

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
  in `/usr/share/libalpm/hooks/`. It calls [`k114s-uki-install`](../linux/k114s-uki-install), which must be executable
  in `/usr/local/lib/omarchy-k114s/`.

Nothing installs these two; copy them by hand with mode `0644`. Before a new version, save both. Afterwards compare both
with this repository, and read the new `.pacnew` file for added `Target` lines: copy those over, and keep our `Exec` lines.
To go back, restore both files together with the old package.

## December 31, 2026 adoption

Both agent-run, without a restart. The ways back are in [kernel.md](kernel.md#what-is-installed).

- **`omarchy-mac 0.2.14-8`**, alone and by name; it stays on the hold list for its next version.
  - Patch `0004`, refreshed for it in #574, went in exactly, not by a merge.
  - The boot files, `/etc/pam.d` and `/etc/modprobe.d` did not change, and `NoExtract` kept the notch hook out.
  - `aurora-sep` stays and still gives 23 passes, 0 warnings and 0 failures. `sep-readonly --needed` exits with 1, so the package's own
    `omarchy-mac-sep-readonly.service` has nothing to do here.
  - After a restart of WirePlumber the speaker gate said `v2=1` and the self-check passed. The package now sets `GSK_RENDERER=gl`, and a
    GTK 4 test drew correctly with it.
- **Edge r10131**, with `pcsclite 2.5.6-1` and `gpu-screen-recorder 6.2.5-1`. The update rebuilt both boot images; Stage 2 did not
  change. Backup's image came out byte for byte as the one that started and passed on [December 30](#december-30-2026-adoption). P9, the
  guards and all six patches passed.

A normal start on 2027-01-01 showed the rest (agent-run). Both boot images had been rebuilt again by then, by that day's update to
`systemd 263-2`, `hyprland 0.57.2-36`, `omarchy-hyprland-titlebars 0.7.8-4` and Edge r10205, and Main r3s.spk started cleanly on its
new image. `omarchy-mac-sep-readonly.service` was skipped on its `exec-condition`. `omarchy-mac-touchid-status.service` succeeded and
reported `available`, and `touchid-load` and `touchid-activate` were skipped, because `/etc/omarchy-mac/touchid-on` does not exist.

Not shown by this:

- **Sound by ear.** Nothing was played, and nobody has tried the switch to a wired headset.

## December 30, 2026 adoption

Two held boot packages, one after the other, each with its own restart (agent-run). Both stay on the hold list for their next
version. The ways back are in [kernel.md](kernel.md#what-is-installed).

- **`limine-mkinitcpio-hook 1.41.2-1`**, alone. Our hooks and guards needed no change. Both boot images came out identical to the old
  ones, and Main r3s.spk started cleanly. So its staged copy, which writes a changed image and compares it after reading
  it back ([omarchy-pkgs #6737](https://github.com/omacom/omarchy-pkgs/pull/6737)), first ran with the next package, on both images and
  without a fault.
- **`omarchy-mac-boot 20261231-1`**. It loads `dwc3-apple`, the USB-C port driver, before the disk is unlocked
  ([#368](https://github.com/omacom/omarchy-mac-pkgs/pull/368)).
  1. During the installation, stand-ins for hooks 90 and 91 rebuilt only Backup's image. The real hooks then went back. Stage 2,
     `m1n1/boot.bin` and the macOS way back did not change.
  2. Backup r3r.spk started on that image and passed every check.
  3. `sudo omarchy-boot-sync-initcpio --pacman-hook` rebuilt both images and recorded the new state of the early boot files. The
     only new file in them is `dwc3-apple.ko`; `appledrm` and `dcp_fabric_core` stayed out.
  4. Main r3s.spk started on its new image and passed: P9, the guards, all six Omarchy patches, the speaker gate and self-check, the
     Touch ID status (no finger was pressed), Bluetooth, the keyboard light, notifications, Wi-Fi and Tailscale. No unit had
     failed, and the kernel log had no `Oops`, `BUG`, `WARNING` or `Call Trace`.

| Seconds after the start | `dwc3-apple` loaded | Disk unlock began | Display driver ready |
| --- | ---: | ---: | ---: |
| Backup r3r.spk | 1.07 | 2.48 | 5.37 |
| Main r3s.spk | 1.06 | 2.53 | 5.94 |

Not shown by this: **USB-C with something plugged in.** `tests/k114s-usb-check.sh` passed on both kernels, but with every port empty.
What is still to try is on the [USB-C page](r3-usb.md).

## December 24, 2026 adoption

The Mac moved to the official packages that work here (agent-run). The way back for each is in
[kernel.md](kernel.md#what-is-installed).

- `limine-snapper-sync 1.33.3-1` and `omarchy-mac 0.2.14-5`. The latter pulled in `opencl-aurora` at Mesa's `d3ab9bb2a08-3`
  ([OpenCL](opencl-rusticl.md)).
- `omarchy-mac-boot 20261219-1`: started on Backup r3r.spk first, then on Main r3s.spk. Its hook 98 took `x-systemd.growfs` out
  of `/etc/fstab`, as it should.
- `limine 12.12.0-1`: trial start, installation, self-test ([k114s-boot.md](k114s-boot.md#limine)).
- Aura b23.3 as the configured Stage 2 ([k114s-boot.md](k114s-boot.md#stage-2)).
- `libfprint-git` instead of our `libfprint-aurora 1.94.100-1` ([Touch ID](r3-touchid.md)).
- `omarchy-dev` and `omarchy-settings-dev 4.6.0.r9622.g9354163-1`, with [our patches](omarchy-patches.md).
- Linux 7.4.0 was tried and taken out again ([kernel.md](kernel.md#the-crash-in-newer-kernels)).

## December 14, 2026 adoption

Settings made by hand on the Mac. An update, a channel refresh or a new install can lose them. Only the first is put back
by itself.

- **Notch hook.** `apply-holds` puts this one back: `pacman-conf NoExtract` must list
  `usr/share/libalpm/hooks/91-omarchy-mac-notch-initramfs.hook`. That hook of `omarchy-mac` would rebuild both boot images and
  the boot loader for a setting these kernels do not have. Older versions of `apply-holds` write only `IgnorePkg` and
  `NoUpgrade`, so a channel refresh loses the `NoExtract` line. After a refresh, check all three with `bash tools/k114s-guards-check`.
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
