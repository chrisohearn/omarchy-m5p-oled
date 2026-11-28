# K114s offline QA and hardening

The sprint started on November 28, 2026, at 11:11 a.m. Pacific Time in
`chrisohearn/omarchy-m5p-oled`. The starting revision of `main` was
`1f3c998a357c4846d5c155d833de883eacee0875`.
[Tracking issue #306](https://github.com/chrisohearn/omarchy-m5p-oled/issues/306)

**PARTIAL - BLOCKED.** The sprint verified and closed 53 P1 fixes on `main`
against a target of 50. That total includes the three accepted qualification
issues carried forward from #417. The hardening verification revision was
`d9f35a7b6a5105d5fed36631cf0cd1c1c3a045b7`. Architecture delivery is recorded separately below.

**First delivery wave.** Eleven qualifying issues were verified on
`main` and closed before discovery resumed. The initial code revision verified for this report was
`59ade5fa745f10bbd47f30fefdacc132c51b9eb8`.
[Initial report PR #332](https://github.com/chrisohearn/omarchy-m5p-oled/pull/332)

The repository assembles Omarchy Edge support for the Mac17,13. Linux update
guards protect the proven boot chain while candidate kernels and Stage 2
images are tried. The macOS repair tool works on the Linux EFI System Partition
and keeps backups there. Linux recovery sets live on the encrypted Linux root.

The sprint targets 50 distinct major defects or feature gaps verified on
`main` after merge. Architecture work has its own acceptance record. Each
sprint PR needs hosted replica CI and independent review of its exact head.
The owner retains physical hardware acceptance. The sprint uses synthetic
inputs and temporary replicas for testing.

| Critical journey | Coverage |
| --- | --- |
| Admit an update, arm a trial, recover or retire the old entry | Temporary Linux root and ESP. Sandboxed pacman exercised signed transactions, upgrade holds, free-space thresholds and archive restore. |
| Identify a damaged ESP, restore the boot chain and choose a valid default | Synthetic ESPs with independently generated images. Compared file hashes before and after refusal, interrupted writes, and retries at allocation boundaries. |
| Bootstrap the native build and validate smoke results | Local git repositories, temporary download cache, stub mirror, and fake QEMU exit/serial data. |
| Produce kernel packages and promote a candidate to Main | Package metadata and recipe/checker inspected. Shared slot work depends on #292 and #305. |
| Boot, recover from a hang and qualify peripherals | Synthetic ADT, firmware and diagnostic fixtures. Physical acceptance remains with the owner. |

The first wave comprised 11 P1, zero P0, zero F0, and zero F1.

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
- Synthetic parser checks included `tests/config/test_validate_config.py`,
  `tests/test-firmware-check.py`, `tests/test-adt-camera-facts.py` and
  `tests/test-adt-touchid-facts.py`. The fake-root boot-screen rebuild, initcpio
  sync, factory reset, brightness, USB diagnostics and Omarchy patch tests also
  passed.
- Historical macOS FAT and image tests require a macOS environment and
  owner-provided inputs. Physical boot, firmware and peripheral acceptance
  remain with the owner.

## Delivery

| Issue | Status | Evidence |
| --- | --- | --- |
| [#306](https://github.com/chrisohearn/omarchy-m5p-oled/issues/306) · Replica CI | Merged and verified on main, excluded from the hardening count | [#307](https://github.com/chrisohearn/omarchy-m5p-oled/pull/307), merge `6648fb5b2d99143c1323d0bf8da95235ff322663`. Hosted CI and independent review passed at `a114e79f69ed719263fdeb160f2c992fbe36410a`. |
| [#308](https://github.com/chrisohearn/omarchy-m5p-oled/issues/308) · Recovery set completion | P1, verified and closed | [#310](https://github.com/chrisohearn/omarchy-m5p-oled/pull/310), exact head `8086f857d817f39bc769ef314d74a288eda1b761` passed hosted CI and independent review. The release and recovery suites passed 165 and 58 assertions on merge `3ba3c6d14ae031fc4e0012dc6f46e099deb6fdf4`. |
| [#309](https://github.com/chrisohearn/omarchy-m5p-oled/issues/309) · QEMU smoke result | P1, verified and closed | [#311](https://github.com/chrisohearn/omarchy-m5p-oled/pull/311), exact head `87b0ebe130378af4dc3cbef48efa8726878c6e71` passed hosted CI and independent review. `bash tests/native/test-qemu-smoke.sh` passed all five synthetic cases on merge `81c61cfaddf4577e33d098f69e5101658ecb17e9`. |
| [#312](https://github.com/chrisohearn/omarchy-m5p-oled/issues/312) · Native Aura source verification | P1, verified and closed | [#317](https://github.com/chrisohearn/omarchy-m5p-oled/pull/317), exact head `e16cae22fd50c4cc51f15406c34f96efaba07de1` passed hosted CI and independent review. The synthetic Git fixture passed on merge `2a232470818fff7a3b283c77a86a0af8f3612a8a`. |
| [#315](https://github.com/chrisohearn/omarchy-m5p-oled/issues/315) · Pre-install backup | P1, verified and closed | [#318](https://github.com/chrisohearn/omarchy-m5p-oled/pull/318), exact head `07e8ea2ac0eb70f67dd7f4f69e24c225d3187c34` passed hosted CI and independent review. Merge `1bad78fbfc72712427e9bed585446eb0d0f374d2`. The installer suite passed 73 assertions on the combined wave. |
| [#316](https://github.com/chrisohearn/omarchy-m5p-oled/issues/316) · Rollback space accounting | P1, verified and closed | [#319](https://github.com/chrisohearn/omarchy-m5p-oled/pull/319), exact head `ac735c0d2730eebffe20d8a7bfb0f6d752c1045c` passed hosted CI and independent review. The guard suite passed 189 assertions on merge `0037cc53dd3130b4e13e33b3a4756d6ce159fefc`. |
| [#313](https://github.com/chrisohearn/omarchy-m5p-oled/issues/313) · Limine menu publication | P1, verified and closed | [#322](https://github.com/chrisohearn/omarchy-m5p-oled/pull/322), exact head `0698085304e698942b643e97257fd98a098f11bf` passed CI and independent review. The merged release suite passed 172 assertions at `9d28c0dceba915d6b98ed346631676d1f2ea3830`. |
| [#314](https://github.com/chrisohearn/omarchy-m5p-oled/issues/314) · Extras restore retry | P1, verified and closed | [#320](https://github.com/chrisohearn/omarchy-m5p-oled/pull/320), exact head `57f8f70655c603efb97489060b1d095c468dcf69` passed CI and independent review. The merged pacman replica passed 205 assertions at `5cec9743e76e89f24016b6f89192103859110797`. |
| [#321](https://github.com/chrisohearn/omarchy-m5p-oled/issues/321) · Native download retry | P1, verified and closed | [#323](https://github.com/chrisohearn/omarchy-m5p-oled/pull/323), exact head `d918d24101e416893427a7962daf031d4db78722` passed CI and independent review. The focused synthetic cache suite passed on merge `af72cd6cea673cebf91180897799aa772125307f`. |
| [#324](https://github.com/chrisohearn/omarchy-m5p-oled/issues/324) · Recoverable ESP recognition | P1, verified and closed | [#327](https://github.com/chrisohearn/omarchy-m5p-oled/pull/327), exact head `63d71b25ac5a96c223dcdcec94883ce90a2d6771` passed CI and independent review. The three synthetic macOS suites passed 224 assertions on merge `55879d1022c04528b0b84c4f234c28ad9da7a4a8`. |
| [#325](https://github.com/chrisohearn/omarchy-m5p-oled/issues/325) · Repair space | P1, verified and closed | [#329](https://github.com/chrisohearn/omarchy-m5p-oled/pull/329), exact head `155c0a4b8dc936a23bfb70631c154dc08ca2d41b` passed CI and independent review. The synthetic macOS suites passed 245 assertions on merge `59ade5fa745f10bbd47f30fefdacc132c51b9eb8`. |
| [#326](https://github.com/chrisohearn/omarchy-m5p-oled/issues/326) · Stale repair default | P1, blocked in draft | [#331](https://github.com/chrisohearn/omarchy-m5p-oled/pull/331), head `a3bf790ab3799fe502d5e3f51721c2fbd8c9d43f`. The promoted-ESP suite passed 241 checks. Independent review reproduced two remaining regressions. |
| [#328](https://github.com/chrisohearn/omarchy-m5p-oled/issues/328) · Stage 2 recovery guidance | P1, verified and closed | [#330](https://github.com/chrisohearn/omarchy-m5p-oled/pull/330), exact head `b669b1797b0e8cb12cc4f2db20d7aeab2538fa6e` passed CI and independent review. The release suite passed 174 assertions on merge `878ed5ab067233c7a5f786d2cfff8298358a08c3`. |

The remaining #326 failures involve an extra directive following the saved
block moving into a different entry, and a partial file from an unrelated
menu operation being mistaken for a pending restore. Two review rounds
replaced earlier blockers with two new blockers each. The correction stall
limit applies. Keep #331 in draft pending an authorized correction round.

The synthetic macOS interruption confirmed that `rollback all` refuses
while the original boot menu still lacks the new entry. `rollback stage2`
restored Stage 2 and the original boot path remained usable. The outstanding
cleanup and retry problem ranks P2 on the observed evidence.

The package-slot architecture candidate depends on resolving overlap with
the active packaging change in #305. #292 already tracks the promoted
r3f/r3g package identity mismatch.

The r2c bundle assembler's flat source-copy loop encounters directories in
the current tree. The README keeps delivered bundle revisions immutable.
The historical r2c inputs were unavailable, and generating a replacement
bundle was outside the sprint's validation.

Existing reports #295 through #301 concern local trial and recovery tooling.
The source needed to verify its installed behavior was outside the public
checkout. #203 and #208 concern agent credential state and depend on their
owning upstream paths. These issues remain on their original records.

## First-wave integration coverage

- The first merged wave at `81c61cfaddf4577e33d098f69e5101658ecb17e9`
  passed `bash tests/linux/run-r3.sh` with 1,755 assertions.
- The first-wave Linux tooling run at `878ed5ab067233c7a5f786d2cfff8298358a08c3`
  passed the same command with 1,786 assertions, zero failures and zero
  skipped test files. The Linux tooling and its tests match the last verified
  code revision of that wave byte for byte.
- On the first-wave code revision, `bash tests/macos/test-no-original-uki.sh`,
  `bash tests/macos/test-promoted-esp.sh` and
  `bash tests/macos/test-repair-tool-install.sh` passed 245 assertions. Two
  optional real build-artifact checks skipped.
- On the same revision, `bash tests/native/test-aura-base.sh`,
  `bash tests/native/test-qemu-smoke.sh`, and
  `bash tests/native/test-fetch-alarm-pkg.sh` passed. The last two used fake
  QEMU and mirror processes to exercise errors without a guest or a download.
- `bash build/check-publishable.sh` passed on the first-wave code revision.
- Fourteen standalone synthetic hardware-diagnostic suites passed. They cover
  capture, GPU, input, media, parity, setup, sleep, snapshots, Vulkan, Widevine,
  Wi-Fi and camera command behavior in prepared test environments.
- The installer suite can read valid older backup layouts. A partial backup
  directory left by an older installer still requires inspection before undo.
- `K114S_CAND=r3f makepkg --printsrcinfo` and the equivalent r3g command
  report their original trial package names. The documented promoted pair
  uses the opposite slots. The #292 correction and common slot mapping will
  need integration against the packaging hunks in #305.

The historical FAT32 fixtures require an owner-provided ESP snapshot and repair
bundle. The nightly post-update path also depends on a private script. The
sprint covers synthetic behavior and source review for these paths. Validating
current Edge hooks and rollbacks, unattended watchdog recovery and physical
device behavior requires owner-run checks on the Mac.

## Architecture pass

The pass started from `1423876ebd2bf0351ff9a35c2b3e8a65ceff9fd8` and verified
`19c085b42bc90aaaaa885e0f40295c1cb676c038` after the last code merge. The dependency map uses
Git-tracked import and source references, installer copy lists, pacman hook commands,
documented entry points and the fixtures that invoke them. Graphify is unavailable
on the Linux execution host. The review compared file history using the last 140
non-merge changes touching build, Linux, macOS, tooling, packaging and hardware
diagnostics. Packaging's recipe and checker had 17 and 13 touches,
`k114s-release` had 12, the overlay library had 10, and the macOS repair tool
and native setup had eight each.

| Area | Dependency and ownership | Maintenance decision |
| --- | --- | --- |
| Native build and Stage 2 | Native setup installs `k114s-dtb` and the shared compiler. The r3a wrapper stages its own overlay, then calls the same compiler. `make-stage2.sh` asks `k114s-fdt` for root board identity. | Keep source selection, native environment, and explicit PMP override with their wrappers. Change preprocessing or dtc warning discovery in one place. |
| ADT and DTB evidence | Firmware uses `build/k114s-adt.py`. Sound supplies its board-aware view to camera, HDMI, Kiwi, parity, Touch ID and USB4. DP audio and external display use display facts. Local lints, diff and fact readers share the release tool's FDT decoder. | Share framing and bounds. Keep the address translation, phandle policy, board predicates and output with the caller that owns each verdict. |
| Linux updates | `k114s-tooling-install` lays out the tools and hooks. `k114s-release` and its evidence and recovery commands use `k114s-lib.sh`. Release invokes pacman, whose hooks can take the same boot-partition lock. Release drops the lock for the transaction and reacquires it for verification. | One full writer owns the proven boot record. Trial states keep their own ordering and rollback requirements. |
| Downstream overlays | The pacman hook runs `omarchy-patches-apply`. It and the installer use `omarchy-patches-lib.sh` for target inventory, ownership and recoverable writes. The base-generation tool uses that library too. | Retain the shared transaction path established by #356–#358 and #393. Apply and undo have different ownership and failure outcomes. |
| Boot and macOS recovery | Linux status, the one-shot tool, the release library and the macOS tool each read Limine. The macOS repair and promotion helpers use `k114s_esp_tool.py` and ship through a separate recovery bundle. | The release parser uses physical menu order for editing. Status and one-shot resolve visible indices and collapsed entries. macOS must remain usable through the existing recovery bundle. |

The inspected imports and shell sources are one-way. At runtime the release
command and pacman hooks share the Limine lock. This map covers the checked entry
points and documented install routes. Owner-local scripts sit outside it.

### Completed batches

| Issue and pull request | Before and after | Exact head | Merge | Merged-tree verification |
| --- | --- | --- | --- | --- |
| [#423](https://github.com/chrisohearn/omarchy-m5p-oled/issues/423) / [#424](https://github.com/chrisohearn/omarchy-m5p-oled/pull/424) | Two compiler recipes became one. Native and r3a wrappers retain their own input rules. | `79d17c2394d203e7a80ff2b292991f08f930a1d5` | `c8b7190b642b2bb7e0939d2df8f848c53f1a48d4` | `test-dtb-source.sh` and `test-setup-downloads.sh` passed. The candidate reproduced the published R1 DTB hash. |
| [#422](https://github.com/chrisohearn/omarchy-m5p-oled/issues/422) / [#425](https://github.com/chrisohearn/omarchy-m5p-oled/pull/425) | Five ADT decoders became one. USB still refuses empty-property nodes at any depth. | `38702b8902f72bbbfd67d311d97873d596d537e5` | `e6710c92bc14911146a08d375f0cb0cf0c1e74cb` | Display 17, firmware 22 and USB 8 checks passed, along with parity compile and negative fixtures. |
| [#426](https://github.com/chrisohearn/omarchy-m5p-oled/issues/426) / [#428](https://github.com/chrisohearn/omarchy-m5p-oled/pull/428) | Seven diagnostics removed their local FDT walkers. The shared reader rejects unknown structure tokens and handles v16 and v17. | `d15216fd934e0e3e31379725e4af413d9125bdf7` | `caa8ba9d0b3764f0a443f2f34b81184be341f2e3` | Stage 2, USB, Touch ID and parity suites passed. Sound passed 56 checks. |
| [#427](https://github.com/chrisohearn/omarchy-m5p-oled/issues/427) / [#429](https://github.com/chrisohearn/omarchy-m5p-oled/pull/429) | Two full known-good writers became one. Manual capture, UKI retirement and Stage 2 promotion retain their own evidence selection. | `592c9c6308a3c39cc375520707efa6ae45c81dcd` | `19c085b42bc90aaaaa885e0f40295c1cb676c038` | Release 202 and UKI publication 28 checks passed, including failed publication and retry. |

Each completed batch passed independent exact-head review and Replica CI. The
issue records link the checks and preserve each batch's acceptance criteria.
The focused proof used temporary roots, locally compiled DTBs, synthetic ADT
bytes and stub hardware. The optional host speaker daemon check and the USB4
compile suite need inputs unavailable in this run.

### Pending design decisions

All admitted and unblocked batches are complete.

- The Linux status and one-shot readers duplicate Limine entry numbering and
  entry-ID generation. A shared reader is worthwhile once a compatible
  distribution route is agreed. The documented one-shot install copies one file,
  the lid-sleep installer can restore an older single-file helper, and the status
  command is installed separately. Requiring a new sibling library immediately
  would break those supported recovery and install paths. A migration needs
  version-mixed install and undo proof.
- Sharing a boot-menu implementation with macOS would require coordinating
  the on-ESP tool and existing recovery bundles. Revisit after the separate
  repair admission and compatibility issues are resolved.

The pass did not admit a generic shell utility layer, an overlay rewrite or a
release-command split by file size. Those changes would move the same lifecycle
rules to new callers or leave the same ownership decisions in place.

### Blocked architecture

- The kernel recipe and package checker both assign package names to candidates.
  The r3g and r3f pair demonstrates the drift tracked in
  [#292](https://github.com/chrisohearn/omarchy-m5p-oled/issues/292). Both
  callers also change in [#305](https://github.com/chrisohearn/omarchy-m5p-oled/pull/305).
  Resume after the owner merges or closes #305 and verify both old and current
  slots against the resulting package contract.

## Resumed delivery

The owner authorized two further correction rounds for #326 on November 28, 2026.
The installed correction command requires a D5b verdict from the sidecar. The
extension could not be admitted through that interface, so #331 remains in draft.
The owner also reserved disposition of #305. The #292 batch waits until the
owner merges or closes that PR.

| Issue | Merge and verification |
| --- | --- |
| [#334](https://github.com/chrisohearn/omarchy-m5p-oled/issues/334) · Compressed module qualification | [#335](https://github.com/chrisohearn/omarchy-m5p-oled/pull/335) at `360376d520ace0ed734ee9ccd4129a9835837480`. Exact head `40c6cbdfe612422f1bc127692dbc17ce85126567` passed CI and independent review. The synthetic release-check suite passed 90 checks on the merge revision. |
| [#333](https://github.com/chrisohearn/omarchy-m5p-oled/issues/333) · Interrupted Stage 2 promotion | [#338](https://github.com/chrisohearn/omarchy-m5p-oled/pull/338) at `b131f5e0402ddec57a3f7e7ac204a11b84c96e63`. Exact head `d624339aaa55b503bbbdac6491d3368f0f38defd` passed CI and independent review. The release suite passed 182 checks on the merge revision. |
| [#336](https://github.com/chrisohearn/omarchy-m5p-oled/issues/336) · Built-in trackpad binding | [#343](https://github.com/chrisohearn/omarchy-m5p-oled/pull/343) at `e86dca048e7b1a258de1ca3c5427e0a54a85421e`. Exact head `520fbca1261237f8a2b8879f831b9a06bb722b80` passed CI and independent review. The combined release suite passed 184 checks. |
| [#339](https://github.com/chrisohearn/omarchy-m5p-oled/issues/339) · Wi-Fi qualification journals | [#344](https://github.com/chrisohearn/omarchy-m5p-oled/pull/344) at `776acfb8583c014442da1589bbb52a10f5bbce3b`. Exact head `c0981848a544420645e6dffe07c80f33bb8901f1` passed CI and independent review. All 15 synthetic Wi-Fi checks passed on the merge revision. |
| [#340](https://github.com/chrisohearn/omarchy-m5p-oled/issues/340) · GPU soak kernel evidence | [#345](https://github.com/chrisohearn/omarchy-m5p-oled/pull/345) at `e34a109ce103e648153324284893219ffdac7ae8`. Exact head `93a63b253710434f32dd43fb4dfd96120c7221cb` passed CI and independent review. All ten synthetic GPU checks passed on the merge revision. |
| [#337](https://github.com/chrisohearn/omarchy-m5p-oled/issues/337) · Module cleanup ownership | [#352](https://github.com/chrisohearn/omarchy-m5p-oled/pull/352) at `7965d2023325e7a6f3695ee81acfd3fb0834982c`. Exact head `e6bdf52733cbd310c343147db49b8b7104b15ab4` passed CI and independent review. The release suite passed 190 replica checks. |
| [#342](https://github.com/chrisohearn/omarchy-m5p-oled/issues/342) · Audio undo ownership | [#347](https://github.com/chrisohearn/omarchy-m5p-oled/pull/347) at `cf658063608517664be8539f1e29e07759f7a049`. Exact head `00b1b7ea8b41fa3bd7933644743a90ef0d4bfc31` passed CI and independent review. The temporary-root suite passed 90 checks. The optional private PipeWire graph was skipped. |
| [#341](https://github.com/chrisohearn/omarchy-m5p-oled/issues/341) · One-boot cancellation | [#346](https://github.com/chrisohearn/omarchy-m5p-oled/pull/346) at `e35a4647e41757119b4f37d3536d817ece944142`. Exact head `4b1352101a1f27cf5a6db5d97252d3c90be56581` passed CI and independent review. The fake variable-store and lid suites passed 150 and 130 checks. |
| [#351](https://github.com/chrisohearn/omarchy-m5p-oled/issues/351) · Native bootstrap downloads | [#354](https://github.com/chrisohearn/omarchy-m5p-oled/pull/354) at `1346dcd98d71228b8718080b20aa4d64811f6364`. Exact head `84d8115a7de5e98de2e4f11b11a0ee0303f13c86` passed CI and independent review. Synthetic LLVM and Rust installer cache checks passed. |
| [#350](https://github.com/chrisohearn/omarchy-m5p-oled/issues/350) · Integration DTB inputs | [#353](https://github.com/chrisohearn/omarchy-m5p-oled/pull/353) at `650b0a8ea59837a853900b3e876b841a75f73fe1`. Exact head `39403f622eff176fe1e1a69e9bbf5718ecd9e79f` passed CI and independent review. Both wrappers passed with a minimal device-tree fixture. |
| [#349](https://github.com/chrisohearn/omarchy-m5p-oled/issues/349) · Module relocation comparison | [#355](https://github.com/chrisohearn/omarchy-m5p-oled/pull/355) at `dbe7f65fb1e75bb6481e509cd5b92636f0f01deb`. Exact head `57eeb44f473d461bf540a7c095db9716859d692c` passed CI and independent review. Synthetic AArch64 object comparison passed. #360 tracks reordering of independent relocations. |
| [#359](https://github.com/chrisohearn/omarchy-m5p-oled/issues/359) · Incoming titlebar ABI | [#362](https://github.com/chrisohearn/omarchy-m5p-oled/pull/362) at `3e387b3fd59d85f22e362c5c16bf73ff66aa9312`. Exact head `198c804fbab88d6d469c3dbf86ca4796d55b333a` passed CI and independent review. The installer and ABI helper passed 55 checks. |
| [#348](https://github.com/chrisohearn/omarchy-m5p-oled/issues/348) · Complete native R1 checkout | [#361](https://github.com/chrisohearn/omarchy-m5p-oled/pull/361) at `0bac823f60c8fc3a66aefbfca7374bd6f86652f6`. Exact head `ffe29dd8de5a73c9855c934344e3cf0622f72b61` passed CI and independent review. The R1, toolchain download and Aura source fixtures passed. |
| [#358](https://github.com/chrisohearn/omarchy-m5p-oled/issues/358) · Overlay refresh staging | [#364](https://github.com/chrisohearn/omarchy-m5p-oled/pull/364) at `da1fca7f719dca540b510429ad90bf0561337c93`. Exact head `c49b4ac249ec357f988295182313860a1d9e22e1` passed CI and independent review. All 127 synthetic overlay checks passed on the merge revision. |
| [#357](https://github.com/chrisohearn/omarchy-m5p-oled/issues/357) · Overlay undo recovery | [#363](https://github.com/chrisohearn/omarchy-m5p-oled/pull/363) at `df9dc97344cdf11d8be89d42263a760aa5b2ff4e`. Exact head `2c3a3cb6741ddfc1614e716e8c639d4525d6d60e` passed CI and independent review. The integrated overlay suite passed 137 checks. |
| [#365](https://github.com/chrisohearn/omarchy-m5p-oled/issues/365) · Known-good menu preparation | [#370](https://github.com/chrisohearn/omarchy-m5p-oled/pull/370) at `261e8bb03f28ea89cc9cfffa0fa7435d187abdd3`. Exact head `ec26da16ad833bffc3851cf3acd49f9e99c36a44` passed CI and independent review. The simulated release suite passed 194 checks. |
| [#368](https://github.com/chrisohearn/omarchy-m5p-oled/issues/368) · One-shot qualification evidence | [#372](https://github.com/chrisohearn/omarchy-m5p-oled/pull/372) at `d90bc0fb5447a6d75067cb8bba6328c8896cab81`. Exact head `8dc1bdaf77843759c653ed4c52cdf78baa4351b0` passed CI and independent review. The one-shot and lid-sleep suites passed 155 and 130 checks. |
| [#369](https://github.com/chrisohearn/omarchy-m5p-oled/issues/369) · Required Stage 2 recovery copy | [#378](https://github.com/chrisohearn/omarchy-m5p-oled/pull/378) at `c6927f48158713ee94cb1dd54be9543f94a76b45`. Exact head `8570e3722b75b6569906a3498c5abea80e9c07f4` passed CI and independent review. The recovery and release suites passed 78 and 194 checks. |
| [#367](https://github.com/chrisohearn/omarchy-m5p-oled/issues/367) · Stage 2 trial record publication | [#371](https://github.com/chrisohearn/omarchy-m5p-oled/pull/371) at `5ffb072169e3c046aecc6789df42cedca2d3a0e7`. Exact head `ef7de61faa027b58c59197f7647426c45605f158` passed CI and independent review. The release suite passed 198 replica checks. |
| [#374](https://github.com/chrisohearn/omarchy-m5p-oled/issues/374) · Per-module vermagic evidence | [#380](https://github.com/chrisohearn/omarchy-m5p-oled/pull/380) at `74a23ee6980564f2f34a08a9cce26e1c471d7787`. Exact head `708863fa74927c6c996ea7a9ea53415b7f43ac00` passed CI and independent review. The normal checker passed four synthetic archive cases. |
| [#375](https://github.com/chrisohearn/omarchy-m5p-oled/issues/375) · Complete initcpio slot inventory | [#381](https://github.com/chrisohearn/omarchy-m5p-oled/pull/381) at `af212383756c85c4a2e2152f0e5ccae57c65f063`. Exact head `8475eb4837b0f2e8ec495b2d72fd8fdb0a184a35` passed CI and independent review. The initcpio and overlay fixtures passed 15 and 137 checks. |
| [#356](https://github.com/chrisohearn/omarchy-m5p-oled/issues/356) · Recoverable exact overlay writes | [#377](https://github.com/chrisohearn/omarchy-m5p-oled/pull/377) at `4c3a5cbdb4f2da5217c992fb4da79f8e389262a0`. Exact head `bd1e76e7388f7609eca503029fdc215a3552ba99` passed CI and independent review. The combined overlay and initcpio fixtures passed 149 and 15 checks. |
| [#376](https://github.com/chrisohearn/omarchy-m5p-oled/issues/376) · Legacy ESP space measurement | [#382](https://github.com/chrisohearn/omarchy-m5p-oled/pull/382) at `57d6fcbf194fb50567142e01344c4ddebb2f3c50`. Exact head `6c7e901e052182cc17b4e2de76d87756e84ef5d0` passed CI and independent review. The guard suite passed 197 checks. |
| [#383](https://github.com/chrisohearn/omarchy-m5p-oled/issues/383) · Stage 2 board identity | [#387](https://github.com/chrisohearn/omarchy-m5p-oled/pull/387) at `fbc7d609e220e0c6f0a2e5d0ad5463353200c49d`. Exact head `425e5c2051cc4e940779a21d500a06b4bf295511` passed CI and independent review. Synthetic DTBs compiled with `dtc`. |
| [#386](https://github.com/chrisohearn/omarchy-m5p-oled/issues/386) · Numeric suspend counters | [#390](https://github.com/chrisohearn/omarchy-m5p-oled/pull/390) at `9abd20b58136208934c2d518aa09414f59f60950`. Exact head `30e68ab975a40344e34d9acd05ad9df7608356c7` passed CI and independent review. Fake power and `pm_test` cleanup. |
| [#384](https://github.com/chrisohearn/omarchy-m5p-oled/issues/384) · Display brightness evidence | [#389](https://github.com/chrisohearn/omarchy-m5p-oled/pull/389) at `e80760f9ccb369c134a2cc499c854ae45e616fc7`. Exact head `552a1326bea61f7db2bb02c710dbd2a9ca90d39b` passed CI and independent review. 42 display assertions. |
| [#385](https://github.com/chrisohearn/omarchy-m5p-oled/issues/385) · QEMU module workload | [#391](https://github.com/chrisohearn/omarchy-m5p-oled/pull/391) at `2a25e33a7be9f9403731e3dcc4b48dc9c9ed9a2f`. Exact head `e273c62ce516e2f0e80966b0a4fe31c01c9a9b3f` passed CI and independent review. 13 fake-QEMU cases and native setup download fixtures. |
| [#392](https://github.com/chrisohearn/omarchy-m5p-oled/issues/392) · Complete ESP trim backup | [#400](https://github.com/chrisohearn/omarchy-m5p-oled/pull/400) at `87a04cfadfc7b8f2dcf1de0096d772955c9e1607`. Exact head `cb1e1b86fbc27a42b530598e16c8d51fb17ab815` passed CI and independent review. 39 fake-root trim and restore checks. |
| [#393](https://github.com/chrisohearn/omarchy-m5p-oled/issues/393) · Unresolved overlay undo | [#401](https://github.com/chrisohearn/omarchy-m5p-oled/pull/401) at `be06491392f9b460f4e065aae532b7077759b88d`. Exact head `64b8104ba48258c8a9cafd1dd592e7e28c804bfb` passed CI and independent review. 158 simulated package overlay assertions. |
| [#395](https://github.com/chrisohearn/omarchy-m5p-oled/issues/395) · Complete greeter Lua reads | [#402](https://github.com/chrisohearn/omarchy-m5p-oled/pull/402) at `32a6d9f2bca0dc0451197e9c3e7cd43f9206950e`. Exact head `eb95057ce69ee9117b71f3a99a691bbcc5ba7786` passed CI and independent review. 27 greeter and 204 display runbook assertions. |
| [#396](https://github.com/chrisohearn/omarchy-m5p-oled/issues/396) · Staged desktop colour rendering | [#404](https://github.com/chrisohearn/omarchy-m5p-oled/pull/404) at `c9ef7230b8f510737d482c9a1617cf0cafe0d49b`. Exact head `43cae05f590b27f87504d35f50b84d75cca23659` passed CI and independent review. 30 fake configuration assertions. |
| [#399](https://github.com/chrisohearn/omarchy-m5p-oled/issues/399) · Verified VRR connector output | [#405](https://github.com/chrisohearn/omarchy-m5p-oled/pull/405) at `ab2ab78ad27aa4c6126e62ece659ad91d015d5c9`. Exact head `c62ad9ee60b379206e06c74904c8e6b946dfd1d9` passed CI and independent review. 44 synthetic display assertions. |
| [#366](https://github.com/chrisohearn/omarchy-m5p-oled/issues/366) · Verified rebuilt UKI and retry | [#388](https://github.com/chrisohearn/omarchy-m5p-oled/pull/388) at `64837a376914222888b4f64df44abc8da71a0121`. Exact head `063578f5fa4f3f2dfc77dbfc177d56ef1f5befe5` passed CI and independent review. 28 publication, 214 sandboxed pacman and 198 release assertions. |
| [#394](https://github.com/chrisohearn/omarchy-m5p-oled/issues/394) · Complete lid-sleep backup | [#403](https://github.com/chrisohearn/omarchy-m5p-oled/pull/403) at `af6c3da6d3778040d14db07a8eb7b039e3a111b0`. Exact head `47ec86db72481d7f314a4445b307ee6dc7447635` passed CI and independent review. 168 lid-sleep and 24 sleep-gate assertions. |
| [#397](https://github.com/chrisohearn/omarchy-m5p-oled/issues/397) · Staged headphone profile replacement | [#407](https://github.com/chrisohearn/omarchy-m5p-oled/pull/407) at `f15b5dc7a064e3484019c56253b90fff422871c9`. Exact head `997e99a2c56b64ef5ee4221110dff552fe81eeff` passed CI and independent review. 92 scoped audio checks. The optional PipeWire graph was skipped for this change. |
| [#398](https://github.com/chrisohearn/omarchy-m5p-oled/issues/398) · Required microphone limiter | [#414](https://github.com/chrisohearn/omarchy-m5p-oled/pull/414) at `a6c5379aef3cfb6bb5d127237053790a5359cfec`. Exact head `93dd7dae0fbaf4b34ffc182a1ff58d324c12e6b3` passed CI and independent review. 96 audio assertions, including startup of the plain graph on a private PipeWire socket. The optional beamformed graph requires Triforce. |
| [#408](https://github.com/chrisohearn/omarchy-m5p-oled/issues/408) · Offline r2c assembly | [#415](https://github.com/chrisohearn/omarchy-m5p-oled/pull/415) at `54d3d327cdf7acfe787175fd1c764cf1b3764199`. Exact head `3f4fe853107b23734c51becc812a914a1ed403ac` passed CI and independent review. Five synthetic bundle assembly cases, including publication failures and retry. |
| [#406](https://github.com/chrisohearn/omarchy-m5p-oled/issues/406) · Pinned Aura reference build | [#413](https://github.com/chrisohearn/omarchy-m5p-oled/pull/413) at `207172e51a708e6f9450f68a61337fd505e26434`. Exact head `b64413cec9f4600f23da68be24618589c740250e` passed CI and independent review. Local repositories and a stub toolchain proved refusal after source drift and continued named-variant support. |
| [#409](https://github.com/chrisohearn/omarchy-m5p-oled/issues/409) · Complete LLVM extraction | [#416](https://github.com/chrisohearn/omarchy-m5p-oled/pull/416) at `2973d3e27a805d6300cc154d67c47f06c8cb1cc0`. Exact head `896ddd84913a04d35ccd262e3b44adc9ad58f0d1` passed CI and independent review. Offline tests covered extractor failure, truncated libclang, cache recovery and healthy legacy reuse. |
| [#410](https://github.com/chrisohearn/omarchy-m5p-oled/issues/410) · Nonempty package firmware | [#420](https://github.com/chrisohearn/omarchy-m5p-oled/pull/420) at `98c1286d08e528c3fe31e55adf7dc4977808b936`. Exact head `d1e523a9637e8e27fecd79bdd13695a1ac2b64d8` passed CI and independent review. All 13 synthetic firmware checks passed on main. |
| [#411](https://github.com/chrisohearn/omarchy-m5p-oled/issues/411) · Incomplete owner-session results | [#419](https://github.com/chrisohearn/omarchy-m5p-oled/pull/419) at `45335bbb36de166d5ac446cb0fcecb9ef1e19746`. Exact head `fcd8e0f9baed86e81bc417598ae0fd6a4588999f` passed CI and independent review. The 13-assertion stubbed owner-session self-test passed on main. |
| [#412](https://github.com/chrisohearn/omarchy-m5p-oled/issues/412) · Successful capture finalization | [#418](https://github.com/chrisohearn/omarchy-m5p-oled/pull/418) at `d9f35a7b6a5105d5fed36631cf0cd1c1c3a045b7`. Exact head `a7c939a216a77de9ba8f1844d293810d20134289` passed CI and independent review. All 17 closed-PATH checks passed on main. |

## Resumed integration coverage

- The Linux update-tooling replica run passed 1,948 assertions, with zero
  failures and zero skipped test files. The run used a temporary source export
  of `21946b58dfcb0f3f4eb27b6f72a741b6d34a9e22` and omitted the single
  assertion that probes the host's mount path. The suite exercised signed
  pacman transactions, release preparation and rollback, one-shot handling,
  ESP trim and restore, and the synthetic display runbooks.
- The three macOS recovery replicas passed 245 assertions with two optional
  real artifact checks skipped. The r2c assembler passed five separate
  synthetic publication cases.
- All eight native fixtures, the five bundle assembly cases and
  `bash build/check-publishable.sh` passed at the final verified code revision.
  Files used by the Linux update-tooling and macOS repair suites match the
  replica run inputs. The official LLVM archive and native toolchain
  installation remain outside the synthetic proof.
- The overlay fixture passed 158 assertions. The boot splash and initcpio
  rebuild fixtures passed 22 and 15 assertions respectively.
- The audio installer and private PipeWire run passed 96 assertions. The
  plain graph initialized with the signed LSP package extracted into scratch.
  The optional beamformed graph requires Triforce.

- The three qualification suites passed 43 assertions at `d9f35a7b6a5105d5fed36631cf0cd1c1c3a045b7`.
  They used synthetic firmware, a stubbed owner session, and fake recorders
  with real shortened deadlines. A separate check used a generated H.264 clip
  and real `ffprobe`. The publishability scan also passed.

## Outstanding work

- [#326](https://github.com/chrisohearn/omarchy-m5p-oled/issues/326) and [draft #331](https://github.com/chrisohearn/omarchy-m5p-oled/pull/331)
  need a supported D5b verdict to admit the two owner-authorized correction
  rounds. Review reproduced repair-entry boundary and pending-menu provenance
  failures in the draft.
- [#292](https://github.com/chrisohearn/omarchy-m5p-oled/issues/292) stays blocked on
  [#305](https://github.com/chrisohearn/omarchy-m5p-oled/pull/305). Once the owner merges or closes that PR,
  recheck the resulting package contract before sharing the slot mapping.
  [#373](https://github.com/chrisohearn/omarchy-m5p-oled/issues/373) also waits on #305 for its separate
  embedded kernel configuration check.
- Historical FAT32 recovery and nightly post-update verification need
  owner-held inputs. Physical boot, current Edge update and rollback, watchdog
  recovery, and peripherals remain with the owner.
