# Bringing new upstream code to the Mac

An unattended run at night updates packages, looks for new upstream code, and prepares what is worth trying. Anything
that could leave the Mac unable to start waits for the owner. This page is the procedure for both parts. Change it
through a pull request.

Words used here: [kernel.md](kernel.md) says what **Main** and **Backup** are, [k114s-boot.md](k114s-boot.md) what
**Stage 2**, a **one-boot trial** and the **P9** check are. A **kit** is a folder on the Mac with everything one change
needs: the new files, their hashes, the scripts that install and check them, and the files that undo it.

| Change | Unattended run may | Needs the owner |
| --- | --- | --- |
| Packages, Mesa | install, restart, keep it if every check passes | only if a check fails |
| Kernel | build, put it in Backup, boot it once, go back to Main | the soak, and making it Main |
| Stage 2 (Aura, U-Boot, device tree) | build the test file | every trial boot, and adopting it |
| A kernel or loader from an open pull request | build it | every boot |

## Standing rules

**Kernels**
- An unattended run ends with Main unchanged and running, and at most a checked candidate in Backup. It never makes a
  kernel Main.
- A kernel newer than r3s.spk becomes Main only with the owner there, after [the soak](#kernel-soak-and-promotion).
  Passing the boot checks is not enough: r3u.spk passed all 43 and then reset the Mac three times in 15 minutes, and
  r3v.spk passed all 45 and then locked it after 46 minutes of work ([what is known](kernel.md#the-crash-in-newer-kernels)).
- Never install r3t.spk, r3u.spk or r3v.spk again. The planned experiment for Backup is
  [r3w.spk](kernel.md#the-crash-in-newer-kernels), with the open linux #7757. It is built. Do not install it before
  #7757 is merged (owner's decision, 2026-12-31).
- If a kernel crashes, start the other one first and roll back from there. Change no package or boot file while the
  crashing kernel runs.

**Speakers**
- **Stage B v2-only speaker protection stays active.** Never remove or bypass `speakerguardd-v2` protection (`params.bin`,
  `provision.json`, `speaker-qualification`), never unmask legacy `speakersafetyd` or `speakerguardd`, and keep the 8
  Aurora `pipewire 1:1.6.11-2.5` (`pipewire-speaker-graph>=3`) packages pinned in `holds.list`.
- Before keeping any change, `speakerguardd-gate explain --wait 0` must say `v2=1`, and
  `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` must pass.

**The machine**
- Never write the boot flash (SPI NOR or NVRAM), and never edit `limine.conf` by hand in a run.
- Never use Aura b22 with a kernel that contains linux #6536; both installed kernels do. Aura b23 and later carry the
  fix. Every new Aura needs an attended one-boot trial with a Touch ID check. `aura` stays held, and Stage 2 takes b23.3
  from the [loader override](k114s-boot.md#stage-2).
- Change an update guard or a hold only through a pull request the owner approved.
- Restart only through the kit's gate script. It refuses while a `cew-*` user unit is active, checks again just before
  the restart, and keeps the way back. Start a delayed restart with `systemd-run --on-active=...`; a background shell
  can die with its session.
- Start at 10:00 UTC (3:00 a.m. B.C. time); adjust the task's local clock if the Mac's time zone is not B.C. time.
  Restart only while the session is idle (`loginctl` shows `IdleHint=yes`) or the lid is closed. If the owner is working,
  build and prepare, and leave the restarts for another night.

**Privacy**
- Never print the disk-unlock details (`cmdline:` in `limine.conf`), MAC addresses or serial numbers. Read the Bluetooth
  state only as `bluetoothctl show | grep -E '^\s*Powered:'`.
- Run `build/check-publishable.sh` before every push or public post.

## After every boot

Run the kit's check, then P9. Also check that:

- `systemctl --failed` and `systemctl --user --failed` are empty, and the speaker checks above pass;
- the Bluetooth sign in the bar matches the `Powered:` line;
- the owner's remote access works as before. Only look; if it does not, report it and do not repair it.

A missing result counts as a failure. The one check that never blocks is the panel height (notch shown or hidden), which
follows upstream; 120 Hz does block.

## Steps

1. **Packages.** From a fresh checkout:

       update_proof=$(mktemp)
       tools/k114s-edge-update-check preflight > "$update_proof"
       omarchy update -y                                            # only if preflight passed
       tools/k114s-edge-update-check report "$update_proof"

   `preflight` checks the signatures of the planned Omarchy packages and tries our patches on a copy. If a patch no longer
   fits, follow [omarchy-patches.md](omarchy-patches.md#refreshing-without-asking-owners-standing-rule) and run it again.
   If it still fails, skip the update and say why. `report` compares what was installed with what was checked, runs P9,
   and shows the boot state. **A different build or a failed P9 stops all restarts** until it is explained.
   `preflight --current` checks the installed build, as long as Edge still offers it. Then check that:
   - `checkupdates` lists nothing except [held packages](edge-update-path.md#what-is-held-and-why);
   - `pacman -T plymouth-k114s` prints nothing. If it prints the name, an update replaced our build and brought back a
     crash at boot ([plymouth-k114s.md](plymouth-k114s.md));
   - `sudo -n /usr/local/lib/omarchy-k114s/omarchy-patches-apply` reports every patch in place;
   - `/lib/firmware/apple/isp_2226_01XX.dat` exists. If not, the camera falls back to a less exact file until you make it again
     ([r3-camera.md](r3-camera.md)).

   The Mac also updates itself every day at 08:00 B.C. time (`omarchy-daily-update.timer`), without `preflight`. If packages have
   changed since the last run, look at what that update did first. When such an update needs a restart and the Mac is idle,
   `omarchy-scheduled-reboot` restarts it, but since 2026-12-29 only if P9 passes, before and after its five-minute notice
   (`omarchy-settings` #639).
2. **What is new upstream.** Compare with what runs now, which is in `in_use` in
   [pins/sources.json](../pins/sources.json): aurora-silicon `linux` (`main`), `mesa` (`aurora-wip`) and `aura` (`main`),
   and omacom `omarchy-mac-pkgs` and `omarchy-pkgs`. Look for changes to the T6050, K114/K116, M5, G17 or AGX3, or to
   code our patch touches. If there are none, go to step 8.
3. **Kernel.** Build it as [kernel-build.md](kernel-build.md) says, with the build helpers from the fresh checkout and a
   new release name, and package it for the Backup slot. Open a pull request for the recipe and merge it when CI is green.
4. **Mesa.** Use the signed packages from Omarchy Edge; they are not held. Build it yourself only when Edge lacks a fix
   the Mac needs, and then `meson test` must show 0 failures.
5. **Stage 2.** Use the signed `aura` package once Edge ships b23.x; until then the upstream release b23.3 stays. Build the test file with `build/make-stage2.sh`, after the same command has
   rebuilt today's file byte for byte. Add no local loader patches; none are needed any more.
6. **Kit.** Copy the newest kit of the same kind (names in [kernel.md](kernel.md#what-is-installed)) beside it, not into
   a temporary folder that a restart empties. Update every hash, version and slot name. Keep what earlier failures
   taught: a kit holds the package lock while it works, accepts a boot menu in which only the rebuilt entry changed,
   writes its result in one step, and checks free space before every restore. Check it before it touches the system:
   `sha256sum -c`, `pacman-key --verify` for signed files, and for a kernel `check-package.sh` against `linux-aurora` and
   the other slot, `validate-config.py` and the QEMU smoke test.
7. **Try, one change at a time.**
   - *Packages and Mesa:* restart once through the gate. The kit rolls back by itself if its check fails.
   - *Kernel:* install into Backup while Main runs, run P9, boot Backup once, check, and restart into Main. That is where
     an unattended run stops. If the trial hangs, the Mac waits until the owner holds the power button.
   - *Stage 2:* with the owner there, as in [k114s-boot.md](k114s-boot.md#try-a-stage-2-once), including Touch ID.

   If a check fails, put the old state back, write down which check it was, and open an issue.
8. **Write it down.** Update `pins/sources.json`, the kernel or boot page, and the row in [matrix.md](matrix.md), in one
   pull request. Report to the owner: what changed, what failed and where, what was skipped and why, and what needs them.

## Kernel soak and promotion

The candidate is in Backup, its one-boot check has passed, and Main is still the proven kernel.

1. The owner decides how long the soak lasts and boots Backup once, on the charger: an empty battery leaves the same
   trace as a crash. Note `cat /proc/sys/kernel/random/boot_id`.
2. The owner works as usual: browser, several workspaces, video, builds. An idle Mac proves nothing. Meanwhile
   `sudo bash tests/hardware/k114s-gpu-qualify.sh 5 720 | tee ~/gpu-soak.log` records graphics load, heat, power and
   graphics faults for an hour. The last line must be `RESULT: PASS`; no `RESULT` line means that the Mac went down.
3. The soak passes only if the boot ID is still the same at the end, and after a normal restart
   `journalctl -b -g 'uncleanly shut down'` prints nothing. One freeze or reset ends it: go back to Main and restore the
   old Backup.
4. With the owner there, package the same kernel for the Main slot and put the old Main into Backup. Restart normally and
   check again. Keep the kit; it is the way back.

After a new Stage 2 is adopted, the rescue tool must know it too. Run `sudo python3 -I tools/k114s-repair-tool-install
--check`, then without `--check`. Ask the owner to copy the tool to macOS and run its `status` there. Only then renew the
rescue copy in `k114s-repair/configured/`, as [macos-repair.md](macos-repair.md) says.

## Trying an open pull request

- Only with the owner there. A kernel that hangs early does not come back without the power button.
- Never adopt it. Main and the configured Stage 2 stay as they are, and the next start returns to them.
- Afterwards, from Main, put the original Backup package and image back, and pass P9 before any other restart.
- A device tree without a Wi-Fi node has no network. That is expected on that boot, but the kit must restart into Main by
  itself, or nobody can reach the Mac.
- Post the result for the exact commit that was tested, following [UPSTREAM.md](../UPSTREAM.md).

## Way back

Each kit keeps its undo files in its `rollback` folder or in `/var/lib/k114s-recovery/<kit>/`:

- kernel: the previous package, kernel image and `limine.conf`;
- Stage 2: the previous `boot-ctxr.bin`, loader and both copies of the device tree, in `promote-before/`;
- packages: the previous signed or local packages.

If Main does not start, boot Backup. If neither starts, use the rescue tool from macOS. Both are in
[k114s-boot.md](k114s-boot.md#when-linux-does-not-start).
