# Glossary

What the words in these pages mean on this Mac. Each entry links to the page with the details.

## Kernels

- **Main**: the kernel that starts by itself. It is the entry `default_entry` names in the boot menu.
- **Backup**: the other installed kernel. Normally it is an older one known to work, the way back; during a trial it is the candidate
  for the next Main.
- **Soak**: hours of real desktop work on a candidate in Backup, to find crashes that the boot checks miss, before it may become Main
  ([nightly-rollout.md](docs/nightly-rollout.md#kernel-soak-and-promotion)).
- **Test**: an entry asked for once with `k114s-boot-once arm`. The next start uses it, the one after that uses Main again.
- **Slot**: the package name a kernel is installed under, `linux-k114s-r3b` or `linux-k114s`. Either slot can be Main, so ask
  `k114s-boot status` and not the name ([kernel.md](docs/kernel.md)).
- **`r3s`, `r3r` and so on**: our names for kernel builds, in order. `.spk` means that the loudspeakers work.
- **UKI**: one file on the EFI partition with a kernel and its early filesystem. There is room for two
  ([esp-space.md](docs/esp-space.md)).
- **`drm/asahi`** and **`drm/aurora`**: two separate graphics drivers in the upstream kernel. Ours is `drm/asahi`
  (`CONFIG_DRM_ASAHI=y`), although it calls itself `aurora` when running; `drm/aurora` (`CONFIG_DRM_AURORA`) is not in our kernels, so
  fixes to it do not reach them.

## Starting

- **System firmware**, also **`iBoot1`**: Apple's firmware for the whole Mac, shared by macOS and Linux. A macOS update replaces it
  ([macos-repair.md](docs/macos-repair.md#updating-macos-safely)).
- **Stub firmware**, also **`iBoot2`**: the Apple boot files in Linux's own small APFS volume, which start Stage 1. They stay at `27.2`
  whatever macOS runs.
- **EFI partition**, also **ESP**: the small partition, `/boot/efi` in Linux, that holds all boot files.
- **Stage 1**: the first Aura loader, not Apple's. It was installed once through Apple's boot policy and is never changed.
- **Stage 2**: the file the Mac starts from now, `m1n1/boot-ctxr.bin` on the EFI partition: the Aura loader (today b23.3), one device
  tree and U-Boot in one. Both kernels share it; it is not the **Rescue set** ([k114s-boot.md](docs/k114s-boot.md#stage-2)).
- **Device tree**, also **tree** or **DTB**: the list of this Mac's hardware that the kernel gets from Stage 2. The one in the kernel
  package is not used.
- **Pinned tree**: the copy of that device tree from which Stage 2 is rebuilt, kept in two places.
- **Loader override**: `/usr/lib/asahi-boot/m1n1-ctxr.bin`. If it exists, Stage 2 is built from it and not from the installed Aura
  package. Today it holds Aura b23.3, because Edge still ships b21.3 ([k114s-boot.md](docs/k114s-boot.md#stage-2)).
- **Ordinary start**: Main through the normal Stage 2, with nothing asked for once.
- **Trial start**: a start that takes a new Stage 2 (through `aura-try`), a Test kernel, or both, one time only.
- **`aura-try`**: the file on the EFI partition that asks for a Stage 2 trial. `armed` means the next start takes it, `spent` that it
  is used up.
- **Promote**: make something the default after its trial passed. For a kernel, only the owner does that.
- **Rescue set**: a separate, saved Stage 2 and device tree in `k114s-repair/configured/`, which `rollback stage2` in macOS puts back.
  Since 2026-12-30 it holds the same pair as today's **Stage 2** (`stage-b-b23.3-20261224`), but the copy of `k114s_repair.py` in
  macOS must be [updated](docs/macos-repair.md#one-sitting-rescue-set-renewal) before that command can use it.

## Checks and guards

- **Daily update**: the Mac's own unattended update at 8:00 a.m. B.C. time. It skips **Preflight**, and restarts the Mac only when an
  update needs it, the Mac is idle and **P9** passes ([nightly-rollout.md](docs/nightly-rollout.md#steps)).
- **Nightly run**: the AI agent's rollout at night. It runs **Preflight** before it updates and looks for new upstream code
  ([steps and start time](docs/nightly-rollout.md)).
- **Preflight**: `tools/k114s-edge-update-check preflight`, the read-only check before an update that the new Omarchy packages are signed
  and our patches still fit them.
- **P9**: the read-only check to pass before every restart that follows an update. The script itself is only on the Mac
  ([what it checks](docs/k114s-boot.md#what-p9-checks)).
- **Hold**: a package that ordinary updates leave alone, because the channel's version does not work here yet
  ([the list](docs/edge-update-path.md#what-is-held-and-why)). Adopting one reviewed version by name and ending the hold for good are
  separate steps: after the first, the package stays held for its next version.
- **Hold guard**: stops an update that would change certain held packages anyway.
- **Space guard**: stops an update when the EFI partition is too full.
- **Speaker protection**: the service `speakerguardd-v2`. It keeps the loudspeakers within safe limits, and the kernel keeps them at
  the lowest step without it ([r3-audio.md](docs/r3-audio.md)).
- **Lid-sleep gate**: decides at every start whether the Mac may sleep. A trial start may not
  ([r3-lid-sleep-battery.md](docs/r3-lid-sleep-battery.md)).

## Touch ID

- **SEP**: the Secure Enclave, Apple's separate security processor, which keeps the keys and fingerprints. macOS and Linux share it
  ([r3-touchid.md](docs/r3-touchid.md)).
- **Shared xART storage**: the small store on disk in which the SEP keeps its records for macOS and Linux together. The guard
  `xart_guard` protects the records that Linux did not make ([rules](docs/r3-touchid.md#rules)).

## How a result was seen

- **owner-observed**: the owner saw it on the Mac.
- **agent-run**: a command the AI agent ran on the Mac.
- **replica**: a test or an emulator without the Mac. It never proves that something works on the hardware.
- **upstream-reported**: somebody else saw it, on another Mac.

## Hardware names

- **K114s**: Apple's code name for this model. K114c is the same MacBook with the M5 Max. K116s is the 16-inch with M5 Pro, and J714s
  the 14-inch M5 Pro without OLED. Their patches often apply here, but their firmware and calibration never do.
- **DCP**: the display coprocessor, which draws the picture on the panel.
- **SMC**: Apple's controller for power, battery and fans.
- **AOP**: the always-on processor behind the microphones and the light sensor.
