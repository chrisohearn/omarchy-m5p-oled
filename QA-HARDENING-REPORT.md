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

Completed qualifying issues: 2 P1. Completed architecture batches: 0.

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
| #312 · Native Aura source verification | P1, in progress | A synthetic checkout reproduced the false success on rerun. The pinned source and digest-verified patches reproduced the intended Aura tree `a708dc46429358b16e84a8852e3397f029981c11`. |

The synthetic macOS interruption confirmed that `rollback all` refuses
while the original boot menu still lacks the new entry. `rollback stage2`
restored Stage 2 and the original boot path remained usable. The outstanding
cleanup and retry problem ranks P2 on the observed evidence.

The package-slot architecture candidate depends on resolving overlap with
the active packaging change in #305. #292 already tracks the promoted
r3f/r3g package identity mismatch.
