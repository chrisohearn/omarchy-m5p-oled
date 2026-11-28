#!/usr/bin/env python3
"""Assemble an apply-ready bundle from this repository plus the binary payload.

    make-bundle.py REPO PAYLOAD_DIR OUT_DIR

REPO         this repository
PAYLOAD_DIR  the built binaries (kernels, modules, device trees, Stage 2 files, firmware). They
             are not in the repository: kernel and loader binaries are built from the pinned
             sources, and the Apple firmware is extracted from Apple's restore image on the
             owner's side. Every file is checked against manifests/payload-r1.json.
OUT_DIR      must not exist; becomes the bundle (k114s-repair, tools/, linux/, src/, payload/,
             manifest.json, README.md, SHA256SUMS)

Also writes REPO/manifests/<revision>.json: the bundle's manifest, hashes only.
Python 3.9, standard library only.
"""
import hashlib
import json
import os
import shutil
import sys
import tempfile
import time

REVISION = "r2c"
LINUX = ("linux-persist.sh", "update-boot-ctxr-k114s", "apply-holds", "hold-guard", "00-k114s-hold-guard.hook",
         "esp-space-guard", "01-k114s-esp-space.hook", "k114s-booted-esp", "k114s-edge-check", "README-linux.txt")
SOURCES = (
    "dts/t6050-k114s-common.dtsi",
    "dts/t6050-k114s-r1.dts",
    "dts/t6050-k114s-r1-gp1c.dts",
    "dts/t6050-k114s-r1-wifi.dts",
    "dts/t6050-k114s-trial1.dts",
    "patches/linux/pr1568.patch",
    "patches/linux/pr1830.patch",
)


def sha(path):
    digest = hashlib.sha256()
    with open(path, "rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def assemble(repo, payload_dir, out):
    with open(os.path.join(repo, "manifests", "payload-r1.json")) as stream:
        base = json.load(stream)
    os.makedirs(os.path.join(out, "payload"))
    for name, digest in sorted(base["payload"].items()):
        path = os.path.join(out, "payload", name)
        shutil.copyfile(os.path.join(payload_dir, name), path)
        if sha(path) != digest:
            sys.exit("make-bundle: payload file %s does not match manifests/payload-r1.json" % name)
    shutil.copytree(os.path.join(repo, "macos", "tools"), os.path.join(out, "tools"),
                    ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copy2(os.path.join(repo, "macos", "k114s-repair"), os.path.join(out, "k114s-repair"))
    os.makedirs(os.path.join(out, "linux"))
    for name in LINUX:
        shutil.copy2(os.path.join(repo, "linux", name), os.path.join(out, "linux", name))
    os.makedirs(os.path.join(out, "src"))
    for source in SOURCES:
        shutil.copy2(os.path.join(repo, source), os.path.join(out, "src", os.path.basename(source)))
    shutil.copy2(os.path.join(repo, "build", "kernel-build-scripts.txt"), os.path.join(out, "src", "build-scripts.txt"))
    shutil.copy2(os.path.join(repo, "docs", "bundle-" + REVISION + ".md"), os.path.join(out, "README.md"))

    manifest = dict(base)
    manifest["name"] = "K114s repair " + REVISION
    manifest["revision"] = REVISION
    manifest["built"] = time.strftime("%Y-%m-%d")
    manifest["boot_files"] = ("same payload as r1 and r2; ONE repair kernel image is built on the Mac from it, "
                              "with the K114s Wi-Fi firmware inside that image's initramfs")
    manifest["linux"] = {name: sha(os.path.join(out, "linux", name)) for name in LINUX}
    sources = dict(base["sources"])
    sources["linux_side"] = ("omarchy-m5p-oled linux/: hold set and guard hook, owner-boot-chain declaration "
                             "(omacom/omarchy-mac-pkgs 7e50e937 update-verify), booted-ESP check adapted from "
                             "betizzel/omarchy-m5 aurora-boot-mounts-generator (0abeef96, MIT), read-only upgrade "
                             "solve after nickfoy/omarchy-m3-max lib/update_preflight.py (8c16310)")
    sources["wifi_firmware_delivery"] = ("vendorfw/apple/centauri/k114s-ftab.bin in the repair kernel's initramfs; the image's "
                                         "omarchy-vendorfw.service (omacom/omarchy-mac-pkgs 7e50e937) copies /vendorfw to "
                                         "/lib/firmware/vendor before switch_root, the kernel's first firmware path")
    manifest["sources"] = sources
    with open(os.path.join(out, "manifest.json"), "w") as stream:
        json.dump(manifest, stream, indent=1)
        stream.write("\n")

    lines = []
    for folder, _, files in sorted(os.walk(out)):
        for name in sorted(files):
            path = os.path.join(folder, name)
            lines.append("%s  ./%s\n" % (sha(path), os.path.relpath(path, out)))
    with open(os.path.join(out, "SHA256SUMS"), "w") as stream:
        stream.writelines(lines)
    return len(lines) + 1


def refuse_existing(out):
    if os.path.lexists(out):
        sys.exit("make-bundle: %s already exists; a bundle is never rebuilt in place" % out)


def main(repo, payload_dir, out):
    out = os.path.abspath(out)
    refuse_existing(out)
    parent = os.path.dirname(out)
    os.makedirs(parent, exist_ok=True)
    manifests = os.path.join(repo, "manifests")
    release_manifest = os.path.join(manifests, REVISION + ".json")
    with tempfile.TemporaryDirectory(prefix=".make-bundle-", dir=parent) as staging:
        bundle = os.path.join(staging, "bundle")
        count = assemble(repo, payload_dir, bundle)
        with tempfile.TemporaryDirectory(prefix=".make-bundle-", dir=manifests) as manifest_staging:
            staged_manifest = os.path.join(manifest_staging, REVISION + ".json")
            shutil.copyfile(os.path.join(bundle, "manifest.json"), staged_manifest)
            refuse_existing(out)
            os.rename(bundle, out)
            try:
                os.replace(staged_manifest, release_manifest)
            except OSError:
                os.rename(out, bundle)
                raise
    print("make-bundle: %s (%d files); manifest copied to manifests/%s.json" % (out, count, REVISION))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
