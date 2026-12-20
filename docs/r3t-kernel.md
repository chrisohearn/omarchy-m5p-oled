# r3t.spk on the K114s (2026-12-20)

**Main** is `linux-k114s-r3b 7.3.0.r3t.spk-1` (`7.3.0-17.v272-32-k114s-r3t-spk-ARCH`).
**Backup** is [r3s.spk](r3s-kernel.md), `linux-k114s 7.3.0.r3s.spk-1`
(`7.3.0-17.v272-31-k114s-r3s-spk-ARCH`). The one-shot Backup trial and the ordinary
Main boot each passed 41 checks with no failures. No one-shot is pending.

## Source and build

The base is [Aurora Linux 9e644d8c8d06](https://github.com/aurora-silicon/linux/commit/9e644d8c8d067413fb42a91ca4613e436794a53e),
344 commits past [r3s](r3s-kernel.md) (`44e5d71a3b36`). The commits touch drm/aurora, SEP, sleep,
AOP, AVD, Asahi, Bluetooth and apple-dart. The base still carries the headset work (#3458 and
#3461) and K114 v2-only speaker protection. The unmodified upstream `macaudio.c` still uses
`macaudio_j716_cfg` with `.spk_v2_only = true`.

The [series](../patches/linux/r3t-spk.series) is the same single NOR write protection patch as r3s.
It cherry-picked cleanly and its stable patch ID is unchanged (`f82b823f9bc3`). QSPI stays disabled and
read-only. The patched tree is `47fdcb8d9fb8ae9a6e64cc19177d9e5a93c497aa`. Set
`localversion.10-pkgrel` to `-17.v272-32-k114s-r3t-spk`. `olddefconfig` on the r3s configuration
changed nothing. Use `K114S_CAND=r3t.spk` for Backup and `K114S_CAND=r3t.spk-main` for Main, with
`K114S_SRC` and `K114S_OUT` pointing at the r3t tree and build directory.

## Offline checks

The configuration passed all 388 requirements and the kernel booted to a shell in QEMU. The K114s
device tree passed the DTB gate. Each package passed `check-package.sh` against `linux-aurora` and the
other slot without skips, and the two slots share no files.

| Artifact | SHA-256 |
| --- | --- |
| Main package (33,681,836 bytes) | `134758607fecc095b667d7e086f9a70e21e0478cf54229a04d771cbed907076c` |
| Backup trial package (33,678,720 bytes) | `95ffb2d916cfa6084fadd317db401ac3f28cd53c4521dee7611caede3cd0a5e3` |
| Image | `605469d9cb7ba1b81076c6c00446462381cd0e751fec32e20d9f06695e4710fb` |
| Configuration | `81552b353035eff49725edae5990acf3f8c58b607cdcb33c11e12bcca27e9dcd` |
| Packaged K114s device tree | `b2f652d3c3759a5b5eeb30a8669762b01875a8a0b4830962d219b9f8f0b5b546` |

## Agent-run hardware checks

A private kit (`~/.local/state/k114s-recovery/owner-session-r3t-spk`, copied from the r3s kit) holds the
r3s Main and r3r Backup packages, boot images, menu and P9 for rollback. Staging rebuilt only Backup.
The one-shot Backup boot, then the promotion and an ordinary Main boot, each used a four-second
PID 1 timer while the session was idle. Both boots passed 41 checks: Stage 2 `8c26139f` unchanged,
P9, Touch ID, 120 Hz panel, Zink on G17S with Edge Mesa `d3ab9bb2a08-1`, camera node, Bluetooth,
Tailscale 443 to `http://127.0.0.1:3773`, speaker gate `v2=1`, selfcheck pass, and no GPU, kernel
or `apple-sio` failures. The PMP refused zero auxiliary buffer requests. Playback, suspend and
headset calls were outside this test.
