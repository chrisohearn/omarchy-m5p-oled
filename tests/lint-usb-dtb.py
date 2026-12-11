#!/usr/bin/env python3
"""Device tree lint for the K114s USB-C host ports.

    tests/lint-usb-dtb.py [--atc0] [--upstream] K114S.dtb [...] [--reference K116S.dtb]

Checks, for the left-front (ATC1) and right (ATC2) ports of every tree given:
  - the port controller, its bus, the PHY, its mailbox, dwc3 and both DARTs are enabled, and so
    is every power domain any of them needs (a disabled supplier keeps a driver from probing);
  - the connector graph is closed in both directions (controller <-> dwc3 for the USB2 pair and
    the role switch, controller <-> PHY for the SuperSpeed lanes and the Type-C mux);
  - the properties the drivers refuse to work without are there (usb-role-switch, mode-switch,
    orientation-switch, apple,guest-port-reserved, apple,port-index, four PHY power domains);
  - the port-controller buses and controllers carry no interrupt (the generation 4 SPMI driver
    refuses one; the controllers are polled) and at most two register windows;
  - the loader's aliases atcphy1/atcphy2 point at the two PHYs;
  - the left-back port (ATC0, the loader's debug port) is not described. With --atc0 the trees
    must describe it instead: it is then checked like the other two (index 0, hpm0 at 0x0c on
    nub-spmi-a0). With --atc0-reference J716C.dtb its dwc3, PHY, mailbox and DART nodes are
    also compared with the J716c's ATC0 nodes (aurora-silicon/linux t6050-j716c-left-usb4.dtsi),
    property by property, except status, power-domain wiring and the graph port.
With --upstream (implies --atc0, for upstream aurora-silicon/linux t6050-k114s.dts at r3k+ /
aurora-silicon/linux#3598):
  - allows the gen4 SPMI bus IRQ on nub-spmi-a0 and up to three register windows on nub-spmi-a1;
  - accepts the 8-domain PHY power-domain list (usb-aon, common, wrapper, usb, dp0..dp3);
  - verifies connector labels and the MagSafe 3 power-only PD controller (hpm5, usb-pd@8);
  - with --reference K116S.dtb, checks all three ports + hpm5 while permitting only the documented
    14-inch vs 16-inch differences (0x200 vs 0x0 CIO RX_TOP tunables on ATC0/ATC1 PHYs and
    3-window vs 1-window reg on nub-spmi-a1).
With --reference it also compares every one of those nodes, property by property, with the same
node of the reference tree (phandles resolved to node paths). Built from aurora-silicon/linux,
t6050-k116s.dtb is the tree whose USB-C ports Jens Axboe booted on a K116s.

Software check only: it says the description is complete and equal, not that a port works.
"""
import struct
import sys
from pathlib import Path
from runpy import run_path

SOC = "/soc@200000000"
PORTS = [
    # name, bus, controller, dwc3, phy, phy mailbox, DARTs, port index
    ("left-front", SOC + "/spmi@28a188000", "usb-pd@a", SOC + "/usb@2aa280000", SOC + "/phy@2ab000000",
     SOC + "/mailbox@2ab148000", (SOC + "/iommu@2aaf00000", SOC + "/iommu@2aaf80000"), 1),
    ("right", "/soc/spmi@28a1a8000", "usb-pd@c", SOC + "/usb@382280000", SOC + "/phy@383000000",
     SOC + "/mailbox@383148000", (SOC + "/iommu@382f00000", SOC + "/iommu@382f80000"), 2),
]
DEBUG_PORT = [SOC + "/spmi@28a188000/usb-pd@c", SOC + "/usb@2a2280000", SOC + "/phy@2a3000000"]
# The K114s tree takes usb-drd0 and its DARTs from the disabled inventory of t6050-peripherals.dtsi,
# which sits under /soc; the J716c's tree has them under the die node.
ATC0 = ("left-back", SOC + "/spmi@28a188000", "usb-pd@c", "/soc/usb@2a2280000", SOC + "/phy@2a3000000",
        SOC + "/mailbox@2a3148000", ("/soc/iommu@2a2f00000", "/soc/iommu@2a2f80000"), 0)
ATC0_JREF = {"/soc/usb@2a2280000": SOC + "/usb@2a2280000", "/soc/iommu@2a2f00000": SOC + "/iommu@2a2f00000",
             "/soc/iommu@2a2f80000": SOC + "/iommu@2a2f80000"}
EXPECTED_LABELS = {
    "left-front": b"USB-C Left-front\0",
    "right": b"USB-C Right\0",
    "left-back": b"USB-C Left-back\0",
}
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


def lint(path, tree, ref, atc0=False, atc0_ref=None, upstream=False):
    bad = []

    def need(cond, msg):
        if not cond:
            bad.append(msg)

    compat = tree.get("/", {}).get("compatible", b"").split(b"\0")[0].decode()
    need(compat == "apple,k114s", "root compatible is %s" % compat)
    compared = jcompared = 0
    for name, bus, ctl, usb, phy, mbox, darts, index in PORTS + ([ATC0] if atc0 else []):
        pd = bus + "/" + ctl
        con = pd + "/connector"
        before = len(bad)
        for n in (bus, usb, phy, mbox) + darts:
            need(enabled(tree, n), "%s: %s is missing or disabled" % (name, n))
        need(enabled(tree, pd) and tree[pd].get("compatible") == b"apple,sn201202x\0",
             "%s: %s is missing or disabled" % (name, pd))
        if len(bad) > before:
            continue
        if not upstream or bus != SOC + "/spmi@28a188000":
            need("interrupts" not in tree[bus] and "interrupts-extended" not in tree[bus],
                 "%s: the bus has an interrupt, which the generation 4 SPMI driver refuses" % name)
        reg_lens = (16, 32, 48) if upstream else (16, 32)
        need(len(tree[bus].get("reg", b"")) in reg_lens, "%s: the bus has %d register cells, expected %s"
             % (name, len(tree[bus].get("reg", b"")) // 4, "4, 8 or 12" if upstream else "4 or 8"))
        need("interrupts" not in tree[pd] and "interrupts-extended" not in tree[pd],
             "%s: the port controller has interrupts; this bus is polled" % name)
        need(tree.get(con, {}).get("compatible") == b"usb-c-connector\0", "%s: no usb-c-connector" % name)
        if upstream:
            need(tree.get(con, {}).get("label") == EXPECTED_LABELS[name],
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
        if upstream:
            ok_pds = isinstance(pds, list) and (
                (len(pds) == 4 and pd_names == b"usb-aon\0common\0wrapper\0usb\0")
                or (len(pds) == 8 and pd_names == b"usb-aon\0common\0wrapper\0usb\0dp0\0dp1\0dp2\0dp3\0")
            )
            need(ok_pds, "%s: PHY does not name the four USB (or eight USB+DP) domains" % name)
        else:
            need(isinstance(pds, list) and len(pds) == 4 and pd_names == b"usb-aon\0common\0wrapper\0usb\0",
                 "%s: PHY does not name the four domains usb-aon, common, wrapper, usb" % name)
        alias = tree.get("/aliases", {}).get("atcphy%d" % index, b"")
        need(alias == phy.encode() + b"\0", "%s: alias atcphy%d is %r" % (name, index, alias))
        nodes = [bus, pd, con, usb, phy, mbox, *darts]
        nodes += [k for k in tree if k.startswith(con + "/") or k.startswith(usb + "/") or k.startswith(phy + "/")]
        suppliers = closure(tree, nodes)
        for s in sorted(suppliers):
            need(enabled(tree, s), "%s: supplier %s is disabled" % (name, s))
        if ref is not None:
            for n in sorted(set(nodes) | suppliers):
                if n not in ref:
                    bad.append("%s: %s is not in the reference tree" % (name, n))
                    continue
                for k in sorted(set(tree[n]) | set(ref[n])):
                    a, b = tree[n].get(k), ref[n].get(k)
                    if a != b:
                        if upstream and n in (SOC + "/phy@2a3000000", SOC + "/phy@2ab000000") and k in (
                            "apple,tunable-lane0-rx-top-cio", "apple,tunable-lane1-rx-top-cio"
                        ) and a == struct.pack(">III", 0x35c, 0xe00, 0x200) and b == struct.pack(">III", 0x35c, 0xe00, 0x0):
                            continue
                        if upstream and n == "/soc/spmi@28a1a8000" and k == "reg" and isinstance(a, bytes) and isinstance(b, bytes) and len(a) == 48 and len(b) == 16 and a[:16] == b:
                            continue
                        bad.append("%s: %s %s differs from the reference tree" % (name, n, k))
                compared += 1
    if upstream:
        hpm5 = SOC + "/spmi@28a188000/usb-pd@8"
        need(enabled(tree, hpm5) and tree[hpm5].get("compatible") == b"apple,sn201202x\0",
             "magsafe: %s is missing or disabled" % hpm5)
        if hpm5 in tree:
            need("interrupts" not in tree[hpm5] and "interrupts-extended" not in tree[hpm5],
                 "magsafe: the port controller has interrupts; this bus is polled")
            need("apple,no-liquid-detection" in tree[hpm5], "magsafe: %s has no apple,no-liquid-detection" % hpm5)
            need(not any(c == hpm5 + "/connector" or c.startswith(hpm5 + "/connector/") for c in tree),
                 "magsafe: %s unexpectedly has a connector node" % hpm5)
            if ref is not None:
                if hpm5 not in ref:
                    bad.append("magsafe: %s is not in the reference tree" % hpm5)
                else:
                    for k in sorted(set(tree[hpm5]) | set(ref[hpm5])):
                        if tree[hpm5].get(k) != ref[hpm5].get(k):
                            bad.append("magsafe: %s %s differs from the reference tree" % (hpm5, k))
                    compared += 1
    if atc0 and atc0_ref is not None:
        # Same values, other place: the J716c names its die node, this tree the SoC's /soc for the
        # inventory nodes. The J716c PHY also carries the DisplayPort and USB4 banks (an extra
        # last register window and tunables), which a USB-only port leaves out: its first 11
        # register windows are compared, and no tunable (the loader fills those from the ADT).
        def norm(v):
            if isinstance(v, list):
                return [(t.replace(SOC + "/iommu", "/soc/iommu"), a) for t, a in v]
            return v
        _n, _b, _c, usb0, phy0, mbox0, darts0, _i = ATC0
        skip = {"status", "power-domains", "power-domain-names", "remote-endpoint", "phandle"}
        for n, rn in ((usb0, ATC0_JREF[usb0]), (phy0, phy0), (mbox0, mbox0),
                      (darts0[0], ATC0_JREF[darts0[0]]), (darts0[1], ATC0_JREF[darts0[1]])):
            if n not in tree or rn not in atc0_ref:
                bad.append("left-back: %s is not in both trees" % n)
                continue
            for k in sorted((set(tree[n]) | set(atc0_ref[rn])) - skip):
                a, b = tree[n].get(k), atc0_ref[rn].get(k)
                if n == phy0 and k in ("reg", "reg-names"):
                    if a is None or b is None:
                        bad.append("left-back: %s has no %s" % (n, k))
                        continue
                    a, b = a[:176] if k == "reg" else a, b[:176] if k == "reg" else b[:100]
                if n == phy0 and k.startswith("apple,tunable-"):
                    continue    # the loader fills tunables from the ADT; the J716c has its own in the file
                if norm(a) != norm(b):
                    bad.append("left-back: %s %s differs from the J716c tree" % (n, k))
            jcompared += 1
    for n in [] if atc0 else DEBUG_PORT:
        # the controller node must not exist; the SoC's dwc3 and PHY nodes may, disabled
        described = n in tree and (n.rsplit("/", 1)[-1].startswith("usb-pd@") or enabled(tree, n))
        need(not described, "left-back port is described (%s): it is the loader's debug port" % n)
    for b in bad:
        print("FAIL %s: %s" % (path, b))
    if not bad:
        print("  %s: %s complete%s" % (path.rsplit("/", 1)[-1], "all three ports" if atc0 else "both ports",
                                             (", %d nodes equal to the reference" % compared if ref is not None else "")
                                             + (", %d nodes equal to the J716c" % jcompared if atc0_ref is not None else "")))
    return len(bad)


def main(argv):
    args, ref, atc0, atc0_ref, upstream = argv[1:], None, False, None, False
    if "--upstream" in args:
        upstream = True
        atc0 = True
        args.remove("--upstream")
    if "--atc0" in args:
        atc0 = True
        args.remove("--atc0")
    if "--atc0-reference" in args:
        i = args.index("--atc0-reference")
        atc0_ref = resolve(load(args[i + 1]))
        del args[i:i + 2]
    if "--reference" in args:
        i = args.index("--reference")
        ref = resolve(load(args[i + 1]))
        del args[i:i + 2]
    if not args:
        print(__doc__)
        return 64
    bad = sum(lint(a, resolve(load(a)), ref, atc0, atc0_ref, upstream) for a in args)
    print("usb dtb lint:", "FAILED" if bad else "passed", "(%d trees)" % len(args))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
