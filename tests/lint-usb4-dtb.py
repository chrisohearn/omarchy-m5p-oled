#!/usr/bin/env python3
"""Check the USB4/Thunderbolt routers of a compiled K114s device tree.

    python3 -I tests/lint-usb4-dtb.py K114S.dtb

Each of the three routers has its mailbox, five supplier domains, an enabled NHI with a host DROM, an
enabled DART, a PCIe tunnel and its own LSTX pin (77, 79 or 81). The AOP pin controller leaves exactly
those pins and the HDMI hotplug pin 14 open to Linux.
"""
import struct
import sys
from pathlib import Path
from runpy import run_path

walk = run_path(str(Path(__file__).resolve().parents[1] / "linux" / "k114s-fdt"))["parse_properties"]
EXPECT_LSTX = [77, 79, 81]


def check(f):
    nodes = walk(open(f, "rb").read())
    bad = []
    enabled = lambda pr: pr.get("status", b"okay\0") in (b"okay\0", b"ok\0")
    routers = {p: pr for p, pr in nodes.items() if b"apple,t6050-usb4-acio" in pr.get("compatible", b"") and enabled(pr)}
    pins = []
    for p, pr in sorted(routers.items()):
        name = p.rsplit("/", 1)[-1]
        w = struct.unpack(">%dI" % (len(pr.get("lstx-gpios", b"")) // 4), pr.get("lstx-gpios", b""))
        if len(w) < 2:
            bad.append("%s: no LSTX pin" % name)
        else:
            pins.append(w[1])
        if len(pr.get("power-domains", b"")) // 4 != 5:
            bad.append("%s: %d supplier domains, expected 5" % (name, len(pr.get("power-domains", b"")) // 4))
        for need in ("mboxes", "apple,pcie-tunnel", "apple,tunable-rc", "apple,tunable-pcie-adapter", "apple,tunable-router-ap-fw"):
            if need not in pr:
                bad.append("%s: no %s" % (name, need))
        kids = {c: cp for c, cp in nodes.items() if c.startswith(p + "/")}
        nhi = [cp for c, cp in kids.items() if c.count("/") == p.count("/") + 1 and b"apple,t6050-usb4-nhi" in cp.get("compatible", b"")]
        if len(nhi) != 1 or not enabled(nhi[0]) or "apple,thunderbolt-drom" not in nhi[0]:
            bad.append("%s: needs one enabled NHI with a host DROM" % name)
        dart = [cp for c, cp in kids.items() if c.count("/") == p.count("/") + 1 and b"apple,t6050-dart" in cp.get("compatible", b"")]
        if len(dart) != 1 or not enabled(dart[0]):
            bad.append("%s: needs one enabled DART" % name)
    if sorted(pins) != EXPECT_LSTX:
        bad.append("enabled routers use LSTX pins %s, expected %s" % (sorted(pins), EXPECT_LSTX))
    exposed = None
    for p, pr in nodes.items():
        if "gpio-reserved-ranges" in pr and struct.unpack(">I", pr.get("apple,npins", b"\0\0\0\0"))[0] == 85:
            r = struct.unpack(">%dI" % (len(pr["gpio-reserved-ranges"]) // 4), pr["gpio-reserved-ranges"])
            res = set()
            for s, c in zip(r[0::2], r[1::2]):
                res |= set(range(s, s + c))
            exposed = sorted(set(range(85)) - res)
    if exposed != sorted(EXPECT_LSTX + [14]):
        bad.append("AOP pin controller exposes %s, expected %s" % (exposed, sorted(EXPECT_LSTX + [14])))
    return bad


problems = check(sys.argv[1])
for problem in problems:
    print("FAIL %s: %s" % (sys.argv[1], problem))
if not problems:
    print("usb4: three routers complete, LSTX pins %s" % EXPECT_LSTX)
sys.exit(1 if problems else 0)
