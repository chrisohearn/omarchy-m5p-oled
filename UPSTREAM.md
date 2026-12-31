# Reporting upstream

Results and fixes for this Mac go back to the projects they belong to, through each project's normal
public channel, from the owner's GitHub account.

## What is worth sending

1. **Hardware results** for `Mac17,13` / `apple,k114s` / board-id `0x14`, when this machine really shows
   something: what was tested, the date, the exact kernel, loader, device tree and firmware revisions, the
   steps, the result and the limits.
2. **Small fixes**, with their source, what they depend on, why this Mac needs them and which tests ran.
   A fix that only passed software tests is offered as not tested on hardware.
3. **Regressions** met when an upstream change reaches this Mac, with our own local changes named.

## Rules

- Say how each result was seen: **owner-observed** (the owner saw or photographed it), **agent-run** (a
  command the AI agent ran on the Mac or a build host) or **replica** (a test or emulator without the Mac).
  One machine is not an independent reproduction.
- Nothing "works on the Mac" because it compiled or booted in QEMU.
- Read the destination's contributing rules, templates and AI policy first. Use the existing thread. Send
  one report per result, with a cross-link only where it helps.
- Before sending, search the destination for an earlier report of the same result, the owner's own included.
  After sending, read the post back and update the table below.
- Original authors keep their authorship. Never write `Signed-off-by`, `Tested-by` or legal assent for
  anyone. A CLA or DCO that needs the owner is the owner's action.
- Never include Apple firmware, tickets or calibration, MAC addresses, network names, serial numbers,
  credentials, backups, or unredacted logs and photos.
- A post written by the AI agent says so, in the way the destination's rules allow.

## The owner's standing decisions

- He approves the exact text of every report, comment and pull request before it goes out. (On 2026-11-14 he had allowed them
  without that; his newer general rule replaces it.)
- The Mac stays on Omarchy's Edge channel, and `omarchy-dev` stays installed.
- A package is held back only until the channel ships the K114s fix. Then the hold goes, without asking him.
  [Edge updates](docs/edge-update-path.md) says what a boot package has to pass first.

## Where things go

| Subject | Project |
| --- | --- |
| Kernel | [aurora-silicon/linux](https://github.com/aurora-silicon/linux), branch `main` |
| Graphics | [aurora-silicon/mesa](https://github.com/aurora-silicon/mesa), branch `aurora-wip` |
| Loader | [aurora-silicon/aura](https://github.com/aurora-silicon/aura) |
| Speaker protection | [aurora-silicon/speakerguardd](https://github.com/aurora-silicon/speakerguardd) |
| Omarchy, and its Mac packages | [omacom/omarchy](https://github.com/omacom/omarchy), [omacom/omarchy-mac-pkgs](https://github.com/omacom/omarchy-mac-pkgs) |
| Installing Omarchy on a K114s | [betizzel/omarchy-m5](https://github.com/betizzel/omarchy-m5), which accepts this board since its [#13](https://github.com/betizzel/omarchy-m5/pull/13) ([board page](https://github.com/betizzel/omarchy-m5/blob/main/docs/boards/k114s.md)) |

## Open items

Checked on GitHub 2026-12-31.

| Item | What it is about | What is missing |
| --- | --- | --- |
| [linux #7199](https://github.com/aurora-silicon/linux/issues/7199) | Our kernels built from `main` after `44e5d71a3b36` reset or lock the Mac under desktop load, Linux 7.4.0 (`7fae326c912d`) too ([what is known](docs/kernel.md#the-crash-in-newer-kernels)) | Our update, with the 7.4.0 (r3v) hard lock and our `llvm-objdump` stack sizes, was [posted on 2026-12-25](https://github.com/aurora-silicon/linux/issues/7199#issuecomment-8077549724). A contributor's K114s ran 31 minutes under GNOME on a stock kernel without a reset. On 2026-12-25 another contributor pointed to the `drm/asahi` stack overflow that the open [#7757](https://github.com/aurora-silicon/linux/pull/7757) fixes. Our own builds fit that, but do not prove it: `llvm-objdump` shows `drain()` using 800 B of stack in r3s and 1,808 B in r3t and r3v (agent-run). `r3w.spk` (7.4.0 plus #7757 at `0c4db902`) is built and starts in an emulator, not yet on the Mac. In it `drain()` uses 864 B, `Vacated::drop()` 16 B and `rearm_compute` 5,712 B. On 2026-12-31 the owner chose to wait until #7757 is merged before r3w.spk soaks on Backup. Still to do then: that soak, and Hyprland and Electron load on a stock kernel |
| [linux #3107](https://github.com/aurora-silicon/linux/issues/3107) | Turning on variable refresh rate crashes the display coprocessor | The panel's real rate at 120, 60 and 24 fps, measured with the paced modes now in `main`. See [VRR](docs/r3-vrr.md) |
| [speakerguardd #188](https://github.com/aurora-silicon/speakerguardd/issues/188) | Speaker protection for this Mac | Our result with the released packages. On 2026-12-31 the owner chose not to post for now. First comes an owner listening test on `speakerguardd-v2 1.0.0alpha.2-27`, then approval of the exact text |
| [omarchy-mac-pkgs #157](https://github.com/omacom/omarchy-mac-pkgs/pull/157), [#146](https://github.com/omacom/omarchy-mac-pkgs/issues/146) | Microphone names and rules for K boards; here as local patch `0004` | A new review by `@scottjones`, whose request for changes still blocks the merge, although the two changes asked for on 2026-12-06 are in the branch. `@maralcbr` is also asked to review. All five GitHub checks are green on `7a6faeb`: `build`, `Shellcheck`, `Scope and architecture gates`, `Resolve aarch64 package sets`, and `Package, integration and tooling suites`. Greptile's summary gives that commit 5/5, but its separate `Greptile Review` check is still missing. We rebased it onto `4ff86e7` and pushed `7a6faeb` on 2026-12-30, with a [comment](https://github.com/omacom/omarchy-mac-pkgs/pull/157#issuecomment-8242661966). That settled the conflict with #438 in `mac-manual/content/12-hardware.md` and kept `@omarchybot`'s relative runtime fix (`0068769`); it now merges without conflicts. After the merge [all of `0004` can go](docs/platform-data.md#what-the-patch-changes) |
| [omarchy-mac-pkgs #187](https://github.com/omacom/omarchy-mac-pkgs/pull/187) | Check an owner-managed boot chain after an update | A maintainer's review, and approval to run the test workflows. It merges without conflicts |
| [omarchy-mac-pkgs #153](https://github.com/omacom/omarchy-mac-pkgs/issues/153) | The battery percentage in the bar is lower than macOS shows; worked around in `linux/power/` | A maintainer's decision on the open [#298](https://github.com/omacom/omarchy-mac-pkgs/pull/298). `omarchybot` asked for a test of it on this Mac first, with our workaround off. That test passed on 2026-12-25 (agent-run) with #298 at `2f8f3436`, the real `upower.service` and UPower `1.91.6-1`, while the SMC said 82%: 78.7959% before, 82% with #298, 78.8452% after taking it out. The [reply with all three readings](https://github.com/omacom/omarchy-mac-pkgs/pull/298#issuecomment-8078934227) was posted on 2026-12-25; `omarchybot` now asks a maintainer to review it |
| [omarchy #18954](https://github.com/omacom/omarchy/issues/18954) | A channel switch drops the package holds and downgrades the kernel and loader | An upstream fix |
| [omarchy #25790](https://github.com/omacom/omarchy/pull/25790) | Tell two Claude organizations under one login apart ([why it matters here](docs/omarchy-patches.md)) | A maintainer's merge. `@omarchybot` pushed `44f95e92a` and posted **Recommend: Merge** on 2026-12-29; all checks passed, Greptile gave 5/5, and it merges without conflicts. Its tests use made-up accounts (replica); no live sign-in was tried. It supersedes [#18681](https://github.com/omacom/omarchy/pull/18681), [#16144](https://github.com/omacom/omarchy/pull/16144) and [#21697](https://github.com/omacom/omarchy/pull/21697), which change the old Python scripts and are still open |

Merged on 2026-12-28: [omarchy-mac-pkgs #176](https://github.com/omacom/omarchy-mac-pkgs/pull/176) (Touch ID on M5 MacBooks) and
[omarchy-pkgs #2560](https://github.com/omacom/omarchy-pkgs/pull/2560) (`speakerguardd-v2`, opt-in). What each still lacks for this Mac is in
[Edge updates](docs/edge-update-path.md#what-still-has-to-come-from-upstream).

Closed on 2026-12-29: [omarchy #21248](https://github.com/omacom/omarchy/pull/21248) (sign in to Claude again when old credentials are malformed). The Go
rewrite [#24937](https://github.com/omacom/omarchy/pull/24937) [already handles it](https://github.com/omacom/omarchy/pull/21248#issuecomment-8207331358).

Closed on 2026-12-30: [omarchy-mac-pkgs #148](https://github.com/omacom/omarchy-mac-pkgs/issues/148) (the notch covers the bar), as completed, with a
[comment](https://github.com/omacom/omarchy-mac-pkgs/issues/148#issuecomment-8242655887). `omarchy-mac` has shipped the 3024×1986 entry since `0.2.8-1`.
