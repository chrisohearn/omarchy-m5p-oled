# Variable refresh rate (VRR)

The built-in panel runs at a fixed 120 Hz. VRR is available and switched off (`misc:vrr = 0`). One question is
open: does the OLED flicker at low rates?

The kernel says the panel can do 24 to 120 Hz (`vrr_capable 1`). It never tells the display coprocessor about a new
minimum rate. The panel simply refreshes when a new picture arrives. On 2026-12-10 VRR was on for 20 seconds with a
24 fps video, and the coprocessor did not crash. Nobody was watching the screen, so flicker is unknown.

## The open test (owner, two minutes)

    hyprctl eval 'hl.config({ misc = { vrr = 1 } })'

Play a dark film scene at 24 or 30 fps for 20 seconds, then move the pointer over a dark window. Look for flicker or
brightness that pulses. Switch it off again:

    hyprctl eval 'hl.config({ misc = { vrr = 0 } })'

A restart also switches it off. If the picture was steady, VRR can stay on by putting `vrr = 1` in the Hyprland
settings. If it flickered, leave it off. If the panel goes black, restart; afterwards
`journalctl -k -b -1 | grep 'DCP has crashed'` shows whether the coprocessor stopped.

`sudo bash tests/hardware/k114s-display-check.sh --hypr` shows the present state.

## Never change the panel's timing while it runs

Kernels before December 2026 changed the timing to switch VRR on. That crashed the display coprocessor every time, at
a minimum of 24 Hz and of 48 Hz, and the panel stayed black until a restart. The firmware does not survive the change
on this OLED (`apt firmware: video_mode_main_init.c:288`,
[linux #3107](https://github.com/aurora-silicon/linux/issues/3107)). A 60 Hz mode did the same on the M5 Max model. So
do not add a kernel option or patch that sets another rate or a minimum rate on the built-in panel.
