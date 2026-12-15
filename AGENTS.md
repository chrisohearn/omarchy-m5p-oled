# omarchy-m5p-oled

Omarchy (Arch Linux + Hyprland) integration repository for Chris's MacBook Pro 14-inch M5 Pro
OLED (`Mac17,13`, `apple,k114s`, board-id `0x14`, SoC `T6050`). Collects upstream fixes, K114s
device trees, kernel/Omarchy patches, and update/rollback tooling into versioned bundles applied
in place.

## Layout

| Path | Purpose |
| --- | --- |
| `docs/matrix.md`, `docs/` | Subsystem applicability, hardware state, bring-up notes, and runbooks |
| `dts/`, `patches/linux/`, `patches/omarchy/` | K114s device trees, kernel patches, and Omarchy script patches |
| `macos/`, `linux/`, `installer/` | macOS EFI apply/rollback tool, Linux update guards, installer patches |
| `build/`, `tests/` | Bundle assembly, publishable check, and hardware-free replica tests |
| `pins/sources.json`, `ledger/`, `UPSTREAM.md`, `NOTICE.md` | Source pins, checkpoints, upstream reporting rules, licensing |

## Commands

- Publishability & privacy gate (run before pushing): `bash build/check-publishable.sh`
- Linux replicas: `bash tests/linux/k114s-syntax.sh`, `bash tests/linux/test-r3-guard.sh`,
  `bash tests/linux/test-r3-recovery.sh`, `bash tests/linux/test-r3-release.sh`
- macOS replicas: `bash tests/macos/test-no-original-uki.sh`, `bash tests/macos/test-promoted-esp.sh`,
  `bash tests/macos/test-repair-tool-install.sh`, `bash tests/macos/test-configured-rollback.sh`

## Safety and publishability boundaries

- **Never commit secrets, binaries, or Apple artifacts:** no kernels, modules, DTBs, EFI binaries,
  images, archives, Apple firmware/ADT dumps/calibration, serial numbers, logs, or private paths
  (`build/check-publishable.sh` enforces this).
- **In-place only:** no reinstall, repartitioning, or edits to macOS, Apple boot policy, Stage 1,
  or firmware. Never open the encrypted Linux root from macOS.
- **Reversible EFI writes:** back up and verify every Linux EFI partition write with macOS
  `rollback stage2`. Delivered bundles are immutable—make a new revision instead of rebuilding one.
- **Hardware gating:** test new Stage 2 builds with `aura-try` (one-boot trial; the watchdog does
  not arm on this Mac, so failed boots need a forced power-off before falling back). Never drive
  speakers without K114s protection data, never reuse sibling firmware or calibration, and stay on
  Omarchy's Edge channel (no Dev checkout).
- **Honest evidence:** label `owner-observed`, `agent-run`, and `replica/emulator` results clearly.
