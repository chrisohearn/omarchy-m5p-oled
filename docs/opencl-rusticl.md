# OpenCL

OpenCL lets programs calculate on the graphics chip. The package `opencl-aurora` brings it (Omarchy Edge has had it since
[omarchy-pkgs #2873](https://github.com/omacom/omarchy-pkgs/issues/2873) was closed on 2026-12-19). It is not installed on this Mac,
and nobody has tried it here.

**Try it.** `opencl-aurora` must have the same version as the installed `mesa-aurora`.

    sudo pacman -S opencl-aurora clinfo
    clinfo -l                 # must list the platform "rusticl" with an Apple M5 device

If only a processor shows up (`llvmpipe`, `pocl`), it is not using the graphics chip.

Do the first real calculation while you sit at the Mac, with your work saved. A fault in the graphics driver can need a long press
on the power button. To undo: `sudo pacman -Rs opencl-aurora clinfo`.
