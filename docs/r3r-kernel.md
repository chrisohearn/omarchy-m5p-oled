# r3r.spk: Promoted Stage B Main (2026-12-18, owner-attended)

Main is `linux-k114s-r3b 7.3.0.r3r.spk-1`, kernel release `7.3.0-17.v272-30-k114s-r3r-spk-ARCH`.
Backup is [r3q.spk](r3q-kernel.md). The Main package is `linux-k114s-r3b-7.3.0.r3r.spk-1-aarch64.pkg.tar.xz`
(33,570,432 bytes, SHA-256 `1127e9576bed53840b1b6d27d58fa837cace6be7d949449fb45d639fa51fc42b`), verified with
`check-package.sh` against `linux-aurora`, with no file overlap with the `r3q.spk` Backup.

## Live promotion (2026-12-18, owner-attended)

- **One-shot Backup trial** (boot `521c8e6f-2641-4c04-b4a9-51e249130d5c`): every `postboot-check.sh` gate passed:
  Mesa `bd50f4012328f937e44be2ec4b7ce6de94690091`, Touch ID (`apple_sep`, 1 enrolled identity restored, unlock
  preflight passed), `v2=1` speakers, camera, 120 Hz, Zink/Vulkan, `apple-sio probe: 0`, `PMP refused-aux: 0` and
  0 failed units. It also cold-boot verified the PR #525 Bluetooth fix: `k114s-bt-address@hci0.service` ended with
  `status=0/SUCCESS` in 1 s, the separate Linux address was active, `Powered: yes`, 0 latches.
- **Promotion** (boot `c255c7eb-0e5f-4fa2-92b7-baf89940ffaf`): `r3r.spk` went to Main and `linux-k114s 7.3.0.r3q.spk-1`
  rotated to Backup. Stale Bluetooth failure latches from before PR #525 were cleared. All checks passed, with 0 failed
  system and user units and `p9.sh` PASS.
- The official signed Omarchy `aura 1.0.0b21.3-1` and `r3r` device tree Stage 2 were promoted right after
  ([stage2-b21.md](stage2-b21.md)).

The sections below are the 2026-12-17 record of the earlier Backup candidate build and staging.

## Source and safety checks

[Aurora Linux 83a914b881b8](https://github.com/aurora-silicon/linux/commit/83a914b881b8eeebb464d0ae30cf2f1c600230af)
is 143 commits ahead of r3q's base. It adds T6050 display idle caching (#6580), fixes early
display sleep handling (#6636) and reverts the T6050 CPU energy model (#6675).

The [series](../patches/linux/r3r-spk.series) carries only the NOR write gates. The r3q patch applied
cleanly and has the same stable patch ID after re-export. No patches were dropped. QSPI remains
disabled and read-only, with no GD25UF64E write permission, flash child or NVRAM alias.
The patched Git tree is `676f4ad31391c70bfc1184e7046a926f196dea98`. Set
`localversion.10-pkgrel` to `-17.v272-30-k114s-r3r-spk` and use `K114S_CAND=r3r.spk` for packaging.

The base includes #3458 and #3461 for headset audio and #5595 for speakers. The K114 mapping still
uses `macaudio_j716_cfg` with `.spk_v2_only = true`. The macaudio source is unchanged from r3q.
Running `olddefconfig` on r3q's configuration produced a byte-identical file, including capture
privacy mode 1 with automatic indicator style, disabled SoC sleep and modular NTSYNC.

## Agent-run checks and staging

The image passed all 388 configuration requirements and the QEMU shell smoke test.
Both package checks passed without skips against `linux-k114s-r3b` and `linux-aurora`.
All 1,976 modules matched the release, depmod found no unresolved symbols, and the 46
device trees passed the package checks. The compiler warned about unused code and driver
locking. Fakeroot reported two unrecognized payloads. All 2,592 archive entries were
root-owned, and both installed kernels passed the kit's package integrity check.

| Artifact | SHA-256 |
| --- | --- |
| Backup package (33,586,024 bytes) | `c6af2f15c1769ff23fbf307eca3acfc75e3ae6d45ba16cd2d447a75c9477a487` |
| Image | `b9d0a3156a838bd260127d1d80a53eef2c129c2499c545dbf3cde0ca41dea99f` |
| Config | `2d178cbcde5d83d285aadab7d2dbe12d283edcf5393cd963bf45f3d4374c388a` |

The r3r recovery kit saves the r3p Backup package, both boot images, Limine menu, P9 and
package holds. The transaction rebuilt only Backup. Three transaction-local hooks verified
the existing boot files in place of Stage 2 updates. The menu matched the saved copy except
for Backup's hash and version. Main, both Stage 2 files and package holds matched their
pre-install checksums. P9 passed with the new Backup pin. Main remains the next boot,
with no one-shot pending. Hardware testing of r3r was still pending then.
