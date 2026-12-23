# Trackpad: palms and swipes

The trackpad works, and resting a palm on it while typing causes no trouble in everyday use (owner, 2026-12-02). The kernel reports every touch as a finger, because it is not known how this trackpad marks a palm. The desktop
recognises palms by their size. If palms ever become a nuisance, that is the place to look, and it is upstream's code
(`hid-magicmouse`, [linux #1568](https://github.com/aurora-silicon/linux/pull/1568)).

## Swipes that follow the fingers, as in macOS

Omarchy's own three-finger swipe to the left goes to the previous workspace. On this Mac the owner wants it the other way round,
like macOS. That is a personal setting, so nothing here installs it. For the same behaviour, add this to `~/.config/hypr/input.lua`,
once: Hyprland refuses a second swipe with the same fingers and direction, so each of Omarchy's is taken away first.

```lua
for _, f in ipairs({ 3, 4 }) do
  hl.gesture({ fingers = f, direction = "left", action = "unset" })
  hl.gesture({ fingers = f, direction = "right", action = "unset" })
end
hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" })) end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r-1" })) end })
hl.gesture({ fingers = 4, direction = "left", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end })
hl.gesture({ fingers = 4, direction = "right", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end })
```

Three fingers move between workspaces, four fingers take the window along. `hyprctl configerrors` must stay empty.
