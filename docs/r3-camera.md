# Camera

The camera works at 1920x1080 (last seen working on 2026-12-09, with an earlier kernel). Still open: one picture on today's
kernel, and a video call in both directions.

**A small green square under the notch means that the camera is on.** It is the only sign. Whether this Mac has a real camera
light is not known, and nothing in Linux switches one. The driver starts the camera only after the display has confirmed that the
square can be shown.

## Check it

    bash tests/hardware/k114s-camera-check.sh             # is the camera there, with its square?
    bash tests/hardware/k114s-camera-check.sh --capture   # also save one picture to a private folder

Look for the square while the second command runs, then look at the picture. The picture stays on the Mac; delete it afterwards.

| Problem | Look at |
| --- | --- |
| no camera device | `sudo dmesg \| grep -i isp`: the loader must hand the camera over with platform id `0xba` |
| green or grey cast, wrong exposure | the tuning file below is missing |
| the picture is fine, but an app shows nothing | pick the camera in the app's settings; the video decoder also has a `/dev/video*` entry |

## The tuning file

The sensor (a Sony IMX958) needs Apple's settings for colour and exposure: `/lib/firmware/apple/isp_2226_02XX.dat`. Without it the
driver takes a more general file or none, and the picture looks wrong. The file is Apple's, so it is not in this repository and no
package brings it. It comes out of this Mac's own macOS, read from Linux.

**A macOS update does not touch it.** The file lives in Linux, and Linux's stub firmware stays at 27.2. After an update, only
[check the camera](#check-it) again. The steps below are for a file that is lost:

1. Build [linux-apfs-rw](https://github.com/linux-apfs/linux-apfs-rw) for the running kernel:
   `kmake -C <kernel source> O=<kernel build folder> M=$PWD modules` ([build setup](kernel-build.md)).
2. Mount the macOS system volume, read-only: `sudo insmod apfs.ko`, then
   `sudo mount -t apfs -o ro,vol=0 /dev/nvme0n1p2 <empty folder>`. This volume is not encrypted.
3. Copy `usr/sbin/appleh16camerad` out of it, unmount it, and run `sudo rmmod apfs`.
4. Run the camera part of the Asahi firmware tool (`asahi_firmware.isp`) on that copy, with two entries added to its table:
   `SetFile(0x958, 0x22260201, "2226_02XX", 0x6ff4)` and `SetFile(0x958, 0x22240106, "2224_01XX", 0x6ff4)`. Each is found three
   times, and the three copies must be identical.
5. Put `isp_2226_02XX.dat` and `isp_2224_01XX.dat` into `/lib/firmware/apple/` and restart.

`sudo dmesg | grep setfile` then names `isp_2226_02XX.dat` with no complaint after it.
