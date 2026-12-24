# OpenCL

OpenCL lets programs calculate on the graphics chip. It is installed, but **it does not work on this Mac's M5 Pro (G17S)
yet**: it finds no device.

`opencl-aurora` `d3ab9bb2a08-3`, the same version as `mesa-aurora`, came in with `omarchy-mac 0.2.14-5` on 2026-12-24.
That day `clinfo -l` showed the platform `rusticl` with 0 devices, both by default and with `RUSTICL_ENABLE` set to
`asahi`, `aurora` or `aurora-agx`. `clinfo` itself is not installed.

**Check again** after a Mesa update:

    sudo pacman -S clinfo
    clinfo -l                 # works when "rusticl" lists an Apple M5 device

If only a processor shows up (`llvmpipe`, `pocl`), it is not using the graphics chip.

Do the first real calculation while you sit at the Mac, with your work saved. A fault in the graphics driver can need a long press
on the power button.
