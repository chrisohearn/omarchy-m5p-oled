# r3-usb4: USB4/Thunderbolt routers on the K114s (issue #61)

Status: **upstream's K114s tree now describes all three routers and the r3j/r3k kernel bases carry it. Not booted
as a Stage 2 tree, no USB4 device ever plugged in.** Beyond Asahi M1/M2 parity (Thunderbolt/USB4 is work in
progress there); low priority. First written 2026-11-15, updated 2026-12-10.

## Where it stands

- (agent-run, read-only, running K114s, r3a kernel, 2026-11-15) The drivers are present: `CONFIG_USB4=m`,
  `USB4_APPLE_SOC=m`, `USB4_CONFIGFS=m`; `thunderbolt`, `thunderbolt_apple` and the platform drivers
  `thunderbolt-apple-acio` and `thunderbolt-apple-nhi` load. `/sys/bus/thunderbolt/devices` was empty because the
  tree of that time had no `acio` node. The ADT has `/arm-io/acio0..2` (ATC0 left-back, ATC1 left-front,
  ATC2 right) with LSTX pins 77, 79 and 81.
- (upstream-reported) aurora-silicon/linux #1791 (J714s left-front router, merged 2026-11-13), #1841 (K114c right
  router, merged 2026-11-13) and #1930 (stop waiting for a link on a DP tunnel that went away, merged 2026-11-16)
  are in. #1692 (T6020 DP IN tunnels) was closed unmerged on 2026-11-21.
- (agent-run, 2026-12-10) Upstream's own `t6050-k114s.dts` at `c5ae4a8583a9` (the r3j base) and `f0e5ba150b9c`
  (the r3k base) defines `T6050_ATC2_USB4_ROUTER`, `T6050_ATC1_USB4_ROUTER` and `T6050_ATC0_USB4_ROUTER` and includes
  `t6050-k114-usb.dtsi`, which describes the right and left-front routers (with their PCIe and DisplayPort tunnels and
  the host DROM) and `t6050-atc0-enable.dtsi` for the left-back one. Both bases, with the carried r3j patches
  applied, build `t6050-k114s.dtb` with three enabled routers, each with its mailbox, five supplier domains,
  NHI with a host DROM, DART and PCIe tunnel, LSTX pins 77, 79, 81 exposed on the AOP pin controller
  (`tests/test-usb4-dtb.sh KTREE`, `tests/lint-usb4-dtb.py`). The lint fails when a router, its NHI or a pin is
  taken away.

So the kernel-base blocker of the first candidate is gone, and so is the candidate: the 2026-11-15 `dts/t6050-k114s-usb4.dtsi`,
`dts/t6050-k114s-r3-usb4.dts` and the three-line `T6050_K114S_USB4` guard patch only existed to get these routers into
the r3a base. Upstream now selects the routers per port by macro, so they were deleted rather than ported.

## What is not done

- The ADT comparison of the new upstream tree (`tests/k114s-adt-usb4-facts.py t6050-k114s.dtb`, now including ATC0)
  needs root on the Mac. The 2026-11-15 run against the J714s/K114c router text passed all 53 checks for ATC1 and
  ATC2; it has not been re-run on the upstream K114s tree, and the ATC0 entry has never run. The upstream author states
  the K114s ADT equals these values (`t6050-k114-usb.dtsi`), which is not our measurement.
- The Stage 2 trees in `dts/` (r3d lineage) do not build on the r3j/r3k includes (`panel` label, N1 firmware
  defines), so the routers reach a booted tree only when a Stage 2 tree is rebuilt on those includes with the three
  macros defined before its includes (and `t6050-k114-usb.dtsi` or the equivalent router includes). That rebuild is
  the Stage 2 rebase, not part of this issue.
- The routers' tunables and host DROM come from the compiled tree, not the boot loader (no `usb4_N_rc`/`usb4-N-acio`
  aliases, so Aura's `dt_set_acio_tunables()` replaces nothing). The ATC2 DROM in upstream's `t6050-k114-usb.dtsi`
  is documented there as equal to this Mac's ADT; a router's DROM carries its UUID, so keep it from the ADT of
  this unit and not from another model's tree.

## Needs the owner

1. Order: USB host proven first (`docs/r3-usb.md`); the ports are still unplug-tested.
2. A Stage 2 tree on the r3j/r3k includes with the routers, trial boot (never over the default).
3. Plug a USB4/Thunderbolt device in each port and run `bash tests/hardware/k114s-usb4-check.sh`. Expect a router
   bound at boot, NHI after the link trains, `/sys/bus/thunderbolt/devices` entries, and (with a PCIe enclosure)
   an NVMe behind the tunnel.
4. Then add `USB4_NET` and `TYPEC_TBT_ALTMODE` (docs/r3-config.md).
