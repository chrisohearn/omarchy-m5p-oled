# Fixes to Omarchy's own scripts

This Mac needs a few changes to Omarchy's scripts that Omarchy does not have, or not yet. They are kept as patches in
`patches/omarchy/`. An update replaces the files of the packages `omarchy-dev`, `omarchy-settings-dev` and `omarchy-mac`,
and a pacman hook then puts the patches back. The hook can never stop an update.

There are six. All six are in place on the Mac on Edge r10256 and `omarchy-mac 0.2.14-8` (agent-run, 2027-01-02): `0004` as refreshed for
`0.2.14-8` in #574, `0007` as refreshed for r10102 in #567, and `0008` by a clean three-way merge.

> **Known limit since 2026-12-29: two Claude organizations under one login are not kept apart.** Omarchy tells Claude accounts
> apart by user only, and nothing here corrects that now (`0001`, below). Until a signed Omarchy package has the fix in Go:
>
> - Both organizations share one limit cache file in the agents panel, so a limit shown for one can belong to the other.
> - Do not sign in to a Claude account again from the panel, and do not transfer Claude accounts. Omarchy checks the user but
>   not the organization, so one organization's login can take the other's place.
> - A green `preflight` proves that our patches fit the new package. It says nothing about keeping the organizations apart.

| Patch | What it does | Upstream |
| --- | --- | --- |
| `0002` Agents panel | The owner's preference: every limit bar shows what is left, with a line for even pace, and Fable Weekly has its own row | none |
| `0004` Sound names | `omarchy-mac` knows `J` boards only; this adds the `K` boards ([platform-data.md](platform-data.md)) | [omarchy-mac-pkgs #157](https://github.com/omacom/omarchy-mac-pkgs/pull/157), open |
| `0005` Factory reset off | Stops Omarchy's factory reset before it changes anything ([why](platform-audit.md#factory-reset-69)) | none, for this Mac |
| `0007` Early boot files | After a change to the files of the early boot, rebuilds the boot images of Main and Backup only, one at a time, and only with enough room | none, for this Mac |
| `0008` Login screen | Keeps Hyprland's colour management off there; with it on, the panel was black | none, for this Mac |
| `0009` Any other rebuild | The same for every plain `omarchy-boot-rebuild`, so also for a new boot screen and for Omarchy's migrations | none, for this Mac |

`0001` was retired on 2026-12-29 (owner's decision). It made the agents panel tell Claude accounts apart by user *and*
organization, by changing three Python scripts. [omarchy #24937](https://github.com/omacom/omarchy/pull/24937) replaced those
with the compiled Go program `/usr/bin/omarchy-agents-core`, which a patch to installed files cannot change, and without the fix.
We do not install a Go program of our own; the fix has to come from Omarchy.
The same fix in Go is [omarchy #25790](https://github.com/omacom/omarchy/pull/25790), open since 2026-12-29 ([what it waits for](../UPSTREAM.md#open-items)).
It supersedes [#18681](https://github.com/omacom/omarchy/pull/18681), where `0001` came from.

Two were retired on 2026-12-24. `0006` guarded the rebuild for a new boot screen; Omarchy's own command for that calls the plain
`omarchy-boot-rebuild`, which `0009` covers. `0010` hid the menu row of the factory reset; one line in the owner's own menu file does
that now ([factory reset](platform-audit.md#factory-reset-69)), and `0005` still stops the command itself.

**Why `0007` and `0009` matter.** Omarchy's plain rebuild makes a boot image for every installed kernel. On this Mac
that includes the held `linux-aurora`, whose 79 MB image does not fit beside the other two: on 2026-11-26 and 2026-11-30 it
left 48 MB free on the EFI partition, where a rebuild needs about 80 MB. If it happens again, remove the image with
`sudo limine-entry-tool --remove-uki linux-aurora`, unless it is there on purpose as the old repair kernel.

## Install, refresh, undo

From a checkout of this repository, in Linux. It needs `patch` (`sudo pacman -S patch`).

    sudo bash linux/omarchy-patches-install          # install, or refresh after a pull; applies now
    sudo bash linux/omarchy-patches-install --undo   # take every fix out and remove the hook

After a change to `0002`, or to another patch for the panel, run `omarchy-restart-shell`.

| Installed file | From |
| --- | --- |
| `/usr/local/lib/omarchy-k114s/omarchy-patches/` | the patches and their `.base` folders |
| `/usr/local/lib/omarchy-k114s/omarchy-patches-apply` and `omarchy-patches-lib.sh` | `linux/` |
| `/etc/pacman.d/hooks/03-k114s-omarchy-patches.hook` | `linux/03-k114s-omarchy-patches.hook` |
| `/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard` | `linux/00-k114s-boot-rebuild-guard`, for `0007` and `0009`: measures the free space while Limine holds the partition |
| `/etc/pacman.d/hooks/91-omarchy-mac-boot-initramfs.hook` and `/usr/local/lib/omarchy-k114s/k114s-mac-boot-initramfs` | `linux/`, for `0007` |

The last row takes the place of a hook of `omarchy-mac-boot` that rebuilt only the early boot files of `linux-aurora`, a
kernel this Mac does not start. Ours calls the patched sync instead, so both hooks share one record of what has been
built. When the package adds a `Target` line to its hook, add it to ours. Taking out `0007`, or `--undo`, removes both files.

The installer refuses a patch that creates or deletes a file, or that changes a file of any other package. The two files of
`omarchy-settings-dev` that it accepts are the login screen's `greeter.lua` and `omarchy-menu.jsonc`; no patch changes the second now.

## What the hook says after an update

| Message | Meaning | To do |
| --- | --- | --- |
| applied, in place | the fix is there | nothing |
| applied by a three-way merge | Omarchy changed lines close by, and both changes fit together | nothing |
| Omarchy ships this change itself now | the package's own files have it | retire the patch |
| Omarchy ships part of this change itself now | nothing was written | refresh or retire the patch |
| does not fit this Omarchy build | Omarchy changed the same lines; nothing was written, and its own version is back | refresh or retire the patch |

The last two also show a notification on the desktop. The Mac updates itself every day at 08:00 B.C. time without a check beforehand,
so that notification can be the first sign. `sudo /usr/local/lib/omarchy-k114s/omarchy-patches-apply` prints the messages
again at any time.

A patch counts as a whole: every file fits, or none is written. If a write fails, the old files are put back; if that fails
too, the message names the folder with the copies. Reinstall the Omarchy package, move those copies aside, and try again.

## Refreshing without asking (owner's standing rule)

The Mac follows the Edge channel on purpose, so Omarchy often changes the patched lines. An agent that sees one of the last
two messages refreshes the patch at once, or retires it if Omarchy now has the fix: new patch and base for the installed
build, its test, a pull request merged on green CI, `omarchy-patches-install`, and a look that the hook says **applied** or
**in place**. It asks nobody first and tells the owner afterwards (owner's decision, 2026-11-25). A refresh that would change
what the patch *does* is a new decision, and that one is the owner's.

1. Change `patches/omarchy/NNNN-name.patch` so that it fits the installed files. Paths in it are relative to `/usr`.
2. `tools/omarchy-patch-base patches/omarchy/NNNN-name.patch` writes the base folder: Omarchy's files as they are without the
   patch. The three-way merge needs it.
3. `bash tests/run.sh omarchy`, and the test named in the table below.

**To retire a patch**, delete it and its base folder here, then run the installer again. Omarchy's own version of the fix
stays, because the installer takes out only what it put in itself.

**Before you follow "ships this change itself now" right after a recovery** (next section), look into the file. After a
recovery the hook can say this about a patch that went in by a merge, although Omarchy does not have the fix.

| Test | Covers |
| --- | --- |
| `tests/linux/test-omarchy-patches.sh` | the installer, the hook, merging, undo and recovery |
| `tests/linux/test-agents-panel.mjs` | `0002` |
| `tests/test-platform-data.sh` | `0004` |
| `tests/linux/test-factory-reset-gate.sh` | `0005`, and the menu line |
| `tests/linux/test-initcpio-sync-rebuild.sh` | `0007` |
| `tests/linux/test-default-boot-rebuild.sh`, `test-boot-screen-rebuild.sh` | `0009`, called directly and by Omarchy's boot screen command |
| `tests/linux/test-mac-boot-initramfs.sh` | the hook that comes with `0007` |

## Damaged install state

A power loss soon after an install can leave the installed files empty. That happened on 2026-12-01: every patch, base file
and record was empty, while the fixes themselves survived. The installer now writes to the disk before it goes on. If the
hook still finds an empty file, it lists it, shows a notification and does nothing, and the installer and `--undo` refuse.

Recover from the checkout the fixes were last installed from:

```bash
d=/usr/local/lib/omarchy-k114s/omarchy-patches
for p in "$d"/*.patch; do
  n=${p##*/}
  sudo cp "patches/omarchy/$n" "$d/$n"
  if [[ -d patches/omarchy/${n%.patch}.base ]]; then
    sudo rm -r "$d/${n%.patch}.base"
    sudo cp -r "patches/omarchy/${n%.patch}.base" "$d/"
  fi
done
sudo find "$d" -maxdepth 1 \( -name '*.applied' -o -name .records \) -empty -delete
sudo bash linux/omarchy-patches-install
```
