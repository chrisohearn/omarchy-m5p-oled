# Camera

The camera works at 1920x1080 and 30 frames a second, seen on 2026-12-25 with r3s.spk after the update to macOS 27.3.1 (agent-run).

On 2026-12-29, after a normal restart and with the screen awake, `k114s-camera-check.sh --capture` passed (agent-run):
`ok   the picture is lit (mean 118.1, variance 2121.4)`. Nobody looked at the picture; it was deleted unopened. That was the first use
of the camera since the restart. The kernel log has one `setfile apple/isp_2226_01XX.dat` line, the right
[tuning file](#the-tuning-file), and no `missing, falling back` complaint. The driver logs these lines only at the first use, so a
later capture adds none.

Still open:

- the owner seeing the green square by eye;
- a video call in both directions.

**A small green square under the notch means that the camera is on.** It is the only sign. Whether this Mac has a real camera
light is not known, and nothing in Linux switches one. The driver starts the camera only after the display has confirmed that the
square can be shown.

## Check it

    bash tests/hardware/k114s-camera-check.sh             # is the camera there, with its square?
    bash tests/hardware/k114s-camera-check.sh --capture   # also save one picture to a private folder

**The Mac's screen must be awake.** While it sleeps, the square cannot be shown and the driver refuses the camera with `-19`.
Look for the square while the second command runs, then look at the picture. The picture stays on the Mac; delete it afterwards.

The first three frames are always black while the exposure warms up, so the check skips 15 frames. It then refuses and deletes a
picture that is still black or all one grey. A pitch-dark room or a covered lens does that too.

| Problem | Look at |
| --- | --- |
| `capture refused: privacy indicator has no display (-19)` | wake the screen and try again |
| no camera device | `sudo dmesg \| grep -i isp`: the loader must hand the camera over with platform id `0xba` |
| green or grey cast, wrong exposure | the tuning file below is missing |
| the picture is fine, but an app shows nothing | pick the camera in the app's settings; the video decoder also has a `/dev/video*` entry |

## The tuning file

The sensor (a Sony IMX958) needs Apple's settings for colour and exposure. The files are Apple's, so they are not in this
repository and no package brings them. They come out of this Mac's own macOS, read from Linux, and lie in `/lib/firmware/apple/`:

| File | Used by |
| --- | --- |
| `isp_2226_01XX.dat`, 28,736 bytes | the K114s kernels: the right file for this Mac |
| `isp_2224_01XX.dat` | the same kernels, when the first file is missing. The colours may then be slightly off |
| `isp_2226_02XX.dat` | only the older `linux-aurora` repair kernel |

Without any of them the picture looks wrong. `/lib/firmware/updates/apple/`, where the kernel looks first, holds identical copies
of the last two that belong to no package. It has none of `isp_2226_01XX.dat`, so it cannot hide that file.

**A macOS update does not touch it.** The file lives in Linux, and Linux's stub firmware stays at 27.2. After an update, only
[check the camera](#check-it) again. The steps below are for files that are lost:

1. Build [linux-apfs-rw](https://github.com/linux-apfs/linux-apfs-rw) for the running kernel:
   `kmake -C <kernel source> O=<kernel build folder> M=$PWD modules` ([build setup](kernel-build.md)).
2. Mount the macOS system volume, read-only: `sudo insmod apfs.ko`, then
   `sudo mount -t apfs -o ro,vol=0 /dev/nvme0n1p2 <empty folder>`. This volume is not encrypted.
3. Copy `usr/sbin/appleh16camerad` out of it, unmount it, and run `sudo rmmod apfs`.
4. Run the camera part of the Asahi firmware tool (`asahi_firmware.isp`) on that copy. The installed version knows only `2224_01XX`, so add two
   entries to its table: `SetFile(0x958, 0x22260101, "2226_01XX", 0x7024)` and
   `SetFile(0x958, 0x22260201, "2226_02XX", 0x6ff4)`. Each file is found three times, and the three copies must be identical. The
   tool fills each file up with zeros to a multiple of 64 bytes.
5. Put the three files into `/lib/firmware/apple/`, compare them with the [firmware check](r3-firmware.md), and restart.

Use the camera once. `sudo dmesg | grep setfile` then names `isp_2226_01XX.dat` with no complaint after it.
