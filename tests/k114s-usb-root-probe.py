#!/usr/bin/env python3
"""What the USB-C port controllers (SN201202x) themselves report on the running Mac. Read-only, needs root.

    sudo python3 tests/k114s-usb-root-probe.py

Run it with a device plugged in when tests/k114s-usb-check.sh shows the port IDLE although something is
attached: it tells whether the controller sees the plug, in which role and with which data connection. It
reads the driver's debugfs files, /sys/kernel/debug/usb/tipd/<controller>/regs, which are the same register
reads the driver makes every half second. No serial number or hardware address is printed.
"""
import glob
import os
import struct
import sys

# Register layout from drivers/usb/typec/tipd (tps6598x.h, core.c) at aurora-silicon/linux a34d26c255c2.
# Values are little-endian.
REG_MODE, REG_EVENT1, REG_MASK1, REG_STATUS, REG_POWER_STATUS, REG_DATA_STATUS = 0x03, 0x14, 0x16, 0x1a, 0x3f, 0x5f
CONN_STATE = {0: "no connection", 1: "port disabled", 2: "audio accessory", 3: "debug accessory",
              4: "no connection, Ra seen", 5: "reserved", 6: "connected, no Ra", 7: "connected, Ra seen"}


def decode_status(v):
    return ["plug present" if v & 1 else "NO plug",
            "connection state %d (%s)" % ((v >> 1) & 7, CONN_STATE[(v >> 1) & 7]),
            "plug upside down" if v & (1 << 4) else "plug upright",
            "power role source" if v & (1 << 5) else "power role sink",
            "data role host (DFP)" if v & (1 << 6) else "data role device (UFP)",
            "VCONN on" if v & (1 << 7) else "VCONN off"]


def decode_data_status(v):
    out = ["data connection" if v & 1 else "NO data connection"]
    for bit, name in ((4, "USB2"), (5, "USB3"), (6, "USB3 Gen 2"), (8, "DisplayPort"), (16, "Thunderbolt"),
                      (23, "USB4")):
        if v & (1 << bit):
            out.append(name)
    out.append("this port is the USB DEVICE on the link" if v & (1 << 7) else "this port is the USB host on the link")
    return out


def verdict(mode, status, data_status):
    """One sentence on what the controller reports, for the USB host question."""
    if mode not in (b"APP ", b"APP1", b"DBMa"):
        return "controller is in mode %r, not its application firmware" % mode.decode("ascii", "replace")
    if not status & 1:
        return "the controller sees no plug: nothing is attached, or the plug is not detected at the connector"
    if not data_status & ((1 << 4) | (1 << 5)):
        return "plug present without a USB2 or USB3 data connection (a charger, or a cable with no device)"
    if data_status & (1 << 7):
        return "plug present, but this Mac is the USB device on the link: the host-only port stays off"
    return "plug present with a USB host connection: xHCI must be up; if it is not, the fault is after the controller"


def read_reg(path, reg, length):
    fd = os.open(path, os.O_RDONLY)
    try:
        data = os.pread(fd, length, reg)
    finally:
        os.close(fd)
    if len(data) != length:
        raise OSError("short read of register 0x%02x" % reg)
    return data


def probe_regs(root="/sys/kernel/debug/usb/tipd"):
    files = sorted(glob.glob(os.path.join(root, "*", "regs")))
    if not files:
        print("no %s/*/regs: not root, debugfs not mounted, or no port controller is bound" % root)
        return 2
    rc = 0
    for path in files:
        name = os.path.basename(os.path.dirname(path))
        try:
            mode = read_reg(path, REG_MODE, 4)
            status = struct.unpack("<I", read_reg(path, REG_STATUS, 4))[0]
            power = struct.unpack("<H", read_reg(path, REG_POWER_STATUS, 2))[0]
            data = struct.unpack("<I", read_reg(path, REG_DATA_STATUS, 4))[0]
            event = struct.unpack("<Q", read_reg(path, REG_EVENT1, 8))[0]
            mask = struct.unpack("<Q", read_reg(path, REG_MASK1, 8))[0]
        except OSError as e:
            print("%s: register read failed: %s" % (name, e))
            rc = 1
            continue
        print("%s: mode %r" % (name, mode.decode("ascii", "replace")))
        print("  status       0x%08x: %s" % (status, "; ".join(decode_status(status))))
        print("  power status 0x%04x: %s, %s" % (power, "connected" if power & 1 else "not connected",
                                                 "sink" if power & 2 else "source"))
        print("  data status  0x%08x: %s" % (data, "; ".join(decode_data_status(data))))
        print("  events 0x%016x pending, mask 0x%016x" % (event, mask))
        print("  => %s" % verdict(mode, status, data))
    return rc


if __name__ == "__main__":
    sys.exit(probe_regs())
