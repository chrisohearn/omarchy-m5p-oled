# Touch ID

Touch ID has worked since 2026-11-16: `sudo`, administrator dialogs and the lock screen accept the finger, other fingers are
refused, and the enrolled finger survives a restart (tried by the owner). Still open: nobody has checked Touch ID and
unlocking in macOS since then. Do that at the next macOS start.

Nothing in this repository is needed for it. The kernel and its device tree know this Mac, and the packages `aurora-sep` and
`libfprint-aurora` do the rest.

    sudo aurora-sep status             # attached, writes enabled, keybag present
    fprintd-list "$USER"               # the enrolled fingers
    fprintd-verify                     # touch the sensor: verify-match

## Rules

- **The Secure Enclave is shared with macOS.** Linux keeps its own key bag there and may rewrite only records it made itself. A
  fault could lock macOS out of its own keys, and with FileVault on that means a restore that erases the whole Mac, Linux
  included. Never lower the guard (`xart_guard`) and never delete records by hand. `XART-SAFETY.md` in the package explains it.
- **Before a change to Stage 1 or to Apple's boot settings**, run `sudo aurora-sep-policy-change --expect`. The first unlock
  afterwards rewrites one record, and the guard refuses that unless it was announced. Files on the EFI partition do not count.
- **After a new loader (`aura`)**, test the finger, `sudo` and the lock screen before you keep it. One loader version broke Touch
  ID: see [k114s-boot.md](k114s-boot.md#stage-2).
- **Do not use Omarchy's Setup > Security > Fingerprint.** It installs `libfprint-git`, which speaks an older version of the
  sensor's interface, and it calls this Mac unsupported (last read in November 2026).

## How it was set up

For a new install, follow `README.omarchy-m5.md` in the package `aurora-sep`. On this Mac that came down to:

1. An image of the partition `iBootSystemContainer`, kept on another machine. It is evidence, not an undo: the enclave's counters
   only go forward.
2. `/etc/modprobe.d/aurora-sep-xart.conf` with `options apple_sep xart_writes=1 provision_keybag=1`. The package's default writes
   nothing.
3. `sudo aurora-touchid-setup`. It builds `mesacal-k114s.bin` and `msrk-k114s.bin` in `/usr/lib/firmware/apple/` from this Mac's
   own factory data. They belong to this one Mac: never publish them and never use another Mac's.
4. `sudo systemctl enable aurora-sep.service`, a restart, then `fprintd-enroll`.
5. The `pam_fprintd` lines in `/etc/pam.d/sudo` and `/etc/pam.d/polkit-1`, behind Omarchy's `omarchy-hw-laptop-closed` test, and
   `omarchy-apply-lock` for the lock screen.

## Undo

As root, then restart:

    systemctl disable aurora-sep.service
    rm /etc/modprobe.d/aurora-sep-xart.conf
    rm /etc/pam.d/polkit-1             # it did not exist before

and copy the old `/etc/pam.d/sudo` back from `/var/lib/k114s-recovery/touchid/pam-before-*/`.

The key bag and the finger stay in the enclave until `install-aurora-sep.sh --reset-touchid`.
