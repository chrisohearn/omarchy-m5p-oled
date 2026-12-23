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
| `default k114s`, `default k114s-r3b` | makes that kernel slot the default. `status` shows which one is the default now |
| `restore-repair --check`, then `restore-repair` | the last resort: puts an old fixed kernel image back. It has steps before and after, so read the boot page first |

In `status`, `Stage 2 (boot-ctxr)` must show a name, not `unknown`; `rescue set` must name a set; `Limine default entry` must end
in an entry number. A line that starts with `PROBLEM` names a file that Linux needs and that is gone, and makes `status` exit
with an error. On the `rescue set` line, `PROBLEM` means that a renewal was cut short: `rollback stage2` still works, with the set
before it. On the `Limine default entry` line it means that `default_entry` is there more than once; remove all but the first.
`installed kernel UKI: REMOVED` is normal: it means November's original image, which is gone on purpose.

Every file is written beside the old one, read back, and only then put in its place. If the tool stops, it says why, and
normally that nothing was written. Three common stops:

- `found 2`: another disk with Omarchy on it is plugged in. Unplug it.
- `could not mount`: a program is using that partition. Close it. An external disk that cannot be mounted is only skipped.
- `found 0`: the partition lacks `limine.conf`, `m1n1/boot.bin`, `vendorfw/` or every kernel image. `rollback stage2` still
  works without `boot.bin` or `vendorfw/`, as long as the rescue set is whole.

Do not use `check`, `apply`, `kernel`, `rollback all`, `default original`, `default aurora` or `default repair`. They belong to
November's layout and stop on today's. `stage2 NAME` is different: it writes a November Stage 2 at once, without asking.

After a rollback, change no kernel or loader package in Linux until its files match the restored set. The tool prints which
loader and tree that needs, and the boot page says how.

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

If the first two hashes are not a pair from that table, a renewal was cut short: use the two files in
`k114s-repair/configured.prev/` instead, or those in your `before-renewal-DATE/` copy in the repair folder. Always take both files from
the same folder.

## What it needs

| Where | Files | For |
| --- | --- | --- |
| repair folder in macOS | `k114s-repair`, `manifest.json`, and in `tools/` both `k114s_repair.py` and `k114s_esp_tool.py` | every command |
| | `promotion/` | `restore-repair` and `stage2 r3-gpu` |
| | `payload/` | the other `stage2` names |
| | `before-renewal-DATE/` | nothing in the tool. Your own copy of the rescue folders, for when both on the partition are damaged |
| EFI partition | `k114s-repair/configured/` | `rollback stage2`. Without this folder it restores the Stage 2 from before November's repair |
| | `k114s-repair/configured.prev/` | the spare: the set before that one, for `rollback stage2` while `configured/` is not whole. There since the first renewal |
| | the rest of `k114s-repair/` | `restore-repair` |

If the macOS folder is lost, its first four files come from this repository: [`macos/k114s-repair`](../macos/k114s-repair), the
two files in [`macos/tools/`](../macos/tools), and [`manifests/r2c.json`](../manifests/r2c.json) saved as `manifest.json`.
`promotion/` and `payload/` hold boot images that are not public.

## Keep it current

Nothing updates the tool in macOS by itself. After a change to it, or a new Stage 2:

1. In Linux, from a checkout of this repository, run `sudo python3 -B -I tools/k114s-repair-tool-install --check`, then the same
   without `--check`. It puts the tool on the EFI partition, and lists the loader and U-Boot of today's Stage 2 beside it in
   `k114s-repair/known-loaders.json`.
2. In macOS, copy the tool into the repair folder, and the rescue folders beside it (`configured`, and `configured.prev` if it is
   there). Each pair of hashes must show up twice, the same in both places. Then run `status`:

   ```sh
   sudo diskutil mount <EFI volume>
   sudo cp /Volumes/EFI/k114s-repair/promotion/k114s_repair.py tools/k114s_repair.py
   saved=before-renewal-$(date +%Y%m%d)
   sudo mkdir $saved && sudo cp -R /Volumes/EFI/k114s-repair/configured* $saved/
   shasum -a 256 /Volumes/EFI/k114s-repair/configured*/* $saved/*/*
   sudo diskutil unmount <EFI volume>
   sudo ./k114s-repair status
   ```

3. Only then renew the rescue set, in Linux: `sudo python3 -B -I tools/k114s-repair-tool-install --configured --check`, then
   the same without `--check`. It first puts a whole copy of the old set in `k114s-repair/configured.prev/`, and then copies the
   Stage 2 in use and its tree to `k114s-repair/configured/`. So a power cut at any moment leaves a set that `rollback stage2` can
   use; run the same command again to finish. It says `done` or `up to date` only when both folders hold a whole set. The
   order of these steps matters: `rollback stage2` restores only pairs listed in the tool's `CONFIGURED_SETS`, and an older tool
   does not know `configured.prev/`. When it meets a newer or a half-written pair it stops, and then there is no way back until
   step 2 is done.
4. In macOS once more: `sudo ./k114s-repair status` must name the new set on its `rescue set` line. Then put the new hashes in
   the [table](k114s-boot.md#stage-2).

Steps 1 and 3 write nothing when less than [95 MB](esp-space.md#the-limits) would stay free. The rescue tool in macOS needs only
about 5 MB of that for a rollback.

**Take a renewal back.** Keep the new tool in macOS until this is finished and checked: it is the only one that can use the spare
while the set itself is half-written. In Linux:

```sh
sudo sh -ec 'cd /boot/efi/k114s-repair
cp configured.prev/k114s.dtb configured.prev/boot-ctxr.bin configured/
sync
sha256sum configured/* configured.prev/*'
```

Both folders must show the same two hashes, a pair from the [table](k114s-boot.md#stage-2), and `sudo ./k114s-repair status` in
macOS must name that set. Only then may an older tool go back. If `configured.prev/` is not right either, copy both files from
`before-renewal-DATE/`.

The tool knows a Stage 2 by the exact sha256 of its loader and of its U-Boot. A new Stage 2 therefore needs a line in
`CONFIGURED_SETS`, and a new loader or U-Boot also one in `KNOWN_LOADERS` or `KNOWN_TRAILERS`, all in
`macos/tools/k114s_repair.py`.
