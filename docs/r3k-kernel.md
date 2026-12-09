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

Stage A `r3k` (`linux-k114s 7.3.0.r3k-1`, `7.3.0-17.v272-22-k114s-r3k-ARCH`) is installed in
the **Backup** slot alongside promoted Stage B Main `r3k.spk-1`; see
`## Promoted Stage B Main (r3k.spk-1, 2026-12-09)` below.

## Attended Stage 2 blocker (resolved, 2026-12-09)

**Resolved / superseded by `## Promoted Stage B Main (r3k.spk-1, 2026-12-09)` below.**
Prior to the 2026-12-09 Stage 2 promotion, booting `r3k` was blocked on an attended
owner-at-Mac `aura-try` Stage 2 DTB update because upstream `#5132` (`sound/soc/apple/aop_audio.rs`)
requires `apple,machine-kind` on `&aop_audio` (absent from the Nov 24 Stage 2 `m1n1/boot-ctxr.bin`,
`f31a9b27`). With configured Stage 2 promoted to `26e16231` (Stage-B DTB `d7602874`), `r3k` is now
installed as Backup alongside Stage B Main `r3k.spk-1`.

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

## Promoted Stage B Main (`r3k.spk-1`, 2026-12-09)

Stage B (`linux-k114s-r3b 7.3.0.r3k.spk-1`, `7.3.0-17.v272-23-k114s-r3k-spk-ARCH`) is
now **promoted to Main** alongside Stage A `r3k` (`linux-k114s 7.3.0.r3k-1`) in Backup,
with Stage 2 updated to `m1n1/boot-ctxr.bin` (`26e16231569dc6e615d6fc29ae077938118d0dbe568f8eb4a4ca7db8831d1d27`,
Stage-B DTB `d7602874173abcb69b31a175493748009bf9e2a512e975f30546e1c25158cf3c`).

- **Pinned tree & series:** `346bd250fafc6e131e9e2acee3e93e81db2d20d6`, `patches/linux/r3k-spk.series`
  on base `f0e5ba150b9c3b2ad34ce7bd0c5c46f6fa374c10`:
  1. `0001-K114s-keep-the-boot-NOR-write-gates.patch`: keeps QSPI `read_only = true`,
     removes `GD25UF64E`, and deletes `nvram` and `flash@0` from `t6050-k114s.dts`.
  2. `0002-K114s-enable-v2-only-speakers-and-10-nit-panel-floor.patch`: maps
     `apple,k114-macaudio` to `macaudio_j716_cfg` (v2-only speaker protection) and sets
     `apple,min-brightness = <10>` on `&panel` (#3181).
- **Audio stack & holds:** 8 Aurora `pipewire 1:1.6.11-2.5` packages (`alsa-card-profiles`,
  `gst-plugin-pipewire`, `libpipewire`, `pipewire`, `pipewire-alsa`, `pipewire-audio`,
  `pipewire-jack`, `pipewire-pulse`, providing `pipewire-speaker-graph>=3`) are pinned in
  `/usr/local/lib/omarchy-k114s/holds.list` and `/etc/pacman.conf`; legacy `speakersafetyd`
  and `speakerguardd` stay masked while `speakerguardd-v2 1.0.0alpha.2-24` enforces live
  v2 protection (`wiring cbba18ec53f0a442`, `AID49` tuning `8599c34b8d09`).
- **Live ordinary Main boot verification (2026-12-09):** `uname -r` =
  `7.3.0-17.v272-23-k114s-r3k-spk-ARCH`, no `aurora,trial` chosen property, `p9.sh` passed
  (`ESP free: 114962432`), `speakerguardd-gate explain --wait 0` returned `v2=1`,
  `speakerguardd-selfcheck verify --params /var/lib/speakerguardd/params.bin` passed across
  kernel/hardware/voicing/graph/mic checks, default sink `sgv2.voicing.k114` and default
  source `sgv2.mic.k114` active (owner listening confirmation "sound works!"), `dmesg`
  logged `brightness requests below 10 nits are raised to 10 nits`, QSPI `spi@505110000`
  disabled, 0 failed units, Tailscale 443 and Bluetooth `Powered: yes` verified.
- **Promotion & rollback kit:** `~/.local/state/k114s-recovery/stage-b-20261209-promotion`
  (keeps prior Stage A Main/Backup packages, Stage 2 `b3ecc0b1`, `limine.conf`, `p9.sh`,
  and `holds.list`).

| Stage B Artifact | SHA-256 |
| --- | --- |
| Main package (`linux-k114s-r3b-7.3.0.r3k.spk-1-aarch64.pkg.tar.xz`) | `2e8a09304fc5768748125b28de15bb8d444b9356bb899ce195a5fef7e12ddbae` |
| Backup candidate (`linux-k114s-7.3.0.r3k.spk-1-aarch64.pkg.tar.xz`) | `da8027867ee8ade4e0ed6057873be94e8196b49d473a09cb7962afd3037f19df` |
| Image | `5c68203a7cdcabd302dca99572b53b1994140f385e65cdb0ac75a10647e1b36b` |
| Config | `835618c62ef3b2670de326db3efc1ac9c9238aa75e910e936a65d78a39c6151e` |
| Stage-B `t6050-k114s.dtb` | `d7602874173abcb69b31a175493748009bf9e2a512e975f30546e1c25158cf3c` |
