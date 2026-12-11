# r3: left-back USB-C port (ATC0)

Status (updated 2026-12-11): **both upstream blockers have merged and are carried in the promoted Stage-B boot stack (`m1n1/boot-ctxr.bin` `26e16231` = Aura `1.0.0b18.r20261203-2` + Stage-B DTB `d7602874`, `r3k.spk-1`/`r3l.spk-1`/`r3m.spk-1` Main).** Physical device plug/flip enumeration and USB-C charging on Chris's K114s have **not yet been observed** and remain the owner steps in #72.

Evidence labels: `agent-run`, `upstream-reported`, `replica`. Live hardware plug/charge proof on this unit is pending (`owner-observed` / `agent-run` on the Mac).

## Answer

The left-back port (ATC0, `hpm0` on `nub-spmi-a0` at `0x0c`) is no longer withheld by either the device tree or the Stage 2 loader on the promoted Stage-B stack:

1. **Device tree (`aurora-silicon/linux#3598`, merged 2026-11-29 at `aa76613615e6`, `upstream-reported`):**
   `arch/arm64/boot/dts/apple/t6050-k114s.dts` includes `t6050-k114-k116-usb.dtsi` → `t6050-atc0-enable.dtsi` (`t6050-atc0.dtsi` + `t6050-atc0-dp-tunnel.dtsi`). It enables `hpm0` (`usb-pd@c`, connector `"USB-C Left-back"`), `atc0_phy` (`phy@2a3000000`, `apple,port-index = <0>`, `apple,guest-port-reserved`, alias `atcphy0`, 8 power domains `usb-aon..dp3`), `atc0_phy_mbox`, `usb_drd0`, both `usb0_dart*` IOMMUs, all supplier domains, the `acio0` USB4/DisplayPort tunnel infrastructure, and `hpm5` (`usb-pd@8`, MagSafe 3 power-only PD controller with `apple,no-liquid-detection` and no `connector` node).
2. **Stage 2 loader (`aurora-silicon/aura#574`, merged 2026-11-30 at `0e20607ca6a0`, carried in `v1.0.0b18`+, `upstream-reported`):**
   `t6050_setup_atc()` in `src/kboot_atc.c` exports ATC0's PHY tunables on normal boots whenever `atc0_phy` is enabled with `apple,guest-port-reserved`, and clears/withholds tables on debug boots (`aura-debug`, `aura-console`, or a `DEBUGUSB_PROXY` host on DockChannel).
3. **Kernel PHY driver (`aurora-silicon/linux#1268`, merged, `upstream-reported`):**
   `atc-t6050-dp.c` bounds `apple,port-index` only from above (`port > 5`), so index `0` binds directly.

## Offline verification on the promoted `r3m.spk-1` / Stage-B stack (2026-12-11, `agent-run`)

- **Stage-B DTB reproduction:** Compiling `aurora-silicon/linux` `38bfb6b2bd37` (`r3m.spk-1` base) with the `t6050-k114s.dts` hunk of `patches/linux/r3m-spk/0001-K114s-keep-the-boot-NOR-write-gates.patch` reproduces the live Stage-B DTB `d7602874173abcb69b31a175493748009bf9e2a512e975f30546e1c25158cf3c` byte for byte (`tests/test-usb-base-dtb.sh`).
- **Three-port + MagSafe lint & K116s comparison:** `tests/lint-usb-dtb.py --upstream --reference t6050-k116s.dtb` passes on both upstream `t6050-k114s.dtb` and the Stage-B `d7602874` DTB (`88 nodes equal to the reference`), allowing only the documented 14-inch vs 16-inch differences:
  - `apple,tunable-lane0-rx-top-cio` and `apple,tunable-lane1-rx-top-cio` on ATC0 (`phy@2a3000000`) and ATC1 (`phy@2ab000000`): `0x200` on K114s vs `0x0` on K116s.
  - `reg` on `nub-spmi-a1` (`spmi@28a1a8000`): 3 register windows (48 bytes) on K114s vs 1 window (16 bytes) on K116s, matching first window.
- **Negative lint & check coverage (`agent-run` / `replica`):**
  - `tests/test-usb-base-dtb.sh` verifies seven negative DTB mutations (`phy-off`, `no-guest-reserved`, `no-atcphy0-alias`, `hpm0-off`, `drd0-off`, `domain-off`, `bad-rx-top`).
  - `tests/k114s-usb-check.sh` classifies bound power-only PD controllers without a USB connector (`hpm5`, MagSafe 3) as `POWER-ONLY` (exit `0`) instead of `NOT-PROBED` (`tests/test-usb-check.sh`).
  - `tests/hardware/k114s-atc0-plug-test.sh --status` checks `"USB-C Left-back"` presence, checks whether Aura exported `apple,tunable-auspll` on `phy@2a3000000`, and prints the sysfs port report (`tests/hardware/test-atc0-plug-test.sh`).
  - `tests/k114s-usb-root-probe.py adt` promotes ATC0 addresses (`usb-drd0`, `atc-phy0`, `acio-phy-cpu0`, `dart-usb0`) into the ADT verdict (`tests/test-usb-root-probe.py`).

## Retired and superseded repository artifacts

| Path | Disposition (2026-12-11) |
| --- | --- |
| `patches/aura/atc0/0001-kboot-T6050-describe-port-0-ATC-tunables-unless-aura-debug.patch` | **Retired/removed.** Upstream `aurora-silicon/aura#574` (`0e20607ca6a0`) landed in `v1.0.0b18` / `1.0.0b18.r20261203-2`. |
| `dts/t6050-k114s-usb.dtsi` section `K114S_R3_USB_ATC0` | **Superseded (old v272 base only).** Kept solely so `tests/test-usb-dtb.sh` keeps linting the `a34d26c2` trees; do not include on `r3k+`. |
| `dts/t6050-k114s-r3-usb-atc0.dts` | **Superseded (old v272 base only).** Lint fixture for `tests/test-usb-dtb.sh`; do not install or boot on `r3k+`. |

## Prior ADT & loader evidence (2026-11-15, `agent-run` / `upstream-reported`)

- `sudo python3 tests/k114s-usb-root-probe.py adt` on this Mac confirmed `hpm0` on `nub-spmi-a0` at SPMI `0x0c` (`port-type 2`), `usb-drd0` reg[0] `0x2a2280000`, `atc-phy0` reg[2] `0x2a3000000`, `acio-phy-cpu0` reg[0] `0x2a3148000`, and `dart-usb0` reg[0] `0x2a2f00000`.
- `aurora-silicon/linux#3598` reported boot, binding (`phy@2a3000000`, `usb@2a2280000`, `spmi 1-0c` `hpm0`, `acio0`), and J616s VDM tether on another K114s (`upstream-reported`, 2026-11-29); USB3/USB4 device enumeration on that port was not run there either.

## Not verified on this Mac, and risks

- **Live port bind, USB enumeration, replug, and charging on Chris's K114s have not been observed.** Although Stage-B DTB `d7602874` and Aura `1.0.0b18.r20261203-2` are promoted on Main, no `k114s-usb-check.sh`, `k114s-atc0-plug-test.sh`, USB device plug, or USB-C charging check has run on this Mac since ATC0 was enabled.
- **Charging & inherited boot attachments.** With `hpm0` described, `tipd` drives the left-back PD controller, and `hpm5` drives MagSafe 3 (`POWER-ONLY`). Behavior with a charger or USB device attached to the left-back port across boot/replug/sleep has not been checked on this unit.

## Owner steps on an ordinary promoted Main boot

No separate Stage 2 trial boot is needed — promoted Main (`m1n1/boot-ctxr.bin` `26e16231`, DTB `d7602874`, `r3m.spk-1`) already carries ATC0 and `aura#574`:

1. **Non-blocking status check (read-only, no device needed):**
   `bash tests/hardware/k114s-atc0-plug-test.sh --status`
   Expect `ATC0 PHY tables: ... (Aura exported ATC0 tunables)`, `"USB-C Left-back"` `IDLE` (not `NOT-PROBED`), left-front and right `IDLE`, and MagSafe `POWER-ONLY`, exit `0`.
2. **Plug/flip/unplug test (charger on MagSafe):**
   `bash tests/hardware/k114s-atc0-plug-test.sh 90`
   While it runs, plug a USB device (flash drive, keyboard, or USB Ethernet adapter — not a charger) into the **left-back** port; unplug, flip, and plug again. Paste the output into #72.
3. **If the verdict is `IDLE` or `NO-HOST` with a device plugged in:**
   Run `sudo python3 tests/k114s-usb-root-probe.py regs` with the device plugged in (read-only) to see whether `hpm0` reports the plug/data connection and check the driver lines printed by `k114s-usb-check.sh`.
4. **Charger check:**
   Move the USB-C charger into the left-back port and verify charging state / `macsmc-ac` and `tps6598x-source-psy-*` behavior.

---

## Historical: 2026-11-20 offline r3c Stage 2 candidate (superseded by Stage B `26e16231`)

Before `aurora-silicon/linux#3598` and `aurora-silicon/aura#574` landed upstream and entered Stage B, an offline `r3c` Stage 2 trial payload was assembled against Aura `22b71758` (`beceb683…`) + the retired `patches/aura/atc0/0001` patch and a flagged `r3c` wrapper (`677f04ca…` control matched byte for byte):

| Historical `r3c` trial component (2026-11-20) | Bytes | SHA-256 |
| --- | ---: | --- |
| Stage 2 payload | 4,548,706 | `ae2efe84c17c77b091220faf983cd115288f7c87fc3492dabb8e6d3791311dad` |
| Aura prefix | 4,063,232 | `a918ac179dfc81f4ae3f692ed7011029d3a637cd6e0487418e2624f977dc1cdf` |
| K114s DTB | 151,464 | `daac8c9092d2f549cd47a3f9af61cc22ff114ee60769548a43f2b4c0dcec4ffe` |
| U-Boot trailer, identical to the control | 334,010 | `9d8dc11ea755e8405a7380683bd82cfeb7391b1fc68245e56e10bf5155a746ad` |
