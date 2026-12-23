# External displays: USB-C, HDMI, their sound, and Apple display brightness

Nobody has connected a display to this Mac under Linux yet. Everything on the Linux side is switched on: the kernel, the
device tree and the loader support displays on the HDMI port and on the left-front and right USB-C ports, and the kernel lists
their connectors (agent-run, 2026-12-11). No local patch is needed. What is missing is someone plugging one in.

| Output | Connector in Linux | Say what you see |
| --- | --- | --- |
| HDMI port | `HDMI-A-1` | picture, resolution, refresh rate |
| USB-C left-front (nearest you) and right | one of `DP-1` to `DP-12` | the same, in both plug directions |
| USB-C left-back (nearest the hinge) | not known | try it last: the kernel source plans no direct display path for it, only one through Thunderbolt |
| Sound over any of them | a new output named after the display | sound, no crackle |

## Try one

Save your work first: a fault in the display processor can take the built-in panel down until a restart.

1. With nothing connected, run `sudo bash tests/hardware/k114s-hdmi-check.sh`. It must end with `0 BAD`.
2. Plug the display in, awake, with its own power supply on. Give it 20 seconds.
3. `hyprctl monitors` lists it with its resolution. For HDMI also run the check again.
4. Unplug it. The laptop panel must keep working and windows must move back to it. Plug it in once more.
5. For sound, pick the display in the audio panel and play something. `wpctl status` must list it under Sinks.
6. Close the lid with the display connected and the charger in: the Mac must stay awake ([rules](r3-lid-sleep-battery.md)).

If it fails, save `sudo dmesg | grep -iE 'dcp|hdmi|dptx|atc|typec'` before you restart, and note the display, the cable and
the port. A dock or a Thunderbolt display also needs USB4, which is untested: see [r3-usb.md](r3-usb.md).

HDMI sound is an open question even if the picture works. The device tree gives sound to three of the four outside display
engines, and we do not know that the HDMI port is served by one of them.

## Brightness of an Apple display

Only for a Studio Display or Pro Display XDR on USB-C. Omarchy sets their brightness over USB with `asdcontrol`, which is
installed with the rights it needs. The display must therefore show up as a USB device too.

1. Click on the Apple display so that it has the focus, then press the brightness keys. Its brightness and the indicator on the
   screen must change, and the built-in panel must not. Shift jumps to full or to 1 %, Alt goes in steps of 1 %.
2. Try the slider in the monitor panel.
3. If nothing changes, `sudo asdcontrol --detect /dev/usb/hiddev*` tells whether Linux sees the display's control at all. If it
   does, compare the `make` and `model` that `hyprctl monitors` shows with the names in
   `/usr/bin/omarchy-hyprland-monitor-focused-apple`.

With two Apple displays, both sets of keys control the first one found.

For other displays Omarchy uses DDC, a control channel in the display cable. It opens `/dev/i2c-*`, which only root and the group
`i2c` may do here, so expect the keys to do nothing on such a display.
