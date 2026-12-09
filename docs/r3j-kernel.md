# r3j kernel candidate

r3j rebases the K114s series onto Aurora Silicon Linux `main` at
[`c5ae4a8583a9`](https://github.com/aurora-silicon/linux/commit/c5ae4a8583a9f14d39273e6baf2b5a281877f53b),
which carries [Aurora Linux #3458](https://github.com/aurora-silicon/linux/pull/3458)
(`625fd0f15687`, Centauri Wi-Fi), [#3461](https://github.com/aurora-silicon/linux/pull/3461)
(`0042866636a6`, N1 headset audio), [#3105](https://github.com/aurora-silicon/linux/pull/3105)
(brightness floor), [#2009](https://github.com/aurora-silicon/linux/pull/2009)
(K114s display/panel), [#2694](https://github.com/aurora-silicon/linux/pull/2694)
(upstream panel EDR ceiling), and upstream VRR, ISP camera, ANE/AVE, and DCP deep-sleep
handling.

The pinned tree is `92184c29e0bead4415a842e66306a5106d28ecf2`. Apply
[`r3j.series`](../patches/linux/r3j.series) with `git am`. For an out-of-tree
build, write `-17.v272-21-k114s-r3j` to `localversion.10-pkgrel` in the source
tree. Kbuild and the package recipe both read it there.

r3j is staged unarmed in `~/.local/state/k114s-recovery/owner-session-r3j` for
the Backup slot as `linux-k114s 7.3.0.r3j-1` (`7.3.0-17.v272-21-k114s-r3j-ARCH`).
Live Main stays `linux-k114s-r3b 7.3.0.r3h-1` and live Backup stays
`linux-k114s 7.3.0.r3g.pr3461-1` until the idle nightly window.

## Patch disposition

25 of the 27 `r3h` patches (`0001` through `0025`) are carried upstream in
`c5ae4a8583a9`, leaving two carried patches in `patches/linux/r3j/`:

1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`,
   removes `GD25UF64E` (`0xc8, 0x83, 0x17`) from `spi-apple-qspi-policy.h`, and
   deletes `nvram` and `flash@0` from `arch/arm64/boot/dts/apple/t6050-k114s.dts`.
2. `0002-K114s-keep-the-speakers-off.patch`: adds `macaudio_k114_cfg` with
   `.enable_speakers = false` and `.safe_vol = 0`, updates `macaudio-admission-test.h`
   and `macaudio-amp-level-test.h`, removes `#include "t6050-sn012776-speakers.dtsi"`
   from `t6050-k114.dtsi`, and moves it to `t6050-k114c.dts` under `apple,j714-macaudio`.

Safety invariants preserved:

- K114s audio uses `macaudio_k114_cfg` (`apple,k114-macaudio`) and refuses speaker
  admission; K114c keeps its own speaker profile.
- QSPI stays fail-closed (`read_only = true`), `GD25UF64E` stays out of the write
  allowlist, and the K114s DTB omits any `nvram` partition or `jedec,spi-nor` node.
- `CONFIG_APPLE_SOC_SLEEP` remains disabled, and DCP firmware-27 deep sleep is refused.
- Upstream ISP (`2226_01XX` setfile tuning, `apple,camera-indicator`) and upstream
  centered notch indicator (`dcp-privacy-render.h`) are carried directly from `main`.
- Upstream panel EDR handling from #2694 is carried directly without the removed
  `fw27_panel_edr_max_nits` cap parameter.

## Offline checks

| Check | Result |
| --- | --- |
| `python3 tools/asahi/qspi-nvram-tests.py` | Passed all functional tests and all 23 changed-guard mutants. |
| `olddefconfig` from r3h (`7.3.0-17.v272-19-k114s-r3h-ARCH`) | Passed; `kernelrelease` = `7.3.0-17.v272-21-k114s-r3j-ARCH`, `# CONFIG_APPLE_SOC_SLEEP is not set`. |
| `build/validate-config.py` | Passed: 385 requirements, 0 not met, 21 built in where a module was requested. |
| `CHECK_DTBS=1` (`t6050-k114s.dtb`, `t6050-k114c.dtb`, `t6050-j714s.dtb`) | Passed; `dtc` confirmed 0 `nvram`, `jedec,spi-nor`, `ti,sn012776`, or `Speaker` links on `t6050-k114s.dtb`, while `t6050-k114c.dtb` keeps `ti,sn012776`. |
| `K114S_LABEL=K114S-R3J kmake Image modules dtbs` | Exited 0. |
| `k114s-qemu-smoke shell` | `PASS (shell, 7.3.0-17.v272-21-k114s-r3j-ARCH)`. |
| `makepkg` + `check-package.sh` vs `linux-aurora` and `linux-k114s-r3b` | Both passed (`check-package: all passed`): 1,974 modules with matching vermagic, clean `depmod -a -e`, 46 DTBs matching `dtbs.list`, and all safety/driver string checks green. |

| Artifact | SHA-256 |
| --- | --- |
| Package (`linux-k114s-7.3.0.r3j-1-aarch64.pkg.tar.xz`) | `2afa000749c5c4b5e1eab32df24c79b8f727034094a1670d3774805fa989d8aa` |
| Image | `fb8025e738e58d47e2e4e9775554ef9ecf71e47b7e98002b165d51e5882cc99d` |
| Config | `36958f793d683f3f9492567d402f39333e22e73303d9feda00cd9b0311135d70` |
| Packaged `t6050-k114s.dtb` | `004278ab2384895630788b517e8c8d5b996ea360c0be6c559ab170f54f49325e` |

## Next step

Stage and one-shot trial `linux-k114s 7.3.0.r3j-1` in the Backup slot during the
idle `09:00Z` nightly window using an updated guarded trial kit, preserving Main
`r3h` and P9/Limine rollback until checks pass.
