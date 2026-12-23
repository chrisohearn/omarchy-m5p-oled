# Vulkan

Vulkan works, and the desktop depends on it: OpenGL programs, Hyprland included, run through Zink, which turns OpenGL into Vulkan.
The driver is `vulkan-aurora`. It calls itself "Borealis" and the chip "Apple M5 Pro (G17S B1)". It offers Vulkan 1.4 but has not
passed the official conformance tests, so a program can still find a gap. Still open: nobody has written down that a program that
uses Vulkan by itself draws properly in a window.

**Try it.** `sudo pacman -S vulkan-tools`, then:

    vulkaninfo --summary      # one device, Apple M5 Pro; no "llvmpipe", which is the processor
    vkcube                    # a cube must turn smoothly; close the window to end it

If `vkcube` crashes or stays black, keep its output and `journalctl --user -b | tail -50`, and
`sudo dmesg | grep -iE 'aurora|gpu'`. A fault in the driver belongs to the project named in the package (`pacman -Qi vulkan-aurora`).

`mesa-aurora` and `vulkan-aurora` must always have the same version; update them together. For computing without graphics see
[opencl-rusticl.md](opencl-rusticl.md).
