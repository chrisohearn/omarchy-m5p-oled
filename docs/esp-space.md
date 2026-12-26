# The EFI partition: what is on it, how full it may get, and snapshots

`/boot/efi` holds everything the Mac needs before Linux runs. It is small: 523 MB, against about 79 MB for one kernel's
boot image. The numbers below were read from the Mac on 2026-12-24: 348.1 MB used, 175.0 MB free.

## What is on it

| Path | MB | What it is | Can it go? |
| --- | ---: | --- | --- |
| `EFI/Linux/omarchy_linux-k114s-r3b.efi`, `omarchy_linux-k114s.efi` | 158.2 | the boot images of Main and Backup | no |
| `asahi/` | 90.2 | the firmware files the Asahi installer copied from macOS. `asahi-fwupdate` builds `vendorfw/` from them, and the Touch ID setup reads them | no |
| `vendorfw/firmware.cpio` | 56.3 | Apple firmware that every boot loads early, before the Linux disk | no |
| `m1n1/boot-ctxr.bin` | 4.8 | the Stage 2 the Mac boots ([k114s-boot.md](k114s-boot.md)) | no |
| `m1n1/boot.bin` | 10.2 | what the loader packages write. `update-boot-ctxr-k114s` takes U-Boot from it and uses the [loader override](k114s-boot.md#stage-2) | no |
| `m1n1/boot-ctxr-r3-gpu.bin` | 4.4 | the Stage 2 of the last-resort repair; P9 stops without it | no |
| `k114s-repair/` | 17.1 | the way back from macOS ([macos-repair.md](macos-repair.md)): the pinned device tree `k114s.dtb` and the saved boot files. The first renewal of the rescue set adds 5 MB, the copy in `configured.prev/` | no |
| `aurora/`, `EFI/BOOT/`, `EFI/limine/`, `limine.conf` | 6.4 | Stage 1, the macOS recovery app, the boot menu, and the [older Limine](k114s-boot.md#limine) as a way back | no |

`k114s-repair/r2c/` still holds the installer from November. **Never run its `linux-persist.sh --undo`.** On this Mac it
would remove every update guard and package hold, and make the next loader update write the wrong Stage 2.

## The limits

| Limit | Where | What happens past it |
| --- | --- | --- |
| 95,000,000 bytes free | `01-k114s-esp-space.hook` on the Mac | `esp-space-guard` stops every package transaction before it changes anything. `k114s-repair-tool-install`, with `--check` too, stops when its own files would go past it |
| 88,080,384 bytes free, plus the new boot picture | Omarchy patches `0007` and `0009` | Omarchy's own rebuild of the boot images stops with an error; the old images stay |
| 85 % full | `LIMIT_USAGE_PERCENT` in `/etc/limine-snapper-sync.conf` | no snapshot entry is added to the boot menu |

Why 95 MB: a rebuild writes the new image while the old one is still there, one kernel after the other. That takes one image,
and leaves about 16 MB for the loader files that a transaction may write too. If the guard has to be passed with less, create
`/etc/omarchy-k114s/allow-low-esp` and delete it afterwards. It never passes when `/boot/efi` is not mounted, because the new
image would then land on the Linux disk.

## Firmware is moved off by itself

`asahi-fwupdate`, which runs when `aurora-fwextract` is updated, writes the vendor firmware twice: `firmware.cpio` for the
early boot, and `firmware.tar` (56.5 MB) for the running system. The second copy does not have to stay.
[`vendor-firmware`](../linux/vendor-firmware) keeps it at `/var/lib/omarchy/k114s-firmware.tar`, unpacks it to `/lib/firmware` and
deletes it from the EFI partition. It runs before and after every package transaction (hooks `00-` and `02-k114s-vendor-firmware`)
and at boot (`30-k114s-archive.conf`, a drop-in for `omarchy-vendor-firmware.service`).

While `asahi-fwupdate` works, the old and the new files are there at the same time. That needs about 110 MB more, and no guard
counts it.

## Snapshots are not in the boot menu

Snapper still takes its snapshots of the Linux disk. They get no entry in the Limine menu:
`EXCLUDE_SNAPSHOT_TYPES="single, pre, post"` in `/etc/limine-snapper-sync.conf` turns that off, because an entry needs a copy of
each kernel's boot image.

| Snapshot entry | Full | Free | |
| --- | ---: | ---: | --- |
| none (now) | 67 % | 175 MB | |
| with one kernel | 82 % | 96 MB | fits, but 1 MB above the space guard: one more small file and every update is stopped |
| with both kernels | 97 % | 17 MB | refused by the 85 % limit |

Leave the 85 % limit alone; a higher one only moves the stop to the space guard. If snapshot entries are ever wanted, cap them at
one entry (`MAX_SNAPSHOT_ENTRIES=1`) with one kernel (`EXCLUDE_SNAPSHOT_ENTRIES`), and try it on a copy first. Do not leave the
number on `auto`: it deletes entries to make room, and in November that removed the saved copy of the original boot image.

A snapshot entry starts with today's Stage 2 and device tree, because those are not part of the snapshot. It can only work for a
snapshot whose kernel (`usr/lib/modules/*/vmlinuz` in it) is one of the installed ones.

The boot menu shows for 5 seconds at every start. `systemctl reboot --boot-loader-menu=0` should make the next start wait in the menu
until a key is pressed; nobody has tried it on this Mac. The built-in keyboard does not work there, so plug in a USB keyboard first.
