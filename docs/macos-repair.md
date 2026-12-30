# The macOS rescue tool

When Linux does not start, macOS still does. From there this tool can put a proven Stage 2 back on Linux's EFI partition, or
make the other kernel the default. It never touches macOS, the encrypted Linux disk, Apple's boot policy or the partition
layout. Which command fits which failure: [When Linux does not start](k114s-boot.md#when-linux-does-not-start).

## Use it

1. Hold the power button until Startup Options appears, choose macOS, and open Terminal.
2. `cd` to the repair folder, the one that holds `k114s-repair`.
3. Look first: `sudo ./k114s-repair status`. Then run one command. Restart, and hold the power button to choose Omarchy.

| Command | What it does |
| --- | --- |
| `status` | changes nothing; shows what is on the partition |
| `rollback stage2` | puts back the rescue set, the Stage 2 and device tree kept in `k114s-repair/configured/`, and cancels a Stage 2 trial that is still armed |
| `default k114s` | makes the `linux-k114s` slot the default, whichever role it has |
| `restore-repair --check`, then `restore-repair` | the last resort: puts an old fixed kernel image back. It has steps before and after, so read the boot page first |

In `status`, `Stage 2 (boot-ctxr)` must show a name, not `unknown`, and `Limine default entry` must end in an entry number.
`installed kernel UKI: REMOVED` is normal: it means November's original image, which is gone on purpose.

Every file is written beside the old one, read back, and only then put in its place. If the tool stops, it says why, and
normally that nothing was written. One exception: an error at the end of `rollback stage2` can come from the status it prints
last, after the files are already back. Three common stops:

- `found 2`: another disk with Omarchy on it is plugged in. Unplug it.
- `could not mount`: a program is using that partition, or a plugged-in stick cannot be read. Close it or unplug it.
- `found 0`: the partition lacks `limine.conf`, `m1n1/boot.bin`, `vendorfw/` or every kernel image.

Do not use `check`, `apply`, `kernel`, `rollback all`, `default original`, `default aurora` or `default repair`. They belong to
November's layout and stop on today's. `stage2 NAME` is different: it writes a November Stage 2 at once, without asking.

After a rollback, change no kernel or loader package in Linux until its files match the restored set. The boot page says how.

## Without the tool

Find the EFI partition of about 524 MB with `diskutil list internal`. These lines do by hand what `rollback stage2` does; they
have not been tried on the Mac:

```sh
sudo diskutil mount <EFI volume>
cd /Volumes/EFI
shasum -a 256 k114s-repair/configured/*        # compare with the table in k114s-boot.md
sudo sed -i '' 1s/armed/spent/ aura-try        # cancels an armed trial
sudo cp k114s-repair/configured/k114s.dtb k114s-repair/k114s.dtb
sudo cp k114s-repair/configured/boot-ctxr.bin m1n1/boot-ctxr.bin
shasum -a 256 k114s-repair/k114s.dtb m1n1/boot-ctxr.bin        # the same two hashes
cd / && sudo diskutil unmount <EFI volume>
```

## What it needs

| Where | Files | For |
| --- | --- | --- |
| repair folder in macOS | `k114s-repair`, `manifest.json`, and in `tools/` both `k114s_repair.py` and `k114s_esp_tool.py` | every command |
| | `promotion/` | `restore-repair` and `stage2 r3-gpu` |
| | `payload/` | the other `stage2` names |
| EFI partition | `k114s-repair/configured/` | `rollback stage2`. Without this folder it restores the Stage 2 from before November's repair |
| | the rest of `k114s-repair/` | `restore-repair` |

If the macOS folder is lost, its first four files come from this repository: [`macos/k114s-repair`](../macos/k114s-repair), the
two files in [`macos/tools/`](../macos/tools), and [`manifests/r2c.json`](../manifests/r2c.json) saved as `manifest.json`.
`promotion/` and `payload/` hold boot images that are not public.

## Updating macOS safely

A macOS update replaces the system firmware (`iBoot1`), which Linux shares. Linux's own stub firmware (`iBoot2`) stays at `27.2`
([the words](../GLOSSARY.md#starting)). These steps have not been run as a whole yet;
[the update of 2026-12-25](#update-20261225) got part of the way. Never do them on the same day as a kernel test: a fault must
have only one possible cause.

1. **In Linux**, before anything else:
   - match a real finger with `fprintd-verify`, `sudo` and the lock screen;
   - start Backup once, then go back to Main, and pass [P9](k114s-boot.md#what-p9-checks);
   - save the output of `nproc` and `sudo build/k114s-adt.py firmware-report`;
   - copy a fresh image of the partition `iBootSystemContainer` to another machine. It is
     [evidence, not an undo](r3-touchid.md#how-it-was-set-up).
2. **In macOS, before the update**, restart and unlock with the FileVault password, then lock the screen and unlock it with Touch ID.
   If either fails, stop: the update is not the cause, and must not hide it.
3. Copy the current rescue tool into the repair folder and run `status` (step 2 of [Keep it current](#keep-it-current)).
4. In System Settings > General > Software Update, switch Beta Updates off. Install only the stable release. Do not touch the `27.2`
   stub, do not run the Linux installer again, and do not arm
   [`aurora-sep-policy-change --expect`](r3-touchid.md#rules).
5. Try the password and Touch ID in macOS again. Expect macOS to have made itself the startup disk: choose Omarchy again in
   System Settings > General > Startup Disk, or in Startup Options with the power button held.
6. **Back in Linux**, compare `nproc` and the firmware report with step 1, run the [firmware check](r3-firmware.md), and pass P9. Then
   try the finger, the [camera](r3-camera.md#check-it) and both kernels. If Aura does not know the new `iBoot1`,
   `/proc/device-tree/chosen/asahi,system-fw-version` says `unknown`. On a K114s that is only a label.
7. Only when all of that is good, renew the rescue set in `k114s-repair/configured/` (step 3 of [Keep it current](#keep-it-current)).

<a id="update-20261225"></a>**The update of 2026-12-25.** The owner updated macOS from the 27.3 beta (`iBoot1`
`mBoot-20457.60.65.0.1`) to the stable 27.3.1 (`mBoot-20457.61.4`). Main r3s.spk then started and passed its checks (agent-run):

- **Firmware:** `asahi,system-fw-version` says `unknown`, as expected. The stub (27.2, `mBoot-20457.41.3`), Stage 1 `1.0.0b13`,
  Stage 2 `1.0.0b23.3` and Limine 12.12.0 did not change. The firmware check passed: 20 files, 13 identities, 0 failures.
  Later that day `isp_2226_01XX.dat`, a camera file that had been missing all along, was added; the check now covers
  [21 files](r3-firmware.md).
- **Firmware report:** 3 of its 87 lines changed, all the same new image for the USB-C/Thunderbolt ports (`acio-phy-cpu1`, `2` and
  `3`): `BFCC82AC-63C4-30FE-BD65-4D63ADEC2123` became `F4C31022-D2B9-3355-B0A3-F0571E36A39E`. The other 24 nodes are the same.
- **The rest:** 18 processor cores, P9 (175 MB free on the EFI partition), 3024×1986 at 120 Hz, Vulkan (G17S), the speaker gate
  (`v2=1`) and self-check, Bluetooth, the closed boot flash, Wi-Fi, Tailscale and the camera driver (`apple-isp`) were in order.
  No unit had failed. Touch ID: [its own page](r3-touchid.md).
- **Tried afterwards:** a charger in the right USB-C port gave 60 W (20 V, 3 A), and the [camera](r3-camera.md) delivered 1080p at 30
  frames a second. After the restart of 2026-12-29 it took a picture with the screen awake, and the kernel opened `isp_2226_01XX.dat`
  without falling back to another file (agent-run).

**Not tried since that update:** a start of Backup r3r.spk, a finger on the sensor, the camera's green square seen by eye, a USB data
or Thunderbolt device, and in macOS the copy of `k114s_repair.py` and the renewal of `configured/` (step 7;
[in one sitting](#one-sitting-rescue-set-renewal)).

## Keep it current

Nothing updates the tool in macOS by itself. After a change to it, or a new Stage 2:

1. In Linux, from a checkout of this repository, run `sudo python3 -B -I tools/k114s-repair-tool-install --check`, then the same
   without `--check`. It puts the tool on the EFI partition, and lists the loader and U-Boot of today's Stage 2 beside it in
   `k114s-repair/known-loaders.json`.
2. In macOS, copy the tool into the repair folder, then run `status`:

   ```sh
   sudo diskutil mount <EFI volume>
   sudo cp /Volumes/EFI/k114s-repair/promotion/k114s_repair.py tools/k114s_repair.py
   sudo diskutil unmount <EFI volume>
   sudo ./k114s-repair status
   ```

3. Only then renew the rescue set, by copying a proven `m1n1/boot-ctxr.bin` and `k114s-repair/k114s.dtb` into
   `k114s-repair/configured/`. The order matters: `rollback stage2` restores only pairs listed in the tool's `CONFIGURED_SETS`.
   An older tool that meets a newer pair stops, and then there is no way back until step 2 is done.

### One-sitting rescue-set renewal

Due now, and not done yet: `configured/` still holds the pair of 2026-12-15 (`stage-b-b21-20261215`), while the Mac runs
`stage-b-b23.3-20261224`. The owner has to be there. **Do it before `r3w.spk` replaces `r3r.spk` in Backup:** r3r.spk is the only
installed kernel that has started on the old pair, so without it `rollback stage2` could restore a Stage 2 that no installed kernel
is known to start on. The full hashes are in the [Stage 2 table](k114s-boot.md#stage-2).

1. **In Linux**, pass [P9](k114s-boot.md#what-p9-checks) and [start Backup r3r.spk once](k114s-boot.md#try-a-kernel-once). There, press a
   real finger: `fprintd-verify` must say `verify-match`. Go back to Main. If any of it fails, stop here.
2. Still in Linux, `sudo python3 -B -I tools/k114s-repair-tool-install --check` must say `up to date` twice, as it did on 2026-12-29
   (agent-run). If not, run it without `--check`.
3. **In macOS**, in the repair folder, save the old pair first, then copy the new tool:

   ```sh
   sudo diskutil mount <EFI volume>
   mkdir configured-20261215
   cp /Volumes/EFI/k114s-repair/configured/boot-ctxr.bin /Volumes/EFI/k114s-repair/configured/k114s.dtb configured-20261215/
   shasum -a 256 configured-20261215/*        # c30439d9… and 4a481d02…
   sudo cp /Volumes/EFI/k114s-repair/promotion/k114s_repair.py tools/k114s_repair.py
   sudo diskutil unmount <EFI volume>
   sudo ./k114s-repair status                 # Stage 2 (boot-ctxr) must show a name, not unknown
   ```

4. Only if the hashes and `status` are right, renew the pair:

   ```sh
   sudo diskutil mount <EFI volume>
   cd /Volumes/EFI
   shasum -a 256 m1n1/boot-ctxr.bin k114s-repair/k114s.dtb        # 95dab5ac… and aa4590f3…, or stop
   sudo cp m1n1/boot-ctxr.bin k114s-repair/configured/boot-ctxr.bin
   sudo cp k114s-repair/k114s.dtb k114s-repair/configured/k114s.dtb
   shasum -a 256 k114s-repair/configured/*                        # the same two hashes
   cd - && sudo diskutil unmount <EFI volume>
   ```

   If the last hashes differ, copy the two files from `configured-20261215/` back into `k114s-repair/configured/` and check them again.
5. Start Omarchy, pass P9, and update the "macOS way back" rows of the Stage 2 table and the [glossary](../GLOSSARY.md#starting).

The tool knows a Stage 2 by the exact sha256 of its loader and of its U-Boot. A new Stage 2 therefore needs a line in
`CONFIGURED_SETS`, and a new loader or U-Boot also one in `KNOWN_LOADERS` or `KNOWN_TRAILERS`, all in
`macos/tools/k114s_repair.py`.
