#!/usr/bin/env python3
"""Check the USB-C ports of a compiled K114s device tree.

    python3 -I tests/lint-usb-dtb.py [--reference K116S.dtb] K114S.dtb

For the left-back (ATC0), left-front (ATC1) and right (ATC2) ports:
  - the port controller, its bus, the PHY, its mailbox, dwc3 and both DARTs are enabled, and so is every
    supplier any of them needs (a disabled one keeps a driver from probing);
  - the connector graph is closed in both directions (controller and dwc3, controller and PHY);
  - the properties the drivers refuse to work without are there, and the loader's atcphyN alias points at
    the PHY;
  - the port controllers carry no interrupt: these buses are polled.
Also the MagSafe port controller (hpm5), which is power only and has no connector node.

With --reference every one of those nodes must equal the same node of the reference tree, phandles
resolved to node paths. Allowed differences between the 14-inch and 16-inch boards: the RX_TOP tunables
of ATC0 and ATC1, and two more register windows on nub-spmi-a1.

This reads the description only. It does not say that a port works.
"""
import argparse
import struct
import sys
from pathlib import Path
from runpy import run_path

SOC = "/soc@200000000"
PORTS = [
    # name, bus, controller, dwc3, phy, phy mailbox, DARTs, port index
    # The left-back port's dwc3 and DARTs come from t6050-peripherals.dtsi, which puts them under /soc.
    ("left-back", SOC + "/spmi@28a188000", "usb-pd@c", "/soc/usb@2a2280000", SOC + "/phy@2a3000000",
     SOC + "/mailbox@2a3148000", ("/soc/iommu@2a2f00000", "/soc/iommu@2a2f80000"), 0),
    ("left-front", SOC + "/spmi@28a188000", "usb-pd@a", SOC + "/usb@2aa280000", SOC + "/phy@2ab000000",
     SOC + "/mailbox@2ab148000", (SOC + "/iommu@2aaf00000", SOC + "/iommu@2aaf80000"), 1),
    ("right", "/soc/spmi@28a1a8000", "usb-pd@c", SOC + "/usb@382280000", SOC + "/phy@383000000",
     SOC + "/mailbox@383148000", (SOC + "/iommu@382f00000", SOC + "/iommu@382f80000"), 2),
]
MAGSAFE = SOC + "/spmi@28a188000/usb-pd@8"
CELLS = {"power-domains": "#power-domain-cells", "phys": "#phy-cells", "iommus": "#iommu-cells",
         "mboxes": "#mbox-cells", "resets": "#reset-cells", "remote-endpoint": None}


parse_properties = run_path(str(Path(__file__).resolve().parents[1] / "linux" / "k114s-fdt"))["parse_properties"]


def load(path):
    return parse_properties(Path(path).read_bytes())


def resolve(nodes):
    """Phandle-bearing properties as lists of (target path, argument cells); phandle dropped."""
    by_handle = {struct.unpack(">I", v["phandle"])[0]: k for k, v in nodes.items() if len(v.get("phandle", b"")) == 4}
    out = {}
    for path, props in nodes.items():
        o = {}
        for k, v in props.items():
            if k == "phandle":
                continue
            if k in CELLS and len(v) % 4 == 0:
                c, i, refs = list(struct.unpack(">%dI" % (len(v) // 4), v)), 0, []
                while i < len(c) and c[i] in by_handle:
                    tgt = by_handle[c[i]]
                    n = struct.unpack(">I", nodes[tgt][CELLS[k]])[0] if CELLS[k] and CELLS[k] in nodes[tgt] else 0
                    refs.append((tgt, tuple(c[i + 1:i + 1 + n])))
                    i += 1 + n
                if i == len(c):
                    v = refs
            o[k] = v
        out[path] = o
    return out


def enabled(tree, path):
    return path in tree and tree[path].get("status", b"okay\0") in (b"okay\0", b"ok\0")


def closure(tree, start):
    """Every node the start nodes need through a power domain, PHY, IOMMU, mailbox or reset."""
    seen, todo = set(), list(start)
    while todo:
        p = todo.pop()
        for k in ("power-domains", "phys", "iommus", "mboxes", "resets"):
            v = tree.get(p, {}).get(k)
            if isinstance(v, list):
                for tgt, _args in v:
                    if tgt not in seen:
                        seen.add(tgt)
                        todo.append(tgt)
    return seen


def allowed_difference(node, prop, a, b):
    if node in (SOC + "/phy@2a3000000", SOC + "/phy@2ab000000") and \
            prop in ("apple,tunable-lane0-rx-top-cio", "apple,tunable-lane1-rx-top-cio"):
        return a == struct.pack(">III", 0x35c, 0xe00, 0x200) and b == struct.pack(">III", 0x35c, 0xe00, 0x0)
    if node == "/soc/spmi@28a1a8000" and prop == "reg":
        return isinstance(a, bytes) and isinstance(b, bytes) and len(a) == 48 and len(b) == 16 and a[:16] == b
    return False


def lint(path, tree, ref):
    bad = []

    def need(cond, msg):
        if not cond:
            bad.append(msg)

    compat = tree.get("/", {}).get("compatible", b"").split(b"\0")[0].decode()
    need(compat == "apple,k114s", "root compatible is %s" % compat)
    compared = 0

    def compare(name, node):
        nonlocal compared
        if node not in ref:
            bad.append("%s: %s is not in the reference tree" % (name, node))
            return
        for k in sorted(set(tree[node]) | set(ref[node])):
            a, b = tree[node].get(k), ref[node].get(k)
            if a != b and not allowed_difference(node, k, a, b):
                bad.append("%s: %s %s differs from the reference tree" % (name, node, k))
        compared += 1

    for name, bus, ctl, usb, phy, mbox, darts, index in PORTS:
        pd = bus + "/" + ctl
        con = pd + "/connector"
        before = len(bad)
        for n in (bus, usb, phy, mbox) + darts:
            need(enabled(tree, n), "%s: %s is missing or disabled" % (name, n))
        need(enabled(tree, pd) and tree[pd].get("compatible") == b"apple,sn201202x\0",
             "%s: %s is missing or disabled" % (name, pd))
        if len(bad) > before:
            continue
        if bus != SOC + "/spmi@28a188000":
            need("interrupts" not in tree[bus] and "interrupts-extended" not in tree[bus],
                 "%s: the bus has an interrupt, which the generation 4 SPMI driver refuses" % name)
        need(len(tree[bus].get("reg", b"")) in (16, 32, 48), "%s: the bus has %d register cells, expected 4, 8 or 12"
             % (name, len(tree[bus].get("reg", b"")) // 4))
        need("interrupts" not in tree[pd] and "interrupts-extended" not in tree[pd],
             "%s: the port controller has interrupts; this bus is polled" % name)
        need(tree.get(con, {}).get("compatible") == b"usb-c-connector\0", "%s: no usb-c-connector" % name)
        need(tree.get(con, {}).get("label") == b"USB-C " + name.capitalize().encode() + b"\0",
             "%s: connector label is %r" % (name, tree.get(con, {}).get("label")))
        # graph: connector port@0 <-> dwc3, connector port@1 <-> PHY
        for port, far, what in ((con + "/ports/port@0/endpoint", usb + "/port/endpoint", "USB2/role switch"),
                                (con + "/ports/port@1/endpoint", phy + "/port/endpoint", "SuperSpeed/mux")):
            a, b = tree.get(port, {}).get("remote-endpoint"), tree.get(far, {}).get("remote-endpoint")
            need(a == [(far, ())] and b == [(port, ())], "%s: %s graph is not closed (%s <-> %s)" % (name, what, port, far))
        u, ph = tree[usb], tree[phy]
        need(b"apple,t6050-dwc3\0" in u.get("compatible", b""), "%s: dwc3 compatible" % name)
        need("usb-role-switch" in u, "%s: dwc3 has no usb-role-switch" % name)
        need(isinstance(u.get("phys"), list) and len(u["phys"]) == 2 and all(t == phy for t, _ in u["phys"]),
             "%s: dwc3 does not take its two PHYs from %s" % (name, phy))
        need(isinstance(u.get("iommus"), list) and [t for t, _ in u["iommus"]] == list(darts),
             "%s: dwc3 iommus are not %s" % (name, " ".join(darts)))
        need(isinstance(u.get("resets"), list) and [t for t, _ in u["resets"]] == [phy],
             "%s: dwc3 reset is not the PHY's" % name)
        need(b"apple,t6050-combo-phy\0" in ph.get("compatible", b""), "%s: PHY compatible" % name)
        for p in ("mode-switch", "orientation-switch", "apple,guest-port-reserved"):
            need(p in ph, "%s: PHY has no %s" % (name, p))
        need(ph.get("apple,port-index") == struct.pack(">I", index), "%s: PHY apple,port-index is not %d" % (name, index))
        need(ph.get("mboxes") == [(mbox, ())], "%s: PHY mailbox is not %s" % (name, mbox))
        pds, pd_names = ph.get("power-domains"), ph.get("power-domain-names")
        need(isinstance(pds, list) and (len(pds), pd_names) in (
            (4, b"usb-aon\0common\0wrapper\0usb\0"), (8, b"usb-aon\0common\0wrapper\0usb\0dp0\0dp1\0dp2\0dp3\0")),
             "%s: PHY does not name the four USB (or eight USB+DP) domains" % name)
        alias = tree.get("/aliases", {}).get("atcphy%d" % index, b"")
        need(alias == phy.encode() + b"\0", "%s: alias atcphy%d is %r" % (name, index, alias))
        nodes = [bus, pd, con, usb, phy, mbox, *darts]
        nodes += [k for k in tree if k.startswith(con + "/") or k.startswith(usb + "/") or k.startswith(phy + "/")]
        suppliers = closure(tree, nodes)
        for s in sorted(suppliers):
            need(enabled(tree, s), "%s: supplier %s is disabled" % (name, s))
        if ref is not None:
            for n in sorted(set(nodes) | suppliers):
                compare(name, n)
    need(enabled(tree, MAGSAFE) and tree[MAGSAFE].get("compatible") == b"apple,sn201202x\0",
         "magsafe: %s is missing or disabled" % MAGSAFE)
    if MAGSAFE in tree:
        need("interrupts" not in tree[MAGSAFE] and "interrupts-extended" not in tree[MAGSAFE],
             "magsafe: the port controller has interrupts; this bus is polled")
        need("apple,no-liquid-detection" in tree[MAGSAFE], "magsafe: %s has no apple,no-liquid-detection" % MAGSAFE)
        need(not any(c.startswith(MAGSAFE + "/connector") for c in tree),
             "magsafe: %s unexpectedly has a connector node" % MAGSAFE)
        if ref is not None:
            compare("magsafe", MAGSAFE)
    for b in bad:
        print("FAIL %s: %s" % (path, b))
    if not bad:
        print("usb: three ports and MagSafe complete" +
              (", %d nodes equal to the reference" % compared if ref is not None else ""))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reference")
    ap.add_argument("tree")
    args = ap.parse_args()
    return lint(args.tree, resolve(load(args.tree)), resolve(load(args.reference)) if args.reference else None)


if __name__ == "__main__":
    sys.exit(main())
