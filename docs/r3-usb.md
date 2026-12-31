# USB-C ports

All three USB-C ports are switched on, and their drivers are bound. Nobody has yet watched a USB device work in one of
them under Linux. Charging works in daily use; the left-back port was never looked at on its own. Still open:

- a USB device in each port, in both plug directions;
- a USB keyboard at the disk password. The port driver loads before that
  [since 2026-12-30](edge-update-path.md#december-30-2026-adoption), but no keyboard has been tried;
- charging through the left-back port;
- a USB4 or Thunderbolt device.

| Port (label in the reports) | Port controller | USB controller |
| --- | --- | --- |
| left, nearest the hinge (`USB-C Left-back`) | `hpm0`, `1-0c` | `2a2280000.usb` |
| left, nearest you (`USB-C Left-front`) | `hpm1`, `1-0a` | `2aa280000.usb` |
| right (`USB-C Right`) | `hpm2`, `2-0c` | `382280000.usb` |
| MagSafe | `hpm5`, `1-08` | none: power only |

Go by the label. The kernel's own numbers (`port0`, `port1`) change between boots.

## Three things that look like faults and are not

- **No USB controller and an empty `/sys/bus/usb/devices` with nothing plugged in.** The driver starts a port's USB
  controller when a device is attached and stops it when the cable goes.
- **A port that stays off with a charger or another computer in it.** These ports can only be the host.
- **`POWER-ONLY`** for MagSafe.

## Test a port

No root, nothing is written, no serial numbers are printed. Leave the charger on MagSafe.

1. Run `bash tests/k114s-usb-check.sh --watch 90`.
2. Plug a flash drive, keyboard or USB network adapter straight into the port. Wait for the report to change.
3. Unplug it, turn the plug over and plug it in again. Then try the next port.
4. Once, start the Mac with the device already plugged in, and run the script without `--watch`.

| Verdict | Meaning | Next step |
| --- | --- | --- |
| `OK` | the device is listed with its speed | write down port, speed and plug direction |
| `IDLE` with a device plugged in | the driver sees no plug | `sudo python3 tests/k114s-usb-root-probe.py` with the device in: it tells whether the port controller itself sees the plug |
| `NOT-A-HOST` | a charger or another computer is on the cable | try a real device |
| `NO-HOST` | a device is there, but the USB controller did not start | the kernel lines the script prints name the stage that failed |
| `HOST-EMPTY` | the USB controller runs, but the device did not answer | turn the plug over; try a USB 2 device |
| `NOT-PROBED` | a driver is not bound | on the left-back port, read the line about its PHY settings first |

The left-back port needs settings that the loader (Aura) hands to Linux. Aura does so since `1.0.0b18`, but not on a debug
boot, because Apple uses this port for debugging. The script says if they are missing; then the loader is the cause.

**Charging on the left-back port.** Move the charger there and read which supply is online:

    grep . /sys/class/power_supply/{macsmc-ac,tps6598x-source-psy-*}/online

`macsmc-ac` should say 1. Note what the `tps6598x` lines and the battery status say, and check again after a restart and
after sleep.

## USB4 and Thunderbolt

The device tree in use describes a USB4 router for all three ports (read in the kernel source it was built from,
aurora-silicon/linux `83a914b881b8`; no live tree was dumped). No USB4 device has been tried. Test plain USB first. Then plug
the device in and run `bash tests/hardware/k114s-usb4-check.sh`. Expect a bound router, a line under "NHI" once the link is
up, and the device under "thunderbolt devices".

When the kernel configuration was last reviewed (November 2026), Thunderbolt networking (`USB4_NET`),
`TYPEC_TBT_ALTMODE` and hot-plugged PCIe devices (`HOTPLUG_PCI_PCIE`) were off. Look before testing a dock or a PCIe case:

    zgrep -E 'USB4_NET|TYPEC_TBT_ALTMODE|HOTPLUG_PCI_PCIE' /proc/config.gz

A router's identity block (DROM) in the device tree holds an ID of its own. Never copy one from another model's tree.
