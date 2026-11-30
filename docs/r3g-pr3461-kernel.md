# r3g.pr3461 kernel

The 2026-11-30 Backup one-shot passed on the K114s. It used the
[r3g source and config](r3g-kernel.md) plus Wi-Fi PR [#3458](https://github.com/aurora-silicon/linux/pull/3458)
at `625fd0f15687` and Bluetooth PR [#3461](https://github.com/aurora-silicon/linux/pull/3461)
at `0042866636a6`. The kernel release is
`7.3.0-17.v272-18-k114s-r3g-pr3461-ARCH`. The build produced 1,973 modules
and 46 DTBs. The K114s DTB matches r3g byte for byte.

| Package | SHA-256 |
| --- | --- |
| Tested Backup `linux-k114s 7.3.0.r3g.pr3461-1` | `1b115ce4531c1b161de341063d1170ffdfd748371c0992771dcc88fb1e262e36` |
| Promotion Main `linux-k114s-r3b 7.3.0.r3g.pr3461-1` | `bc6e6bff62bb8d06650bdd486ea2558d374a1d3d8e2445d088a2935accb2c375` |
| Promotion Backup `linux-k114s 7.3.0.r3g-1` | `4803ee2c400c845c748b1c7fd12243a55f43b56c4197100cc11e9b46a143dc47` |

The AirPods Pro microphone worked over mSBC, the owner heard a recording
through the AirPods, and A2DP AAC resumed. The trial recorded zero
Bluetooth transport failures, stable Wi-Fi and no new error-priority
kernel lines, GPU events or failed units against Main. See the
[Bluetooth evidence](r3-bluetooth-audio.md) and the [upstream hardware row](https://github.com/aurora-silicon/linux/pull/3461#issuecomment-7290265969).

After the trial, the machine returned to r3g Main and restored r3f Backup.
The owner approved adoption. The offline promotion keeps the tested kernel,
modules, DTBs and config bytes and changes package identity for the slot
move. It keeps Main as the Limine default, gives Backup the proven r3g
payload, and archives the current two packages, UKIs, menu and boot guards.
Promoted on 2026-11-30 (owner's go). The first ordinary Main boot passed every comparison against r3g (Wi-Fi,
Bluetooth, compositor, GPU, 120 Hz panel, camera, ALS, SEP, Touch ID, trackpad, QSPI read-only, speaker gate,
Tailscale; no new failed units, GPU events or kernel errors) and P9 with the new pins.
