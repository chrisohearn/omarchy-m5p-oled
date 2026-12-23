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
      Stage 2: the configured m1n1/boot-ctxr.bin (8c26139f)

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

In use since 2026-12-18, after a one-boot trial on Main and on Backup:

| Part | Bytes | sha256 |
| --- | ---: | --- |
| loader, `/usr/lib/asahi-boot/m1n1.bin` of `aura 1.0.0b21.3-1` | 4,079,616 | `1529967e6bfac605af0b3019b510806557f5e8c2631a119b19a744adc9b6fe15` |
| pinned device tree, from the r3r.spk kernel build | 254,801 | `aa4590f3050d3590aeacedca2135201e0741f23549476d2fa831677e33e423a9` |
| U-Boot, `uboot-aurora 2026.07.aurora12-1`, compressed | 400,969 | `25817df46db35588fb2b37ac876a29c4d76ec1f02d7783f4ff8abe66e573e2f5` |
| **`m1n1/boot-ctxr.bin`**, the three joined | 4,735,386 | `8c26139f1d9e85ab38e2dadf04fcf1a0f698b38e3cc62d804683d11c2259b4cd` |
| `m1n1/boot.bin`, not booted; U-Boot is copied from it | 10,190,064 | `3f034428b46021d865795a4cdb47ffb99a827194cb7da3e4711e52441c1e7593` |
| macOS way back, `k114s-repair/configured/boot-ctxr.bin` | 4,818,205 | `c30439d97fb2acc1ea1617d14ff45df2a21bd8db60f0bcd4bea92cf9a75af8eb` |
| its tree, `k114s-repair/configured/k114s.dtb` | 255,700 | `4a481d025d6abd1845137711a90e07c3d97fce89afc4bea5cfaf90c61ece7745` |

Linux reports the running loader (`1.0.0b21-gb31fa7f6`) in `/proc/device-tree/chosen/asahi,m1n1-stage2-version`.
The macOS way back is the pair used before, with a self-built Aura b21. It was proven on 2026-12-15 with older kernels;
nobody has started today's kernels on it.

**What rewrites it.** A pacman hook runs `update-boot-ctxr` (source: `linux/update-boot-ctxr-k114s`) whenever a package
changes a kernel's device trees or `/usr/lib/asahi-boot/`. It joins the installed loader, the pinned tree and the U-Boot
from `boot.bin`. In doubt it stops and leaves the old file. Three things to know:

- The tree comes from `k114s-repair/k114s.dtb`, or from `/usr/local/lib/omarchy-k114s/k114s.dtb` if that is missing. Keep
  the two identical. A new kernel package never changes the tree, unless someone creates the file
  `/usr/local/lib/omarchy-k114s/use-packaged-dtb`. Do not.
- A file `/usr/lib/asahi-boot/m1n1-ctxr.bin` replaces the packaged loader. There is none today. While one exists, a new
  `aura` package does not reach Stage 2.
- `M1N1_UPDATE_DISABLED=1` in `/etc/default/update-m1n1` stops only the rebuild of `boot.bin`, not this hook. The
  hook refuses when `boot.bin` does not begin with the installed loader, so a new `aura` needs `boot.bin` rebuilt as well.

**Why `aura` is held.** Never use Aura b22 with a kernel that contains linux #6536: Touch ID breaks, and both installed
kernels contain it. Aura b23 and later have the fix, but a new `aura` or `uboot-aurora` makes a new Stage 2, and that needs
a trial.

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
tested file. Keep the old files on the Linux disk (today's are in
`/var/lib/k114s-recovery/stage2-b21.3-20261218/promote-before/`), update the hashes P9 expects, and put a proven pair in
`k114s-repair/configured/`. The macOS tool restores only pairs listed in its `CONFIGURED_SETS`.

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

- Stage 2, both copies of the pinned tree, and whether a loader override exists;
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
| It stops before any kernel text, or Stage 2 was just changed | `sudo ./k114s-repair rollback stage2` |
| Main fails, Backup was fine | Make Backup the default |
| Both kernels fail, for example after an update rebuilt both images | `restore-repair`, the last resort |

**Stage 2.** `rollback stage2` marks a pending trial `spent`, then puts back the tree and Stage 2 from
`k114s-repair/configured/`. If it ends with an error, run `status`: the files may already be restored. Without the tool,
mount the partition, copy `configured/boot-ctxr.bin` over `m1n1/boot-ctxr.bin` and `configured/k114s.dtb` over
`k114s-repair/k114s.dtb`, and compare each with `shasum -a 256`. Back in Linux, change no kernel or loader package yet: the
hook would join today's loader with the older tree. Copy `/usr/local/lib/omarchy-k114s/k114s.dtb` over
`/boot/efi/k114s-repair/k114s.dtb` and run `sudo /usr/local/lib/omarchy-k114s/update-boot-ctxr`; with the table's loader and
tree that gives `8c26139f` again (worked out from the script, not tried).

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

It needs about 120 MB free. If it is interrupted, run it again. Afterwards there is no room to build a kernel image beside
the old one, so in Linux remove a broken image first (`sudo limine-entry-tool --remove-uki linux-k114s-r3b`). The repair
relies on things that look unused. Do not tidy them away:

- on macOS, the `promotion/` folder beside the tool;
- on the EFI partition, `k114s-repair/promotion/`, `k114s-repair/backup-before-r1/` and `k114s-repair/r2c/repair-uki.txt`;
- in Linux, the package `linux-aurora 7.3.0.aurora17.v272-4`, which holds that kernel's modules.

**Do not use** `rollback all`, `apply`, `kernel`, `default original` or `default aurora`: they belong to a layout this Mac
no longer has. The kernel options `nomodeset` and `module_blacklist=appledrm` were never tested as a way back.

The installed tools may still name older pages (`stage2-b21.md`, `r3a-promotion.md`, `r3-display-d5-d9.md` and others). This
page replaces them; they are in git history.

## Display and update traps

- **`appledrm` must stay out of both images.** Loaded that early, the display driver starts before the disk is open.
  `/etc/mkinitcpio.conf.d/99-k114s-no-appledrm.conf` keeps it out (`linux/initramfs-no-appledrm-k114s`, `--undo` removes
  it). A build with `mkinitcpio -c` ignores that file.
- **A black desktop on a working kernel** can be a missing colour setting: run `linux/display/k114s-dcp-colour --check`. An
  Omarchy update once rewrote the file it lives in.
- **`DCP has crashed`** in the kernel log means the display processor stopped: the panel and its brightness stay dead until
  a restart. Changing the panel's timing while it runs caused this. Read [r3-vrr.md](r3-vrr.md) before touching refresh
  rates.
- **Keep** `pd_ignore_unused clk_ignore_unused m5_pmgr_ro` on the kernel command line, and macOS firmware 27.2 (26B8125) for
  Linux. The loader refuses a display firmware it does not know. Never add one to its list unchecked: the kernel calls
  that firmware by number, and a wrong number crashes it.
- **A slow desktop** may be drawing on the processor: the session looked for the display before it was ready.
  `~/.config/uwsm/env.d/60-k114s-display` waits up to five seconds for it. Install it as the desktop user with
  `install -Dm644 linux/gpu-desktop/60-k114s-display ~/.config/uwsm/env.d/60-k114s-display`, then log out and in. To undo,
  add `.disabled` to its name.
- **After an update**, ignore its advice to run `mkinitcpio -P`, `update-m1n1` and `omarchy-mac-boot-update`: that check
  looks at `linux-aurora`, not at Main. An Omarchy migration can also rebuild both images where the
  [space guard](esp-space.md) does not see it. Run P9 before you restart.
- `limine-snapper-*` commands ignore options they do not know and use `sudo` by themselves: even `--help` runs a full sync.
- Start a delayed restart with `systemd-run --on-active=...`; a background shell can die with its session.
