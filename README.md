# omarchy-m5p-oled

[Omarchy](https://github.com/omacom/omarchy) (Arch Linux with the Hyprland desktop) on one particular Mac: the
**MacBook Pro 14-inch with M5 Pro and the OLED touchscreen** (`Mac17,13`, `apple,k114s`, board-id `0x14`, chip `T6050`).

The Mac runs Omarchy every day, straight from its encrypted disk. The keyboard, trackpad, display, graphics, sound, camera, Wi-Fi,
Bluetooth, Touch ID and charging work. External displays, USB devices, SD cards and the touchscreen are switched on, but
nobody has tried them on this Mac. [docs/matrix.md](docs/matrix.md) has the state of every part and what is still to be checked.

Most of the support lives upstream. This repository holds the rest: one kernel patch, the kernel configuration, fixes to Omarchy's
own scripts, the guards that keep a daily update from breaking the start, a rescue tool for macOS, and the tests for all of it.

**It is one owner's setup, not an installer.** To put Omarchy on this model, start at
[betizzel/omarchy-m5](https://github.com/betizzel/omarchy-m5/blob/main/docs/boards/k114s.md).

## Where to look

| I want to | Page |
| --- | --- |
| get the Mac to start again | [When Linux does not start](docs/k114s-boot.md#when-linux-does-not-start) |
| know what works, and what is still untested | [docs/matrix.md](docs/matrix.md) |
| understand the start, Stage 2 and the trial starts | [docs/k114s-boot.md](docs/k114s-boot.md) |
| know which kernels are installed | [docs/kernel.md](docs/kernel.md) |
| build a kernel | [docs/kernel-build.md](docs/kernel-build.md) |
| update the Mac, or hold a package back | [docs/edge-update-path.md](docs/edge-update-path.md) |
| bring new upstream code to the Mac | [docs/nightly-rollout.md](docs/nightly-rollout.md) |
| look up a word | [GLOSSARY.md](GLOSSARY.md) |

## What is in here

| Path | What |
| --- | --- |
| `docs/` | one page per subject |
| `patches/linux/` | the one kernel patch, and the configuration every kernel must have |
| `patches/omarchy/` | fixes to Omarchy's scripts, put back after every update ([page](docs/omarchy-patches.md)) |
| `packaging/` | the kernel package, and a Plymouth with a crash fix |
| `linux/` | what is installed in Linux: update guards, start and sleep tools, display, sound, Bluetooth and power settings |
| `macos/` | the rescue tool that runs from macOS ([page](docs/macos-repair.md)) |
| `build/`, `tools/` | build scripts, the publish check, and helpers for updates |
| `tests/` | tests that need no Mac. `tests/hardware/` also holds checks to run on it |
| `pins/`, `manifests/` | exact source versions, and hashes of files that are not here |

There are no kernels, loaders or other binaries, and nothing of Apple's: no firmware, no device tree dumps, no calibration. There are
no serial numbers, logs or backups either. `build/check-publishable.sh` checks that before every push.

Run all tests with `bash tests/run.sh`.

## Safety rules

- Nothing here reinstalls, repartitions, or changes macOS, Apple's boot policy, Stage 1 or firmware. The encrypted Linux disk is
  never opened from macOS.
- Every change to a boot file is backed up, read back, and has a way back that works from macOS.
- A new kernel or Stage 2 starts once as a trial before it may become the default. The owner decides whether it stays.
- Firmware, calibration and identities of other Macs are never used. The loudspeakers play only through the protection made for this
  model ([why](docs/r3-audio.md#rules-for-the-loudspeakers)).
- The Mac stays on Omarchy's Edge channel.

## Thanks

- [betizzel/omarchy-m5](https://github.com/betizzel/omarchy-m5): the installer, image and kernel series for the M5 MacBook Pro that this
  setup started from.
- [Aurora Silicon](https://github.com/aurora-silicon): kernel, loader, graphics and speaker protection, with the K114 and K116 work of
  Jens Axboe and Joshua Warren.
- [Asahi Linux](https://github.com/AsahiLinux): everything underneath.
- [nickfoy/omarchy-m3-max](https://github.com/nickfoy/omarchy-m3-max): the method for looking at an update before it runs.

Who wrote which file is in [NOTICE.md](NOTICE.md), and what goes back to these projects in [UPSTREAM.md](UPSTREAM.md).

Most of the code and text here is written by an AI agent (Claude) working for the Mac's owner, who directs it and tests on the
hardware. The pages say how a result was seen: **owner-observed**, **agent-run** (a command the agent ran on the Mac) or **replica** (a
test without the Mac).

## License

MIT for this repository's own files ([LICENSE](LICENSE)). Kernel patches and files from other projects keep their licenses
([NOTICE.md](NOTICE.md)).
