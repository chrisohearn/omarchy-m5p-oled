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

Checked on GitHub 2026-12-23; the first row 2026-12-25.

| Item | What it is about | What is missing |
| --- | --- | --- |
| [linux #7199](https://github.com/aurora-silicon/linux/issues/7199) | Our kernels built from `main` after `44e5d71a3b36` reset or lock the Mac under desktop load, Linux 7.4.0 (`7fae326c912d`) too ([what is known](docs/kernel.md#the-crash-in-newer-kernels)) | The 7.4.0 result is not in the issue yet; the owner approves the text first. A contributor's K114s ran 31 minutes under GNOME on a stock kernel without a reset. Another contributor points to the stack overflow that the open [#7757](https://github.com/aurora-silicon/linux/pull/7757) fixes; the stack sizes in our own builds fit, and that is not in the issue either. Still to do: the owner's decision on r3w.spk, and Hyprland and Electron load on a stock kernel |
| [linux #3107](https://github.com/aurora-silicon/linux/issues/3107) | Turning on variable refresh rate crashes the display coprocessor | The panel's real rate at 120, 60 and 24 fps, measured with the paced modes now in `main`. See [VRR](docs/r3-vrr.md) |
| [speakerguardd #188](https://github.com/aurora-silicon/speakerguardd/issues/188) | Speaker protection for this Mac | Our result with the released packages. A draft is held for the owner: `git show 9ca10dd:docs/upstream-drafts/speakerguardd-174-k114s-aid49-confirmation.md` |
| [omarchy-mac-pkgs #157](https://github.com/omacom/omarchy-mac-pkgs/pull/157), [#146](https://github.com/omacom/omarchy-mac-pkgs/issues/146) | Microphone names and rules for K boards; here as local patch `0004` | Conflicts with `main` again; then a new review |
| [omarchy-mac-pkgs #187](https://github.com/omacom/omarchy-mac-pkgs/pull/187) | Check an owner-managed boot chain after an update | Review |
| [omarchy-mac-pkgs #153](https://github.com/omacom/omarchy-mac-pkgs/issues/153) | The battery percentage in the bar is lower than macOS shows; worked around in `linux/power/` | An upstream fix |
| [omarchy-mac-pkgs #148](https://github.com/omacom/omarchy-mac-pkgs/issues/148) | The notch covers the bar | Nothing for this Mac: `omarchy-mac` ships the entry since 0.2.13. The issue can be closed |
| [omarchy #18954](https://github.com/omacom/omarchy/issues/18954) | A channel switch drops the package holds and downgrades the kernel and loader | An upstream fix |
| [omarchy #21248](https://github.com/omacom/omarchy/pull/21248) | Sign in to Claude again when old credentials are malformed | Review |
