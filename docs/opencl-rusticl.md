# OpenCL (Rusticl) on the K114s (issue #27)

Parity target: Asahi M1/M2 ships Mesa Rusticl OpenCL (OpenCL 3.0 on the Apple GPU). Omarchy's Apple
package list does not require it, so this is low priority.

## Evidence

| Fact | Label |
|---|---|
| Installed `mesa-aurora 26.3.0_devel.20261109.j714s2` ships `libgallium` only: no Rusticl library, no `/etc/OpenCL/vendors`, no `opencl-mesa`, no `clinfo` | agent-run, 2026-11-15 and 2026-11-16 |
| The recipe (`omacom/omarchy-pkgs`, `pkgbuilds/mesa-aurora/PKGBUILD`, pkgver `26.3.0_devel.20261208.236031.78d870ebcc3`) sets `-Dgallium-drivers=asahi,zink,softpipe,llvmpipe -Dvulkan-drivers=asahi` and no `-Dgallium-rusticl`, so Rusticl is not built, not just unpackaged. `pkgname` is `mesa-aurora` and `vulkan-aurora` only | agent-run, read 2026-12-09 |
| Upstream question [omacom/omarchy-pkgs#2873](https://github.com/omacom/omarchy-pkgs/issues/2873) ("is Mesa rusticl built or planned?") is open with no replies | agent-run, checked 2026-12-09 |
| Vulkan compute queue families exist (graphics+compute+transfer, compute+transfer, transfer), see [vulkan-clients.md](vulkan-clients.md) | agent-run, 2026-11-15 |

## What enabling it would take (recipe reading, not a build)

The recipe already has most Rusticl build dependencies in `makedepends`: `clang`, `llvm`, `libclc`,
`spirv-llvm-translator`, `rust`, `rust-bindgen`, and it builds against the shared system LLVM. The
changes this reading suggests, for betizzel/omacom to confirm with a trial build:

- `-Dgallium-rusticl=true` (plus `-Drust_std` if Mesa's Rust edition check asks for it).
- The recipe passes `-Dspirv-tools=disabled` to the driver build; Mesa's Rusticl path may need
  SPIRV-Tools, so that flag may have to be flipped (`spirv-tools` is already in `makedepends`).
- A package (a new `opencl-aurora`, or an extra file set in `mesa-aurora`) carrying
  `libRusticlOpenCL.so*` and `/etc/OpenCL/vendors/rusticl.icd`, plus `ocl-icd` as the loader.
- `check()` asserts that only the Gallium megadriver links LLVM; the Rusticl library also links LLVM
  and clang, so that guard needs to allow it.
- The Rusticl library links shared LLVM and clang libraries, so the existing "an LLVM major bump
  blocks the upgrade" soname dependency has to cover it too.

`RUSTICL_ENABLE=asahi` (and `ASAHI_M5_BRINGUP=1` for the M5 device) is expected to be needed at run
time, as on Asahi. None of this is verified on the K114s.

## Check script

`tests/hardware/k114s-opencl-check.sh` (software-tested by `tests/hardware/test-opencl-check.sh`)
reports the packaging state (ICD file, library), runs `clinfo -l` and `clinfo` summaries under a
timeout, and checks the Vulkan queue families for compute. It never dispatches a kernel. Today it
exits 0 with INFO lines (no ICD) and SKIP for missing tools. After a Rusticl-carrying `mesa-aurora`
is installed it passes only if `clinfo -l` shows a `rusticl` platform with an Apple M5 device. A
CPU-only platform (pocl) does not count. `media-smoke.sh` keeps its short OpenCL section.

## Owner steps (only after the package exists)

1. `sudo pacman -S clinfo` and install the Rusticl-carrying mesa-aurora build through the guarded
   update path.
2. `bash tests/hardware/k114s-opencl-check.sh`; paste the output into #27.
3. Only with the owner at the Mac and the keyboard free: a short, bounded OpenCL kernel run (for
   example `clpeak` with a timeout). A GPU fault on an unqualified driver can need a forced
   power-off, so no agent runs this unattended.

## What is left

Upstream decision on #2873 (packaging), then steps 1 to 3. Nothing else is open without hardware.
