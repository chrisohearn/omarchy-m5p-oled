# K114s offline QA and hardening

The sprint started on November 28, 2026, at 11:11 a.m. Pacific Time. The
starting revision of `main` was `1f3c998a357c4846d5c155d833de883eacee0875`.
[Tracking issue #306](https://github.com/chrisohearn/omarchy-m5p-oled/issues/306)

The repository assembles Omarchy Edge support for the Mac17,13. Linux update
guards protect the proven boot chain while candidate kernels and Stage 2
images are tried. The macOS repair tool works on the Linux EFI System Partition
and keeps backups there. Linux recovery sets live on the encrypted Linux root.

The sprint targets 50 distinct major defects or feature gaps verified on
`main` after merge. Architecture work has its own acceptance record. Each
sprint PR needs hosted replica CI and independent review of its exact head.
The owner retains physical hardware acceptance. The sprint uses synthetic
inputs and temporary replicas for testing.

| Area | Coverage at start |
| --- | --- |
| Linux update guards and rollback | Baseline pending |
| macOS repair and interrupted writes | Baseline pending |
| Kernel package identities and promotion | Coordinate with #292 and #305 |
| Physical boot, firmware, and peripherals | Owner acceptance outstanding |

Completed qualifying issues: 5 P1. Completed architecture batches: 0.

## Baseline

Ran on x86-64 Linux with Git 2.56.1, Bash 5.3.20 and Python 3.15.2 at
the starting revision.

- `bash tests/linux/run-r3.sh` passed 1,752 assertions without a failed
  assertion or a skipped test file. It exercised real pacman and detached
  signature validation inside temporary user namespaces.
- `bash tests/macos/test-no-original-uki.sh`,
  `bash tests/macos/test-promoted-esp.sh`, and
  `bash tests/macos/test-repair-tool-install.sh` passed 217 assertions across
  synthetic ESPs. Two optional local build-artifact checks skipped.
- Synthetic firmware, ADT, kernel config, USB, microphone and input parser
  tests passed. The fake-root boot-screen rebuild, initcpio sync, factory reset,
  brightness, USB diagnostics and Omarchy patch tests also passed.
- Historical macOS FAT and image tests require a macOS environment and
  owner-provided inputs. Physical boot, firmware and peripheral acceptance
  remain with the owner.

## Delivery

| Issue | Status | Evidence |
| --- | --- | --- |
| #306 · Replica CI | Merged and verified on main, excluded from the hardening count | #307, merge `6648fb5b2d99143c1323d0bf8da95235ff322663`. Hosted CI and independent review passed at `a114e79f69ed719263fdeb160f2c992fbe36410a`. |
| #308 · Recovery set completion | P1, verified and closed | #310, exact head `8086f857d817f39bc769ef314d74a288eda1b761` passed hosted CI and independent review. The release and recovery suites passed 165 and 58 assertions on merge `3ba3c6d14ae031fc4e0012dc6f46e099deb6fdf4`. |
| #309 · QEMU smoke result | P1, verified and closed | #311, exact head `87b0ebe130378af4dc3cbef48efa8726878c6e71` passed hosted CI and independent review. `bash tests/native/test-qemu-smoke.sh` passed all five synthetic cases on merge `81c61cfaddf4577e33d098f69e5101658ecb17e9`. |
| #312 · Native Aura source verification | P1, verified and closed | #317, exact head `e16cae22fd50c4cc51f15406c34f96efaba07de1` passed hosted CI and independent review. The synthetic Git fixture passed on merge `2a232470818fff7a3b283c77a86a0af8f3612a8a`. |
| #315 · Pre-install backup | P1, verified and closed | #318, exact head `07e8ea2ac0eb70f67dd7f4f69e24c225d3187c34` passed hosted CI and independent review. Merge `1bad78fbfc72712427e9bed585446eb0d0f374d2`. The installer suite passed 73 assertions on the combined wave. |
| #316 · Rollback space accounting | P1, verified and closed | #319, exact head `ac735c0d2730eebffe20d8a7bfb0f6d752c1045c` passed hosted CI and independent review. The guard suite passed 189 assertions on merge `0037cc53dd3130b4e13e33b3a4756d6ce159fefc`. |
| #313 · Limine menu publication | P1, in progress | The release fixture reproduced an intermediate menu, overwritten backup on retirement retry, and a partially applied `forget-image`. |
| #314 · Extras restore retry | P1, in review | #320. The sandboxed pacman fixture reproduced false success after an archive member could not be restored. |
| #321 · Native download retry | P1, in progress | A synthetic transfer left a partial database file. Exit 18 on the first call became a permanent cache hit on the retry. |

The synthetic macOS interruption confirmed that `rollback all` refuses
while the original boot menu still lacks the new entry. `rollback stage2`
restored Stage 2 and the original boot path remained usable. The outstanding
cleanup and retry problem ranks P2 on the observed evidence.

The package-slot architecture candidate depends on resolving overlap with
the active packaging change in #305. #292 already tracks the promoted
r3f/r3g package identity mismatch.

## Integration coverage

- The first merged wave at `81c61cfaddf4577e33d098f69e5101658ecb17e9`
  passed `bash tests/linux/run-r3.sh` with 1,755 assertions.
- Fourteen standalone synthetic hardware-diagnostic suites passed. They cover
  capture, GPU, input, media, parity, setup, sleep, snapshots, Vulkan, Widevine,
  Wi-Fi and camera command behavior in prepared test environments.
- The installer suite can read valid older backup layouts. A partial backup
  directory left by an older installer still requires inspection before undo.
- `K114S_CAND=r3f makepkg --printsrcinfo` and the equivalent r3g command
  report their original trial package names. The documented promoted pair
  uses the opposite slots. The #292 correction and common slot mapping will
  need integration against the packaging hunks in #305.
