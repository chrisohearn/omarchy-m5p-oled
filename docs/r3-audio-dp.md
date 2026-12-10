# HDMI / DisplayPort audio (issue 42)

Status: the offline work is done, and the kernel side already exists. The pinned kernel base
(aurora-silicon/linux `f0e5ba150b9c`, r3k) describes K-board display audio, so no K114s dpaudio nodes
need porting. What is left is the owner listening test, which needs an external display
(docs/r3-display-gpu.md, docs/r3-external-display.md). Evidence labels: agent-run, upstream-reported,
source-read.

## What the K114s ADT has (agent-run: `sudo python3 tests/k114s-adt-dp-audio.py`)

| ADT node | Facts |
|---|---|
| `dp-audio0` to `dp-audio4` | no `reg`, no `compatible`; properties `power-gates`, `clock-gates` (one id each: 154, 68, 81, 75, 78), `function-device_reset_dpa`, `dma-channels` (identical in all five), `dma-parent` |
| `dp-audio0` | belongs to the internal `disp0`; `dma-parent` is `admac-disp0` |
| `dp-audio1` to `dp-audio4` | `audio` property of `dcpext0` to `dcpext3`; `dma-parent` is `admac-dispext0` to `admac-dispext3` |
| `admac-disp0`, `admac-dispext0..3` | `admac,t6050` (not the t8103-style ADMAC), windows 0x48a140000, 0x2b2140000, 0x392140000, 0x302140000 (size 0x24000), one interrupt each; each has an `admacled,t6050` "ced-ssw" companion node |
| `sio`, `dart-sio` | `sio` is `iop,ascwrap-v6` at 0x505e00000; `dart-sio` is `dart,t8110` at 0x505060000 |

## Comparison with the merged upstream pattern (source-read, aurora-silicon/linux `integration/aurora`)

Two merged trees describe display audio:

- J714s (same SoC as the K114s, ADMAC-fed): `t6050-j714s-dpaudio.dtsi` (commit b8e6029323c7). One
  `apple,t6050-dpaudio` node with `dmas = <&admac_dispext0 0>`, `power-domains = <&ps_dispext0_adma>`
  and an OF-graph endpoint to `dcpext0`. `t6050-peripherals.dtsi` defines `admac_dispext0` at
  0x2b2140000 (size 0x24000) as `apple,t6050-display-admac`, and an alias
  `admac-dispext0-control` that the loader uses to find the ced-ssw block and copy its ADT tunables.
  This is the same per-display ADMAC window and path the K114s ADT shows, so it is the direct
  reference.
- J616s (M4, SIO-fed): aurora-silicon/linux#1267 (merged 2026-11-09, "display audio on by default, ELD
  names, J616s DCPEXT1 audio"), `t6040-j616s-dpaudio.dtsi`: `apple,t6041-dpaudio` with
  `dmas = <&sio 0x66>` and `<&sio 0x68>` and `ps_dpa1` / `ps_dpa2`. The SIO pattern does not apply to
  the K114s, whose `dp-audio*` nodes do not point at `sio`.

K114s versus J714s: the ADT shape matches (no `dp-audio*` MMIO window, per-display ADMAC, `dp-audio1`
on `dcpext0`).

## Already in the pinned kernel base (source-read, aurora-silicon/linux `f0e5ba150b9c`, 2026-12-10)

- `t6050-j714s-dpaudio.dtsi` is present (`b8e6029323c7` is an ancestor of `f0e5ba150b9c`).
- `t6050-peripherals.dtsi` defines `admac_dispext0..3` as `apple,t6050-display-admac` with
  `apple,admac-control` pointing at each `admac_dispextN_ced_ssw` block, and the `ps_dispextN_adma`
  power domains.
- `t6050-k114-k116-display.dtsi` (commit `1957b934eeb0`, "K boards: describe DisplayPort audio") ends
  with `#include "t6050-j714s-dpaudio.dtsi"`, noting that the K boards' ADT has the same display
  engines, ADMACs and `dp-audio0..4` as the J714s. `t6050-k114s.dts` reaches it through
  `t6050-k114-display.dtsi`. So the K114s r3k DTB carries dpaudio1 to dpaudio3 on `dcpext0..2`;
  `dcpext3` (the on-board HDMI route) has no `dp-audio4` node, as on the J714s, where that display's audio
  belongs to the primary engine.
- The loader copies the ced-ssw tunables by the `admac-dispextN-control` aliases, set in the same file.
- The DCP side starts unless `appledrm.hdmi_audio=0`.

Our own `dts/` overlays do not touch this; nothing here needs a patch.

## What is left

- Owner: external display bring-up (docs/r3-display-gpu.md); display audio rides the DCP.
- Owner: a monitor with speakers on USB-C. Expected result: an ALSA card and PipeWire sink named for the
  display (ELD name), and sound. For the fixed HDMI port, whether it gets audio is open, since `dcpext3` has
  no `dp-audio4` node in the base.
- Until an external display works there is nothing to run: `cat /proc/asound/cards` shows no display
  card, as today. After it works, check `cat /proc/asound/cards` and `wpctl status`.
