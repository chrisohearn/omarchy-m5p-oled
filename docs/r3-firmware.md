# Firmware files

This Mac needs firmware that comes from Apple, or that Asahi wrote to replace Apple's. None of it is in this
repository. [`manifests/k114s-firmware.json`](../manifests/k114s-firmware.json) lists names and hashes, and one
command compares them with the Mac:

    sudo python3 -I tests/hardware/k114s-firmware-check.py

It only reads. Exit 0 means that every file and every identity matches.

## What it covers

| Firmware | Where it comes from | What is checked |
| --- | --- | --- |
| Trackpad and keyboard, `tpmtfw-k114s.bin` | Apple's 27.2 restore image | hash |
| ASMedia USB controller | Apple's 27.2 restore image | hash |
| Camera, `isp_*.dat` for six other sensors | Apple's 27.2 restore image | hash |
| Camera, `isp_2226_02XX.dat` (this Mac's sensor) and `isp_2224_01XX.dat` | copied out of this Mac's own macOS ([r3-camera.md](r3-camera.md)) | present and not empty; **no hash recorded yet** |
| Light sensor calibration, `HmCA-*` and `aop-als-cal.bin` | this Mac's factory data | present and not empty. It belongs to one Mac, so its hash is never recorded |
| Video decoder, seven `avd-fw-*.bin` | the `avd-fw` package, Asahi's open replacement | hash; a difference is only a note, because the package may update it |
| 13 coprocessors, such as audio, power, display and GPU | loaded by Apple's boot code; there is no file | name and build ID, from the device tree Apple's boot code hands over |

**Not covered:** the Wi-Fi and Bluetooth, touchscreen and Touch ID files. If one is missing, this check still passes.
`build/make_k114s_ftab.py` makes the Wi-Fi file from Apple's 27.2 restore image (26B8125), the only one it accepts until
its checks are updated.

It passed on November 15, 2026 with 17 files and 13 identities (agent-run). The two camera files copied from macOS were
added later and have not been through it.

## Open

- Record the two missing hashes. The check prints them. Put each in its manifest row as `sha256` and delete the row's
  `hash_pending`.
- Linux's boot files come from macOS 27.2, while macOS itself is newer. If a build ID changes after a macOS update, extract
  the firmware again from the matching restore image.

`sudo build/k114s-adt.py firmware-report` lists the identities. `tests/test-firmware-check.py` tests the check with made-up
data.

One message in every boot log is harmless: `Direct firmware load for apple/tpmtfw-k114s.bin failed with error -2`, at about
0.9 seconds. The file is unpacked moments later and the trackpad starts at about 1.4 seconds.
