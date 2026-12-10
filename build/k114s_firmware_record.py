#!/usr/bin/env python3
"""Hash-only record of the K114s (k114sap) AOP, camera and decoder firmware. Never copies Apple bytes.

Two owner-side steps, each printing names and hashes only:

  components BUILDMANIFEST [--json]
      Reads BuildManifest.plist from the 27.2 (or later) restore image for the k114sap "macOS Customer"
      identity (same identity checks as make_k114s_ftab.py) and lists every manifest component with its
      path and digest, tagged aop / camera / decoder where the component name says so. The digests are the
      image's own published hashes of each component; no component is fetched. Use the result to see which
      restore-image members carry the AOP, ISP and AVD images before extracting anything.

  hash FIRMWARE_DIR [--manifest FILE] [--write]
      Hashes the extracted files under FIRMWARE_DIR (the tree Asahi's extraction wrote, laid out like
      /lib/firmware) that manifests/k114s-firmware.json lists. Files the manifest records with
      "hash_pending": true get their sha256 filled in with --write; files already hashed are only compared.
      Per-unit calibration is reported as present/absent and never hashed.

usage: k114s_firmware_record.py components BUILDMANIFEST [--json]
       k114s_firmware_record.py hash FIRMWARE_DIR [--manifest FILE] [--write]
"""
import argparse
import glob
import hashlib
import json
import os
import plistlib
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEVICE_CLASS, CHIP, BOARD = "k114sap", 0x6050, 0x14
# Substrings of a BuildManifest component name that mark the firmware this inventory tracks.
KINDS = (("aop", "aop"), ("isp", "camera"), ("avd", "decoder"), ("ave", "decoder"))


def number(v):
    return v if isinstance(v, int) else int(str(v), 0)


def kind_of(name):
    low = name.lower()
    return next((k for sub, k in KINDS if sub in low), None)


def components(manifest):
    ids = [b for b in manifest["BuildIdentities"]
           if b["Info"]["DeviceClass"] == DEVICE_CLASS and b["Info"]["Variant"] == "macOS Customer"]
    if len(ids) != 1:
        raise SystemExit(f"expected exactly one {DEVICE_CLASS} macOS Customer identity, found {len(ids)}")
    ident = ids[0]
    if number(ident["ApChipID"]) != CHIP or number(ident["ApBoardID"]) != BOARD:
        raise SystemExit("identity is not chip 0x6050 board 0x14")
    rows = []
    for name, e in sorted(ident["Manifest"].items()):
        digest = e.get("Digest")
        rows.append({"component": name, "kind": kind_of(name),
                     "path": e.get("Info", {}).get("Path"),
                     "trusted": e.get("Trusted"),
                     "digest": digest.hex() if isinstance(digest, bytes) else None})
    return {"build": manifest.get("ProductBuildVersion"), "identity": DEVICE_CLASS, "components": rows}


def cmd_components(args):
    with open(args.buildmanifest, "rb") as f:
        rec = components(plistlib.load(f))
    if args.json:
        print(json.dumps(rec, indent=1, sort_keys=True))
        return 0
    tagged = [r for r in rec["components"] if r["kind"]]
    print(f"build {rec['build']}, {rec['identity']}: {len(rec['components'])} components, {len(tagged)} aop/camera/decoder")
    for r in tagged:
        print(f"{r['kind']:8} {r['component']}  {r['path']}  {(r['digest'] or '')[:16]}")
    if not tagged:
        print("no component name mentions aop, isp, avd or ave: the images may ship outside BuildManifest "
              "(use --json for the full list)")
    return 0


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def cmd_hash(args):
    with open(args.manifest) as f:
        man = json.load(f)
    changed = bad = 0
    for e in man["files"]:
        if e.get("package_owned"):
            continue  # the avd-fw package's open replacement, not extracted from Apple's image
        hits = [h for h in glob.glob(os.path.join(args.dir, e["name"])) if os.path.isfile(h)]
        if e.get("per_unit"):
            print(f"{'present' if hits else 'absent '} {e['name']} (per unit, not hashed)")
            bad += 0 if hits else 1
            continue
        if not hits:
            print(f"absent  {e['name']}")
            bad += 1
            continue
        got = sha256(hits[0])
        if e.get("hash_pending"):
            print(f"hashed  {e['name']} {got}" + ("" if args.write else "  (use --write to record)"))
            if args.write:
                e["sha256"] = got
                del e["hash_pending"]
                changed += 1
        elif got != e.get("sha256"):
            print(f"differs {e['name']} recorded {str(e.get('sha256'))[:12]} now {got[:12]}")
            bad += 1
        else:
            print(f"match   {e['name']}")
    if changed:
        with open(args.manifest, "w") as f:
            json.dump(man, f, indent=1, sort_keys=True)
            f.write("\n")
        print(f"recorded {changed} hash(es) in {args.manifest}")
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("components")
    c.add_argument("buildmanifest")
    c.add_argument("--json", action="store_true")
    h = sub.add_parser("hash")
    h.add_argument("dir")
    h.add_argument("--manifest", default=os.path.join(REPO, "manifests", "k114s-firmware.json"))
    h.add_argument("--write", action="store_true")
    args = ap.parse_args()
    return cmd_components(args) if args.cmd == "components" else cmd_hash(args)


if __name__ == "__main__":
    sys.exit(main())
