# Provenance and licenses

This repository's own files are MIT, see [LICENSE](LICENSE). The files below come from other projects, or
are based on them, and keep their authors and licenses. Where a row says MIT, the terms are the ones in
`LICENSE` with the copyright line given here. The other license texts are at <https://spdx.org/licenses/>.

| Path | Where it comes from | Authors | License |
| --- | --- | --- | --- |
| `patches/linux/0001-K114s-keep-the-boot-NOR-write-gates.patch` | Written here. Changes files of [aurora-silicon/linux](https://github.com/aurora-silicon/linux): `t6050-k114s.dts`, `spi-apple-qspi-policy.h`, its KUnit test and `qspi-nvram-tests.py` | This repository; the changed files by the Aurora Silicon and Asahi Linux contributors | As the files it changes: GPL-2.0-only; the device tree GPL-2.0-or-later OR MIT |
| `patches/linux/config/k114s-required.config` | Written here. The lines marked `[recipe]` restate `j714s-required.config` of [betizzel/omarchy-m5](https://github.com/betizzel/omarchy-m5) | Copyright (c) betizzel and omarchy-m5 contributors, for those lines | MIT |
| `build/validate-config.py`, `build/native/kmake` | Method of betizzel/omarchy-m5 `installer/recipes/linux-aurora-j714s`, rewritten | Copyright (c) betizzel and omarchy-m5 contributors | MIT |
| `patches/omarchy/0001-claude-account-by-user-and-organization.patch` | [omacom/omarchy #18681](https://github.com/omacom/omarchy/pull/18681), which carries #16144, adapted here | Michele Di Giovanni (mikjkd), Viktor Tar (viktortar98), Omarchybot | MIT, Copyright (c) David Heinemeier Hansson |
| `patches/omarchy/*.patch`, `patches/omarchy/*.base/` | The other patches are written here. The `.base` folders are unmodified files of [omacom/omarchy](https://github.com/omacom/omarchy) and, for `0004`, [omacom/omarchy-mac-pkgs](https://github.com/omacom/omarchy-mac-pkgs). The patch or [its page](docs/omarchy-patches.md) names the release | Omarchy contributors | MIT, Copyright (c) David Heinemeier Hansson |
| `linux/90-mkinitcpio-install.hook`, `linux/90-mkinitcpio-apple-install.hook` | [limine-mkinitcpio-hook 1.41.0-3](https://github.com/omacom/omarchy-pkgs/tree/77765be39401a5a3b0a57973742cd8c730fb6e62/pkgbuilds/limine-mkinitcpio-hook), with the kernels of this Mac | Zesko; mkinitcpio and Omarchy contributors | GPL-3.0 |
| `linux/91-omarchy-mac-boot-initramfs.hook` | The hook of the same name in omarchy-mac-boot (omacom/omarchy-mac-pkgs), with another action | Omarchy contributors | MIT, Copyright (c) David Heinemeier Hansson |
| `linux/update-boot-ctxr-k114s`, `linux/k114s-booted-esp` | betizzel/omarchy-m5: its J714s `update-boot-ctxr` hook, and the identity test of `aurora-boot-mounts-generator` (`0abeef96`) | Copyright (c) betizzel and omarchy-m5 contributors | MIT |
| `linux/k114s-edge-check` | Method of `lib/update_preflight.py` in [nickfoy/omarchy-m3-max](https://github.com/nickfoy/omarchy-m3-max) (`8c16310`), rewritten | Copyright (c) 2026 omarchy-m3-max contributors | MIT |
| `linux/audio/share/mic-beamformer.json` | Structure of `firs/j314/mic.json` in [asahi-audio](https://github.com/AsahiLinux/asahi-audio) | Copyright The Asahi Linux Contributors | MIT |
| `linux/audio/ucm2/aop_audio-k114-HiFi.conf` | After `aop_audio/3chan/HiFi.conf` of [alsa-ucm-conf-asahi](https://github.com/AsahiLinux/alsa-ucm-conf-asahi), as packaged in alsa-ucm-conf-aurora | Copyright (c) 2022, Asahi Linux Contributors | BSD-3-Clause |
| `packaging/plymouth-k114s/` | [Arch Linux's plymouth package](https://gitlab.archlinux.org/archlinux/packaging/packages/plymouth) 26.134.222-3. `0001-*.patch` is written here, against Plymouth | Arch Linux contributors, named in the `PKGBUILD` | 0BSD, see `LICENSE` in that folder; the patch as Plymouth, GPL-2.0-or-later |
| `dts/`, `releases/r1/src/*.dts*` | aurora-silicon/linux `t6050-k114s.dts`, `t6050-k114-k116.dtsi` and `t6050-k116s.dts` (pull requests 1025, 1648, 1688, 1789, 1859), ported to this Mac | The Asahi Linux Contributors, Aurora Silicon contributors, Jens Axboe, Joshua Warren | GPL-2.0-or-later OR MIT, see the first line of each file |
| `releases/r1/src/pr1568.patch`, `pr1830.patch` | aurora-silicon/linux pull requests [1568](https://github.com/aurora-silicon/linux/pull/1568) and [1830](https://github.com/aurora-silicon/linux/pull/1830) | Joshua Warren; Jens Axboe | GPL-2.0-only |
| `macos/tools/asahi_firmware/`, `releases/r1/tools/asahi_firmware/` | [asahi-installer](https://github.com/AsahiLinux/asahi-installer) `asahi_firmware` | Copyright (c) 2021 The Asahi Linux contributors | MIT |

Nothing of Apple's is in this repository. Firmware is read from Apple's own restore image on the owner's
machine and never redistributed.

Commit trailers name the AI model that co-wrote a change. No `Signed-off-by` or `Tested-by` line is added
for anyone.
