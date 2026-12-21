# Updates on the Edge channel

What keeps the K114s boot chain intact through package updates, and how that was tested.
Written 2026-11-14 for bundle r2.

## December 20, 2026 adoption

Agent-run on the live Mac while `r3u.spk-1` was Main. The [rollback](r3u-kernel.md) restored
`r3s.spk-1` Main and `r3r.spk-1` Backup and kept the desktop changes.

- **`omarchy-mac 0.2.14-4`** adopted. Patch `0004` was refreshed in PR #534 to apply to this release.
  `resolved.conf.pacnew` merged cleanly.
- **Stock Hyprland.** The custom `hyprland-m5` and `omarchy-hyprland-titlebars 1:0.7.4+m5-3` are retired in
  favour of the stock signed `omarchy/hyprland 0.57.2-24` and `omarchy/omarchy-hyprland-titlebars 0.7.4-13`.
  Both now follow the channel: they are no longer held, protected or kept out by `NoExtract`, and `rivals.list`
  no longer blocks `hyprland`. Rollback archives of the old packages are in
  `~/.local/state/k114s-recovery/hyprland-stock-switch/`. The `IgnorePkg` example further down is the
  historical (pre-retirement) shape.

### Boot-package follow-up (December 20)

**`limine-mkinitcpio-hook 1.41.0-3`** adopted live (`agent-run`) through the [guarded steps below](#limine-hook-overrides).
Archive SHA-256 `081ea6d539af0935f761dd75ee714bdc02d7b71be13bda6c09b9587f3fb7402a`. `NoUpgrade` and the merged 90 hooks
(`--not-mac`) were preserved, and the `.pacnew` was verified and archived. Both K114s UKIs were rebuilt with zero
`linux-aurora` UKI. P9 passed with 176.17 MB free. Stage 2 `8c26139f` and the EFI loaders were unchanged. `v2=1` and the
selfcheck passed, and 0 units failed. The rollback kit is in
`~/.local/state/k114s-recovery/limine-mkinitcpio-hook-1.41.0-3/`. The package stays held.

**`omarchy-dev` / `omarchy-settings-dev 4.6.0.r9538.g88171d0-1`** adopted (`agent-run`), up from `r9537.g622bf39-1`.

**`limine-snapper-sync 1.33.2-1`** adopted live (`agent-run`) as a standalone transaction, without
`allow-coupled-update`. Archive SHA-256 `52d50d0e08a6b78b16b5602d574ba444f34c26316bc14ee73aa8fc253fa9505e`. The signed
rollback kit is in `~/.local/state/k114s-recovery/limine-snapper-sync-1.33.2/`. It stays in `holds.list`. The FD 200
guard, the 85% limit and the `single, pre, post` exclusions were preserved. All 8 boot hashes were unchanged, the
watcher is active and 0 units failed.

**Wave 3A qualification** (`replica/emulator`, no live change). The other three boot packages stay held:

| Package | Verdict | SHA-256 | Why |
| --- | --- | --- | --- |
| `omarchy-mac-boot 20261219-1` | `KEEP_HELD` | `3bea0f7560936f76eb4805b13f5cf0301827325aebdc8c29c152e2b16e370ddc` | Rebuilds both K114s UKIs at once. The cmdline migration adds 2 new and 6 duplicate options. Hook 98 removes `x-systemd.growfs` (0 slack). Must qualify through Backup first. |
| `limine-mkinitcpio-hook 1.41.0-3` | Adopted live later on December 20, still held | `081ea6d539af0935f761dd75ee714bdc02d7b71be13bda6c09b9587f3fb7402a` | Overwrote the package-owned local `--not-mac` override in the replica and built `linux-aurora`. [Protect and refresh both hooks](#limine-hook-overrides) before retrying. |
| `limine 12.12.0-1` | `KEEP_HELD` | `4d664724f3f465fe9cc38b778e716eb553822ebdedb87d5b82d56dd2a0e0a4d5` | Hook 81 replaces the shared primary loader. The one-shot durability proof predates the installed `12.11.3-1`. Needs the owner physically present, a fresh durability measurement and an external keyboard recovery net before chainloading. |

**Migrating an existing `hyprland-m5` install.** Save rollback archives of the old packages. On older installs
with the r3 guards, run `k114s-tooling-install --refresh` **before the swap** to refresh `protected.list`,
`rivals.list` and `noextract.list`. The refresh preserves `holds.list`. Remove `hyprland-m5` and
`omarchy-hyprland-titlebars` from that list if present, run `apply-holds`, and check that `pacman-conf NoExtract`
no longer lists `usr/lib/omarchy-hyprland-titlebars/titlebars.so`. Then switch to stock `hyprland` and
`omarchy-hyprland-titlebars` together.

### Limine hook overrides

For an existing two-kernel K114s setup, keep `limine-mkinitcpio-hook` held. Before any trial of a new version (`1.41.0-3` was
adopted this way on December 20), save the two local hooks and check that `/usr/local/lib/omarchy-k114s/k114s-uki-install`
is executable. It selects only `linux-k114s` and `linux-k114s-r3b`.

1. On r2c, update and run the installed `apply-holds`. On r3, run `k114s-tooling-install --refresh`.
   Both write `NoUpgrade = etc/pacman.d/hooks/90-mkinitcpio-install.hook` in the managed block.
   Verify that `pacman-conf NoUpgrade` lists this path alongside `usr/local/lib/omarchy-j714s/update-boot-ctxr`.
2. Install the [generic hook](../linux/90-mkinitcpio-install.hook) and [Apple hook](../linux/90-mkinitcpio-apple-install.hook)
   under their original names in `/etc/pacman.d/hooks/` (mode `0644`). The guard installer does not copy these
   overrides. Only the generic file is package-owned here. Keep its `limine-apple-gate --not-mac` action.
   The local Apple hook shadows the package's `/usr/share/libalpm/hooks/` copy and calls `k114s-uki-install`.
3. Check both files against the templates after the trial. Review the generic hook's `.pacnew` for trigger
   changes and keep the local actions. For rollback, restore the saved pair with the old package.

Both local hooks retain `modules.builtin`, the device tree and hardware ID paths, and the `mkinitcpio`
package triggers. The verified archive adds these seven paths for install, upgrade and removal.

```ini
Target = usr/lib/systemd/systemd-udevd
Target = usr/bin/mdadm
Target = usr/bin/pdata_tools
Target = usr/lib/libcryptsetup.so
Target = usr/lib/libp11-kit.so
Target = usr/lib/libpcsclite.so
Target = usr/lib/modprobe.d/
```

## December 14, 2026 adoption

Owner-approved after the 2026-12-14 two-provider review (agent-run on the live Mac, `r3o.spk-1` Main):

- **`omarchy-mac 0.2.14-1`** (held; installed by name). Its new `91-omarchy-mac-notch-initramfs.hook` runs
  `omarchy-mac-boot-update` (re-derives the Limine command line, rebuilds UKIs and redeploys Limine) when it retires
  `/usr/lib/modprobe.d/asahi-notch.conf`. K114s kernels have no `show_notch` and keep `appledrm` out of the initramfs,
  so `/etc/pacman.conf` now carries `NoExtract = usr/share/libalpm/hooks/91-omarchy-mac-notch-initramfs.hook` (outside
  the managed holds block). Patch `0004` applied (offset only) and was refreshed with its base; all 9 patches in place;
  P9 holds; 0 failed units.
- **`aurora-audio 4.1.aurora5-1` + `alsa-ucm-conf-aurora 10.aurora5-1`** (held pair, upgraded together). The new
  universal `aop_audio.conf` is not used on this Mac: the locally owned long-name UCM files
  (`MacBook Pro Microphones.conf`, `MacBook Pro K114.conf`) take precedence. Speaker gate `v2=1`, self-check
  (voicing, graph, mic) pass, one speaker sink and one microphone source. Roll back with the `aurora4-1` archives in
  the pacman cache.
- **`speakerguardd-v2 1.0.0alpha.2-27`** (signed `alarm-aurora` `testing-20261214.3`, signature checked in an isolated
  GnuPG home against the archived Aurora key `A33623FB30665BEFAA0FFB6DE35EC749219B20F7`, plus `SHA256SUMS`). It
  replaces the local Dec 9 build of `-24`; our `patches/speakerguardd-v2/0001` is upstream (`6a64b6c`). Wiring
  `cbba18ec53f0a442`, raw-PCM rule `hw:AppleK114,1`/`,2`. `aurora-speaker-upgrade` stays at `0.1-17` (`0.1-0.43`
  sorts lower and its files are byte-identical). The 8 PipeWire holds are unchanged.
- **Mesa** stays on Edge: `alarm-aurora` testing versions (`202612130948.*`) sort above every future Edge build.
- **Local fixes:** `sshd.service.d/20-omarchy-tailnet.conf` adds `ExecStartPre=-/usr/bin/timeout 30 /usr/bin/tailscale
  wait` (tailscaled signals ready ~6 s before the tailnet address exists, so sshd failed to bind twice per boot);
  `bluetooth.service.d/20-k114s-noplugin.conf` runs `bluetoothd --noplugin=hfp,bap` (BlueZ's own Hands-Free unit took
  RFCOMM channel 7 from WirePlumber's, and LE Audio needs ISO sockets this kernel lacks; A2DP and the AirPods HFP
  microphone stay with WirePlumber); the installed `esp-space-guard` now fails closed (the repository version) with a
  95,000,000-byte minimum in `01-k114s-esp-space.hook`.

## December 2, 2026 adoption

The held package set can be updated selectively. Each transaction uses the signed
repository archives and retains the prior packages for rollback. The package
holds remained in place after this batch.

| Package | Result on K114s |
| --- | --- |
| `omarchy-mac 0.2.13-1` | Installed. The built-in panel ran at 3024 × 1986 and 120 Hz with Quickshell running and Hyprland reporting no configuration errors. mpv used `gpu-next` and Apple Video Decoder hardware decoding for ordinary H.264 and High 10. fprintd listed the existing enrollment. The speaker-safety service stayed inactive and the speaker readiness check found no output path. |
| `mesa-aurora` and `vulkan-aurora` 20261201 (`a47a8a6766b`) | Installed together. Zink rendered on the Apple M5 Pro and returned the expected pixel, and Vulkan passed an upload and download. |
| `omarchy-steam-fex 1.0.0-5` | Installed with `fex-emu-steam`, `aurora-userpages`, and the matching guest Mesa package. The guest Mesa overlay mounted, and both a native subprocess and a FEX guest reported 4096-byte pages. |
| `aurora-scripts 20261023-5` | Installed. The signed archive changed `asahi-fwupdate` and left the installed initramfs inputs byte-identical. A scoped transaction avoided rebuilding the UKIs from the same inputs. P9 and the boot-file hashes matched before and after. |
| `libva-v4l2_request-avd 1.3.r11.r169.gc653eaa-2` | Deferred from the first batch by a file ownership conflict with the held firmware package. Installed on December 3 with the official firmware packages (below). |
| `asahi-fwextract` | Skipped. The newer `aurora-fwextract 0.9.2-2` already replaces it. |

Omarchy Mac’s approved migration retired the Asahi Alarm repository and its
signing key. The old repository configuration, keyring package and public key
were saved for rollback. A forced database refresh passed. The other repository
entries and trusted keys matched the prior state.

The official VA-API archive hardware-decoded H.264 High 10 in mpv when
`LIBVA_V4L2_H264_HIGH10=ffmpeg` was explicitly set. The setting may replace the
local autodetection patch once the alias ownership conflict is resolved. The
[upstream VA-API repo](https://github.com/omacom/libva-v4l2_request) documents
that compatibility mode.

The `omarchy-mac-boot 20261202-1` Backup trial booted successfully and
returned automatically to Main. An unrelated package transaction ran during
the trial, which invalidated the promotion window. The rollback verified the
previous `20261129-3` package and both original UKIs. The retry on Edge
r8805 passed its Backup trial and subsequent ordinary Main boot, and the
system kept the signed `20261202-1` package.

Aura `1.0.0b17.r20261202-2` passed a one-shot Stage 2 test and the ordinary
Main boot after promotion. The signed package was installed with the existing
K114s camera row in the local Stage 2 override.

U-Boot `2026.07.aurora12-1` booted successfully as the one-shot Stage 2
trailer while `aurora9-1` remained installed. The first ordinary return
boot still ran `aurora9` and reported a Plymouth core dump. Its failure
record was retained. One independently reviewed ordinary recheck passed,
and the promotion consumed its scoped package permit once. The installed
archive and promoted Stage 2 passed the next ordinary boot.

Limine `12.11.3-1` passed a chainload trial after a fresh measurement
confirmed that aurora12 and the previous loader durably consume the
one-shot request. The trial returned to the original loader. The temporary
entry, alternate loader and temporary P9 menu variant were removed and
verified before deployment. The signed upgrade then passed its ordinary
Main boot, and the previous signed loader was retained for recovery.

The installed Omarchy signing keyring matched the official signed archive.
After the notch overlay was retired, the stock eDP bar was verified at
3024 × 1986 and 120 Hz. Two inactive SDDM files, one retired environment
file and five disabled trial units were archived and removed. Greetd
remained active.

The EDR cap trial aborted before its brightness probe when the early
service ran twice during the same boot. Recovery verified the exact
1200-nit configuration file and removed the trial units. The display
remained in SDR Display P3 at 120 Hz, with no new DCP or appledrm error
fingerprints. The read-only module parameter had already loaded at 0
on that boot. The restored file applies when the module next loads.

The macboot trial kit review tracks reboot acknowledgement binding in
[#465](https://github.com/chrisohearn/omarchy-m5p-oled/issues/465) and the
remaining observations in [#466](https://github.com/chrisohearn/omarchy-m5p-oled/issues/466).

### Official firmware packages (December 3)

The local firmware build `omarchy-aurora-firmware 20261014.j714s14-1` and the
local AVD driver `-2.2` were replaced by five signed Omarchy packages:

| Package | Version |
| --- | --- |
| `omarchy-aurora-firmware` | `20261014-8` |
| `avd-fw` | `0.2.aurora4-1` |
| `libva-v4l2_request-avd` | `1.3.r11.r169.gc653eaa-2` |
| `aurora-audio` | `4.1.aurora4-1` |
| `alsa-ucm-conf-aurora` | `10.aurora4-1` |

The package names did not change, so the existing holds stayed byte-identical.
Before installation, a Backup one-shot trial booted a Btrfs copy of the root with
the new packages. The trial and the promoted Main boot each passed the following
checks:

- Both early firmware services finished before the switch to the real root.
- Wi-Fi associated and AOP loaded.
- H.264 8-bit and High 10 decoded through VA-API against the earlier baseline.
- The microphone sources and fingerprint enrollment matched the earlier baseline.
- P9 passed, the speakers stayed disabled, and QSPI stayed read-only.

The trial took three attempts. Two were stopped by their own checks:

1. **Build stage.** The trial image was built inside a container. Omarchy's platform
   detector therefore reported generic `aarch64`, so the initramfs left out the early
   firmware hooks. The fix is the detector's image-target manifest, which declares
   `aarch64-apple` in the copied root only.
2. **Trial boot.** Limine passes an entry's `cmdline` to the UKI, and that overrode
   the UKI's embedded root selector, so the trial booted the ordinary root. The fix
   was two-part. The trial menu now gives the Backup entry the same root selector as
   the UKI. A check in the trial initramfs also refuses any other root before the
   switch.

The package-log guard now records a persistent filesystem and subvolume identity,
because the runtime Btrfs device number changes on every reboot.

High 10 decoding through FFmpeg still needs `LIBVA_V4L2_H264_HIGH10=ffmpeg`.
The setting is kept as an `environment.d` drop-in until the packaged driver
detects the FFmpeg convention itself
([omacom/libva-v4l2_request#25](https://github.com/omacom/libva-v4l2_request/issues/25)).

## The situation

The installed image (betizzel/omarchy-m5 release 3) already uses Omarchy's Edge repositories. It
pins the packages its set built itself, in one line of `/etc/pacman.conf`:

```
IgnorePkg = aurora-sep aurora-speaker-upgrade hyprland-m5 libfprint-aurora linux-aurora m1n1-aurora
            mesa-aurora omarchy omarchy-aurora-firmware omarchy-mac omarchy-mac-boot omarchy-settings
            speakerguardd-v2 uboot-aurora vulkan-aurora
```

As of the 2026-11-14 baseline, Edge's packages of those names were older or generic builds with no M5 Pro
support. Read from the image on that date, Edge offers `linux-aurora 7.2.11.aurora16-1` against the installed
`7.3.0.aurora17.v272-4`, and likewise older `m1n1-aurora`, `uboot-aurora`, Mesa, firmware and
Omarchy builds. Without the pins a downgrade-capable upgrade installs them.

Three things can remove or bypass the pins:

1. **A channel refresh.** `omarchy-refresh-pacman` copies a template over `/etc/pacman.conf`
   (no `IgnorePkg` line), runs the user hook `pre-refresh-pacman`, then
   `pacman -Syyuu --noconfirm`. Channel changes and `omarchy reinstall` go through it.
2. **A named install or a removal.** pacman asks "is in IgnorePkg. Install anyway? [Y/n]" and
   `--noconfirm` answers yes; `IgnorePkg` never covers removals.
3. **The channel switch itself.** After the refresh it installs `omarchy-dev` and
   `omarchy-settings-dev`, which conflict with and remove `omarchy` and `omarchy-settings`.
   Different names, so no hold applies.

Separately, Omarchy's last update step (`update-verify`, from `omarchy-mac-boot`) compares the
kernel file with its package. The repair replaces that file, so the check fails on every update
and tells the user not to reboot.

## What bundle r2 installs (`linux/linux-persist.sh`, run once in Linux)

| Piece | Effect |
| --- | --- |
| `holds.list` + `apply-holds` | Records the image's own pinned set (read with `pacman-conf` before anything can drop it) plus the K114s boot stack, and writes it back as one managed block. The `pre-refresh-pacman` user hook calls it, so a refresh keeps the whole set, not three names |
| `00-k114s-hold-guard.hook` + `hold-guard` | A pacman pre-transaction hook in `/etc/pacman.d/hooks/`, which the template does not touch. It stops any transaction that installs, upgrades or removes `linux-aurora`, `m1n1-aurora`, `uboot-aurora`, `omarchy-aurora-firmware`, `omarchy-mac-boot` or `limine-mkinitcpio-hook`, or removes `omarchy` or `omarchy-settings`. pacman runs it before changing anything. A marker file lets a deliberate change through |
| `/etc/omarchy-mac-boot/owner-boot-chain` | Upstream's own declaration for a Mac whose owner builds part of the boot chain: a failed boot check becomes a warning, the update finishes, and the automatic rebuild after a snapshot restore is skipped |
| explicit install reasons | The boot-chain packages are marked explicitly installed, so `omarchy update`'s orphan cleanup never removes them |
| `k114s-booted-esp` | The Stage 2 hook and the persist script refuse to write to an ESP this boot did not come from (betizzel release 4's identity test) |
| `k114s-edge-check` | Read-only: solves the pending upgrade in a private copy of the package database and reports whether any held package would change |
| a record | Package list and boot-file checksums as they were before the script changed anything |

`--undo` reverses every step.

## Tests

**Fake root** (`tests/linux/`, on a Linux host, 2026-11-14): 79 tests of the persist script,
hold list, guard, declaration, install reasons, record, undo and refusals; 18 tests of the
Stage 2 hook against the image's real `boot.bin`.

**Replica** (`tests/macos/`, 2026-11-14): 85 tests of the macOS apply/rollback tool against the
image's ESP files, including applying r2 on top of r1.

**Inside a copy of the installed image** (`tests/isolation/edge-iso.sh`, 2026-11-14): the image's
`root.img` and `boot.img` and a FAT ESP built by the macOS tool, mounted on an x86 host and
entered with user-mode emulation, with real pacman against the live Edge repositories.

| Step | Result |
| --- | --- |
| Omarchy's boot check before persist | passes |
| persist, then undo | undo is exact: `pacman.conf`, kernel files, hook script, hook folder and install reasons as before |
| Omarchy's boot check after persist, without the declaration | fails: the kernel file "does not match the package mtree" |
| `update-verify` after persist, with the declaration | warns that the owner manages the boot chain; finishes with status 0 |
| `k114s-edge-check` | 40 packages would change; none held; no package changed by the check |
| `pacman -Syu` (what `omarchy update` runs) | status 0; 40 packages upgraded; the fifteen held packages unchanged; Stage 2, kernel file and boot menu unchanged |
| Channel refresh: template over `pacman.conf`, the user hook, `pacman -Syyuu` | the template has no `IgnorePkg`; the hook restores all fifteen; pacman ignores eight downgrades (kernel, loader, U-Boot, Mesa, Vulkan, firmware, Omarchy, Omarchy settings); 0 packages changed |
| The same upgrade with every hold removed | the guard stops it; status 1; 0 packages changed |
| A named reinstall of `linux-aurora`, a forced removal of `uboot-aurora` | pacman accepts each despite `IgnorePkg`; the guard stops both; 0 packages changed |
| The channel switch's package swap | the guard stops it; `omarchy` and `omarchy-settings` unchanged |
| A deliberate loader-package change with the marker file | goes through; the Stage 2 hook rebuilds the K114s file: same loader, exactly one device tree (`apple,k114s`, the pinned one), the package's new U-Boot |

## What this does not show

- **Nothing here ran on a K114s.** The isolation run used emulation, with pacman's download
  sandbox turned off because emulation has no Landlock.
- It ran the package transaction and the boot check. It did not run the rest of `omarchy update`:
  the snapshot, the migrations, the orphan step, or anything that needs a desktop session.
- **Switching the desktop to Edge's `omarchy-dev` is untested.** Forced through in the image copy,
  the swap stopped in another package hook that needs a running session, so there is no result
  either way. r2 therefore stops the switch; lifting that needs a run on hardware.
- The kernel is still a file placed under a package-owned path. The proper fix is a K114s kernel
  package, after which the boot-chain declaration can go.

## Still open

| Gap | State |
| --- | --- |
| Kernel as a real package with the K114s tree | planned with the next kernel candidate |
| A recovery set from one moment (root snapshot, `/boot`, ESP, package archives) | r2 records state and the macOS tool keeps a checked copy of the ESP boot files; archives of the held packages are not kept yet |
| Edge desktop swap (`omarchy-dev`) | needs a hardware run; stopped by the guard until then |
| The loader's ESP name on a K114s | read `/proc/device-tree/chosen/asahi,efi-system-partition` at the next boot; if absent the check passes without checking |
