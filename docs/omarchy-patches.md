# Fixes to Omarchy's own scripts

Most of this repository is about the boot chain. This part is smaller: a few fixes to Omarchy's
user-space scripts that this machine needs before Omarchy ships them. Each one is an upstream
change that is still open, kept here as a patch with its authorship (see `NOTICE.md`).

The Omarchy package (`omarchy`, or `omarchy-dev` on the Edge channel) owns most of
`/usr/bin/omarchy-*`. `omarchy-mac` (the Apple Silicon platform data and audio rules) owns the files that patch 0004 changes (`0003` was retired once `omarchy-mac 0.2.13-1+` shipped the `eDP` 3024×1986 notch cutout natively). Every update replaces those files. So a fix made by hand there is silently lost on the next
`omarchy update`. A pacman hook puts the patches back after every transaction that installs or
upgrades the package, and stops reapplying them once they no longer fit.

Patch paths are relative to `/usr`: `bin/omarchy-...` for Omarchy's `bin/`, and
`share/omarchy/shell/...` for its `shell/`, which installs as `/usr/share/omarchy/shell`. A patch
may also carry a local preference rather than an upstream fix; the table below says which.

## Install, refresh, undo

From a checkout of this repository, inside Linux:

```bash
sudo bash linux/omarchy-patches-install          # install, or refresh after a pull; applies now
sudo bash linux/omarchy-patches-install --undo   # take the fixes out and remove the hook
```

It installs:

| Installed as | From |
| --- | --- |
| `/usr/local/lib/omarchy-k114s/omarchy-patches/*.patch` | `patches/omarchy/` |
| `/usr/local/lib/omarchy-k114s/omarchy-patches/*.base/` | `patches/omarchy/*.base/` |
| `/usr/local/lib/omarchy-k114s/omarchy-patches-apply` | `linux/omarchy-patches-apply` |
| `/usr/local/lib/omarchy-k114s/omarchy-patches-lib.sh` | `linux/omarchy-patches-lib.sh` |
| `/etc/pacman.d/hooks/03-k114s-omarchy-patches.hook` | `linux/03-k114s-omarchy-patches.hook` |
| `/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard` (with patch 0006, 0007 or 0009) | `linux/00-k114s-boot-rebuild-guard` |
| `/etc/pacman.d/hooks/91-omarchy-mac-boot-initramfs.hook` and `/usr/local/lib/omarchy-k114s/k114s-mac-boot-initramfs` (with patch 0007) | `linux/91-omarchy-mac-boot-initramfs.hook`, `linux/k114s-mac-boot-initramfs` |

It is independent of the repair bundles. It touches no boot file, package hold or EFI partition,
and `linux-persist.sh --undo` leaves it alone. It needs GNU `patch` (`sudo pacman -S patch`), which
Omarchy does not depend on. Without it, the installer refuses and the hook writes nothing and says so.

Script patches take effect on the next run. A patch to the shell's QML (such as 0002) is not
picked up by the running bar: run `omarchy-restart-shell` once after installing or after an update.

A patch may change files installed by `omarchy`, `omarchy-dev` or `omarchy-mac`, as recorded in the package database. The installer refuses one that creates or deletes a
file (a file it created could later collide with one Omarchy ships and stop an update) or that changes
a file without a package ownership record. The settings packages can authorize only
`/usr/share/omarchy/default/splash/greeter.lua` (for the K114s DCP colour guard) and
`/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc` (to hide the unqualified Factory Reset row on K114s).

## Base folders: the three-way merge

Each patch may have a base folder beside it, `patches/omarchy/NNNN-name.base/`, holding a copy of
every file the patch changes as it was in the Omarchy build the patch was written for (paths
relative to `/usr`). When Omarchy has since changed lines near the patch's, so that it no longer
applies exactly, the hook merges instead: `git merge-file` carries the patch's change (base to base
with the patch) into Omarchy's new files. A change that only sits near Omarchy's own goes in; one
that overlaps it is a conflict, and then nothing is written. Taking such a patch out reverses it
the same way. The installer refuses a base folder that does not hold every file the patch changes
or that the patch does not apply to exactly.

Write or refresh a base whenever a patch is refreshed against a new Omarchy build:

```bash
tools/omarchy-patch-base patches/omarchy/NNNN-name.patch [USR_DIR]   # USR_DIR defaults to /usr
```

`USR_DIR` holds the files the patch was written for, either as Omarchy ships them or with the patch
in place. For a patch to Omarchy's `bin/` or `shell/`, an export of omacom/omarchy at the build's
commit works, with `shell/` moved to `share/omarchy/shell`.

## What the hook does after each update

Each patch is checked as a whole before anything is written, and without fuzz:

- **applied**: the package put its own files back and the patch fits them exactly. Beside the
  patch, a record (`<patch>.applied`) lists each file it touches with the sha256 the package
  database (the `omarchy` or `omarchy-dev` entry under `/var/lib/pacman/local/`) had for that
  file at that moment.
- **in place**: the files have it and the record still matches the package database, so the
  package has not replaced them since. Nothing is written.
- **Omarchy ships this change itself now**: the files have it, but the package has installed new
  versions of them since it was applied here. The change in them is the package's own. Nothing is
  written. Retire the patch.
- **applied by a three-way merge**: the patch no longer fits exactly, but its base folder merges
  cleanly with Omarchy's changes. The record is written as for **applied**, and later runs report
  **in place (merged with this Omarchy build's changes)**.
- **Omarchy ships part of this change itself now**: with a base folder, the merge would change the
  files, but taking the change out of the result again would not give them back exactly: some of
  it (a hunk, in the same file or another) is already there. Nothing is written, because a later
  take-out would remove Omarchy's part too. Refresh or retire the patch.
- **does not fit this Omarchy build**: Omarchy changed those lines (with a base folder: the same
  lines, so the merge conflicts). Nothing is written, and the update carries on, with that fix
  missing until the patch is refreshed or retired.

A merge writes its files only after every one of them merged cleanly. If a write still fails, each
file already written is put back as it was, and the patch counts as not applied. If putting a file
back fails too, copies of the originals are saved in a new `<patch>.rescue.XXXXXX/` directory beside
the installed patch. If the copy fails, the work directory holding the originals is kept. The hook
or installer reports the exact location and says to reinstall the Omarchy package. A patch that does
not fit, is partly shipped or fails while applying also raises one desktop notification after the
update, to each signed-in user, naming it: Omarchy's own behaviour is back until it is refreshed.
The notification is best effort and never fails the hook.

The hook runs after the transaction and can never stop an update. It leaves no `.orig` or `.rej`
files. `pacman -Qkk omarchy-dev` lists the patched files as modified, which is expected.

## Damaged install state

The installer flushes each file to disk before a rename publishes it, and each folder after its
renames. The hook does the same for the files it writes and their `.applied` records. Without
this, a power loss soon after an install can leave the installed files empty. On 2026-12-01 four
forced power-offs within 18 minutes of an install emptied every `.patch`, `.base/` copy and
`.applied` record, while the patched files in `/usr` survived (#453).

An installed patch, a `.applied` record or a file in a `.base/` folder is never empty when intact.
(`.records` is empty by design.) When any of them is, the hook lists the empty files and checks or
writes nothing, because the patches stack. It raises one desktop notification, so Omarchy's own
behaviour comes back with the next update. The installer and `--undo` refuse with the same list
and change nothing. Recover from the checkout the fixes were last installed from:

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

With no `.records` file, the install first records each patch that is still in the files as
applied here, then refreshes and applies the set as usual.

## Refreshing without asking (owner's standing rule)

This Mac follows Omarchy's Edge channel on purpose (`omarchy-channel-current` prints `edge`), to get
Apple Silicon changes early, so Omarchy changes the patched lines often. When the hook reports a
patch as **does not fit this Omarchy build** or **Omarchy ships part of this change itself now**,
the agent that sees it refreshes the patch (or retires it, if Omarchy now has the fix) straight
away: new patch and base against the installed build, its test, a PR merged on green CI alone,
and `omarchy-patches-install`, then a check that the hook reports it **applied** or **in place**. No
approval is asked first; the owner is told afterwards (owner's decision, 2026-11-25). The patch's
own safety rules still apply, and a refresh that would change what the patch does, rather than
carry it onto the new lines, is a new decision.

## Retiring a patch

When the upstream change is merged and the Edge build carries it, the hook reports **Omarchy
ships this change itself now**. Delete the file from `patches/omarchy/`, then run
`linux/omarchy-patches-install` again. To retire the last patch, run it with `--undo` instead.
If Omarchy merged a different version of the change, the hook reports **does not fit**. Check
that the problem is fixed upstream, then retire the patch the same way.

Taking a patch out (a refresh without it, a change to the patch or its base, or `--undo`) reverses it only
while its record shows the change was made here. Once the package has replaced the files, the
change in them is the package's and is left alone, so retiring a merged fix never takes Omarchy's
own fix back out, even when other patches share those files. A patch applied by the first
version of this tool, which kept no record, is adopted once, by the next install, refresh or undo,
when every file it touches differs from the package's. After that the install is marked
(`.records`) and nothing is adopted again. Patches stack in name order. Before the set changes,
every installed patch from the lowest one the change reaches is taken out from the top down, and
the wanted set goes back on from the bottom up.

The installer copies replacements and sets their permissions in temporary directories before it
takes out any installed patch. If staging fails, the installed sources, ownership records, hooks,
and patched files stay in place. Fix the reported error and rerun the installer.

If the installer reports **incomplete reversal**, it keeps the installed patch, its base folder,
and its applied record for another attempt. The pacman hook and Limine guard stay installed.
Restore Git if it is missing or resolve the conflicting edits before retrying.

An exact patch is staged away from the installed files. Exact and three-way writes retain the
pre-operation bytes until the patch and any new ownership record finish. A failed write restores
those bytes where possible. If restoration fails, the hook or installer reports the saved copies
and leaves a `<patch>.write-recovery` or `<patch>.undo-recovery` link. A subsequent undo or refresh
reports the same recovery location. Undo also recognizes older rescue directories. Reinstall the
affected Omarchy package, then move the reported copies and any associated link aside before
retrying. The installer keeps its Limine guard if an installed rebuild script still refers to it.

## The patches

| Patch | Fixes | Upstream | State |
| --- | --- | --- | --- |
| `0001-claude-account-by-user-and-organization.patch` | The agents panel keys a Claude account by the claude.ai user alone. One user who belongs to two organizations (a personal plan and a Team) cannot add the second one ("That's Main ..., sign in as the other account"), and both would share one usage cache. The patch keys the account by user and organization in the account registry, the account copy and the Claude usage cache, and checks the organization when an account signs in again. | [omacom/omarchy#18681](https://github.com/omacom/omarchy/pull/18681) (head `560ce87ad93b`), carrying [#16144](https://github.com/omacom/omarchy/pull/16144) onto `quattro`; reconciled here with quattro's login seating and collector locking at `a490d5bdb` (omarchy-dev `4.0.0.r8044`) | open upstream; applied here 2026-11-14; refreshed 2026-11-18 after r8044 changed its lines, 2026-11-24 after r8296 added the account email (#243), and 2026-12-18 after r9507 added Gemini accounts beside its lines (same changes; Omarchy's account, copy and usage tests pass at `2346d40` except the copy test's installed-receiver mock, which advertises no `organizations` and so gets the bundled receiver by design) |
| `0002-agents-panel-room-left-pace-and-model-rows.patch` | Local preference, not an upstream fix. In the agents panel every limit meter reads as room left (it drains), as T3 Code's usage view does, so Claude's and Codex's bars move the same way. A hairline marks even pace (the share of the window's time left), and the tooltip says ahead of, on or under pace within 5 points. A model-scoped window such as Fable Weekly gets its own row instead of a tick on the Weekly bar. For Claude and Codex, an exhausted weekly allowance blocks the session bar and removes its pace marker. The panel marks retained readings as Stale after failed refreshes. The usage records still hold the share used. | none (local display policy) | applied here 2026-11-15; refreshed for omarchy-dev r8743 on 2026-12-01 |
| `0003-omarchy-mac-k114s-display-cutout.patch` | **Retired (2026-12-09).** `omarchy-mac 0.2.13-1+` now ships the 3024×1986 `eDP` `top: 96` cutout entry natively; upstream notch defaults apply. | merged in `omarchy-mac` | retired 2026-12-09 |
| `0004-omarchy-mac-k-board-audio-names.patch` | The M5 MacBook Pros are K boards (`AppleK114`, `effect_output.k114-mic`), so omarchy-mac's jNNN patterns miss them: the stereo microphone mapper, `audio.json`, the microphone name and the no-suspend rule (`asahi-audio-no-suspend.conf` keeps `AppleK114,0` open locally while post-`#229` `hw:AppleJ604,1` 5 s suspend applies cleanly). | [omacom/omarchy-mac-pkgs#157](https://github.com/omacom/omarchy-mac-pkgs/pull/157) | open upstream (`changes requested` 2026-12-07: drop no-suspend hunk or supply evidence, fold `#260` `ARRAY` widening, rebase on `#229`/`#235`); active on `omarchy-mac 0.2.14-4` (patch and base refreshed 2026-12-21: new hunk for the WirePlumber loopback script `omarchy-asahi-mic.lua`, which matches only `effect_output.jNNN-mic`; upstream `0.2.14-4` already widens `ARRAY` to `Apple[JK]`) |
| `0005-factory-reset-off-on-k114s-until-qualified.patch` | Local safety switch. The stock `Remove > Factory Reset` action (`remove.factory-reset`) calls `omarchy-system-factory-reset` on btrfs roots. On the K114s the stock reset would replace the Limine menu (dropping Main, Backup, and any K114s repair entry), rebuild the release-3 `linux-aurora` boot files from `@factory`, and erase the system. The patch stops the command before sudo and before any change when the device tree says `apple,k114s` and `/etc/omarchy-k114s/factory-reset-qualified` does not exist. Companion patch `0010` suppresses the menu row in `omarchy-settings-dev` using the same qualification marker (and [platform-audit.md](platform-audit.md#factory-reset-69) keeps the optional user extension fallback). | none (this machine's choice) | Gate present in `/usr/bin/omarchy-system-factory-reset` on `omarchy-mac` (read-only, 2026-11-20). Real reset remains unqualified. |
| `0006-boot-screen-rebuilds-only-k114s-images.patch` | On Edge r8584 and later builds where `omarchy-update-boot-splash` has the same rebuild path, a bare rebuild would also publish the held stock kernel. On K114s, require Limine as the only managed backend and rebuild the installed `linux-k114s*` kernels one at a time. The pre-build hook checks the mounted EFI partition for the minimum reserve plus the splash directory size while Limine holds the partition lock. Refuse if the guard is missing or disabled. If the splash hook is absent, skip the rebuild as Omarchy does. | none (this machine's choice) | Checked with the signed r8584 and r8697 packages and the stub rebuild and mutex tests. The r8584 base still matches the r8697 package byte for byte. |
| `0007-initcpio-sync-rebuilds-only-k114s-images.patch` | The omarchy-settings post-transaction hook runs `omarchy-boot-sync-initcpio`, which rebuilds all installed kernels when the initramfs inputs change or no hash has been saved. On 2026-11-26 it put the held stock `linux-aurora` image back on the EFI partition and left 48 MB free. On the K114s the hook requires Limine alone, rebuilds only installed `linux-k114s` kernels one at a time, and uses the same locked EFI space check as 0006. If the package ownership query fails, the hook exits before any rebuild and leaves the saved hash as it was, so a healthy retry rebuilds every installed K114s kernel. It saves the new hash only after all rebuilds succeed. | none (this machine's choice) | Based on omarchy-dev r8421 and tested with stub commands. |
| `0008-k114s-greetd-colour.patch` | Restore the OLED colour guard on greetd. The packaged Hyprland greeter disables colour management on an Apple K114s with the display coprocessor bound. P9 checks that the stock greetd launcher loads this configuration and verifies its effective colour setting. | none (K114s local) | Tested against Edge r8595. |
| `0009-default-boot-rebuild-only-k114s-images.patch` | On K114s, a zero-argument `omarchy-boot-rebuild` runs as root with Limine as the sole managed backend and rebuilds only the installed K114s kernel packages, one per call. Each call passes the minimum free space plus the splash size to the existing Limine pre-build guard. Missing guard, incomplete kernel inventory or a failed rebuild stops the command. Explicit arguments and other machines follow Omarchy's dispatch. | none (this machine's choice) | Based on signed omarchy-dev `4.6.0.r8697.gc587bba-1` and tested with a fake root and stubs. |
| `0010-factory-reset-menu-off-on-k114s-until-qualified.patch` | Companion to `0005`: hides `Remove > Factory Reset` (`remove.factory-reset`) in `share/omarchy/default/omarchy/omarchy-menu.jsonc` (`omarchy-settings-dev`) when `/proc/device-tree/compatible` lists `apple,k114s` and `/etc/omarchy-k114s/factory-reset-qualified` does not exist. | none (this machine's choice) | Based on `omarchy-settings-dev 4.6.0.r8996.gdfd2437-1` and replica-tested offline (`test-factory-reset-gate.sh`, `test-omarchy-patches.sh`); pending `omarchy-patches-install` on `omarchy-mac`. |

Tests: `node tests/linux/test-agents-panel.mjs` exercises the display rules in the patched panel.
`tests/test-platform-data.sh` runs `0004` (and its `.base`) through the installer in fake roots — against `/usr` when `omarchy-mac` is installed or against the pinned `0004-*.base` offline/in CI — checking K114s names, post-`#229` `asahi-audio-no-suspend.conf` compatibility and three-way merge, K-board rules (`asahi-device-names.conf`, `asahi-audio-no-suspend.conf`, `82-k114-audio.conf`, `audio.json`, `omarchy-audio-asahi-mic-map`, `omarchy-asahi-mic.lua`), K114 mic UCMs, and upstream `display-cutouts.json` when present (docs/platform-data.md). `tests/hardware/test-platform-data-check.sh` exercises `k114s-platform-data-check.sh` against Stage A and Stage B fixtures.
`tests/linux/test-factory-reset-gate.sh` exercises both `0005` (command gate) and `0010` (menu visibility gate, JSONC parsing, `MenuModel.js`, and fake-root install/three-way-merge/undo). `tests/linux/test-boot-screen-rebuild.sh` runs 0006's rebuild block and Limine pre-build hook with stub commands and a temporary lockfile.
With 0007 the installer also replaces omarchy-mac-boot's `91-omarchy-mac-boot-initramfs.hook` in
`/etc/pacman.d/hooks`. Its triggers match `omarchy-mac-boot 20261213-1`. When the package adds a
target, update both the override and `01-k114s-guard-esp.hook`. The space guard's audit compares
literal targets, even when a broader wildcard already covers the path.

**Why.** Every omarchy-settings channel build ships `etc/initcpio/install/*`, which fired the original. The original rebuilds every mkinitcpio preset. On the K114s the only preset is the unbooted `linux-aurora`, so every update rebuilt a 25 MB initramfs and printed its warnings, and it never rebuilt the K114s images.

**What the replacement runs.** `k114s-mac-boot-initramfs` calls the patched `omarchy-boot-sync-initcpio`.
On K114s, the sync hashes the files covered by both hooks, including the install hooks, the Mac boot scripts
under `usr/lib/omarchy/initcpio/`, and the keyboard backlight rule. The first hook to finish a rebuild saves
the hash so the second hook can skip those same inputs. A failed rebuild keeps the previous hash for retry.
The replacement refuses to run if the sync lacks patch 0007's shared input hash.

**Removal.** Retiring 0007 or `--undo` removes both files. A local file of that name is refused and never deleted. `tests/linux/test-mac-boot-initramfs.sh` covers the action.

`tests/linux/test-initcpio-sync-rebuild.sh` runs 0007 with stub commands and checks partial ownership queries, retries, and when the hook writes its hash.
`tests/linux/test-default-boot-rebuild.sh` runs 0009 with stub commands and checks kernel selection, the locked space guard, failure handling and argument passthrough.
`tests/linux/test-omarchy-patches.sh linux [OMARCHY_SRC]` runs the mechanism in a fake
root. With `OMARCHY_SRC`, an omacom/omarchy checkout at the installed revision, it also checks that
each real patch applies to it without fuzz and comes out again byte for byte. For 0001 against
`a490d5bdb` (the Edge build `4.0.0.r8044`), Omarchy's own account tests pass on the reconciled
change (`agent-account-test`, `agent-account-copy-test`, `agent-usage-accounts-test`,
`agent-account-recovery-test`, `agent-account-autoswitch-test`, `agent-account-exec-test`: 128
checks, one of them new for signing in again in another organization). Patches to omarchy-mac's
files (`0004`) have no counterpart in an omacom/omarchy tree, so that run skips it and says so.

## 2026-11-30 boot rebuild incident

Edge r8697 migration `1796067194.sh` removed `cpuidle.governor=teo` from boot entries and
called `sudo omarchy-boot-rebuild` with no arguments. Limine rebuilt every installed kernel,
including the held stock `linux-aurora`. Its 79 MB `omarchy_linux-aurora.efi` left 48 MB
free on the ESP and P9 failed. The stock image was removed with
`limine-entry-tool --remove-uki linux-aurora`. Patch 0009 covers zero-argument calls at the
rebuild command, including future migrations.

The 0006 **applied** entry refers to `/usr/bin/omarchy-update-boot-splash`, which replaced
`omarchy-plymouth-set` in r8584. Applying 0006 to the signed r8697 package's splash script
produced the installed script byte for byte. With 0009 in place, an upstream bare rebuild
from the splash or initcpio callers would also get K114s kernel selection and a locked space
check. Keep 0006 and 0007 for their caller-specific behavior, including the retry message
from 0006 and 0007's inventory check before it records the input hash.

The signed r8697 package has these zero-argument callers in `bin/`. The equivalents
under `/usr/share/omarchy/bin/` are symlinks to `/usr/bin/`.

- `omarchy-device-keyboard-toprow` (line 144).
- `omarchy-boot-switch` (line 488 and line 694 when the rebuild argument array is empty).
  The K114s default rebuild refuses the staged dual-backend switch.
- `omarchy-boot-sync-initcpio` (line 130 through the default `REBUILD_CMD`).
- `omarchy-hibernation-setup` (lines 116, 135 and 220) and `omarchy-hibernation-remove` (line 71).
- `omarchy-provision-owner` (line 1071) and `omarchy-provision-hardware` (line 150).
- `omarchy-setup-security-passwordless-login` (lines 307 and 443).
- `omarchy-update-boot-splash` (line 19 in the shipped script, with the K114s path already covered by 0006).

In `/usr/share/omarchy/migrations/` the callers are `1794855305.sh`, `1795274792.sh`,
`1795285870.sh`, `1795348551.sh`, `1795354093.sh`, `1795725833.sh`, `1795789868.sh`
and `1796067194.sh`.

## On another Omarchy machine

0001 and 0002 are not specific to the K114s. A second machine of the owner's (x86_64, Omarchy
stable 4.5.0, package `omarchy`) runs those two, installed on 2026-11-15 from a copy of
this repository with the source narrowed to them. The same 0002 patch carries the provider
through the nested account rows on Stable and older Edge layouts.

**The 0001 refreshed on 2026-11-18 targets the Edge build (r8044) and does not fit `v4.5.0`.**
Installing it there would take the working 0001 out and skip the new one. Until that machine's
stable build carries the Edge code the new 0001 expects, a reinstall there uses the 0001 it was
written for, from commit `050dd93`, as below. The K114s patches (0004 and later; 0003 is retired) must never go
there; a plain install from the checkout would add them.

```bash
W=$(mktemp -d) && mkdir "$W/src" &&
  git cat-file -e 050dd93 &&   # a shallow clone may lack it: git fetch --unshallow first
  git show 050dd93:patches/omarchy/0001-claude-account-by-user-and-organization.patch \
    > "$W/src/0001-claude-account-by-user-and-organization.patch" &&   # the stable-build 0001
  cp patches/omarchy/0002-*.patch "$W/src/" &&
  cp -r patches/omarchy/0002-*.base "$W/src/" &&
  sudo env K114S_OMARCHY_PATCHES_SRC="$W/src" bash linux/omarchy-patches-install &&
  omarchy-restart-shell
```

Both applied to `v4.5.0` without fuzz on 2026-11-15, and `tests/linux/test-omarchy-patches.sh`
passed with only those two in the source against an export of that tag (74 checks). The hook
keeps the installed copies through Omarchy updates. A change to 0002 here reaches that machine
when the install is run there again.
