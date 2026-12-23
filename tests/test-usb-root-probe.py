#!/usr/bin/env python3
"""Software test of tests/k114s-usb-root-probe.py with made-up register files. No hardware and no root involved."""
import contextlib
import importlib.util
import io
import os
import struct
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("probe", os.path.join(HERE, "k114s-usb-root-probe.py"))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)


def run(fn, *args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = fn(*args)
    return rc, out.getvalue()


class Regs(unittest.TestCase):
    def controller(self, root, name, mode, status, power, data):
        os.makedirs(os.path.join(root, name))
        buf = bytearray(0x80)
        buf[0x03:0x07] = mode
        buf[0x1a:0x1e] = struct.pack("<I", status)
        buf[0x3f:0x41] = struct.pack("<H", power)
        buf[0x5f:0x63] = struct.pack("<I", data)
        with open(os.path.join(root, name, "regs"), "wb") as f:
            f.write(buf)

    def test_decoding(self):
        with tempfile.TemporaryDirectory() as root:
            self.controller(root, "1-0a", b"APP ", 0, 0, 0)
            # plug, connected no Ra, source, host; USB2 + USB3 host connection
            self.controller(root, "2-0c", b"APP ", 0x1 | (6 << 1) | (1 << 5) | (1 << 6), 0x1, 0x1 | (1 << 4) | (1 << 5))
            rc, out = run(probe.probe_regs, root)
        self.assertEqual(rc, 0, out)
        idle, host = out.split("2-0c:")
        self.assertIn("NO plug", idle)
        self.assertIn("the controller sees no plug", idle)
        self.assertIn("plug present; connection state 6 (connected, no Ra)", host)
        self.assertIn("data role host (DFP)", host)
        self.assertIn("data connection; USB2; USB3; this port is the USB host on the link", host)
        self.assertIn("xHCI must be up", host)

    def test_verdicts(self):
        self.assertIn("not its application firmware", probe.verdict(b"BOOT", 1, 0))
        self.assertIn("charger", probe.verdict(b"APP ", 1, 1))
        self.assertIn("host-only port stays off", probe.verdict(b"APP ", 1, (1 << 4) | (1 << 7)))

    def test_no_debugfs(self):
        with tempfile.TemporaryDirectory() as root:
            rc, out = run(probe.probe_regs, root)
        self.assertEqual(rc, 2)
        self.assertIn("not root", out)


if __name__ == "__main__":
    unittest.main()
