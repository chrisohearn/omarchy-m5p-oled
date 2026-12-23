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

The tool knows a Stage 2 by the exact sha256 of its loader and of its U-Boot. A new Stage 2 therefore needs a line in
`CONFIGURED_SETS`, and a new loader or U-Boot also one in `KNOWN_LOADERS` or `KNOWN_TRAILERS`, all in
`macos/tools/k114s_repair.py`.
