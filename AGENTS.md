# omarchy-m5p-oled

What keeps Omarchy (Arch Linux + Hyprland) working on Chris's MacBook Pro 14-inch M5 Pro OLED (`Mac17,13`, `apple,k114s`,
board-id `0x14`, SoC `T6050`): one kernel patch and the kernel configuration, fixes to Omarchy's scripts, update guards, a macOS
rescue tool, and their tests. [README.md](README.md) lists the folders, [docs/matrix.md](docs/matrix.md) the state of each part,
[GLOSSARY.md](GLOSSARY.md) the words.

## Commands

- Publish and privacy check, before every push: `bash build/check-publishable.sh`
- All tests, about a minute: `bash tests/run.sh`; some of them: `bash tests/run.sh PART-OF-A-PATH`

## Keeping it small

- State each fact once, on the page of its subject. Hashes and versions of what runs now are in `docs/kernel.md`,
  `docs/k114s-boot.md` and `pins/sources.json`; other pages link there.
- Write what is true today. Old kernels, trials and incident reports live in git history.
- Files in `linux/` are installed on the Mac, and its boot check compares some of them byte for byte. Change one only together
  with a plan to install it.
- On the Mac, read a tool before you run it: `limine-mkinitcpio` and `limine-snapper-*` do not know `--help` and start working.

## Safety and publishability boundaries

- **Never commit secrets, binaries, or Apple artifacts:** no kernels, modules, DTBs, EFI binaries,
  images, archives, Apple firmware/ADT dumps/calibration, serial numbers, logs, or private paths
  (`build/check-publishable.sh` enforces this).
- **In-place only:** no reinstall, repartitioning, or edits to macOS, Apple boot policy, Stage 1,
  or firmware. Never open the encrypted Linux root from macOS.
- **Reversible EFI writes:** back up and verify every Linux EFI partition write with macOS
  `rollback stage2`. Never rebuild something already
  delivered under the same name; make a new revision.
- **Hardware gating:** test new Stage 2 builds with `aura-try` (one-boot trial; the watchdog does
  not arm on this Mac, so failed boots need a forced power-off before falling back). Never drive
  speakers without K114s protection data, never reuse sibling firmware or calibration, and stay on
  Omarchy's Edge channel (no Dev checkout).
- **Honest evidence:** label `owner-observed`, `agent-run`, and `replica/emulator` results clearly.
