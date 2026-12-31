# How this Mac boots, and how to get back when it does not

1. **Stage 1**, installed once through Apple's boot policy, reads the EFI partition. It is never changed.
2. **Stage 2**, one file, `m1n1/boot-ctxr.bin`: the Aura loader, one K114s device tree and U-Boot. Every kernel shares it.
3. **Limine** reads `limine.conf` and starts the entry that `default_entry` names, without asking.
4. **The kernel image** in `EFI/Linux/` holds the kernel and its early filesystem, and unlocks the disk.

Linux mounts the EFI partition at `/boot/efi`; paths without a leading slash are on it. In a hurry? Go to
[When Linux does not start](#when-linux-does-not-start).

## Which kernel is Main

`k114s-boot status` answers that and changes nothing. (To install it: `sudo install -m755 linux/k114s-boot /usr/local/bin/`.)
For example:

    K114s boot
      Backup  Omarchy/linux-k114s          <kernel release>
      Main    Omarchy/linux-k114s-r3b      <kernel release>   <- running now
      Next boot: Main (no test boot pending)
      Stage 2: the configured m1n1/boot-ctxr.bin (95dab5ac)

- **Main** is the entry `default_entry` names. **Backup** is the other kernel, the way back. **Test** is an entry asked for
  once ([below](#try-a-kernel-once)). The entry names do not say which is which, and the roles have swapped before, so ask
  the tool. [kernel.md](kernel.md) lists the two kernels installed now.
- The menu keeps the package names because the repair tool and the checks look entries up by them, and
  `limine-snapper-sync` reserves words such as "Backup". The built-in keyboard does not work in that menu.
- `default_entry` must appear once and be an entry path such as `Omarchy/linux-k114s-r3b`, with no blank after it. A number
  would shift when an entry is added. A folder or an unknown name stops at the menu. An image that does not match the
  `#hash` in its `path:` line makes Limine wait for a key. Either way the only way on is to hold the power button.
- `limine.conf` also holds the disk-unlock command line. Never print or share the whole file. Leave
  `ENABLE_ENROLL_LIMINE_CONFIG` off: with it on, Limine refuses a file edited by hand, and the ways back below need that.

## Stage 2

In use since 2026-12-24, after [one-boot trials](#aura-b233-trials):

| Part | Bytes | sha256 |
| --- | ---: | --- |
| loader, Aura `v1.0.0b23.3`, as `/usr/lib/asahi-boot/m1n1-ctxr.bin` | 4,177,920 | `2dcf7e23603b191df1cae6751ca274ac4116d008682b5d3b49229549e8041815` |
| pinned device tree, from the r3r.spk kernel build | 254,801 | `aa4590f3050d3590aeacedca2135201e0741f23549476d2fa831677e33e423a9` |
| U-Boot, `uboot-aurora 2026.07.aurora12-1`, compressed | 400,969 | `25817df46db35588fb2b37ac876a29c4d76ec1f02d7783f4ff8abe66e573e2f5` |
| **`m1n1/boot-ctxr.bin`**, the three joined | 4,833,690 | `95dab5ac263f1dc4e796a04bcd65b84e484a67d47d1043b93dbcba532139ea09` |
| packaged loader, not booted: `/usr/lib/asahi-boot/m1n1.bin` of `aura 1.0.0b21.3-1` | 4,079,616 | `1529967e6bfac605af0b3019b510806557f5e8c2631a119b19a744adc9b6fe15` |
| `m1n1/boot.bin`, not booted: starts with the packaged loader; U-Boot is copied from it | 10,190,064 | `3f034428b46021d865795a4cdb47ffb99a827194cb7da3e4711e52441c1e7593` |
| macOS way back, `k114s-repair/configured/boot-ctxr.bin` | 4,833,690 | `95dab5ac263f1dc4e796a04bcd65b84e484a67d47d1043b93dbcba532139ea09` |
| its tree, `k114s-repair/configured/k114s.dtb` | 254,801 | `aa4590f3050d3590aeacedca2135201e0741f23549476d2fa831677e33e423a9` |

Linux reports the running loader (`1.0.0b23.3`) in `/proc/device-tree/chosen/asahi,m1n1-stage2-version`. On 2026-12-24 that
folder had no `aurora,trial`, so this was an ordinary start, and it had `aurora,sep-handoff`. Both kernels started cleanly on this
Stage 2 on 2026-12-30, with the boot images rebuilt for Omarchy r10102 and r10103 and the system firmware of macOS 27.3.1
(`mBoot-20457.61.4`):

- **Backup r3r.spk** passed the full check (agent-run): P9, 120 Hz, Vulkan (G17S), the speaker gate (`v2=1`) and its self-check at
  the first try, `aurora-sep status` with 23 passes, 0 warnings and 0 failures, Wi-Fi, Tailscale, the camera driver and the closed
  boot flash. No unit had failed, and the kernel log had no `Oops`, `BUG` or `WARNING`. Then the owner pressed a real finger:
  `fprintd-verify` said `verify-match` (owner-observed), and the kernel log shows the match.
- **Main r3s.spk**, started next, passed the full check too (agent-run), with the same speaker and Touch ID status results and
  with Bluetooth on under its Linux address.

After those two starts, and with the owner's approval, the macOS way back was renewed from Linux. It is now
`stage-b-b23.3-20261224`, the same two files as today's Stage 2 and tree. P9 passed, and the repository's repair tool recognises the
pair (agent-run). It repairs a damaged or replaced Stage 2, not a fault in b23.3 itself; the older Aura b21 pair is saved only on
the Linux disk. The tool's copy in macOS is older and [must be updated first](macos-repair.md#one-sitting-rescue-set-renewal), and
no rollback to this pair has been run from macOS yet.

**What rewrites it.** A pacman hook runs `update-boot-ctxr` (source: `linux/update-boot-ctxr-k114s`) whenever a package
changes a kernel's device trees or `/usr/lib/asahi-boot/`. It joins the installed loader, the pinned tree and the U-Boot
from `boot.bin`. In doubt it stops and leaves the old file. Three things to know:

- The tree comes from `k114s-repair/k114s.dtb`, or from `/usr/local/lib/omarchy-k114s/k114s.dtb` if that is missing. Keep
  the two identical. A new kernel package never changes the tree, unless someone creates the file
  `/usr/local/lib/omarchy-k114s/use-packaged-dtb`. Do not.
- **The loader override is on.** The file `/usr/lib/asahi-boot/m1n1-ctxr.bin` (Aura b23.3) replaces the packaged loader in
  Stage 2. While it exists, a new `aura` package does not reach Stage 2. `99-k114s-aura-override-watch.hook`, only on the Mac,
  says so when one is installed.
- `M1N1_UPDATE_DISABLED=1` in `/etc/default/update-m1n1` stops only the rebuild of `boot.bin`, not this hook. The
  hook refuses when `boot.bin` does not begin with the installed `m1n1.bin`, so a new `aura` needs `boot.bin` rebuilt as well.
  That is why `boot.bin` stays on b21.3, like the package, while Stage 2 is on b23.3.

**Why `aura` is held.** Never use Aura b22 with a kernel that contains linux #6536: Touch ID breaks, and both installed
kernels contain it. Aura b23 and later have the fix, but Edge still ships b21.3. When Edge ships b23.x: try it, adopt it,
and remove the override and its watch hook, so that Stage 2 follows the signed package again.

<a id="aura-b233-trials"></a>**Aura b23.3 trials, 2026-12-24** (attended, one boot each). Upstream `v1.0.0b23.3` on Stage 1
`1.0.0b13`, in a Stage 2 with the r3r tree (`aa4590f3…`) and the aurora12 U-Boot (`95dab5ac…`), passed on Main r3s.spk
(0 failures) and on r3v.spk, then in Backup (38 PASS, 0 FAIL). `aurora,sep-handoff` was there with `handoff_active=1`, and the
three `LOAD_CATACOMB` restores (master, owner, user) returned status 0 and "Restored", so the b22 Touch ID fault is gone. That
evening it became the configured Stage 2. r3v.spk itself [locked up](kernel.md#the-crash-in-newer-kernels) 46 minutes into
its trial start.

To go back to b21.3 from Linux, run `rollback.sh --owner-approved` in the kit `stage2-b23.3-20261224`: it puts back `8c26139f` and P9.

## Try a Stage 2 once

Build a candidate with `build/make-stage2.sh TREE.dtb OUT.bin [LOADER_DIR]`. First rebuild today's file with it and
compare the hash. Copy the candidate to the EFI partition as `m1n1/boot-ctxr-NAME.bin` (16 MiB at most) and arm it:

    printf 'armed\nm1n1/boot-ctxr-NAME.bin\n' | sudo tee /boot/efi/aura-try && sudo sync -f /boot/efi

- Stage 1 changes `armed` to `spent` before it reads the candidate, so a trial can never repeat by itself.
- The loader's watchdog does not work on this Mac (`WDT: could not arm the trial watchdog`). If the trial hangs, hold the
  power button until the Mac is off. The next start uses the configured Stage 2.
- To take it back: `sudo sed -i 1s/armed/spent/ /boot/efi/aura-try && sudo sync -f /boot/efi`, then read the file.
- `tr -d '\0' < /proc/device-tree/chosen/aurora,trial` names the trial file; on an ordinary boot it does not exist.
- The loader's own log is 16 KiB and covers only this boot. Save it first: `sudo cat /dev/mtd1ro | tr -d '\0'`.

Try it on both kernels, because both share Stage 2; a pass counts only for the kernel release it ran on. For Backup, arm
the [one-shot](#try-a-kernel-once) with `--with-stage2-trial` first and `aura-try` last. Check Touch ID, the speaker guard
(`speakerguardd-gate`, `speakerguardd-selfcheck verify`), OpenGL and Vulkan, the camera, 120 Hz, Bluetooth, Wi-Fi, no
failed units, and no `Oops`, `BUG` or `WARNING` in the kernel log.

To adopt it, change the loader and both copies of the tree together, then run `update-boot-ctxr`: it must write exactly the
tested file. Keep the old files on the Linux disk (the ones before today's are in
`/var/lib/k114s-recovery/stage2-b23.3-20261224/promote-before/`) and update the hashes P9 expects.

**Leave `k114s-repair/configured/` alone at first.** The macOS tool restores only pairs listed in its `CONFIGURED_SETS`. With
any other pair in that folder, `rollback stage2` writes nothing and the way back is gone. So replace the pair only after a tool
that lists the new one is in the macOS folder and has shown it there ([in this order](macos-repair.md#keep-it-current)).
The renewal of 2026-12-30 did not wait for that. The repository's tool and its copy on the EFI partition list the new pair
(compared 2026-12-30), but the copy in the macOS folder [still has to be updated](macos-repair.md#one-sitting-rescue-set-renewal).

## Limine

Since 2026-12-24 the boot loader is the signed `limine 12.12.0-1`. The Mac starts `EFI/BOOT/BOOTAA64.EFI`:

| File | sha256 |
| --- | --- |
| `BOOTAA64.EFI`, 12.12.0 | `1b91a27b66deadf48f31b43596b8a925afdab69a6476fee3ed1797421275b3f5` |
| `BOOTAA64-K114S-12113.bak`, 12.11.3, the way back | `daede28eb2d98b51855679860c75f87bcfce7b40374381900c0c30584619d591` |

`bootctl status` names the running one (`Product: Limine 12.12.0`). It was first started once from the old loader (`TRIAL PASS`),
then installed, and as the default it passed the self-test that an erased one-time request stays erased
(`SELFTEST PASS for Limine 12.12.0`). **A new `limine` needs the same three steps**, because its hook 81 replaces the one loader
that both kernels use. The kit `limine-12.12.0-20261224` has the scripts.

## Try a kernel once

`sudo /usr/local/lib/omarchy-k114s/k114s-boot-once arm Omarchy/linux-k114s` starts that entry at the next boot only. Limine
erases the request before it starts the kernel, and `default_entry` is never changed. `status` shows a pending request,
`clear` takes it back, `entries` lists the menu and `check` tests the safety conditions. `arm` refuses unless:

- one `default_entry` starts a kernel, both images match their `#hash`, and the target is not Main's own image;
- `remember_last_entry` is not on, and no Stage 2 trial is armed (`--with-stage2-trial` allows one);
- the trial cannot sleep: hibernation is masked and [the lid-sleep gate](r3-lid-sleep-battery.md) holds back suspend;
- `/var/lib/k114s-recovery/boot-once-selftest-ok` exists. To make it, arm Main itself, restart, and run `status` first
  thing: it measures that the erase really reached the disk. If an erase ever fails to survive a power cut, run
  `mark-not-durable`. That blocks every trial until someone removes the `boot-once-not-durable` file beside it by hand.

If the trial hangs, hold the power button. If it hung before Limine, the request is still there and the next start tries
that kernel again. If it hung after Limine, the next start is Main.

**If the Test entry keeps coming back**, the erase did not last. In macOS, rename the entry the request names, never the one
`default_entry` names. For `linux-k114s`:

    sudo diskutil mount <EFI volume>
    sudo sed -i '' 's#^\([[:blank:]]*//linux-k114s\)[[:blank:]]*$#\1-off#' /Volumes/EFI/limine.conf
    grep -n 'default_entry\|//linux-k114s' /Volumes/EFI/limine.conf
    sudo diskutil unmount <EFI volume>

Limine drops a request it cannot match and starts Main. In Linux run `k114s-boot-once clear`, then undo the rename.

## What P9 checks

P9 is the read-only check to pass before every restart that follows an update or a change to the boot files. The script is
only on the Mac; `tools/k114s-edge-update-check report` runs it. This list comes from its first version, and its hashes
are updated with each new kernel or Stage 2:

- Stage 2, both copies of the pinned tree, and that the loader override is Aura b23.3;
- `EFI/Linux` holds exactly the two kernel images, and neither contains `appledrm` or `dcp_fabric_core`;
- the menu holds exactly the two kernel entries, each `#hash` matches, and there is one exact `default_entry`;
- `k114s-boot-once check` passes, `aura-try` is `spent`, and the sleep targets are masked or gated;
- `M1N1_UPDATE_DISABLED=1` and the package holds are in place, and at least 95,000,000 bytes are free;
- the desktop and login-screen colour guards are in place (`k114s-dcp-colour --check`, `k114s-greeter-colour --check`);
- the files for the last-resort repair (below) and the old `m1n1/boot-ctxr-r3-gpu.bin` are still on the EFI partition.

## When Linux does not start

**A black screen is not proof of a hang.** Try to log in over the network first. If that works, save the loader and kernel
logs and restart normally. If not, wait five minutes so the log reaches the disk, then hold the power button until the Mac
is off, and start it again. Still stuck? Hold the power button to reach Startup Options, choose macOS, open Terminal in the
repair tool's folder ([macos-repair.md](macos-repair.md)) and look first, which changes nothing:

    sudo ./k114s-repair status

| What you see | What to do in macOS |
| --- | --- |
| It stops before any kernel text, or Stage 2 was just changed | [copy the current tool first](macos-repair.md#one-sitting-rescue-set-renewal), then `sudo ./k114s-repair rollback stage2` |
| No boot menu any more, after a change of `limine` | [the old Limine](#the-old-limine) |
| Main fails, Backup was fine | Make Backup the default |
| Both kernels fail, for example after an update rebuilt both images | `restore-repair`, the last resort |

**Stage 2.** `rollback stage2` marks a pending trial `spent`, then puts back the tree and Stage 2 from
`k114s-repair/configured/`. Both installed kernels have started on that pair; if Main fails, try Backup.

If the tool ends with an error, the files may be restored all the same. `status` can stop with the same error, so compare them
yourself with the last two rows of the [table](#stage-2). If both match, the rollback is done:

    sudo diskutil mount <EFI volume>
    shasum -a 256 /Volumes/EFI/m1n1/boot-ctxr.bin /Volumes/EFI/k114s-repair/k114s.dtb
    sudo diskutil unmount <EFI volume>

Without the tool, mount the partition, copy `configured/boot-ctxr.bin` over `m1n1/boot-ctxr.bin` and `configured/k114s.dtb` over
`k114s-repair/k114s.dtb`, and compare each in the same way.

<a id="back-to-todays-stage-2"></a>**Back to today's Stage 2.** `rollback stage2` now restores today's pair, so nothing more is needed
after it. At its end the tool advises removing the loader override: do not, because today's Stage 2 is built from it. After
`stage2 r3-gpu`, change no kernel or loader package in Linux until this is done: the hook would join today's loader with the
older tree, a pair nobody has tried. In Linux, copy `/usr/local/lib/omarchy-k114s/k114s.dtb` over
`/boot/efi/k114s-repair/k114s.dtb` and run `sudo /usr/local/lib/omarchy-k114s/update-boot-ctxr`. With the table's loader and tree
that gives `95dab5ac` again (worked out from the script, not tried).

<a id="the-old-limine"></a>**The old Limine.** Not tried from macOS yet:

    sudo diskutil mount <EFI volume>
    sudo cp /Volumes/EFI/EFI/BOOT/BOOTAA64-K114S-12113.bak /Volumes/EFI/EFI/BOOT/BOOTAA64.EFI
    shasum -a 256 /Volumes/EFI/EFI/BOOT/BOOTAA64.EFI        # daede28e, as in the table under Limine
    sudo diskutil unmount <EFI volume>

Then start Linux and run `rollback.sh --owner-approved` in the kit `limine-12.12.0-20261224`, so that the package matches again.

**The other kernel.** `sudo ./k114s-repair default k114s` selects the `linux-k114s` slot, whichever role it has. For the
`linux-k114s-r3b` slot, edit the file by hand:

    sudo diskutil mount <EFI volume>
    sudo sed -i '' 's#^default_entry: .*#default_entry: Omarchy/linux-k114s-r3b#' /Volumes/EFI/limine.conf
    grep -n '^default_entry' /Volumes/EFI/limine.conf
    sudo diskutil unmount <EFI volume>

**The old repair kernel.** `restore-repair` puts back a fixed `linux-aurora` image as the first and default entry. That
kernel has only ever run on old Stage 2 files, so write the last of those first. This has not been tried on today's layout:

    sudo ./k114s-repair stage2 r3-gpu
    sudo ./k114s-repair restore-repair --check
    sudo ./k114s-repair restore-repair

It needs about 120 MB free. If it is interrupted, run it again. Then, in Linux (worked out from the scripts, not tried):

1. **Install no kernel or loader package while the repair kernel runs.** The hook would replace the Stage 2 it is running on.
2. There is no room for a new image beside the old one. Remove the broken one, then build it again, for example for Main:
   `sudo limine-entry-tool --remove-uki linux-k114s-r3b`, then `sudo limine-mkinitcpio linux-k114s-r3b`.
3. Go [back to today's Stage 2](#back-to-todays-stage-2), and compare `m1n1/boot-ctxr.bin` with the table.
4. Set `default_entry` back to Main as above, pass P9, and restart.

The repair relies on things that look unused. Do not tidy them away:

- on macOS, the `promotion/` folder beside the tool;
- on the EFI partition, `k114s-repair/promotion/`, `k114s-repair/backup-before-r1/`, `k114s-repair/r2c/repair-uki.txt` and
  `m1n1/boot-ctxr-r3-gpu.bin`, the original of the file that `stage2 r3-gpu` writes;
- in Linux, the package `linux-aurora 7.3.0.aurora17.v272-4`, which holds that kernel's modules.

**Do not use** `rollback all`, `apply`, `kernel`, `default original` or `default aurora`: they belong to a layout this Mac
no longer has. The kernel options `nomodeset` and `module_blacklist=appledrm` were never tested as a way back.

The tools may still name older pages (`stage2-b21.md`, `r3a-promotion.md`, `r3-display-d5-d9.md` and others). This page
replaces them; they are in git history.

## Display and update traps

- **`appledrm` must stay out of both images.** Loaded that early, the display driver starts before the disk is open.
  `/etc/mkinitcpio.conf.d/99-k114s-no-appledrm.conf` keeps it out. To put it back, run
  `sudo install -Dm644 linux/99-k114s-no-appledrm.conf /etc/mkinitcpio.conf.d/99-k114s-no-appledrm.conf`. A build with
  `mkinitcpio -c` ignores that file.
- **A black desktop on a working kernel** can be a missing colour setting: run `linux/display/k114s-dcp-colour --check`. An
  Omarchy update once rewrote the file it lives in.
- **`DCP has crashed`** in the kernel log means the display processor stopped: the panel and its brightness stay dead until
  a restart. Changing the panel's timing while it runs caused this. Read [r3-vrr.md](r3-vrr.md) before touching refresh
  rates.
- **Keep** `pd_ignore_unused clk_ignore_unused m5_pmgr_ro` on the kernel command line, and the stub firmware for Linux at 27.2
  (26B8125). A macOS update leaves it alone: [Updating macOS safely](macos-repair.md#updating-macos-safely). The loader
  refuses a display firmware it does not know. Never add one to its list unchecked: the kernel calls
  that firmware by number, and a wrong number crashes it.
- **A slow desktop** may be drawing on the processor: the session looked for the display before it was ready.
  `~/.config/uwsm/env.d/60-k114s-display` waits up to five seconds for it. Install it as the desktop user with
  `install -Dm644 linux/gpu-desktop/60-k114s-display ~/.config/uwsm/env.d/60-k114s-display`, then log out and in. To undo,
  add `.disabled` to its name.
- **After an update**, ignore its advice to run `mkinitcpio -P`, `update-m1n1` and `omarchy-mac-boot-update`: that check
  looks at `linux-aurora`, not at Main. An Omarchy migration can also rebuild both images where the
  [space guard](esp-space.md) does not see it. Run P9 before you restart.
- **Never ask `limine-mkinitcpio` or a `limine-snapper-*` command for `--help`.** They have no help, do not refuse the word,
  and use `sudo` by themselves. The first starts to rebuild boot images, the others run a full sync. Read the script instead.
- Start a delayed restart with `systemd-run --on-active=...`; a background shell can die with its session.
