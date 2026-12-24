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
| `rescue-set NAME FOLDER` | [takes a renewal of the rescue set back](#take-back). `FOLDER` is the one that holds your copy of `configured`, not `configured` itself |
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
have not been tried on the Mac. First look, which changes nothing:

```sh
sudo diskutil mount <EFI volume>
cd /Volumes/EFI
shasum -a 256 k114s-repair/configured/*
```

Go on only if both hashes are one pair from the [table](k114s-boot.md#stage-2). If they are not, a renewal was cut short: look at
`k114s-repair/configured.prev/` in the same way, then at `before-renewal-DATE/configured/` in the repair folder, and use the first
folder with a whole pair in both `cp` lines. The first line cancels an armed trial, and the last but one must show the same two
hashes:

```sh
sudo sed -i '' 1s/armed/spent/ aura-try
sudo cp k114s-repair/configured/k114s.dtb k114s-repair/k114s.dtb
sudo cp k114s-repair/configured/boot-ctxr.bin m1n1/boot-ctxr.bin
shasum -a 256 k114s-repair/k114s.dtb m1n1/boot-ctxr.bin
cd / && sudo diskutil unmount <EFI volume>
```

## What it needs

| Where | Files | For |
| --- | --- | --- |
| repair folder in macOS | `k114s-repair`, `manifest.json`, and in `tools/` both `k114s_repair.py` and `k114s_esp_tool.py` | every command |
| | `promotion/` | `restore-repair` and `stage2 r3-gpu` |
| | `payload/` | the other `stage2` names |
| | `before-renewal-DATE/` | nothing in the tool. Your own copy of the rescue folders, to [take a renewal back](#take-back) |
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
   there). Then run `status`. `SHA256` is the one that step 1 printed for the tool; without that file the old tool stays:

   ```sh
   sudo diskutil mount <EFI volume>
   sudo cp /Volumes/EFI/k114s-repair/promotion/k114s_repair.py tools/k114s_repair.py.new
   shasum -a 256 tools/k114s_repair.py.new | grep SHA256 && sudo mv tools/k114s_repair.py.new tools/k114s_repair.py
   sudo mkdir before-renewal-DATE && sudo cp -R /Volumes/EFI/k114s-repair/configured* before-renewal-DATE/
   sudo diff -r /Volumes/EFI/k114s-repair/configured before-renewal-DATE/configured
   sudo diskutil unmount <EFI volume>
   sudo ./k114s-repair status
   ```

   `diff` must say nothing, and the `rescue set` line must name a set, without a `PROBLEM`; if not, go no further. Write that name
   down: it is the set your copy can bring back. If the copying was cut short, delete that `before-renewal` folder and do it again,
   but never after step 3.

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
about 5 MB of that for a rollback, and 10 MB for `rescue-set`.

<a id="take-back"></a>**Take a renewal back.** In macOS, with the name and the folder from step 2:

```sh
sudo ./k114s-repair rescue-set NAME before-renewal-DATE
```

It puts that set in both folders on the partition. First it looks for a whole copy of exactly that set, by the hashes in the tool:
in the two folders, then in `before-renewal-DATE/configured/`. Without one it writes nothing. A folder with a whole set is never
touched before the other one is right, so this also works after a renewal that was cut short. If it is cut short itself, run it
again.

Then run the same command once more. It reads both folders from the disk again, and must say `already in place, nothing written`.
`sudo ./k114s-repair status` must name the set too. Only then may an older tool go back: it cannot use the spare, and refuses a
half-written set. Never copy one of the folders over the other by hand. A half-written spare over a whole set leaves neither.

The tool knows a Stage 2 by the exact sha256 of its loader and of its U-Boot. A new Stage 2 therefore needs a line in
`CONFIGURED_SETS`, and a new loader or U-Boot also one in `KNOWN_LOADERS` or `KNOWN_TRAILERS`, all in
`macos/tools/k114s_repair.py`.
