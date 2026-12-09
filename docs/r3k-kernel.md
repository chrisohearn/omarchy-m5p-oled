# r3k kernel candidate

r3k rebases the K114s series onto Aurora Silicon Linux `main` at
[`f0e5ba150b9c`](https://github.com/aurora-silicon/linux/commit/f0e5ba150b9c3b2ad34ce7bd0c5c46f6fa374c10),
carrying upstream [#5124](https://github.com/aurora-silicon/linux/pull/5124) (DCP
mic capture indicator), [#5132](https://github.com/aurora-silicon/linux/pull/5132)
(`AppleK114Mic` microphone card split), [#5169](https://github.com/aurora-silicon/linux/pull/5169)
(`apple,camera-indicator` on `t6050-k114s.dts`), [#3989](https://github.com/aurora-silicon/linux/pull/3989)
(T6050 USB4 supplier dedup), [#5257](https://github.com/aurora-silicon/linux/pull/5257)
(G17S `26B8125`), [#5305](https://github.com/aurora-silicon/linux/pull/5305),
[#5344](https://github.com/aurora-silicon/linux/pull/5344), and
[#5302](https://github.com/aurora-silicon/linux/pull/5302).

The pinned tree is `8c82ab8218acdd64c2939e0f318f83474d32353c`. Apply
[`r3k.series`](../patches/linux/r3k.series) with `git am`. For an out-of-tree
build, write `-17.v272-22-k114s-r3k` to `localversion.10-pkgrel` in the source
tree. Kbuild and the package recipe both read it there.

r3k is staged unarmed in `~/.local/state/k114s-recovery/owner-session-r3k` as
`linux-k114s 7.3.0.r3k-1` (`7.3.0-17.v272-22-k114s-r3k-ARCH`), alongside its
standalone `t6050-k114s.dtb`.

## Attended Stage 2 blocker

Booting `r3k` is **blocked on an attended owner-at-Mac Stage 2 `aura-try` DTB update**.
Upstream `#5132` (`sound/soc/apple/aop_audio.rs`) requires `apple,machine-kind` on
`&aop_audio`, which is absent on the live Nov 24 Stage 2 `m1n1/boot-ctxr.bin`
(`f31a9b27`). Attempting to boot `r3k` on the unmodified Stage 2 without updating
Stage 2 via `aura-try` must not be performed unattended.

## Patch disposition

The same two carried patches remain in `patches/linux/r3k/`:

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
  allowlist, and `t6050-k114s.dtb` omits any `nvram`, `jedec,spi-nor`,
  `ti,sn012776`, or `Speaker` nodes.
- `CONFIG_APPLE_SOC_SLEEP` remains disabled.
- `t6050-k114s.dtb` carries `apple,camera-indicator`, `apple,hpai-indicator`,
  `apple,machine-kind = "MacBook Pro"`, `apple,chassis-name = "K114"`, and
  `apple,panel-cutout`.

## Offline checks

| Check | Result |
| --- | --- |
| `python3 tools/asahi/qspi-nvram-tests.py` & `aop-capture-activity-tests.py` | Passed. |
| `olddefconfig` + `build/validate-config.py` | Passed: 385 requirements, 0 not met, `# CONFIG_APPLE_SOC_SLEEP is not set`. |
| `CHECK_DTBS=1` (`t6050-k114s.dtb`, `t6050-k114c.dtb`) | Passed; `dtc` confirmed 0 `nvram`, `jedec,spi-nor`, `ti,sn012776`, or `"Speaker"` nodes on `t6050-k114s.dtb`. |
| `K114S_LABEL=K114S-R3K kmake Image modules dtbs` | Exited 0 (`Image` 55,429,632 bytes). |
| `k114s-qemu-smoke shell` | `PASS (shell, 7.3.0-17.v272-22-k114s-r3k-ARCH)`. |
| Offline Stage B `wiring.py describe` (`--dtb t6050-k114s.dtb`) | Exited 0 (`hash: cbba18ec53f0a442`, `amps: 6`, `sense: 12`, `plugin: 6ch-vi`, `card: AppleK114`, `transport: aop-dma`). |
| `makepkg` + `check-package.sh` vs `linux-aurora` and `linux-k114s-r3b` | Both passed (`check-package: all passed`): 1,974 modules with matching vermagic, clean `depmod -a -e`, 46 DTBs matching `dtbs.list`, and all safety/driver string checks green. |

| Artifact | SHA-256 |
| --- | --- |
| Package (`linux-k114s-7.3.0.r3k-1-aarch64.pkg.tar.xz`) | `c402ae8dd62ec3ced9f2319988f411667e9b5f79be3d9ce3a4152978532a4855` |
| Image | `00b7dbc2ce1c7760625ed1acf8f4c60bcdfb4e9d92fd47b2d35674044f031416` |
| Config | `835618c62ef3b2670de326db3efc1ac9c9238aa75e910e936a65d78a39c6151e` |
| Packaged `t6050-k114s.dtb` | `ecd6dc767d321f8fbfd7c6c7b710a38cda5a5716d9a45e69ac474cb5015657be` |
