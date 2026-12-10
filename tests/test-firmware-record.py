#!/usr/bin/env python3
"""Replica test of build/k114s_firmware_record.py with a made-up BuildManifest and made-up firmware bytes.

    python3 tests/test-firmware-record.py

Proves: the identity gate, the aop/camera/decoder tagging, hash-only output, the hash-pending fill-in,
per-unit files never hashed, and a changed hash reported. No Apple data is used.
"""
import hashlib
import json
import os
import plistlib
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(os.path.dirname(HERE), "build", "k114s_firmware_record.py")
fails = 0


def check(cond, what):
    global fails
    print(("ok   " if cond else "FAIL ") + what)
    fails += 0 if cond else 1


def run(*a):
    r = subprocess.run([sys.executable, "-I", TOOL, *a], capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


def identity(device="k114sap", chip=0x6050, board=0x14):
    comp = lambda path: {"Digest": bytes(range(48)), "Trusted": True, "Info": {"Path": path}}
    return {"Info": {"DeviceClass": device, "Variant": "macOS Customer"}, "ApChipID": chip, "ApBoardID": board,
            "Manifest": {"AOP": comp("Firmware/aop/madeup.im4p"), "ISP": comp("Firmware/isp/madeup.im4p"),
                         "AVE": comp("Firmware/ave/madeup.im4p"), "LLB": comp("Firmware/madeup/llb.im4p")}}


with tempfile.TemporaryDirectory(prefix="k114rec.") as d:
    bm = os.path.join(d, "BuildManifest.plist")
    plistlib.dump({"ProductBuildVersion": "TEST", "BuildIdentities": [identity(), identity("other", 1, 2)]}, open(bm, "wb"))
    rc, out = run("components", bm)
    check(rc == 0 and "3 aop/camera/decoder" in out and "LLB" not in out, "components tags AOP, ISP and AVE, not LLB")
    rc, out = run("components", bm, "--json")
    rec = json.loads(out)
    check(rc == 0 and {r["kind"] for r in rec["components"]} == {None, "aop", "camera", "decoder"} and
          rec["components"][0]["digest"] == bytes(range(48)).hex(), "components --json carries the digests")
    plistlib.dump({"ProductBuildVersion": "TEST", "BuildIdentities": [identity(board=0x08)]}, open(bm, "wb"))
    rc, out = run("components", bm)
    check(rc != 0 and "board 0x14" in out, "a wrong board is refused")
    plistlib.dump({"ProductBuildVersion": "TEST", "BuildIdentities": []}, open(bm, "wb"))
    rc, out = run("components", bm)
    check(rc != 0 and "exactly one" in out, "a missing identity is refused")

    fw = os.path.join(d, "fw", "apple")
    os.makedirs(fw)
    open(os.path.join(fw, "setfile.dat"), "wb").write(b"made-up setfile")
    open(os.path.join(fw, "cal-0001"), "wb").write(b"made-up per-unit")
    open(os.path.join(fw, "known.bin"), "wb").write(b"known")
    mpath = os.path.join(d, "m.json")
    man = {"files": [{"name": "apple/setfile.dat", "hash_pending": True},
                     {"name": "apple/cal-*", "per_unit": True},
                     {"name": "apple/known.bin", "sha256": hashlib.sha256(b"known").hexdigest()},
                     {"name": "apple/pkg.bin", "sha256": "0" * 64, "package_owned": True}]}
    json.dump(man, open(mpath, "w"))
    fwdir = os.path.join(d, "fw")
    rc, out = run("hash", fwdir, "--manifest", mpath)
    check(rc == 0 and "hashed  apple/setfile.dat" in out and "match   apple/known.bin" in out, "hash reports a pending and a matching file")
    check("pkg.bin" not in out and hashlib.sha256(b"made-up per-unit").hexdigest() not in out and
          "per unit, not hashed" in out, "package-owned files are skipped and per-unit bytes are never hashed")
    check("hash_pending" in open(mpath).read(), "no --write leaves the manifest unchanged")
    rc, out = run("hash", fwdir, "--manifest", mpath, "--write")
    got = json.load(open(mpath))["files"][0]
    check(rc == 0 and got["sha256"] == hashlib.sha256(b"made-up setfile").hexdigest() and "hash_pending" not in got,
          "--write records the sha256 and clears hash_pending")
    open(os.path.join(fw, "known.bin"), "wb").write(b"changed")
    rc, out = run("hash", fwdir, "--manifest", mpath)
    check(rc == 1 and "differs apple/known.bin" in out, "a changed hash is reported")
    os.unlink(os.path.join(fw, "setfile.dat"))
    rc, out = run("hash", fwdir, "--manifest", mpath)
    check(rc == 1 and "absent  apple/setfile.dat" in out, "an absent file is reported")

print(f"firmware-record tests: {'FAILED' if fails else 'passed'} ({fails} failed)")
sys.exit(1 if fails else 0)
