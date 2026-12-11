# Platform audit: first boot, startup disk, snapshots, factory reset

Issues #63, #64, #68 and #69 (Omarchy Apple Silicon parity map, 2026-11-15). The original audit used
read-only commands on the running K114s (agent-run, 2026-11-15), some of them through
`sudo cat`, `sudo ls`, `sudo du`, `sudo lsinitcpio` and the verifier below run as root. Nothing was
written to the machine, no mount was made, nothing was started, enabled or rebooted. Evidence
labels: **agent-run**, **owner-observed**, **upstream-reported**, **replica** (a software test
against a fixture), **inferred** (read from code or state, not seen happening).

Versions read: `omarchy-mac` 0.2.3-2, `omarchy-mac-boot` 20261104-1, `aurora-bless` 0.4.4.aurora2-1,
`limine` 12.9.6-1, `limine-snapper-sync` 1.32.1-2, `snapper` 0.13.2-2, `omarchy-dev`
4.0.0.r7859.g9ac0883-1, kernel 7.3.0-17.v272-4.

## Summary

| Issue | Finding | Verdict |
| --- | --- | --- |
| #63 first boot | setup-system ran to its last line, first boot and owner provisioning both finished, no step failed. Two effects the baseline expects are not delivered on this Mac, none by a failure: Electron wrappers (the runtime has no helper), the Wi-Fi resume fix (the chip test cannot match the N1). | **verified** (agent-run with sudo reads 2026-11-15, 0 FAIL); the remaining WARN is the Electron wrapper steps, skipped because the runtime lacks `omarchy-cmd-electron-gl-wrap` and `omarchy-cmd-desktop-exec-repair` (an omacom runtime item). The `installer/` patch audit against upstream is still not done |
| #64 startup disk | `aurora-bless` needs `/dev/mtd/by-name/nvram`. The booted tree has no flash node and no `nvram` alias; the K114s ADT has the NVRAM region, identical to the J775D's. Not the J714s or K116s: neither carries the node in this kernel base. | cause **found**; node **drafted, not built**; the write test is **blocked on the owner** |
| #68 snapshots | Limine has **no** snapshot entry, so no Snapshots boot is possible today. Each would cost a 75.7 MiB UKI; the ESP has 111 MB free after the r3a promotion (the repair image is gone) and 167.5 MB is needed (one k114s UKI plus the guard). `LIMIT_USAGE_PERCENT=85` is what refuses them. | a Snapshots boot is **not safe to enable** here; keep the limit at 85 |
| #69 factory reset | `@factory` exists. Traced `omarchy-mac-boot`'s `factory-reset.sh` and `provision.sh` against the Stage B dual-slot K114s layout: `omarchy-mac-kernel` selects held stock `linux-aurora` (not `linux-k114s*`), `reset_limine_menu` drops all existing Limine entries (Main, Backup, repair), `rebuild_factory_boot` rebuilds release-3 `linux-aurora` without K114s guards, and the root swap drops all K114s kernels, holds, hooks, `speakerguardd-v2` provisioning, and patches while leaving Stage-B Stage 2/DTB on the ESP. | **Patch `0005` gate present** in `/usr/bin/omarchy-system-factory-reset` on `omarchy-mac` (read-only, 2026-11-20); **patch `0010` menu suppression built and replica-tested offline** (pending `omarchy-patches-install` on `omarchy-mac`). Real reset remains unqualified. |

## First boot: omarchy-mac-setup-system and -setup-user (#63)

### Where they run

`omarchy-lifecycle-dispatch setup-system` (root, on every install, hardware rerun and image first
boot, with `image-first-boot` meaning no network) execs `/usr/bin/omarchy-mac-setup-system`.
`setup-user` runs as the user at the end of user finalization and again in first run, and
`post-install <browser|steam>` reruns `omarchy-mac-setup-user` after a browser install. All of it
exits at once unless `omarchy-hw-apple-silicon` passes.

### Every effect, and what this Mac shows

`tests/hardware/omarchy-mac-setup-verify.sh` checks each row (root for the ones marked R).

| Script | Effect it should leave | This Mac (agent-run, root, read-only) |
| --- | --- | --- |
| setup-system | `options brcmfmac feature_disable=0x82000` removed from `/etc/modprobe.d/brcmfmac.conf`; migration marker `1789172112-initramfs-pending` written only if it removed it | no quirk line; file absent; marker absent |
| setup-system | `/etc/mpv/mpv.conf`: an unedited copy of the earlier omarchy-mac default (sha256 `9e186dd8...`) is replaced by the current default (`hwdec=vaapi-copy`, `vo=gpu`, `gpu-sw=yes`) | **OK (updated 2026-11-15, #30)**: the file now equals the Apple default (`hwdec=vaapi-copy`, `gpu-sw=yes`; cmp-identical, agent-run). The earlier WARN (the file was `omarchy-settings-dev`'s, `hwdec=auto-safe`) is outdated. mpv still decodes in software here until the decoder is on a tree |
| setup-system | `omarchy-wifi-resume-fix.service` enabled plus marker `/var/lib/omarchy-mac/wifi-configured`, only where `wifi-supported` passes | unit disabled, no marker. `wifi-supported` matches Broadcom IDs `14e4:4425/4433/4434`; the N1 is `106b:1902`, so it can never pass here. Harmless: the unit's `ExecCondition` is the same test, and suspend is blocked anyway (docs/r3-sleep-lid.md) |
| setup-system | `speakersafetyd.service` preset applied once, marker `/var/lib/omarchy-mac/speaker-safety-configured` | marker present, unit `enabled`, state `inactive`: a local drop-in (`90-k114s.conf`) requires `/usr/share/speakersafetyd/apple/k114.conf`, which does not exist. Intended; the speakers stay muted until protection data exists (docs/r3-audio-protection.md). Nothing here changes that |
| setup-system | `wifi.backend=iwd` in NetworkManager (package file `20-omarchy-mac-wifi.conf`), iwd reads `/etc/iwd` then the omarchy-mac default (6 GHz joins off) | backend is iwd. iwd's environment points at `/usr/lib/omarchy-aurora/iwd-n1` instead: `omarchy-aurora-firmware`'s `30-aurora-n1-6ghz.conf` replaces the list on purpose (N1, 6 GHz on). INFO. 6 GHz is untried here (docs/matrix.md). The omarchy-mac 0.0 default is moot on this image; the radio offers 59 6 GHz channels and a join needs a 6 GHz AP ([docs/wifi-n1.md](wifi-n1.md), PR #96; #58) |
| setup-system (R) | `wifi-iwd-profiles`: one iwd profile per saved NetworkManager WPA network | 1 iwd profile, 1 saved connection (R; names not read) |
| setup-system | `omarchy-cmd-electron-gl-wrap` wrappers in `/usr/local/bin` for Chromium, 1Password and Cursor, when installed | **WARN**: the runtime has no such helper, so the install log says "Skipping Electron launchers". Chromium 157 is installed and has no wrapper; that only matters where the GPU has no render node. Same for setup-user's desktop-entry repair |
| setup-system | Steam FEX launcher where Steam is installed (online only) | Steam not installed: N/A. Feasibility is documented ([steam-fex-muvm.md](steam-fex-muvm.md)): unsupported until the owner trial (#29) |
| setup-system | its last output (`systemctl cat`, `NetworkManager --print-config`, `appledrm` options) | in `/var/log/omarchy-install.log` (world-readable): present, then "Completed: platform-setup.sh" |
| first boot | `pending` gone, no `last-error`, keyring recorded, `/var/log/omarchy-mac-first-boot.log` ends in `committed` | all true (R for the log: 83 lines, no failure). `mac-first-boot/deferred-steps` is left behind: the encryption conversion token |
| owner provisioning | `/var/log/omarchy-provision-owner.log` ends in "first-boot setup complete" | true (R). Two lines match fail/error: unit text `Restart=on-failure` and one `cat: write error: Broken pipe`; the rest is mise's offline "no versions found" noise |
| package files | omarchy-mac, omarchy-mac-boot, aurora-bless | `pacman -Qkk`: 99, 127 and 8 files, 0 altered |
| setup-user | `--disable-features=AcceleratedVideoDecoder` in each Chromium-family `*-flags.conf` | present in `chromium-flags.conf` |
| setup-user | `omarchy-asahi-mic.service` linked into the user's `graphical-session.target.wants`, marker `mac-microphone-configured` | both present, unit active |
| setup-user | `omarchy-audio-watchdog.service` (package-wanted by the graphical session) | active |

Result of the run: `0 FAIL`, with the four WARN/INFO lines above. The only item that was not run is
`--mount-factory` (it mounts the btrfs top level, read only, and is for the owner; see #69).

### Running it again

```bash
tests/hardware/omarchy-mac-setup-verify.sh          # no root; per-user units too
sudo tests/hardware/omarchy-mac-setup-verify.sh     # adds the log tails and the iwd profile count
```

Read only. Output is counts and verdicts; log tails have UUIDs, hex and MACs masked. Test:
`tests/hardware/test-setup-verify.sh` (12 checks against a fixture root; a good fixture passes and
each effect turns into a FAIL when removed). The "earlier mpv default" branch cannot be built in a
fixture (it hashes a file this repository does not hold), so that one line is untested.

### Not done in this pass

The `installer/` patches were not re-audited against `omacom/omarchy-mac-installer` or betizzel
release 4. This Mac's own first boot is evidence that the installed image path works; it does not
audit the patches.

## Startup disk selection: aurora-bless (#64)

### What it expects (agent-run, from the binary and its help)

- Default device `/dev/mtd/by-name/nvram` (`-d/--device` overrides it). The string is in the
  binary beside `apple-nvram/src/mtd.rs`, `v1v2.rs` and `v3.rs`.
- To list or choose volumes it also reads the GPT of `/dev/nvme0n1`.
- Modes: `--get-boot`, `--set-boot NAME|INDEX`, `--set-boot-macos`, `--next` (next boot only),
  `--clear-next`, `--list-volumes`. A write fails with "Failed to save new nvram contents".
- Run without root it stops at "Failed to collect boot candidates, try running with sudo?"
  (agent-run). It was not run as root: even `--get-boot` first reads the disk and then the NVRAM.

### What the booted tree has (agent-run)

| Check | Result |
| --- | --- |
| `/proc/mtd` | three entries only: `aura_stage1.log`, `aura_stage2.log` and `adt` (type `ram`, from the loader). No `nvram` |
| `/dev/mtd/by-name/` | `adt`, `aura_stage1.log`, `aura_stage2.log` |
| `/proc/device-tree/aliases` | `atcphy1 atcphy2 bluetooth0 gpu serial0 wifi0`. No `nvram` alias |
| `/proc/device-tree/soc@200000000/spi@505118000` | present, compatible `apple,t6050-qspi`, `apple,t8140-qspi`, **`status = "disabled"`**, no `flash@0` child |
| `/proc/device-tree/chosen` | no `nvram-bank-count` or `nvram-bank-size` (the loader fills them only where the alias exists) |
| kernel config | `CONFIG_SPI_APPLE_QSPI=m`, `CONFIG_MTD_SPI_NOR=y`, `CONFIG_MTD_OF_PARTS=y`, `CONFIG_MTD_PARTITIONED_MASTER` not set. The module `spi-apple-qspi.ko` ships |

### What the K114s ADT has (agent-run, a copy of the `adt` partition read with `sudo cat`, kept outside the repository)

`/arm-io/qspi` (`qspi,qspimc`, register block `0x305118000`, chip select 0) has a child `spinor`
(`nor-flash,spi`) with a child `anvram` (`nvram,nor`): `reg = <0x700000 0xc0000>`, 12 banks of
64 KiB (`nvram-bank-count 12`, `nvram-bank-size 0x10000`), board-id 0x14, `nvram-raw 1`. That is
the same region and size the K116s-base tree uses for the J775D. The NVRAM payload was not read.

### What the other trees carry (agent-run, kernel tree `aurora-silicon/linux` at the K116s work copy)

Only `t6050-j775d.dts` has the node (alias `nvram`, `&qspi` enabled, `flash@0` `jedec,spi-nor`
at 25 MHz, single wire, partition `nvram@700000` `status = "disabled"` for the loader to fill). Its
comment says the controller's T8140 policy "admits programs and erases only inside this partition".
`t6050-j714s.dts`, `t6050-j716s.dts`, `t6050-k114s.dts` and `t6050-k116s.dts` carry no
NVRAM node. The issue's premise that the J714s and K116s trees have one is not what this base
shows; the laptops of the M1/M2 generation get theirs from `spi1-nvram.dtsi`, the T6050 desktop from
the J775D file.

### Draft node (NOT built, NOT linted, NOT booted)

For `dts/t6050-k114s-*.dtsi` or a K114s overlay, copied from the J775D file:

```dts
/ {
	aliases {
		nvram = &nvram;
	};
};

&qspi {
	status = "okay";

	flash@0 {
		compatible = "jedec,spi-nor";
		reg = <0>;
		spi-max-frequency = <25000000>;
		spi-rx-bus-width = <1>;
		spi-tx-bus-width = <1>;

		partitions {
			compatible = "fixed-partitions";
			#address-cells = <1>;
			#size-cells = <1>;

			nvram: partition@700000 {
				label = "nvram";
				reg = <0x0 0x0>;	/* filled by the loader from ADT anvram */
				status = "disabled";
			};
		};
	};
};
```

Open questions before anyone builds it (none answerable offline):

1. Does the **Aura** loader fill the partition (`dt_set_nvram`) the way m1n1 does? The J775D
   comment names m1n1 only. If it does not, the partition stays empty and the node does nothing.
   **Answered 2026-11-15 (#64, agent-run strings):** the installed Stage 2 loader (`m1n1-aurora` 1.6.1.aurora24.v272-3) carries the `dt_set_nvram` fill-in for `/arm-io/qspi/spinor/anvram`. Still untested at boot.
2. The J775D file's `flash@0` has `reg = <0>`; its comment also says the flash is "spinor's CS0
   (second cell 0x19)". The K114s `function-spi_cs0` and `spinor` reg match, but nobody has
   booted a K114s tree with the controller on.
3. It exposes a writable window of the boot flash. docs/brightness-boot-stage.md already says this
   needs its own review. A wrong `--set-boot` write can need Recovery.

Verdict: the missing node is the cause (agent-run). Turning it on is a boot-affecting change for
the owner; it stays unbuilt here. Draft upstream report text is in the appendix.

## Snapshot boot entries (#68)

### State (agent-run, root read-only)

**Update 2026-11-15 (#68):** after the r3a promotion the ESP has 111 MB free and one k114s UKI plus the guard needs 167.5 MB. The repair image is gone, so the paragraph below on deleting it no longer applies. Snapshots 3 and 4 match the installed kernels; snapshot 1 does not. The `--boot-loader-menu` request may be ignored by Limine, and the owner trial is the test. The figures below are the 2026-11-14 baseline.

- `snapper` config `root`, two snapshots: #1 "K114s baseline image ... KEEP", #2 "BROKEN: mid Edge
  refresh 14:11, stock kernel, no holds: do not restore" (cleanup `number`, limit 5).
- `limine-snapper-sync` and `limine-snapper-watcher` active. `/etc/limine-snapper-sync.conf`:
  `LIMIT_USAGE_PERCENT=85`, `RESTORE_METHOD=replace`. `/etc/default/limine`: `ENABLE_UKI=yes`,
  `BOOT_ORDER="linux-aurora, *, *fallback, Snapshots"`.
- `/boot/efi/limine.conf` (the file this Mac reads): the repair entry block, then the Omarchy
  entry for `linux-aurora`. **No Snapshots section, no snapshot entry.**
  `limine_history/snapshots.json`: `lastSnapshotID 1`, `snapshotEntries []`. The journal for the
  sync service shows only start and stop lines.
- Both snapshot roots carry `usr/lib/modules/*/vmlinuz` and `pkgbase` `linux-aurora`, so a missing
  kernel is not what stops entries. #1 carries 7.3.0-17.v272-4 (the image's kernel); #2 carries
  7.2.11-16-1 (the stock kernel that broke the Mac). **The kernel on `/boot` is not the one in #1**:
  `pacman -Qkk linux-aurora` reports `vmlinuz` altered (sha256 and mtime), and `/boot/vmlinuz-linux-aurora`
  differs from snapshot #1's. This Mac boots a kernel of its own.
- The initramfs on `/boot` (listed with `lsinitcpio`) contains `omarchy-mac-snapshot-overlay`, its
  service and `overlay.ko`, so a snapshot root would get its tmpfs overlay (inferred from the unit;
  no snapshot has been booted).
  The snapshot-check hooks (04 and 99) and the Limine gate (05) are installed.

### What a Snapshots boot would use

A Limine snapshot entry (with `ENABLE_UKI=yes`) boots a UKI copy stored on the ESP per snapshot
(upstream-reported behaviour of limine-snapper-sync; not run here, the tool is a compiled program).
That UKI holds a kernel and an initramfs; it has **no device tree** (agent-run: sections of
`omarchy_linux-aurora.efi` are `.linux`, `.initrd`, `.cmdline`, `.osrel`, `.uname`, `.sbat` and
code, no `.dtb`). The device tree, Stage 2, U-Boot and the pinned K114s DTB live outside any
snapshot, on the ESP (`m1n1/`, `k114s-repair/`, `aurora/`); a snapshot boot reuses them. So the
Stage 2 and DTB do not move; what changes is the **kernel** (the image's, without this Mac's own
changes) and the **initramfs**.

### ESP budget (agent-run numbers, model by arithmetic)

ESP: 510,872 KiB; used 425,244 KiB (83.2 percent); free 85,628 KiB. Biggest users: `EFI/Linux`
187,604 KiB (two UKIs: 77,396 KiB and 109,204 KiB), `vendorfw` 110,232, `asahi` 88,144, `m1n1` 28,468.
The pacman guard `01-k114s-esp-space` needs 86,016 KiB (84 MiB) free, so **it already blocks every
package transaction by 388 KiB** (the same finding as docs/r3-integration.md; the free figure
there was 87.7 MB a day earlier).

| Snapshot UKIs of 77,396 KiB | Used | Free | At or under 85 percent | Pacman guard (86,016 KiB free) |
| --- | --- | --- | --- | --- |
| 0 | 83.2 % | 85,628 | yes | no (short by 388) |
| 1 | 98.4 % | 8,232 | **no** | no |
| 2 | 113.5 % | does not fit | no | no |

The 85 percent line leaves 8,997 KiB of headroom, so a single snapshot UKI exceeds it by about 68,400 KiB.
That is the most likely reason the sync has produced no entry (inferred, not proven: the tool was
not run). Holding one snapshot **and** the pacman guard needs 163,412 KiB free (2026-11-14 baseline; 167.5 MB on 2026-11-15 against 111 MB free).

### Is a Snapshots boot safe here?

**Not to enable.** Reasons, strongest first:

1. It cannot be had without breaking the ESP budget, and a full ESP is the 2026-11-14 incident's
   mechanism (a pruned snapshot UKI).
2. The entry would boot the image's kernel, not this Mac's; whether that kernel boots with the
   present Stage 2 and the pinned DTB has never been tried.
3. Snapshot #2 must never be offered: its kernel is the stock one that broke the Mac.
4. `omarchy-mac-snapshot-check` lets a restore through only from a snapshot booted from the Limine
   menu, which is the same dependency.

What holds today: the check hooks, the overlay unit and the gate are in place; `default_entry: 1`
is the kernel entry; `BOOT_ORDER` puts Snapshots last. Nothing offers a snapshot, so nothing can
boot one by mistake.

**`LIMIT_USAGE_PERCENT`: keep 85.** It is the thing refusing entries. Do not raise it: the
arithmetic above shows any value that admits one UKI (above 98.4) leaves 8 MiB free and breaks every
update. To make Snapshots usable, raise free space to about 167.5 MB, about 54 MiB more than the 111 MB free on 2026-11-15. That is an owner decision, not made here. Do not free it from
`vendorfw`: it holds `firmware.cpio`, `firmware.tar`, `manifest.txt` and a `u-boot` directory, the
Linux vendor-firmware bundle the initramfs uses (Wi-Fi, Bluetooth and others), not macOS data.
The repair image `omarchy_linux-aurora-k114s.efi` (109,204 KiB) has since come off the ESP in the r3a promotion (copies stay in the macOS bundle folder and on the Linux disk), which is where the 111 MB comes from.

### Replica or QEMU test

Not run. The replica route in this repository has no Limine-and-snapper layer; the check that
matters (the sync's decision under a full ESP) needs the compiled tool and a writable ESP, which
this pass may not touch. The arithmetic above is the model.

### Owner at the Mac (OWNER, writes and reboots; not run)

Only after the ESP has room. `systemctl reboot --boot-loader-menu` (checks that
`omarchy-mac-efi-vars` saved the variable) and one snapshot entry boot, with a forced power-off and
the default entry ready. Read first: `sudo cat /boot/efi/limine.conf`; `df /boot/efi`.

## Factory reset (#69)

### Factory reset menu entry (agent-run)

The 2026-11-15 audit recorded `Setup > Reset Computer` (`setup.reset`). On 2026-11-20, the installed
stock definition in `/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc` (`omarchy-settings-dev`)
used `Remove > Factory Reset` (`remove.factory-reset`). It checks that `/` is btrfs and calls
`omarchy-system-factory-reset` (owned by `omarchy-dev`). Without patch 0005's gate, the command
proceeds in this order:

1. mounts the btrfs top level (writable);
2. requires `@factory`, which **exists** here (subvolume 261, generation 17, so from the image's first boot);
3. asks the dispatcher whether the boot package owns the four reset operations (it does);
4. asks the owner to type `reset`;
5. masks `limine-snapper-sync`, clones `@factory`, scrubs identity and accounts, **edits
   `@factory` in place** (account scrub) and adds a temporary unlock key;
6. calls `reset-prepare`, `reset-verify`, swaps `@` for the clone, then `reset-commit`.

### What `omarchy-mac-boot` (`factory-reset.sh` and `provision.sh`) does against the K114s layout (inferred from upstream `omacom/omarchy-mac-pkgs` source; none of it run)

On the current Stage B dual-slot K114s layout (`linux-k114s-r3b` Main, `linux-k114s` Backup, held stock `linux-aurora`, configured Stage 2 `m1n1/boot-ctxr.bin` with Stage-B DTB `d7602874`, `speakerguardd-v2`, and 8 pinned PipeWire packages), the four `omarchy-lifecycle-dispatch` entrypoints (`reset-prepare`, `reset-verify`, `reset-commit`, `reset-rollback`) and post-reset provisioning (`provision-prepare`, `provision-commit`, `provision-verify`) behave as follows:

| Step / Function | Upstream behaviour (`factory-reset.sh` / `provision.sh`) | K114s consequence |
| --- | --- | --- |
| `omarchy-mac-kernel` & `factory_kernel_coherent` | Queries `pacman -Qq \| awk '/^linux-(asahi\|aurora)$/'` on the running root (`linux-aurora`, ignoring `linux-k114s-r3b` and `linux-k114s`) and requires `$next/usr/lib/modules/*/vmlinuz` for that package to be byte-identical to `/boot/vmlinuz-linux-aurora`. | In the 2026-11-15 baseline `/boot/vmlinuz-linux-aurora` differed from snapshot #1; on the Stage B layout `linux-aurora` is held and unbooted while Main and Backup boot `linux-k114s-r3b` / `linux-k114s`. `@factory` itself has not been mounted to compare (`--mount-factory` in the verifier answers it). If the two differ, `reset-prepare` refuses after setting up `/run/omarchy-mac-boot/reset`; if they ever matched, it would proceed with `linux-aurora` and drop both K114s kernels. |
| `backup_live_boot_files` | Copies `initramfs-*.img`, `grub`, `limine.conf`, `EFI/Linux`, `EFI/BOOT/BOOTAA64.EFI`, and `EFI/<machine-id>` dirs into `/run/omarchy-mac-boot/reset/boot` (tmpfs). | Copies the dual-slot K114s UKIs (`omarchy_linux-k114s-r3b.efi` and `omarchy_linux-k114s.efi`, ~160 MiB) and initramfs images into tmpfs; ESP still needs room during rebuild for a rebuilt `linux-aurora` UKI alongside existing ESP files. |
| `stage_reset_unlock` (encrypted Macs) | On encrypted Macs, copies live `/etc/crypttab` and `/etc/default/grub` into `$next`, removes `x-systemd.growfs` from `/` in `$next/etc/fstab`, and writes `rd.luks.key=` into `$next/etc/default/grub`. (Only unencrypted Macs retain `@factory`'s `/etc/default/grub`.) | Keeps the live root's `/etc/default/grub` flags for the first post-reset boot, though any local kernel or root-side hook assumptions in `@factory` are unchanged. |
| `reset_limine_menu` | Overwrites `/boot/efi/limine.conf` with `$next`'s stock template (`usr/share/omarchy/install/assets/limine/limine.conf` or `default/limine/limine.conf`) and deletes old `machine-id` directories on the ESP. | Drops all existing Limine entries — K114s Main (`linux-k114s-r3b`), Backup (`linux-k114s`), and any K114s repair entry — leaving only the single stock `linux-aurora` entry `limine-update` later adds. |
| `rebuild_factory_boot` | Bind-mounts `/proc`, `/sys`, `/dev`, `/run`, `/boot` into `$next`, runs `chroot "$next" mkinitcpio -P` and `chroot "$next" omarchy-mac-boot-update` (which calls `omarchy-mac-limine-cmdline`, `limine-update`, and `omarchy-mac-limine-deploy`). | Builds initramfs and a `linux-aurora` UKI from `@factory`'s betizzel release-3 package set without any K114s ESP space guard (`01-k114s-guard-esp.hook` / `00-k114s-boot-rebuild-guard`) or `initramfs-no-appledrm-k114s` check, and overwrites `EFI/BOOT/BOOTAA64.EFI` with `@factory`'s Limine binary if it differs. |
| `reset-verify` | Checks `factory_kernel_coherent`, `initramfs_orders_firmware` on `/boot/initramfs-linux-aurora.img`, `rd.luks.key=` in `$next/etc/default/grub` and `/etc/default/limine`, and `limine_menu_boots` (`machine-id` and UKI blake2b hashes in `limine.conf`). | Only verifies that release-3 `linux-aurora` matches its menu hash and unlocks LUKS; does not check Stage-B Stage 2/DTB compatibility, K114s kernel slots, or speaker protection. |
| `reset-commit` & `reset-rollback` | On commit (after `@` is swapped for `@omarchy-reset-next`), writes the throwaway unlock key to `/boot/omarchy/luks-key` and deletes `/run/omarchy-mac-boot/reset`. On failure before commit, `reset-rollback` restores the manifest-listed boot files (removing rebuilt files first if the ESP is tight) and `encrypt.state`. | If `reset-prepare` fails before activation, `reset-rollback` restores the prior ESP files, while `@factory` has already been stripped of first-boot/provisioning markers in place. |
| `provision.sh` (`provision-prepare`, `provision-commit`, `provision-verify`) | On the first boot after reset, `provision_prepare` checks `encrypt.state`, `luks_root_device`, `initramfs_orders_firmware`, and `esp_selected`; `provision_commit` runs `apple_rekey_boot` (`grub_drop_rd_luks_key`, `mkinitcpio -P`, `omarchy-mac-boot-update`), `boot_image_check_layout` on `EFI/Linux/omarchy_linux-aurora.efi`, shreds `/boot/omarchy/luks-key`, and writes `encrypt.state` `phase=finished`; `provision_verify` checks key removal and `phase=finished`. | All post-reset boot verification and rebuilds operate solely on `omarchy-mac-kernel` (`linux-aurora`) without K114s guards, leaving the Stage-B `m1n1/boot-ctxr.bin` (Stage-B DTB `d7602874`) paired against a release-3 `linux-aurora` root. |
| Kept on ESP | `reset_boot_file_owned` skips `m1n1/`, `vendorfw/`, `asahi/`, `k114s-repair/`, and `aura-try` ("a reset replaces neither firmware nor device trees"). | Configured Stage 2 `m1n1/boot-ctxr.bin` (Stage-B DTB `d7602874`), `m1n1/boot.bin`, `vendorfw/`, `asahi/`, and `k114s-repair/` remain on the ESP, mismatched with `@`'s release-3 kernel and userland. |
| Lost with `@` | Swapping `@` for the `@factory` clone leaves every local root-side customization behind in `@omarchy-old-*`. | Drops `linux-k114s-r3b` and `linux-k114s` packages/modules, pacman holds and guards (`00-k114s-guard-*`, `01-k114s-guard-esp`, `03-k114s-omarchy-patches`), `/usr/local/lib/omarchy-k114s`, `k114s-*` units, `speakerguardd-v2` provisioning/params, the 8 pinned PipeWire packages, and Omarchy patches `0001`–`0010`. |
| Data | Scrubs `uid >= 1000` accounts and machine identity in both `$next` and `@factory`, and arms `wipe-pending`. | Erases the owner's accounts, SSH/network/Tailscale state, and home data. |

### Decision: hide it until qualified

Yes. It is destructive, has never run on this Mac, and on the K114s layout it either fails midway after modifying `@factory` and copying ~160 MiB of UKIs into `/run` or leaves a Stage-B Stage 2/DTB mismatched against an unguarded release-3 `linux-aurora` root with K114s kernel slots, repair menu entries, holds, hooks, and speaker protection dropped. No part of it is a feature the owner is missing today.

How, in the style of docs/omarchy-patches.md:

- **Command patch:** `patches/omarchy/0005-factory-reset-off-on-k114s-until-qualified.patch`. It stops `omarchy-system-factory-reset` (an `omarchy`/`omarchy-dev` file) when `/proc/device-tree/compatible` lists `apple,k114s` and `/etc/omarchy-k114s/factory-reset-qualified` does not exist, before sudo, before the top-level mount and before any question, with a message and exit 1. Only the K114s is affected. Create the marker, as root, after a qualified reset only.
- **Menu suppression patch:** `patches/omarchy/0010-factory-reset-menu-off-on-k114s-until-qualified.patch` (with `.base/` at `omarchy-settings-dev 4.6.0.r8996.gdfd2437-1`). `linux/omarchy-patches-lib.sh` authorizes `share/omarchy/default/omarchy/omarchy-menu.jsonc` alongside `greeter.lua` from `omarchy-settings` / `omarchy-settings-dev`, and `tools/k114s-edge-update-check` preflights `0010` against `omarchy-settings-dev` archives. The patch updates `remove.factory-reset`'s `when` guard so it stays hidden whenever `/proc/device-tree/compatible` matches `apple,k114s` (`grep -Fxqz apple,k114s`) and `/etc/omarchy-k114s/factory-reset-qualified` is absent — sharing the same qualification marker as `0005`.
- **Both gates hold only while their patches still fit or merge cleanly.** If an update conflicts, `linux/omarchy-patches-apply` prints that nothing was written and raises a desktop notification, leaving stock behaviour back until refreshed. As an optional extra fallback layer that survives package updates independently, the owner can also keep this in `~/.config/omarchy/extensions/omarchy-menu.jsonc`:

  ```jsonc
  "remove.factory-reset": {"when": "false"}
  ```

- **Tests:** `tests/linux/test-factory-reset-gate.sh` (replica: checks `0005` against `/usr/bin/omarchy-system-factory-reset` or its base, checks `0010` against `omarchy-menu.jsonc` including JSONC parsing, `bash -euo pipefail` evaluation of the `when` expression across K114s/qualified/other-Mac/lookalike/missing-DT/ext4 cases, `MenuModel.js` visibility when installed, and a fake-root `omarchy-patches-install` + three-way-merge `omarchy-patches-apply` + `--undo` round-trip with both `0005` and `0010`); `tests/linux/test-omarchy-patches.sh linux` also covers `0010` under `omarchy-settings-dev`.

On 2026-11-20, read-only inspection on `omarchy-mac` confirmed the patch `0005` gate in `/usr/bin/omarchy-system-factory-reset`, `apple,k114s` in the live compatible list, and the absence of `/etc/omarchy-k114s/factory-reset-qualified`. Patch `0010` is built and replica-tested offline (`agent-run` 2026-12-11) and awaits `sudo bash linux/omarchy-patches-install` on `omarchy-mac`. A real reset remains unqualified.

### Qualifying it later (OWNER; not run)

Prerequisites, all open: a full recovery set (the repair entry reachable from macOS, a second
copy of `/boot/efi`, `snapper` snapshots 1 and 2 kept, the owner's data off the Mac); the ESP freed
to more than the 84 MiB guard plus 77 MiB; `sudo tests/hardware/omarchy-mac-setup-verify.sh
--mount-factory` showing `@factory` carries the kernel on `/boot` (or the K114s kernel built into
the factory image); the K114s repair entry and local command-line edits carried by a reset-time
hook; a replica run of `reset-prepare` and `reset-verify` against the K114s boot files. Until
all of that is in, the marker file is not created.

## Appendix: draft upstream report (for the root to file; NOT filed)

Target: aurora-silicon/linux (K114s device tree) and aura (loader), or this repository's issue
tracker for the local tree.

> **t6050-k114s: NVRAM (boot NOR) not exposed, so asahi-bless/aurora-bless cannot select a boot volume**
>
> On a K114s (MacBook Pro 14", M5 Pro, `apple,k114s`), `aurora-bless` 0.4.4 looks for
> `/dev/mtd/by-name/nvram`. `/proc/mtd` lists only the loader's `aura_stage1.log`,
> `aura_stage2.log` and `adt`. The booted device tree has `spi@505118000`
> (`apple,t6050-qspi`) with `status = "disabled"`, no flash child and no `nvram` alias.
> The Apple device tree has the region: `/arm-io/qspi/spinor/anvram`, `reg = <0x700000 0xc0000>`,
> 12 banks of 64 KiB, the same as `t6050-j775d.dts` (the only T6050 tree that enables it).
> Question: does the Aura loader fill the `nvram` partition from the ADT as m1n1's `dt_set_nvram`
> does? If so, the J775D block (alias, `&qspi` enabled, `flash@0` with a fixed-partitions
> `nvram@700000`) is what the K114s tree needs; the controller policy limits writes to that
> partition. Not tested; this machine was not booted with it.
