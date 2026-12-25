# Factory reset, startup disk and first boot

Three things Omarchy does on Apple Silicon Macs that this Mac treats differently. Evidence labels:
**agent-run** (read on the Mac), **owner-observed**, **replica** (a test without the Mac), **inferred**
(read from code, never seen happening).

## Factory reset (#69)

**Off on this Mac. Do not switch it on.** Omarchy's `Remove > Factory Reset` runs
`omarchy-system-factory-reset`, which would erase the system and rebuild it from the `@factory` snapshot.
It has never been run here.

What it would do, read from `omarchy-mac-boot`'s `factory-reset.sh` and `provision.sh` (inferred):

| Step | What happens to this Mac |
| --- | --- |
| Choose the kernel | It only knows `linux-aurora` and `linux-asahi`, so it picks the held stock `linux-aurora`, never a `linux-k114s*` package. If that kernel differs between `@factory` and `/boot`, it stops, but by then it has already edited `@factory` |
| Write the boot menu | `limine.conf` is replaced by the stock template. Main, Backup and any repair entry are gone |
| Build the boot files | An initramfs and a `linux-aurora` image come from `@factory`, without this Mac's space guard or display settings |
| Swap the root | The kernels, package holds, guards, speaker protection and Omarchy patches of this repository are all left behind with the old root |
| Leave on the EFI partition | Stage 2, its device tree, `vendorfw/` and `k114s-repair/` stay, so a new device tree meets an old kernel |
| Clean up | The owner's accounts, network settings and home folder are erased |

Two things keep it off:

- `patches/omarchy/0005-factory-reset-off-on-k114s-until-qualified.patch` stops the command before it asks for
  a password or changes anything, as long as `/etc/omarchy-k114s/factory-reset-qualified` does not exist.
- One line in the owner's own menu file, `~/.config/omarchy/extensions/omarchy-menu.jsonc`, hides the menu row. No
  Omarchy update touches that file, but a new user account does not have the line. It does not look at the marker file.

If an Omarchy update makes `0005` stop fitting, the update shows a notification and Omarchy's own command is
back until the patch is refreshed. The menu row stays hidden all the same:

```jsonc
"remove.factory-reset": {"when": "false"}
```

`tests/linux/test-factory-reset-gate.sh` tests both (replica).

### Before anyone switches it on

All of this first, and only then the marker file and the removal of the menu line:

- the rescue tool reachable from macOS, a second copy of the EFI partition, and the owner's data off the Mac;
- room on the EFI partition for one more boot image above the floor ([esp-space.md](esp-space.md));
- `@factory` carrying the kernel that is on `/boot`. This only reads:

  ```bash
  sudo mkdir -p /run/factory
  sudo mount -o ro,subvolid=5 "$(findmnt -no SOURCE / | sed 's/\[.*\]//')" /run/factory
  sudo cmp /run/factory/@factory/usr/lib/modules/*/vmlinuz /boot/vmlinuz-linux-aurora
  sudo umount /run/factory
  ```

- a step that puts this Mac's kernels, boot menu and guards back after the reset;
- a replica run of the reset's prepare and verify steps against this Mac's boot files.

## Startup disk (#64)

Linux cannot choose the startup disk on this Mac, on purpose. `aurora-bless` needs the boot flash's `nvram`
partition. Our kernels remove the boot flash from the device tree, because a wrong write there can leave a Mac
that only starts through Recovery. To start macOS, shut down and hold the power button until the startup
options appear.

It did work once: on November 18, 2026 a kernel that described the flash went to macOS and back with
`aurora-bless` (owner-observed).

## First boot (#63)

Omarchy's setup scripts for Macs, `omarchy-mac-setup-system` and `omarchy-mac-setup-user`, finished on this Mac
without a failure (agent-run, November 15, 2026). One part can never apply: the Wi-Fi resume fix is for Broadcom
chips, and this Mac has Apple's N1 ([wifi-n1.md](wifi-n1.md)).

Snapshots in the boot menu (#68) are covered in [esp-space.md](esp-space.md).
