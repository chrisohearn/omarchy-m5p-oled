# Colour and HDR on the built-in display

The desktop runs in wide colour (Display P3) at 10 bits per channel. HDR is off by choice: full-screen HDR washed
the picture out on this Mac.

## What sets it

Hyprland reads it from `~/.config/hypr/monitors.lua`. `linux/display/k114s-dcp-colour` adds a marked block there
(the text is `linux/display/dcp-colour.lua`):

    bash linux/display/k114s-dcp-colour              # add the block, or bring it up to date
    bash linux/display/k114s-dcp-colour --check
    bash linux/display/k114s-dcp-colour --undo

The block turns colour management on and gives `eDP-1` the preset `dp3` with `bitdepth = 10`. It does nothing on a
start without the real display driver, where `ASAHI_M5_BRINGUP` is not `1`. It would pick HDR on a kernel with the
setting `fw27_panel_edr_max_nits`. Neither installed kernel has it, so the answer is always `dp3`. The owner's own
lines below the block also switch HDR off (`supports_hdr = -1`).

The boot check compares the installed block with the repo's text byte for byte. After a change to `dcp-colour.lua`,
run the first command again before the next restart.

The login screen is separate. It keeps colour management off through Omarchy patch 0008, and
`bash linux/display/k114s-greeter-colour --check` tests that.

## See what is on

    hyprctl monitors | grep -A 30 eDP-1       # currentFormat XRGB2101010, colour preset dp3
    hyprctl configerrors

## Why it is set this way

- Apple's tables name no colour range Linux knows for this panel, and an older kernel then described it with empty
  colours. Hyprland turned that into a black screen. Today the kernel falls back to Display P3, and `dp3` does not
  read the panel's description at all, so it is the safe preset.
- With wide colour on an 8-bit picture, Hyprland warns at every start. 10 bits ends that.

## Before trying HDR again

HDR worked in a watched test on 2026-11-16, but with the brightness capped at 1200 nits by a kernel patch that is
gone. The panel now tells programs that it can do about 2000 nits, and nobody has tried HDR here with that limit. Do
it only while watching, for seconds at a time, and stop at a black panel, flicker or pumping brightness. If the kernel
log says `DCP has crashed`, only a restart brings the picture back. Nobody has measured the real light or the power it
costs.
