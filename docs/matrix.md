# What works on this Mac

One row for each part of the Mac. "Works" means that it was seen working on this Mac, not on a similar one. The dates and the details
are on the linked pages. Reviewed on 2026-12-24. Main then was kernel r3s.spk, Backup r3r.spk ([kernel.md](kernel.md)).

## Works

| Part | Still to check | Page |
| --- | --- | --- |
| Start from the encrypted disk, boot menu, two kernels | | [k114s-boot](k114s-boot.md) |
| Keyboard, its light, top-row keys, power button | | |
| Trackpad | another click strength, if you want one | [palms and swipes](k114s-palm-gestures.md), [click](click-strength.md) |
| Built-in display, 3024×1986 at 120 Hz, wide colour | | [colour and HDR](r3-hdr.md) |
| Brightness; panel off after five idle minutes | | [brightness](r3-brightness.md) |
| Graphics: OpenGL, Vulkan, the desktop | `vkcube` in a window | [Vulkan](vulkan-clients.md) |
| Chromium with the graphics chip | WebGL in an ordinary window | [Chromium](chromium-gpu.md) |
| Video decoding: H.264, HEVC, VP9 up to 1080p | larger and 10-bit HEVC video | [video](r3-avd-decode.md) |
| Screenshots and screen recording | | |
| Loudspeakers, microphones, headphone jack | wired headset: named right, no pop | [sound](r3-audio.md) |
| Camera | a picture and a video call on today's kernel | [camera](r3-camera.md) |
| Wi-Fi | a 6 GHz network | [Wi-Fi](wifi-n1.md) |
| Bluetooth: music and headset microphone | a long call; after sleep; during a big download | [Bluetooth](r3-bluetooth-audio.md) |
| Touch ID | one finger press with the library installed on 2026-12-24; Touch ID in macOS since Linux uses it too | [Touch ID](r3-touchid.md) |
| Battery, charging, charge limit, fans | battery life; fans under a long full load | [power](r3-power.md) |
| Sleep, and what closing the lid does | waking on today's kernels; how fast the battery drains asleep | [sleep](r3-lid-sleep-battery.md) |
| Light sensor and motion sensors | the reading with a hand over the sensor | |
| Daily updates on the Edge channel | | [updates](edge-update-path.md) |
| Firmware files, compared with the recorded hashes | again after a macOS update | [firmware](r3-firmware.md) |

## Switched on, but nobody has tried it here

| Part | What to try | Page |
| --- | --- | --- |
| Three USB-C ports | a USB device in each, both ways round; a charger in the left-back port | [USB-C](r3-usb.md) |
| USB4 and Thunderbolt | one device, after plain USB works | [USB-C](r3-usb.md#usb4-and-thunderbolt) |
| External displays over HDMI and USB-C, their sound, Apple display brightness | one display | [displays](r3-external-display.md) |
| SD card reader (the reader itself is found) | a card you can afford to lose: read and write | |
| Touchscreen | the check; it may need a firmware file made in macOS | [touchscreen](r3-touchscreen.md) |
| Variable refresh rate (switched off) | flicker in dark scenes at 24 fps | [VRR](r3-vrr.md) |
| Protected films | one film from a streaming service | [Widevine](r3-widevine.md) |
| Steam | one small game | [Steam](steam-fex-muvm.md) |

`bash tests/hardware/k114s-owner-session.sh` walks through the checks that need the owner. To check them all takes a display, a USB
device, an SD card, a wired headset and a 6 GHz network.

## Does not work, or is off on purpose

| Part | Why |
| --- | --- |
| Newer kernels than r3s as Main | r3t and r3u reset the Mac in daily use, and r3v (Linux 7.4.0) locked it hard after 46 minutes ([linux #7199](https://github.com/aurora-silicon/linux/issues/7199), [what is next](kernel.md#the-crash-in-newer-kernels)) |
| OpenCL | installed, but `rusticl` finds no device on this M5 Pro ([OpenCL](opencl-rusticl.md)) |
| HDR | washed out here; the panel's higher limit is untried ([colour and HDR](r3-hdr.md)) |
| Deep sleep and hibernation | the kernel does not support them on this chip; ordinary sleep keeps using some power |
| Keyboard in the boot menu | it does not respond there; `default_entry` is the way to choose ([start](k114s-boot.md#which-kernel-is-main)) |
| Snapshots in the boot menu | no room on the EFI partition ([space](esp-space.md)) |
| Factory reset | would erase this setup and start a kernel that is not made for this Mac ([details](platform-audit.md#factory-reset-69)) |
| Choosing the startup disk from Linux | needs the boot flash, which stays closed ([details](platform-audit.md#startup-disk-64)) |
| Video encoding in hardware, Neural Engine | the settings known upstream are for other models |
| Kernel report of graphics power and temperature | not supported upstream when last looked at |
