# omarchy-m5p-oled

Omarchy (Arch Linux with Hyprland) on the **MacBook Pro 14-inch with the OLED touchscreen and
M5 Pro**: Mac17,13, `apple,k114s`, board-id 0x14, SoC T6050.

This is the integration repository for one owner's machine. It collects what upstream already
has for this model and its siblings, adds the few K114s-specific pieces, and turns them into
versioned bundles that are applied in place to an existing install. Scope is the whole machine:
boot, input, radios, display, graphics, media, sound, power, updates.

**Current boot pair.** Main is `r3m.spk` (`linux-k114s-r3b 7.3.0.r3m.spk-1`, Stage B with
`speakerguardd-v2 1.0.0alpha.2-24`) and Backup is `r3l.spk` (`linux-k114s 7.3.0.r3l.spk-1`, Stage B;
Stage A `r3k-1` archived in rollback), Stage 2 `26e16231` (DTB `d7602874`), promoted 2026-12-11
after passing one-shot Backup and ordinary Main boot checks. See the [parity ledger](docs/parity.md),
[subsystem matrix](docs/matrix.md), and [r3m kernel record](docs/r3m-kernel.md) for the current
configuration and evidence.

## Hardware status (2026-12-11)

Omarchy runs natively on this Mac from its encrypted NVMe, with the desktop composited on the
Apple GPU. Evidence labels: *owner-observed* (seen by the owner on the Mac), *agent-run* (checked
on the Mac by the AI agent), *replica* (hardware-free test). States not yet verified on this unit
are defined in [docs/matrix.md](docs/matrix.md) and tracked per-item in [docs/parity.md](docs/parity.md).

| Area | State |
| --- | --- |
| Boot from encrypted NVMe, Limine, built-in keyboard | working (owner-observed) |
| Trackpad, Force Touch haptics, top-row keys, power button | working (`aurora-silicon/linux#1568`, owner-observed; `#43`, `#44`, `#46`, `#47`, `#70`) |
| Internal display (DCP `eDP-1` 3024×1986@120Hz), brightness, notch, P3/HDR, night light, OLED panel-off | working (`owner-observed` / `agent-run`; `r3m.spk-1` carries merged `#3181` 10-nit floor; swap-paced VRR live check passed 2026-12-10, owner low-rate flicker check open) |
| GPU (G17S): OpenGL, Hyprland, Zink Vulkan, AVD hardware video decode, `grim` / `wf-recorder` | working (`owner-observed` / `agent-run`: H.264/HEVC/VP9 decode 3/3 on `r3l.spk-1`; G17S DVFS/power/temp unsupported upstream `#34`; Rusticl OpenCL unpackaged `#27`; Steam/FEX/muvm owner trial pending `#29`) |
| Speakers and internal microphones | working (`owner-observed` / `agent-run`: Stage B `r3m.spk-1` + `speakerguardd-v2` + `AID49` tuning; headphone jack & wired headset everyday use `#37`/`#40`; plugged `#75` panel-name/no-pop check pending) |
| Camera (Apple ISP) | working (`agent-run` capture + `owner-observed` OLED indicator on pre-promotion tree; Stage-B `d7602874` / 2-way call re-check optional) |
| Wi-Fi (N1) and Bluetooth (A2DP + HFP mSBC mic) | working (`agent-run` / `owner-observed`: AirPods Pro HFP mic & A2DP playback verified 2026-11-30; 6 GHz AP join test pending `#58`) |
| Touch ID, battery/charge limit, fans/thermals, `s2idle` suspend, lid lock, MagSafe & USB-C charging | working (`owner-observed` / `agent-run`: `s2idle` RTC cycle passed 2026-12-10 on `r3l.spk-1`; `80/75` charge limit reboot-tested `#53`) |
| Updates on Omarchy's Edge channel & factory-reset gates | guarded (`agent-run` / `replica`: holds, `k114s-guard`, ESP space guard ~114.8 MB free vs 88 MB minimum, `tools/k114s-edge-update-check`, command gate `0005` active, menu gate `0010` ready; snapshots disabled on tight ESP `#68`) |
| USB-C host/ATC0, SD card reader, AOP ambient light sensor | enabled on promoted Stage B (`agent-run`: GL9755/`mmc0` & `aop-sensors-als` live-checked; physical USB/ATC0 plug `#60`/`#72` & SD media `#62` tests pending) |
| External displays, DP audio, Apple display brightness, touchscreen (`kiwi`), USB4 | prerequisites/DT in `r3m.spk-1` (`agent-run` / `upstream-reported`); physical hardware & per-unit touch firmware tests owner-pending (`#23`, `#24`, `#42`, `#48`, `#61`, `#74`) |

Per-subsystem detail, sources and next steps are in [docs/parity.md](docs/parity.md) and [docs/matrix.md](docs/matrix.md).

### What got it here

1. **Bundle r2c**, applied from macOS: a repair kernel with the trackpad fix and the K114s Wi-Fi
   firmware, and a K114s device tree with Wi-Fi, Bluetooth, two USB-C ports and sensors
   ([docs/bundle-r2c.md](docs/bundle-r2c.md)).
2. **Update guards** in Linux (`linux/linux-persist.sh`), installed after an Edge channel refresh
   downgraded the boot chain ([docs/incident-2026-11-14-edge-refresh.md](docs/incident-2026-11-14-edge-refresh.md)).
3. **The GPU**: a device tree that adds only the GPU, booted through the loader's own one-boot
   trial (`aura-try`) so the proven boot file is never overwritten, and a session guard that
   moves the desktop onto the GPU only after an explicit opt-in.
4. **A native build environment** on the Mac ([docs/r3-buildenv.md](docs/r3-buildenv.md)) and the
   next kernel candidate, r3a (Bluetooth hands-free, firewall matches, sleep pieces, the 120 Hz
   gate), built and under review.

`ledger/checkpoints.json` records each change's state separately: evaluated, integrated,
built/tested, staged, applied, awaiting reboot, hardware-verified.

## What is and is not in here

In: device tree sources, kernel patches with their upstream authorship, the macOS apply/rollback
tool, the Linux-side update scripts, tests, build scripts, installer patches, source pins,
manifests (hashes only), notes.

Not in: kernel, module, loader and installer binaries (build them from the pins), and anything
of Apple's: firmware, tickets, device tree dumps, calibration data. The Wi-Fi and trackpad
firmware are extracted on the owner's side from Apple's own restore image by
`build/make_k114s_ftab.py` and the installer. No serial numbers, logs or backups either.
`build/check-publishable.sh` enforces this before every push.

## Built on

- [betizzel/omarchy-m5](https://github.com/betizzel/omarchy-m5): the J714s (14-inch M5 Pro, LCD)
  installer, image and kernel patch series this stack starts from. Primary reference.
- [aurora-silicon/linux](https://github.com/aurora-silicon/linux),
  [aurora-silicon/aura](https://github.com/aurora-silicon/aura): kernel and loader, including the
  preliminary K114/K116 device trees and the K116s and K114c bring-up by Jens Axboe (sithglan) and
  Joshua Warren.
- [omacom/omarchy](https://github.com/omacom/omarchy),
  [omacom/omarchy-mac-pkgs](https://github.com/omacom/omarchy-mac-pkgs),
  [omacom/omarchy-mac-installer](https://github.com/omacom/omarchy-mac-installer).
- [AsahiLinux](https://github.com/AsahiLinux): the installer firmware tooling
  (`macos/tools/asahi_firmware`) and everything underneath.
- [nickfoy/omarchy-m3-max](https://github.com/nickfoy/omarchy-m3-max): the read-only update
  preflight method and the recovery-set discipline. Not hardware support for this machine.

Exact revisions are in `pins/sources.json`; who wrote what is in [NOTICE.md](NOTICE.md).

## Layout

| Path | What |
| --- | --- |
| `docs/parity.md` | M1/M2 parity ledger (`#76`): all 71 features, current evidence, and remaining owner/upstream checks |
| `docs/matrix.md` | subsystem by subsystem: upstream fix, K114s applicability, state, next step |
| `docs/upstream-applicability.md` | the detailed source review behind the matrix |
| `docs/r3-gpu-result.md` | the GPU on the K114s: what ran, what was measured, how to install and undo it |
| `docs/r3m-kernel.md` | promoted Stage B `r3m.spk` Main (`r3l.spk` Backup), Stage 2 `26e16231`, and verification evidence |
| `docs/r3k-kernel.md` | earlier Stage A `r3k` / Stage B `r3k.spk` kernel record and evidence |
| `docs/nightly-rollout.md` | standing rules, current kernel state, and nightly rollout runbook |
| `docs/r3-display-gpu.md` | the display coprocessor and GPU design (only the GPU step has run) |
| `docs/edge-update-path.md` | how updates on the Edge channel are kept safe, and how that was tested |
| `docs/bundle-r2.md` | the bundle's own instructions |
| `dts/` | K114s device tree sources (trial 1, r1 and its variants, the r3 GPU and display trees) |
| `patches/linux/` | kernel patches as used, with their upstream authorship |
| `installer/` | the patches that admit `apple,k114s` in betizzel's installer build |
| `macos/` | apply/rollback tool for the Linux EFI partition; runs from macOS |
| `linux/` | update handling installed inside Linux; `omarchy-patches-install` for `patches/omarchy/` |
| `patches/omarchy/` | open upstream fixes to Omarchy's own scripts, kept across updates by a pacman hook ([docs/omarchy-patches.md](docs/omarchy-patches.md)) |
| `tests/` | replica tests for the macOS tool, fake-root tests for `linux/`, the image isolation run |
| `build/` | bundle assembly, device tree and kernel build scripts, the publish check |
| `releases/r1/` | bundle r1's text files as delivered, with its test evidence |
| `manifests/`, `pins/`, `ledger/` | hashes, source revisions, per-change state and the upstream report registry |

## Safety rules this repository keeps

- In place only: no reinstall, no repartitioning, no change to macOS, Apple boot policy, Stage 1
  or firmware. The encrypted Linux root is never opened from macOS.
- Every write to the Linux EFI partition is backed up first, verified after, and has a rollback
  that runs from macOS. The device tree is shared by all boot entries, so the original kernel
  entry alone is not a fallback; `rollback stage2` is.
- A delivered bundle is never rebuilt. A change makes a new revision.
- A new Stage 2 is tried through the loader's one-boot trial (`aura-try`): the loader marks the trial
  spent before it reads the image, so after a failed try (a forced power-off if it hangs: the trial
  watchdog does not arm on this Mac) the next boot uses the proven one. The GPU tree is re-armed
  only after a clean shutdown of a boot that came up through it.
  Hardware acceptance is the owner's.
- No sibling's firmware, calibration or identity is reused. Speakers are never driven without
  protection data for this model.
- Edge channel only. No Dev checkout.

## Reporting upstream

Hardware results and fixes for this model go back to the projects they belong to. The rules and
the registry of what was sent are in [UPSTREAM.md](UPSTREAM.md).

## Who writes this

Most of the code and text here is written by an AI agent (Claude) working for the machine's owner,
who directs it and performs the hardware tests. Hardware results are the owner's observations
unless a line says otherwise. Emulator and replica tests are labelled as such.

## License

This repository's own files are MIT ([LICENSE](LICENSE)). Kernel patches are GPL-2.0, device tree
sources are GPL-2.0+ OR MIT, and imported tooling keeps its license; see [NOTICE.md](NOTICE.md).
