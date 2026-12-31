# Touch ID

Touch ID has worked since 2026-11-16: `sudo`, administrator dialogs and the lock screen accept the finger, other fingers are
refused, and the enrolled finger survives a restart (tried by the owner, with the packages of that time).

On 2026-12-24 the fingerprint library changed to Omarchy's official one. After that, over several restarts and on the new Stage 2
with Aura b23.3, `fprintd-list` still showed `right-index-finger` and `aurora-sep status` gave 22 passes and 0 failures
(agent-run). Its one warning was harmless: today's driver no longer knows the old settings `xart_writes` and `provision_keybag`.
Since 2026-12-25 our file no longer sets them ([step 2](#how-it-was-set-up)), and the warning is gone. After the restart that
followed [that day's macOS update](macos-repair.md#update-20261225), the status gave **23 passes, 0 warnings and 0 failures**. The
kernel log had no `unknown parameter` line for `apple_sep` and no refusal by the xART guard, and `LOAD_CATACOMB` returned status 0
for master, owner and user (agent-run). **That status cannot replace a real finger match**: it reports `matching` as `unverified`
and still counts it as a pass.

On 2026-12-30, on Backup r3r.spk, the owner pressed a real finger with the new library: `fprintd-verify` said `verify-match`
(owner-observed). Still open:

- **`sudo` and the lock screen with the new library.** Only the owner can try them.
- Touch ID and unlocking in macOS, which nobody has checked since 2026-11-16. Do that at the next macOS start.

The kernel and its device tree know this Mac. Two packages do the rest:

| Package | From |
| --- | --- |
| `libfprint-git 1:1.94.100.r10.g6f9479c-7` | Omarchy Edge, signed, not held. Its Apple driver speaks versions 4 and 5 of the sensor's interface |
| `aurora-sep 1.17.g8679514f4dff-2` | our rebuild of `-1`, changed only to depend on `libfprint-git`. Held |

They replaced our own `libfprint-aurora 1.94.100-1`. To go back, install the two packages in the `rollback` folder of the kit
`libfprint-swap-20261224` (in `~/.local/state/k114s-recovery/`) together.

    sudo aurora-sep status             # attached, writes enabled, keybag present
    fprintd-list "$USER"               # the enrolled fingers
    fprintd-verify                     # touch the sensor: verify-match

## Rules

- **The Secure Enclave is shared with macOS.** Linux keeps its own key bag there and, apart from the exceptions below, may
  rewrite only records it made itself. A fault could lock macOS out of its own keys, and with FileVault on that means a restore
  that erases the whole Mac, Linux included. Never lower the guard (`xart_guard`) and never delete records by hand.
  `XART-SAFETY.md` in the package explains it.
- **What the guard lets through.** `xart_guard=1`, the level in use here, has narrow exceptions: the two root records that all
  systems share; one existing record while Linux's key bag is first created; and existing records during a change of the boot policy,
  one at the first use of the key bag afterwards and a few while root itself asks for such a change. It never lets Linux delete a
  record that it did not make.
- **Before a change to Stage 1 or to Apple's boot settings**, run `sudo aurora-sep-policy-change --expect`. The first use of
  the key bag afterwards rewrites one record. Announcing it keeps Touch ID working even if the guard's own exception does not
  cover it. Files on the EFI partition do not count.
- **Do not run `--expect` before a normal macOS update.** That is not a change to Linux's boot policy, and the permission would cover
  the first existing record the enclave asks to rewrite, whichever that is. Follow
  [Updating macOS safely](macos-repair.md#updating-macos-safely).
- **After a new loader (`aura`)**, test the finger, `sudo` and the lock screen before you keep it. One loader version broke Touch
  ID: see [k114s-boot.md](k114s-boot.md#stage-2).
- **Do not turn Touch ID on in Omarchy's Setup > Security > Fingerprint while `aurora-sep` runs it.** Since `omarchy-mac 0.2.14-8`
  `/usr/lib/omarchy-mac/touchid-eligibility` says `available` here (agent-run, 2026-12-31), and the setup asks
  `Turn on Touch ID? [y/N]`. The default is No; leave it at that. That version has nothing in place of `aurora-sep-policy-change`
  (above), and [omarchy-mac-pkgs #176](https://github.com/omacom/omarchy-mac-pkgs/pull/176), which brought the setup, has no hardware
  report from a K114s yet. It is off as long as `/etc/omarchy-mac/touchid-on` does not exist.

## How it was set up

For a new install, follow `README.omarchy-m5.md` in the package `aurora-sep`. On this Mac that came down to:

1. An image of the partition `iBootSystemContainer`, kept on another machine. It is evidence, not an undo: the enclave's counters
   only go forward.
2. `/etc/modprobe.d/aurora-sep-xart.conf`, which since 2026-12-25 holds only comments. Keep it: it replaces the package's file of
   the same name in `/usr/lib/modprobe.d/`, which asks for read-only (`xart_writes=0 provision_keybag=0`). Without options the
   driver uses its own defaults, which allow writing. Until then the file set both to `1`, but today's driver no longer has them.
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

Removing `/etc/modprobe.d/aurora-sep-xart.conf` brings back the package's read-only file, but that only works for drivers that
know `xart_writes` and `provision_keybag`; on today's kernel, `systemctl disable aurora-sep.service` is what stops the driver
from loading.

The key bag and the finger stay in the enclave until `install-aurora-sep.sh --reset-touchid`.
