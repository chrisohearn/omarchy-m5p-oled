# Chromium and the graphics chip

Chromium draws with the graphics chip: pages, canvas, WebGL and WebGPU. This was read from its own report page without a window,
and its graphics process did not crash (agent-run, 2026-11-15, Chromium 157). Still open: nobody has written down that WebGL works
in an ordinary window.

**Try it.** Open `https://get.webgl.org` in Chromium. The cube must turn, with no message that the GPU process crashed. In
`chrome://gpu`, "WebGL" and "Rasterization" must say "Hardware accelerated".

Three things that look wrong there and are not:

- The chip is called "AGX G13/G14". Chromium has no name for this one; it is the M5 Pro.
- Video decode is "Software only". Omarchy switches it off in `~/.config/chromium-flags.conf` on every Apple Silicon Mac. Players
  such as mpv do use the [video decoder](r3-avd-decode.md).
- Vulkan is "Disabled". That is Chromium's default.

If everything says "Software only", the whole session draws on the processor. Then the fault is in the desktop's start, not in
Chromium: see [k114s-boot.md](k114s-boot.md#display-and-update-traps).
