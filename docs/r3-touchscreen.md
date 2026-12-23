# Touchscreen

The kernel has a driver for the touchscreen (`hid_apple_mtp_kiwi`), and its device tree describes the one in this model. An
upstream developer has used it on another K114s with taps, drags and two fingers (upstream-reported, November 2026). **On this
Mac nobody has tried it**, and we do not know whether the firmware file it needs is there.

## Check it

    sudo bash tests/hardware/k114s-touch-check.sh      # keep your hands off the screen for five seconds
    sudo timeout 30 libinput debug-events              # then touch the corners, drag, use two fingers

| The check says | Meaning |
| --- | --- |
| the input device `Apple MTP touch screen` exists | ready: `TOUCH_DOWN` and `TOUCH_MOTION` lines must follow your fingers |
| `/lib/firmware/apple/tpkiwifw-k114s.bin` is missing | the driver cannot start: make the file, below |
| the file is there, but no input device | read the `kiwi` lines from the kernel log that the check prints |

Then use the Mac for a while. The touch layer shares one connection with the keyboard and trackpad, so look out for typing that
lags. Count it as working when touches arrive after two ordinary starts in a row, and after a sleep.

## The firmware file

`tpkiwifw-k114s.bin` holds Apple's firmware and the calibration of this one screen. It has to be made on this Mac, in macOS,
with the touch firmware tool of the Aurora installer
([aurora-installer #263](https://github.com/aurora-silicon/aurora-installer/pull/263)). Copy it to `/lib/firmware/apple/` and restart.

- Never publish the file, and never use one from another Mac.
- A file named `tpkiwifw-k114c.bin`, made in November, may still be around. It has no calibration. Do not rename it.

Without the file only touch is missing. The keyboard and trackpad do not need it.
