#!/bin/bash
# The macOS tool on the ESP of the r3a promotion (docs/r3a-promotion.md): the repair image and its entry removed, the
# original image gone, the r3a image omarchy_linux-k114s.efi the default by the entry path Omarchy/linux-k114s, and the
# Stage 2 the GPU file. A synthetic bundle and ESP: no payload, no Apple files, no root. It proves what the tool does on
# that layout, not that the real ESP behaves: that is the `status` run on the Mac in runbook step P4b.
#   usage: test-promoted-esp.sh
set -u
H=$(cd "$(dirname "$0")" && pwd); W=$(mktemp -d "${TMPDIR:-/tmp}/k114s-promoted-test.XXXXXX"); trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
has() { if printf '%s' "$2" | grep -q -- "$3"; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: lacks [$3]: $(printf '%s' "$2" | tail -3)"; fi; }
sum() { (cd "$1" && find . -type f -exec sha256sum {} + | sort -k2 | sha256sum | cut -c1-16); }
B=$W/bundle; E=$W/esp
mkesp() { # $1: before (repair entry still first, default the path) | after (promoted: no repair) | aurora (after, plus the hook's linux-aurora entry in front)
  #         | window (the display window of docs/r3-display-plan.md 4.4: after, plus the r3b image and its entry behind r3a's)
  #         | display (the layout after docs/r3-display-d5-d9.md D9: window, plus default_entry the r3b entry, the display Stage 2
  #           (pin loader, brightness tree) configured, and the fallback Stage 2 and tree in promotion/ on the ESP and in the bundle)
  rm -rf "$B" "$E"; mkdir -p "$B/tools" "$B/payload" "$E/EFI/Linux" "$E/m1n1" "$E/vendorfw" "$E/k114s-repair/backup-before-r1/m1n1"
  cp "$H"/../../macos/tools/k114s_repair.py "$H"/../../macos/tools/k114s_esp_tool.py "$B/tools/"; cp -r "$H"/../../macos/tools/asahi_firmware "$B/tools/"
  python3 -I - "$B" "$E" "$1" "${2:-0}" <<'PY'
import hashlib, io, json, os, sys, tarfile, gzip, struct
B, E, layout = sys.argv[1:4]; h = lambda b: hashlib.sha256(b).hexdigest()
aurora_size = int(sys.argv[4])
w = lambda p, d: open(p, "wb").write(d)
def fdt(tag):
    strs = b"compatible\0tag\0"; val = b"apple,k114s\0apple,t6050\0"
    st = struct.pack(">II", 1, 0) + struct.pack(">III", 3, len(val), 0) + val + b"\0" * (-len(val) % 4)
    st += struct.pack(">III", 3, len(tag), 11) + tag + b"\0" * (-len(tag) % 4) + struct.pack(">II", 2, 9)
    off = 40 + 16; total = off + len(st) + len(strs)
    return struct.pack(">10I", 0xd00dfeed, total, off, off + len(st), 40, 17, 16, 0, len(strs), len(st)) + b"\0" * 16 + st + strs
prefix, trailer = b"AURA", gzip.compress(b"u-boot", mtime=0)
d1, d2, dg = fdt(b"r1"), fdt(b"trial1"), fdt(b"gpu")
r1, t1, gpu, comb = prefix + d1 + trailer, prefix + d2 + trailer, prefix + dg + trailer, b"image-combined"
w(B + "/payload/boot-ctxr-k114s-r1.bin", r1); w(B + "/payload/t6050-k114s-r1.dtb", d1)
w(B + "/payload/boot-ctxr-k114s-trial1.bin", t1); w(B + "/payload/t6050-k114s-trial1.dtb", d2)
payload = {n: h(open(B + "/payload/" + n, "rb").read()) for n in os.listdir(B + "/payload")}
json.dump({"stage2_sha256": {"r1": h(r1), "trial1": h(t1), "image-combined": h(comb)}, "payload": payload,
           "original_kernel_sha256": "x", "aura_prefix_bytes": 4, "aura_prefix_sha256": h(prefix), "uboot_trailer_sha256": h(trailer)}, open(B + "/manifest.json", "w"))
w(E + "/m1n1/boot-ctxr.bin", gpu); w(E + "/m1n1/boot.bin", comb); w(E + "/k114s-repair/k114s.dtb", dg)
# the display Stage 2 of D9: another loader (so another prefix length), the brightness tree, the same U-Boot tail
pinp, db = b"PINLDR", fdt(b"bright"); disp = pinp + db + trailer
consts = {"pin_bytes": len(pinp), "pin_sha": h(pinp), "gpu_sha": h(gpu), "gputree_sha": h(dg), "disp_sha": h(disp)}
json.dump(consts, open(os.path.dirname(B) + "/consts.json", "w"))
os.makedirs(B + "/promotion", exist_ok=True); os.makedirs(E + "/k114s-repair/promotion", exist_ok=True)
w(B + "/promotion/boot-ctxr-gpu.bin", gpu); w(B + "/promotion/k114s.dtb.gpu", dg)
if layout == "display":
    w(E + "/m1n1/boot-ctxr.bin", disp); w(E + "/k114s-repair/k114s.dtb", db)
    w(E + "/k114s-repair/promotion/boot-ctxr-gpu.bin", gpu); w(E + "/k114s-repair/promotion/k114s.dtb.gpu", dg)
k = b"the r3a image stand-in"; w(E + "/EFI/Linux/omarchy_linux-k114s.efi", k); kh = hashlib.blake2b(k).hexdigest()
tf = io.BytesIO(); t = tarfile.open(fileobj=tf, mode="w"); i = tarfile.TarInfo("apple/tpmtfw-k114s.bin"); i.size = 3; t.addfile(i, io.BytesIO(b"abc")); t.close()
w(E + "/vendorfw/firmware.tar", tf.getvalue()); w(E + "/vendorfw/firmware.cpio", b"cpio"); w(E + "/vendorfw/manifest.txt", b"m")
head = "timeout: 5\nquiet: no\ndefault_entry: Omarchy/linux-k114s%s\nhash_mismatch_panic: no\n" % ("-r3b" if layout == "display" else "")
repair = ("### K114s repair (added from macOS; remove this block to undo)\n/Omarchy K114s repair r1 (trackpad fix B)\n  protocol: efi\n"
          "  path: boot():/EFI/Linux/omarchy_linux-aurora-k114s.efi\n  cmdline: root=UUID=00000000-0000-0000-0000-000000000000 rw\n\n")
# the static fallback kept off the ESP (P4b) and the block kept on it (P0e), and apply's record of the repair image
ri = b"not a PE: the repair image stand-in"
os.makedirs(E + "/k114s-repair/r2c"); os.makedirs(E + "/k114s-repair/promotion", exist_ok=True); os.makedirs(B + "/promotion", exist_ok=True)
w(E + "/k114s-repair/r2c/repair-uki.txt", ("# record\nvariant r1\nuki EFI/Linux/omarchy_linux-aurora-k114s.efi %d %s\n" % (len(ri), h(ri))).encode())
w(E + "/k114s-repair/promotion/repair-block.conf", repair.encode()); w(B + "/promotion/repair-block.conf", repair.encode())
w(B + "/promotion/omarchy_linux-aurora-k114s.efi", ri)
aur = ""
if layout == "aurora":
    a = bytes(aurora_size) if aurora_size else b"the hook-built linux-aurora image stand-in"
    w(E + "/EFI/Linux/omarchy_linux-aurora.efi", a)
    aur = "  //linux-aurora\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-aurora.efi#%s\n" % hashlib.blake2b(a).hexdigest()
r3b = ""
if layout in ("window", "display"):
    b = b"the r3b image stand-in"; w(E + "/EFI/Linux/omarchy_linux-k114s-r3b.efi", b)
    r3b = "  //linux-k114s-r3b\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-k114s-r3b.efi#%s\n" % hashlib.blake2b(b).hexdigest()
folder = "/+Omarchy\ncomment: Omarchy\n" + aur + "  //linux-k114s\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-k114s.efi#%s\n" % kh + r3b
if layout == "before":
    w(E + "/EFI/Linux/omarchy_linux-aurora-k114s.efi", ri)
    w(E + "/limine.conf", (head + repair + folder).encode())
else:
    w(E + "/limine.conf", (head + folder).encode())
bk = E + "/k114s-repair/backup-before-r1"
w(bk + "/m1n1/boot-ctxr.bin", t1); w(bk + "/limine.conf", b"default_entry: 2\n/Omarchy\n  //linux-aurora\n")
json.dump({"files": {"m1n1/boot-ctxr.bin": h(t1), "limine.conf": h(open(bk + "/limine.conf", "rb").read())}}, open(bk + "/backup.json", "w"))
w(E + "/k114s-repair/applied-r2c.json", b"{}")
PY
}
R="python3 -I $B/tools/k114s_repair.py"
def() { sed -n 's/^default_entry: //p' "$E/limine.conf"; }

mkesp window
cp "$H/../fixtures/limine-collapsed.conf" "$E/limine.conf"
out=$($R status --esp-dir "$E" 2>&1)
has "numeric defaults skip collapsed descendants" "$out" "3 -> linux-k114s (entry 3)"
sed -i 's|^default_entry: .*|default_entry: Archive/Nested/Old|' "$E/limine.conf"
out=$($R status --esp-dir "$E" 2>&1)
has "hidden path defaults have no visible number" "$out" "Archive/Nested/Old -> Old (under a collapsed directory)"
sed -i 's/^default_entry: .*/default_entry: 5/' "$E/limine.conf"
out=$($R status --esp-dir "$E" 2>&1)
has "numeric defaults cannot run past the visible menu" "$out" "5 -> NAMES NO ENTRY"

# --- before step P5: the repair entry is still first, the default is the path (steps P2 to P4) -----------------------
mkesp before
out=$($R status --esp-dir "$E" 2>&1); has "before P5: status reads the path default" "$out" "Limine default entry:  Omarchy/linux-k114s -> linux-k114s (entry 3)"
has "before P5: status reads the synthetic GPU Stage 2 as the bundle's loader with one other tree" "$out" "boot-ctxr):   same-loader-other-trees(1)"
ok "status names this Mac's GPU and r3a Stage 2 files by their hashes" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
print(r.LOCAL_STAGE2["9825a10317866865b49d26bc1df2d0d04a818d385ca62c1a3ce81d96f3d6b8fc"].split()[0], r.LOCAL_STAGE2["5164bb1e1be1fba39aee64229863b2f835828edd8b4f90e8cfa91e71a6fd8cd9"].split()[0])')" "r3-gpu r3a"
ok "a Stage 2 whose hash is listed is named, before the loader check" "$(cd "$B/tools" && python3 -I -c 'import sys, hashlib; sys.path.insert(0, "."); import k114s_repair as r
r.LOCAL_STAGE2[hashlib.sha256(b"gpu-file").hexdigest()] = "r3-gpu (test)"; print(r.stage2_state(b"gpu-file", {"stage2_sha256": {}}))')" "r3-gpu (test)"
out=$($R default repair --esp-dir "$E" 2>&1); has "before P5: default repair works over a path default" "$out" "Default boot entry changed"; ok "before P5: default repair writes 1" "$(def)" 1
out=$($R default k114s --esp-dir "$E" 2>&1); has "before P5: default k114s puts the path back" "$out" "Default boot entry changed"; ok "before P5: the path is written" "$(def)" "Omarchy/linux-k114s"

# The saved original was visible entry 2. With the repair prepended it should be 3.
printf 'original' > "$E/EFI/Linux/omarchy_linux-aurora.efi"
sed -i '/^\/+Omarchy/a //linux-aurora\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-aurora.efi' "$E/limine.conf"
out=$($R default original --esp-dir "$E" 2>&1)
has "original is still visible after repair" "$out" "3 -> linux-aurora (entry 3)"
sed -i 's|^/+Omarchy|/Omarchy|; s/^default_entry: .*/default_entry: 1/' "$E/limine.conf"
before=$(sum "$E")
out=$($R default original --esp-dir "$E" 2>&1)
has "do not select a now-hidden original by number" "$out" "does not boot the original image"
ok "hidden original refusal writes nothing" "$(sum "$E")" "$before"

# --- after step P5: no repair image, no original image: only the r3a image --------------------------------------------
mkesp after; before=$(sum "$E")
out=$($R status --esp-dir "$E" 2>&1); has "after P5: status finds the ESP by the r3a image" "$out" "installed kernel UKI:  REMOVED"
has "after P5: status says the r3a image is the Linux image" "$out" "omarchy_linux-k114s.efi is"
has "after P5: status reads the path default as entry 2" "$out" "Omarchy/linux-k114s -> linux-k114s (entry 2)"
has "after P5: no repair image, no repair entry" "$out" "repair UKI on ESP:     no; Limine repair entry: no"
ok "after P5: status wrote nothing" "$(sum "$E")" "$before"
for c in "default repair" "default original" "rollback all" "kernel r1a" "apply --yes" "default aurora"; do
  out=$($R $c --esp-dir "$E" 2>&1); has "after P5: '$c' stops" "$out" "STOPPED"; ok "after P5: '$c' wrote nothing" "$(sum "$E")" "$before"
done
out=$($R default repair --esp-dir "$E" 2>&1); has "after P5: default repair names the way out" "$out" "Use  default k114s  or  default aurora"
out=$($R rollback all --esp-dir "$E" 2>&1); has "after P5: rollback all says why" "$out" "the r3a promotion removed it on purpose"
out=$($R default aurora --esp-dir "$E" 2>&1); has "after P5: default aurora stops while that entry does not exist" "$out" "has no entry Omarchy/linux-aurora"
out=$($R stage2 r1 --esp-dir "$E" 2>&1); has "after P5: stage2 r1 works (the way back from the GPU tree)" "$out" "Stage 2 is now: r1"
ok "after P5: stage2 r1 wrote the r1 file and the r1 pin" "$(cmp -s "$E/m1n1/boot-ctxr.bin" "$B/payload/boot-ctxr-k114s-r1.bin" && cmp -s "$E/k114s-repair/k114s.dtb" "$B/payload/t6050-k114s-r1.dtb"; echo $?)" 0
out=$($R default k114s --esp-dir "$E" 2>&1); has "after P5: default k114s works" "$out" "Default boot entry changed"; ok "after P5: default k114s keeps the path" "$(def)" "Omarchy/linux-k114s"
echo x >> "$E/EFI/Linux/omarchy_linux-k114s.efi"; b2=$(sum "$E")
out=$($R default k114s --esp-dir "$E" 2>&1); has "after P5: a default whose image does not match its hash is refused" "$out" "does not match its hash"; ok "that refusal wrote nothing" "$(sum "$E")" "$b2"

# --- recovery recognizes the later promoted Main slot and a verified missing Stage 2 ---
mkesp window
rm -- "$E/EFI/Linux/omarchy_linux-k114s.efi" </dev/null
sed 's/^default_entry: .*/default_entry: Omarchy\/linux-k114s-r3b/' "$E/limine.conf" > "$W/r3b-limine"
mv -- "$W/r3b-limine" "$E/limine.conf"
before=$(sum "$E")
out=$($R restore-repair --check --esp-dir "$E" 2>&1)
has "r3b-only ESP: restore check can reach the verified repair plan" "$out" "restore-repair check passed"
ok "r3b-only ESP: the read-only check wrote nothing" "$(sum "$E")" "$before"
out=$($R status --esp-dir "$E" 2>&1)
has "r3b-only ESP: status reports the surviving UKI" "$out" "omarchy_linux-k114s-r3b.efi"

rm -- "$E/m1n1/boot-ctxr.bin" </dev/null
out=$($R rollback stage2 --esp-dir "$E" 2>&1)
ok "missing Stage 2: rollback recovers the digest-verified backup" \
  "$? $(cmp -s "$E/m1n1/boot-ctxr.bin" "$E/k114s-repair/backup-before-r1/m1n1/boot-ctxr.bin"; echo $?)" "0 0"
rm -f -- "$E/m1n1/boot-ctxr.bin"
out=$($R stage2 r1 --esp-dir "$E" 2>&1)
ok "missing Stage 2: a verified backup admits a bundled Stage 2" \
  "$? $(cmp -s "$E/m1n1/boot-ctxr.bin" "$B/payload/boot-ctxr-k114s-r1.bin"; echo $?)" "0 0"

rm -f -- "$E/m1n1/boot-ctxr.bin"
printf 'damaged backup' > "$E/k114s-repair/backup-before-r1/m1n1/boot-ctxr.bin"
before=$(sum "$E")
out=$($R rollback stage2 --esp-dir "$E" 2>&1)
ok "missing Stage 2: recovery refuses a damaged backup without writes" "$? $(sum "$E")" "1 $before"

# Exercise automatic candidate selection entirely against temporary folders.
mkesp window
rm -- "$E/m1n1/boot-ctxr.bin" </dev/null
cp -a -- "$E" "$W/alternate-esp"
out=$(python3 -I - "$B/tools" "$E" "$W/alternate-esp" <<'PYFIXTURE'
import os
import sys
sys.path.insert(0, sys.argv[1])
import k114s_repair as repair

devices = {"one": sys.argv[2], "two": sys.argv[3]}
writable = []
repair.os.geteuid = lambda: 0
def run(*args):
    assert args == ("/usr/sbin/sysctl", "-n", "hw.targettype")
    return b"K114s"
repair.run = run
repair.Esp._efi_partitions = lambda self: list(devices)
def mount(self, device, write):
    if write:
        writable.append(device)
    return devices[device]
repair.Esp._mount = mount
repair.Esp._unmount = lambda self, device, point: None

for recovery, count in ((False, 0), (True, 2)):
    try:
        repair.Esp().open(True, stage2_recovery=recovery)
    except repair.Stop as stop:
        assert "found %d" % count in str(stop), stop
    else:
        raise AssertionError("selected an unavailable or ambiguous ESP")
assert not writable

os.rename(os.path.join(devices["two"], "vendorfw"), os.path.join(devices["two"], "other"))
esp = repair.Esp().open(True, stage2_recovery=True)
assert esp.device == "one" and writable == ["one"]
print("strict, ambiguous and unrelated selections preserved")
PYFIXTURE
)
ok "candidate scan admits only one supported recovery partition" "$? $out" "0 strict, ambiguous and unrelated selections preserved"

# --- after step P6a: the hook's linux-aurora entry is in front of linux-k114s ----------------------------------------
mkesp aurora
out=$($R status --esp-dir "$E" 2>&1); has "after P6a: the path default still names linux-k114s, now entry 3" "$out" "Omarchy/linux-k114s -> linux-k114s (entry 3)"
out=$($R default aurora --esp-dir "$E" 2>&1); has "after P6a: default aurora works (the second image)" "$out" "Default boot entry changed"; ok "after P6a: written as a path" "$(def)" "Omarchy/linux-aurora"
out=$($R default k114s --esp-dir "$E" 2>&1); ok "after P6a: and back" "$(def)" "Omarchy/linux-k114s"
out=$($R rollback all --esp-dir "$E" 2>&1); has "after P6a: rollback all still stops, though an omarchy_linux-aurora.efi is there again" "$out" "STOPPED"

# --- restore-repair: the static repair image back from macOS when both hook-built images fail (section 5) ------------
# RF gives the replica $1 free bytes in 4 KiB clusters and accounts for writes and deletions.
RF() { local f=$1; shift; python3 -I -c '
import os, sys; sys.path.insert(0, sys.argv[1]); import k114s_repair as r
free = int(sys.argv[2])
remove_file, stage_file, publish_file = r.Esp.remove, r.Esp.stage, r.Esp.publish_staged
r.Esp.free = lambda self: free
r.Esp.cluster = lambda self: 4096
def allocated(size):
    return (size + 4095) // 4096 * 4096
def remove(esp, rel):
    global free
    released = allocated(os.path.getsize(esp.path(rel)))
    remove_file(esp, rel)
    free += released
def stage(esp, rel, data, **options):
    global free
    temporary = esp.path(rel) + options.get("suffix", r.STAGED)
    staged = allocated(os.path.getsize(temporary)) if os.path.isfile(temporary) else 0
    need = max(0, allocated(len(data)) - staged)
    if need > free:
        raise r.Stop("writing %s failed (replica out of space)" % rel)
    if rel == r.LIMINE and os.environ.get("INTERRUPT_MENU_START"):
        with open(temporary, "wb"):
            raise SystemExit(86)
    result = stage_file(esp, rel, data, **options)
    free -= need
    return result
def publish(esp, rel, temporary, **options):
    global free
    old = allocated(os.path.getsize(esp.path(rel))) if esp.has(rel) else 0
    publish_file(esp, rel, temporary, **options)
    free += old
r.Esp.remove, r.Esp.stage, r.Esp.publish_staged = remove, stage, publish
if os.environ.get("FAIL_MENU_SYNC_WITH_IMAGE"):
    sync = os.fsync
    def fail_sync(fd):
        esp = sys.argv[-1]
        menu = os.path.join(esp, r.LIMINE + r.RESTORE_STAGED)
        image = os.path.join(esp, r.REPAIR_UKI)
        if os.path.isfile(image) and os.path.isfile(menu) and os.path.samestat(os.fstat(fd), os.stat(menu)):
            raise OSError(5, "simulated menu sync failure after image placement")
        return sync(fd)
    r.os.fsync = fail_sync
if os.environ.get("INTERRUPT_MENU"):
    rename = os.replace
    def interrupt(source, target):
        if os.path.basename(target) == r.LIMINE:
            if os.environ["INTERRUPT_MENU"] == "eio":
                raise OSError(5, "simulated menu rename failure")
            raise SystemExit(86)
        return rename(source, target)
    r.os.replace = interrupt
# kernel V: stop after the old image is removed, before the new one is staged; or after the new image, before the record
if os.environ.get("INTERRUPT_KERNEL_IMAGE"):
    stage_kernel = r.Esp.stage
    def interrupt_image(esp, rel, data, **options):
        if rel == r.REPAIR_UKI:
            raise SystemExit(86)
        return stage_kernel(esp, rel, data, **options)
    r.Esp.stage = interrupt_image
if os.environ.get("INTERRUPT_KERNEL_RECORD"):
    publish_kernel = r.Esp.publish_staged
    def interrupt_record(esp, rel, temporary, **options):
        if rel == r.LINUX_DIR + "/" + r.UKI_RECORD:
            raise SystemExit(86)
        return publish_kernel(esp, rel, temporary, **options)
    r.Esp.publish_staged = interrupt_record
if os.environ.get("INTERRUPT_KERNEL_PUBLISH"):   # stop before the swap renames this basename into place
    publish_named = r.Esp.publish_staged
    def interrupt_named(esp, rel, temporary, **options):
        if os.path.basename(rel) == os.environ["INTERRUPT_KERNEL_PUBLISH"]:
            raise SystemExit(86)
        return publish_named(esp, rel, temporary, **options)
    r.Esp.publish_staged = interrupt_named
try: sys.exit(r.main(["k114s-repair"] + sys.argv[3:]))
except r.Stop as stop: print("k114s-repair: STOPPED: %s" % stop); sys.exit(1)' "$B/tools" "$f" "$@"; }
rimg=$B/promotion/omarchy_linux-aurora-k114s.efi
aurora=$E/EFI/Linux/omarchy_linux-aurora.efi
repair=$E/EFI/Linux/omarchy_linux-aurora-k114s.efi
REPAIR_RESERVE=$((8 * 1024 * 1024))
# RP runs the tool with the constants of this synthetic world: the pin loader's prefix, the r3-gpu file and tree it restores,
# and the display file's name (the real hashes belong to the real files and have a case of their own below)
RP() { python3 -I -c '
import json, sys; sys.path.insert(0, sys.argv[1]); import k114s_repair as r
c = json.load(open(sys.argv[2]))
r.KNOWN_LOADERS = (("pin", c["pin_bytes"], c["pin_sha"]),); r.LOCAL_STAGE2[c["disp_sha"]] = "r3-display (test)"
r.PROMOTED_STAGE2["r3-gpu"] = ("boot-ctxr-gpu.bin", "k114s.dtb.gpu", c["gpu_sha"], c["gputree_sha"], "installed")
try: sys.exit(r.main(["k114s-repair"] + sys.argv[3:]))
except r.Stop as stop: print("k114s-repair: STOPPED: %s" % stop); sys.exit(1)' "$B/tools" "$W/consts.json" "$@"; }
mkesp before; cp "$E/limine.conf" "$W/conf.p2"; before=$(sum "$E")
out=$($R restore-repair --check --esp-dir "$E" 2>&1)
has "before P5: restore-repair --check passes" "$out" "restore-repair check passed"
has "before P5: --check proves the saved block is the live repair entry, byte for byte" "$out" "is exactly the saved block"
has "before P5: --check checks the bundle's image against the ESP's record" "$out" "matches the ESP's record"
ok "before P5: --check wrote nothing" "$(sum "$E")" "$before"
ok "--check never prints the command line" "$(printf '%s' "$out" | grep -c 'root=UUID')" 0
out=$($R restore-repair --esp-dir "$E" 2>&1); has "before P5: restore-repair refuses while the repair entry is there" "$out" "use  default repair"
ok "and writes nothing" "$(sum "$E")" "$before"
sed -i 's#rw$#rw quiet#' "$E/limine.conf"; out=$($R restore-repair --check --esp-dir "$E" 2>&1)
has "before P5: --check stops when the live repair entry is not the saved block" "$out" "is not the saved block"
mkesp before; rm "$repair"; before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair refuses the missing repair image" "$out" "so the repair entry cannot start"
ok "the missing image cannot become the default" "$(sum "$E")" "$before"
cp "$W/conf.p2" "$E/limine.conf"
out=$($R restore-repair --check --esp-dir "$E" 2>&1)
has "the exact stale repair block passes --check" "$out" "restore-repair check passed"
ok "the stale repair check writes nothing" "$(sum "$E")" "$before"
out=$($R restore-repair --esp-dir "$E" 2>&1)
has "restore-repair recovers the missing image under the stale repair block" "$out" "Restored the repair entry as entry 1"
ok "the restored image matches the recorded source" "$(cmp -s "$rimg" "$repair"; echo $?)" 0
ok "the stale repair menu differs only in the default line" \
  "$(diff "$W/conf.p2" "$E/limine.conf" | grep '^[<>]' | tr '\n' '|')" "< default_entry: Omarchy/linux-k114s|> default_entry: 1|"
mkesp before; rm "$repair"; sed -i '/^\/+Omarchy/,$d' "$E/limine.conf"
out=$($R restore-repair --esp-dir "$E" 2>&1)
has "restore-repair can reuse a stale block that is the only entry" "$out" "Restored the repair entry as entry 1"
ok "the only entry now has its recorded image" "$(cmp -s "$rimg" "$repair"; echo $?)" 0
for mode in "" "--check"; do
  mkesp before; rm "$repair"; sed -i '/^\/+Omarchy/i\  comment: changed entry' "$E/limine.conf"; before=$(sum "$E")
  out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
  has "a stale entry that differs from the saved block stops ($mode)" "$out" "is not the saved block"
  ok "the changed stale entry leaves the ESP untouched ($mode)" "$(sum "$E")" "$before"
done
mkesp before; printf 'x' | dd of="$repair" conv=notrunc status=none; before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair refuses an image that differs from the ESP's record" "$out" "does not match the ESP's record"
ok "a mismatched recorded repair image cannot become the default" "$(sum "$E")" "$before"
for mode in "" "--check"; do
  out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
  has "restore-repair refuses a mismatched image still named in the menu ($mode)" "$out" "already named in limine.conf and does not match"
  ok "the mismatched image and menu stay intact ($mode)" "$(sum "$E")" "$before"
done
mkesp before
sed -i '/path: .*aurora-k114s\.efi$/s/aurora-k114s\.efi/k114s.efi/' "$E/limine.conf"
printf '# The repair image is EFI/Linux/omarchy_linux-aurora-k114s.efi\n' >> "$E/limine.conf"; before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair checks the first entry's actual path" "$out" "the first repair entry does not boot"
ok "a repair title pointing to another image cannot become the default" "$(sum "$E")" "$before"
mkesp before
bad_digest=$(printf '%0128d' 0)
sed -i "/path: .*aurora-k114s\.efi\$/s/\$/#$bad_digest/" "$E/limine.conf"; before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair refuses a Limine hash mismatch" "$out" "does not match its hash in limine.conf"
ok "a repair image with a mismatched Limine hash cannot become the default" "$(sum "$E")" "$before"
digest=$(python3 -c 'import hashlib, sys; print(hashlib.blake2b(open(sys.argv[1], "rb").read()).hexdigest())' "$repair")
sed -i "s/#$bad_digest\$/#$digest/" "$E/limine.conf"
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair accepts a matching Limine hash" "$out" "Default boot entry changed"
ok "the verified repair image becomes the default" "$(def)" 1

mkesp before
sed -i '/path: .*aurora-k114s\.efi$/s|boot():/||' "$E/limine.conf"
before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
ok "repair default refuses a bare filename, preserving the menu" "$? $(sum "$E")" "1 $before"

mkesp before
sed -i '/^\/+Omarchy/i\### separator\n  //Child' "$E/limine.conf"
before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
ok "repair default cannot select an entry with children" "$? $(sum "$E")" "1 $before"
rm -- "$repair" </dev/null; before=$(sum "$E")
for mode in "" "--check"; do
  out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
  ok "restore refuses a saved block that has a child entry ($mode)" "$? $(sum "$E")" "1 $before"
done

for mode in "" "--check"; do
  mkesp before; rm -- "$repair" </dev/null
  sed -i '/^### .*added from macOS/i\/Previous\n  protocol: efi\n  path: boot():/EFI/Linux/previous.efi' "$E/limine.conf"
  sed -i '/^\/+Omarchy/i\### separator\n  //Child' "$E/limine.conf"
  before=$(sum "$E")
  out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
  ok "restore refuses to move a later repair entry with a child ($mode)" "$? $(sum "$E")" "1 $before"
done

mkesp before; rm -- "$repair" </dev/null
out=$(INTERRUPT_MENU_START=1 RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
ok "interruption before staging the menu leaves the repair image absent" \
  "$? $(test -e "$repair"; echo $?) $(test -e "$E/limine.conf.k114s-restore"; echo $?) $(def)" "86 1 0 Omarchy/linux-k114s"
out=$(RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
ok "restore can retry an empty earlier staging file" "$? $(def)" "0 1"

mkesp before; rm -- "$repair" </dev/null
out=$(INTERRUPT_MENU=1 RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
ok "interrupting stale restore preserves a verified image and staged menu" \
  "$? $(cmp -s "$rimg" "$repair"; echo $?) $(test -s "$E/limine.conf.k114s-restore"; echo $?) $(def)" "86 0 0 Omarchy/linux-k114s"
before=$(sum "$E")
out=$(RF 0 restore-repair --check --esp-dir "$E" 2>&1)
ok "stale recovery check evaluates the staged plan without writing" \
  "$? $(grep -c 'verification only' <<< "$out") $(sum "$E")" "0 0 $before"
out=$(FAIL_MENU_SYNC_WITH_IMAGE=1 RF 0 restore-repair --esp-dir "$E" 2>&1)
ok "a staged menu sync failure during retry leaves the previous menu and the draft" \
  "$? $(sum "$E")" "1 $before"
out=$(RF 0 restore-repair --esp-dir "$E" 2>&1)
ok "stale restore finishes the staged menu with no free clusters" \
  "$? $(def) $(test -e "$E/limine.conf.k114s-restore"; echo $?)" "0 1 1"

mkesp before; rm -- "$repair" </dev/null
out=$(FAIL_MENU_SYNC_WITH_IMAGE=1 RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
ok "stale restore publishes its verified draft without a second menu sync" "$? $(def)" "0 1"

mkesp before; rm -- "$repair" </dev/null
out=$(INTERRUPT_MENU=eio RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
ok "menu rename failure keeps the staged menu and verified image" \
  "$? $(cmp -s "$rimg" "$repair"; echo $?) $(test -s "$E/limine.conf.k114s-restore"; echo $?) $(def)" "1 0 0 Omarchy/linux-k114s"
out=$(RF 0 restore-repair --esp-dir "$E" 2>&1)
ok "stale restore can retry an earlier rename error without free space" "$? $(def)" "0 1"

mkesp before; rm -- "$repair" </dev/null
python3 -c 'import sys; open(sys.argv[1], "a").write("#" + "x" * 5000 + "\n")' "$E/limine.conf"
out=$(INTERRUPT_MENU=1 RF "$((REPAIR_RESERVE + 12288))" restore-repair --esp-dir "$E" 2>&1)
ok "interrupted stale restore staged a menu longer than one cluster" \
  "$? $(test "$(wc -c < "$E/limine.conf.k114s-restore")" -gt 4096; echo $?)" "86 0"
truncate -s 4096 "$E/limine.conf.k114s-restore"
before=$(sum "$E")
out=$(RF 4096 restore-repair --esp-dir "$E" 2>&1)
ok "a partial restore draft cannot change an intact repair menu" "$? $(sum "$E")" "1 $before"
has "and points to default repair instead" "$out" "use  default repair"
out=$($R default repair --esp-dir "$E" 2>&1)
ok "default repair then selects the verified repair entry" "$? $(def)" "0 1"

# Another menu writer's draft is not a pending restore: the intact pre-promotion default stays.
for draft in "" partial; do
  mkesp before
  # The full draft is byte-for-byte the menu restore would write, under the shared name.
  if [ -n "$draft" ]; then head -c 8 "$E/limine.conf" > "$E/limine.conf.k114s-new"
  else sed 's/^default_entry: .*/default_entry: 1/' "$E/limine.conf" > "$E/limine.conf.k114s-new"; fi
  before=$(sum "$E")
  for mode in "--check" ""; do
    out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
    ok "another writer's ${draft:-full} draft leaves the intact menu ($mode)" "$(sum "$E") $(def)" "$before Omarchy/linux-k114s"
  done
  has "and restore treats it as no pending write (${draft:-full})" "$out" "use  default repair"
done

# Limine reads every line up to the next title as part of the entry, so a directive after the saved block stops
# restore before anything moves (a comment line in between does not hide it).
for mode in "" "--check"; do
  mkesp before; rm -- "$repair" </dev/null
  sed -i '/^### .*added from macOS/i\/Previous\n  protocol: efi\n  path: boot():/EFI/Linux/previous.efi' "$E/limine.conf"
  sed -i '/^\/+Omarchy/i\### separator\n  path: boot():/EFI/Linux/other.efi' "$E/limine.conf"
  before=$(sum "$E")
  out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
  ok "restore refuses a saved block followed by another directive ($mode)" "$? $(sum "$E")" "1 $before"
  has "and names the mismatch ($mode)" "$out" "is not the saved block"
done
mkesp before; rm -- "$repair" </dev/null
sed -i '/^### .*added from macOS/i\/Previous\n  protocol: efi\n  path: boot():/EFI/Linux/previous.efi' "$E/limine.conf"
sed -i '/^\/+Omarchy/i\### separator\n\n# note' "$E/limine.conf"
out=$($R restore-repair --esp-dir "$E" 2>&1)
ok "blank and comment lines after a later saved block still let restore move it" "$? $(def)" "0 1"
ok "and /Previous keeps exactly one path" \
  "$(awk '/^\/Previous/{p=1;next} /^\//{p=0} p&&/path:/' "$E/limine.conf" | wc -l)" 1

# Issue #474 (1): the exact saved block after another entry, with its verified image: default repair refuses (the repair
# entry is not first), so restore-repair moves it to entry 1 instead of pointing back at default repair.
mkesp before
sed -i '/^### .*added from macOS/i\/Previous\n  protocol: efi\n  path: boot():/EFI/Linux/previous.efi' "$E/limine.conf"
before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1); has "a later verified repair entry: default repair refuses" "$out" "not the first menu entry"
out=$($R restore-repair --check --esp-dir "$E" 2>&1)
ok "a later verified repair entry: --check plans the move and writes nothing" \
  "$? $(grep -c 'would make it entry 1' <<< "$out") $(sum "$E")" "0 1 $before"
out=$($R restore-repair --esp-dir "$E" 2>&1)
has "a later verified repair entry: restore-repair makes it entry 1" "$out" "Restored the repair entry as entry 1"
ok "the repair entry is first, the default is 1 and the image is unchanged" \
  "$(grep -m1 '^/' "$E/limine.conf")|$(def)|$(cmp -s "$rimg" "$repair"; echo $?)" "/Omarchy K114s repair r1 (trackpad fix B)|1|0"
ok "the moved menu keeps /Previous with its one path" \
  "$(awk '/^\/Previous/{p=1;next} /^\//{p=0} p&&/path:/' "$E/limine.conf" | wc -l)" 1
out=$($R default repair --esp-dir "$E" 2>&1); has "default repair then works" "$out" "Default boot entry changed"
mkesp before
sed -i '/^### .*added from macOS/i\/Previous\n  protocol: efi\n  path: boot():/EFI/Linux/previous.efi' "$E/limine.conf"
printf 'x' | dd of="$repair" conv=notrunc status=none; before=$(sum "$E")
for mode in "" "--check"; do
  out=$($R restore-repair $mode --esp-dir "$E" 2>&1)
  ok "a later repair entry with a mismatched image still refuses and writes nothing ($mode)" \
    "$? $(grep -c 'already named in limine.conf and does not match' <<< "$out") $(sum "$E")" "1 1 $before"
done

# Issue #474 (2): a restore interrupted after staging, then a menu edit, leaves limine.conf.k114s-restore for another menu.
mkesp before; rm -- "$repair" </dev/null
out=$(INTERRUPT_MENU=1 RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
out=$($R status --esp-dir "$E" 2>&1)
has "status reports a leftover staged restore menu" "$out" "staged restore menu:   limine.conf.k114s-restore is left"
out=$(RF 0 restore-repair --esp-dir "$E" 2>&1)
ok "a matching staged menu is still reused, not removed as stale" \
  "$? $(grep -c 'stale staged' <<< "$out") $(def) $(test -e "$E/limine.conf.k114s-restore"; echo $?)" "0 0 1 1"
ok "status is silent once no staged restore menu is left" "$($R status --esp-dir "$E" 2>&1 | grep -c 'staged restore menu')" 0
mkesp before; rm -- "$repair" </dev/null
out=$(INTERRUPT_MENU=1 RF "$((REPAIR_RESERVE + 8192))" restore-repair --esp-dir "$E" 2>&1)
sed -i 's/^timeout: 5$/timeout: 3/' "$E/limine.conf"; live=$(sha256sum < "$E/limine.conf"); before=$(sum "$E")
out=$($R restore-repair --check --esp-dir "$E" 2>&1)
ok "--check names the stale staged menu and writes nothing" "$(grep -c 'is stale' <<< "$out") $(sum "$E")" "1 $before"
out=$($R restore-repair --esp-dir "$E" 2>&1)
ok "restore-repair removes the stale staged menu and leaves limine.conf alone" \
  "$(grep -c 'removed the stale staged restore menu' <<< "$out") $(test -e "$E/limine.conf.k114s-restore"; echo $?) $(sha256sum < "$E/limine.conf")" \
  "1 1 $live"
has "and still points to default repair for the intact first entry" "$out" "use  default repair"
ok "status no longer reports it" "$($R status --esp-dir "$E" 2>&1 | grep -c 'staged restore menu')" 0
mkesp before; printf 'another menu\n' > "$E/limine.conf.k114s-new"; before=$(sum "$E")
out=$($R restore-repair --esp-dir "$E" 2>&1)
ok "another writer's draft is never removed as a stale restore menu" "$(sum "$E") $(grep -c 'stale' <<< "$out")" "$before 0"

# Issue #474 (3): lines split only at \n, as Limine and limine_entries split them. \x0c and \u2028 inside the repair entry's
# comment are not line breaks: no child entry, no second path.
for inside in '\x0c//child' '\u2028path: boot():/EFI/Linux/other.efi'; do
  mkesp before
  python3 -I -c 'import sys; p = sys.argv[1]; t = open(p, encoding="utf-8").read()
title = "/Omarchy K114s repair r1 (trackpad fix B)\n"
open(p, "w", encoding="utf-8").write(t.replace(title, title + "  comment: a" + sys.argv[2].encode().decode("unicode_escape") + "\n"))' \
    "$E/limine.conf" "$inside"
  has "a repair entry with '$inside' inside a line: status counts entries as before" \
    "$($R status --esp-dir "$E" 2>&1)" "Omarchy/linux-k114s -> linux-k114s (entry 3)"
  out=$($R default repair --esp-dir "$E" 2>&1)
  ok "default repair reads the entry with '$inside' inside a line as limine_entries does" \
    "$? $(grep -c 'Default boot entry changed' <<< "$out") $(def)" "0 1 1"
done


# the promoted ESP: the block cut the way P5a cuts it (k114s-lib.sh), then the hook's linux-aurora entry in front (P5b)
bash -c '. "$1/linux/k114s-lib.sh"; limine_remove_entry_block "$2" EFI/Linux/omarchy_linux-aurora-k114s.efi' _ "$H/../.." "$W/conf.p2" > "$W/conf.p5"
# The old image occupies two clusters, enough for the repair image and the atomic menu copy.
mkesp aurora 4097
ok "the P5a cut of the synthetic menu is the saved block, line for line" \
  "$(diff "$W/conf.p2" "$W/conf.p5" | sed -n 's/^< //p' | cmp -s - "$E/k114s-repair/promotion/repair-block.conf"; echo $?)" 0
before=$(sum "$E")
out=$(RF "$REPAIR_RESERVE" restore-repair --check --esp-dir "$E" 2>&1)
has "after P5b: --check plans to remove the linux-aurora image" "$out" "omarchy_linux-aurora.efi and its entry would be removed"
has "after P5b: --check passes" "$out" "restore-repair check passed"
ok "after P5b: --check wrote nothing" "$(sum "$E")" "$before"
cp "$E/limine.conf" "$W/conf.p5b"
out=$(RF "$REPAIR_RESERVE" restore-repair --esp-dir "$E" 2>&1)
has "after P5b: restore-repair, short of space: done" "$out" "Restored the repair entry as entry 1"
ok "it removed the linux-aurora image and its entry, and put the bundle's repair image on the ESP" \
  "$(test -e "$E/EFI/Linux/omarchy_linux-aurora.efi"; echo $?) $(grep -c -e '//linux-aurora' -e 'omarchy_linux-aurora[.]efi' "$E/limine.conf") $(cmp -s "$rimg" "$E/EFI/Linux/omarchy_linux-aurora-k114s.efi"; echo $?)" "1 0 0"
ok "the menu is the one before P5 with default_entry 1: the default line is the only difference" \
  "$(diff "$W/conf.p2" "$E/limine.conf" | grep '^[<>]' | tr '\n' '|')" "< default_entry: Omarchy/linux-k114s|> default_entry: 1|"
out=$($R status --esp-dir "$E" 2>&1)
has "after restore-repair: status reads entry 1, the repair entry" "$out" "Limine default entry:  1 -> Omarchy K114s repair r1 (trackpad fix B) (entry 1)"
has "after restore-repair: the repair entry is back" "$out" "Limine repair entry: yes"
ok "restore-repair never prints the command line" "$(printf '%s' "$out" | grep -c 'root=UUID')" 0
out=$($R default k114s --esp-dir "$E" 2>&1); ok "after restore-repair: default k114s goes back to the promoted default" "$(def)" "Omarchy/linux-k114s"
mkesp aurora; out=$($R restore-repair --esp-dir "$E" 2>&1)
ok "with room to spare restore-repair keeps the linux-aurora image and its entry" \
  "$(test -e "$E/EFI/Linux/omarchy_linux-aurora.efi"; echo $?) $(grep -c '//linux-aurora' "$E/limine.conf") $(def)" "0 1 1"
# Issue #325: about 0.5 MB free and 1 MB reclaimable cannot fit a 2.2 MB repair image.
mkesp aurora 1000000
python3 -I - "$rimg" "$E/k114s-repair/r2c/repair-uki.txt" <<'PY'
import hashlib, sys
from pathlib import Path
image, record = map(Path, sys.argv[1:])
data = bytes(2200000)
image.write_bytes(data)
record.write_text("uki EFI/Linux/omarchy_linux-aurora-k114s.efi %d %s\n" % (len(data), hashlib.sha256(data).hexdigest()))
PY
before=$(sum "$E")
for mode in --check apply; do
  args=()
  if [ "$mode" = --check ]; then args=(--check); fi
  out=$(RF 499712 restore-repair "${args[@]}" --esp-dir "$E" 2>&1); rc=$?
  ok "insufficient even after reclamation: $mode exits 1" "$rc" 1
  has "insufficient even after reclamation: $mode reports the exact budget" "$out" \
    "NOT ENOUGH after planned removals: 499712 bytes free, 1003520 bytes reclaimable, 10596352 bytes needed"
  ok "insufficient even after reclamation: $mode leaves the ESP byte for byte" "$(sum "$E")" "$before"
done
# The image fits with its reserve, but the old menu still occupies its own cluster during replacement.
mkesp after; before=$(sum "$E")
out=$(RF "$((REPAIR_RESERVE + 4096))" restore-repair --esp-dir "$E" 2>&1)
has "room for the image alone does not cover the atomic menu copy" "$out" "NOT ENOUGH"
ok "menu allocation shortfall leaves the ESP byte for byte" "$(sum "$E")" "$before"
# Replacing an invalid repair image can free enough space by itself.
mkesp aurora; printf 'invalid repair image' > "$repair"
out=$(RF "$((REPAIR_RESERVE + 4096))" restore-repair --esp-dir "$E" 2>&1)
has "reclaiming the invalid repair image alone is enough" "$out" "Restored the repair entry"
ok "replacing the invalid repair image keeps the linux-aurora image and entry" \
  "$(test -e "$aurora"; echo $?) $(grep -c '//linux-aurora' "$E/limine.conf") $(cmp -s "$rimg" "$repair"; echo $?)" "0 1 0"
mkesp after
truncate -s "$((REPAIR_RESERVE + 8192))" "$repair"
before=$(sum "$E")
out=$(RF 0 restore-repair --check --esp-dir "$E" 2>&1)
ok "check can use the invalid image's allocation at zero free clusters" "$? $(sum "$E")" "0 $before"
out=$(RF 0 restore-repair --esp-dir "$E" 2>&1)
ok "apply reclaims the unreferenced invalid image before staging" "$? $(cmp -s "$rimg" "$repair"; echo $?) $(def)" "0 0 1"
# A retry with the verified image already in place only needs room for the atomic menu write.
mkesp aurora; cp "$rimg" "$repair"; before=$(sum "$E")
out=$(RF 0 restore-repair --esp-dir "$E" 2>&1)
has "a verified image still needs room for the menu copy" "$out" "NOT ENOUGH"
ok "the menu-only refusal leaves both images and the menu in place" "$(sum "$E")" "$before"
out=$(RF 4096 restore-repair --esp-dir "$E" 2>&1)
has "a verified image can finish recovery with one free cluster" "$out" "Restored the repair entry"
ok "finishing the menu keeps the linux-aurora image and entry" \
  "$(test -e "$aurora"; echo $?) $(grep -c '//linux-aurora' "$E/limine.conf") $(def)" "0 1 1"

mkesp after
cp -- "$rimg" "$repair"
original=$(sha256sum < "$E/limine.conf")
out=$(INTERRUPT_MENU=1 RF 4096 restore-repair --esp-dir "$E" 2>&1)
ok "an interruption before menu rename leaves a complete draft and the previous menu" \
  "$? $(test -s "$E/limine.conf.k114s-restore"; echo $?) $(sha256sum < "$E/limine.conf")" "86 0 $original"
before=$(sum "$E")
out=$(RF 0 restore-repair --check --esp-dir "$E" 2>&1)
ok "restore check can verify the staged menu with zero free clusters" "$?" 0
ok "that restore check writes nothing" "$(sum "$E")" "$before"
out=$(RF 0 restore-repair --esp-dir "$E" 2>&1)
ok "restore retry finishes the staged menu rename with zero free clusters" \
  "$? $(def) $(test -e "$E/limine.conf.k114s-restore"; echo $?)" "0 1 1"

# A partial temporary file also contributes space when the writer truncates it.
mkesp after
cp -- "$rimg" "$repair"
python3 -c 'import sys; open(sys.argv[1], "a").write("#" + "x" * 5000 + "\n")' "$E/limine.conf"
out=$(INTERRUPT_MENU=1 RF 8192 restore-repair --esp-dir "$E" 2>&1)
ok "the larger staged menu occupied two clusters" "$? $(test "$(wc -c < "$E/limine.conf.k114s-restore")" -gt 4096; echo $?)" "86 0"
truncate -s 4096 "$E/limine.conf.k114s-restore"
before=$(sum "$E")
out=$(RF 4096 restore-repair --check --esp-dir "$E" 2>&1)
ok "restore check credits the partial staged menu before any write" "$? $(sum "$E")" "0 $before"
out=$(RF 4096 restore-repair --esp-dir "$E" 2>&1)
ok "restore retry rewrites the staged menu using its already allocated cluster" \
  "$? $(def) $(test -e "$E/limine.conf.k114s-restore"; echo $?)" "0 1 1"


mkesp aurora; rm "$E/EFI/Linux/omarchy_linux-aurora.efi"; out=$($R restore-repair --esp-dir "$E" 2>&1)
ok "a run stopped after removing the linux-aurora image is finished by running it again (its entry goes)" \
  "$(grep -c -e '//linux-aurora' -e 'omarchy_linux-aurora[.]efi' "$E/limine.conf") $(def)" "0 1"
mkesp after; before=$(sum "$E"); out=$(RF 1000000 restore-repair --esp-dir "$E" 2>&1)
has "short of space with no linux-aurora image to remove: stops" "$out" "no omarchy_linux-aurora.efi to remove"
ok "and writes nothing (no space)" "$(sum "$E")" "$before"
mkesp aurora; echo x >> "$rimg"; before=$(sum "$E"); out=$($R restore-repair --esp-dir "$E" 2>&1)
has "a bundle image that is not the recorded one stops" "$out" "is not the repair image the ESP's record names"
ok "and writes nothing (wrong image)" "$(sum "$E")" "$before"
mkesp aurora; rm "$rimg"; out=$($R restore-repair --esp-dir "$E" 2>&1); has "no bundle image: stops" "$out" "no repair image at"
mkesp aurora; out=$($R restore-repair "$W/nothing.efi" --esp-dir "$E" 2>&1); has "an IMAGE argument is used" "$out" "no repair image at $W/nothing.efi"
mkesp aurora; rm "$E/k114s-repair/promotion/repair-block.conf" "$B/promotion/repair-block.conf"; before=$(sum "$E")
out=$($R restore-repair --esp-dir "$E" 2>&1); has "no saved block: stops" "$out" "no saved repair block"; ok "and writes nothing (no block)" "$(sum "$E")" "$before"
mkesp aurora; rm "$E/k114s-repair/promotion/repair-block.conf"; out=$($R restore-repair --esp-dir "$E" 2>&1)
has "the bundle's copy of the block alone is enough" "$out" "Restored the repair entry"
mkesp aurora; echo '# x' >> "$B/promotion/repair-block.conf"; before=$(sum "$E"); out=$($R restore-repair --esp-dir "$E" 2>&1)
has "an ESP block and a bundle block that differ: stops" "$out" "the saved repair blocks differ"; ok "and writes nothing (two blocks)" "$(sum "$E")" "$before"
for bad in 's#omarchy_linux-aurora-k114s.efi#omarchy_linux-k114s.efi#' '/cmdline:/d' 's#^/Omarchy K114s#/Other#' '$a /Second entry'; do
  mkesp aurora; rm "$B/promotion/repair-block.conf"; sed -i "$bad" "$E/k114s-repair/promotion/repair-block.conf"; before=$(sum "$E")
  out=$($R restore-repair --esp-dir "$E" 2>&1); has "a saved block changed by '$bad' stops" "$out" "STOPPED"; ok "and writes nothing ('$bad')" "$(sum "$E")" "$before"
done
# a menu with_repair_block refuses (two default_entry lines) is found before any write, even when room must be made first
for mode in "" "--check"; do
  mkesp aurora; sed -i '1i default_entry: 2' "$E/limine.conf"; before=$(sum "$E")
  out=$(RF 1000000 restore-repair $mode --esp-dir "$E" 2>&1); has "a refused menu stops ($mode)" "$out" "2 default_entry lines"
  ok "and writes nothing, the linux-aurora image stays ($mode)" "$(sum "$E")" "$before"
done
mkesp aurora; rm "$E/k114s-repair/r2c/repair-uki.txt"; out=$($R restore-repair --esp-dir "$E" 2>&1)
has "no record of the repair image on the ESP: stops" "$out" "cannot be checked"

# --- the display window (docs/r3-display-plan.md 4.3 and 4.4): linux-aurora's image removed, r3b's beside r3a's ---------
# The real ESP then has about 110.8 MB free against the 111.8 MB image plus the reserve: short, and no linux-aurora image
# to make room. The synthetic image is a few bytes, so "short" is faked as 1 MB free (below the 8 MiB reserve alone).
WINDOW_FREE=1000000
mkesp window; before=$(sum "$E")
out=$($R status --esp-dir "$E" 2>&1)
has "window: status reads the path default, r3a" "$out" "Limine default entry:  Omarchy/linux-k114s -> linux-k114s (entry 2)"
has "window: status says the r3a image is the Linux image" "$out" "omarchy_linux-k114s.efi is"
ok "window: status wrote nothing" "$(sum "$E")" "$before"
out=$(RF $WINDOW_FREE restore-repair --check --esp-dir "$E" 2>&1); rc=$?
has "window: --check reads the space as short, with nothing to remove" "$out" "NOT ENOUGH, and no omarchy_linux-aurora.efi to remove"
ok "window: --check exits 1 when short of space" "$rc" 1
ok "window: --check wrote nothing" "$(sum "$E")" "$before"
out=$(RF $WINDOW_FREE restore-repair --esp-dir "$E" 2>&1)
has "window: restore-repair refuses" "$out" "STOPPED: NOT ENOUGH, and no omarchy_linux-aurora.efi to remove"
ok "window: the refusal wrote nothing" "$(sum "$E")" "$before"
out=$($R default aurora --esp-dir "$E" 2>&1); has "window: default aurora stops (no such entry)" "$out" "has no entry Omarchy/linux-aurora"
ok "window: default aurora wrote nothing" "$(sum "$E")" "$before"
out=$($R stage2 r1 --esp-dir "$E" 2>&1); has "window: stage2 r1 works (Stage 2 suspect)" "$out" "Stage 2 is now: r1"
# the manual edit of 4.3 (r3a image suspect only): the default points at r3b by hand
mkesp window; sed -i 's#^default_entry: .*#default_entry: Omarchy/linux-k114s-r3b#' "$E/limine.conf"
out=$($R status --esp-dir "$E" 2>&1)
has "window, default edited to r3b: status reads the r3b entry" "$out" "Omarchy/linux-k114s-r3b -> linux-k114s-r3b (entry 3)"
out=$($R default k114s --esp-dir "$E" 2>&1); ok "window: default k114s puts r3a back" "$(def)" "Omarchy/linux-k114s"
# both suspect: the r3b image comes off first (its entry stays, dangling), then restore-repair has room (about 181 MB)
mkesp window; rm "$E/EFI/Linux/omarchy_linux-k114s-r3b.efi"; cp "$E/limine.conf" "$W/conf.win"
out=$(RF 181000000 restore-repair --check --esp-dir "$E" 2>&1)
has "window, r3b image removed: --check passes" "$out" "restore-repair check passed."
out=$(RF 181000000 restore-repair --esp-dir "$E" 2>&1)
has "window, r3b image removed: restore-repair done" "$out" "Restored the repair entry as entry 1"
ok "it put the bundle's repair image on the ESP" "$(cmp -s "$rimg" "$E/EFI/Linux/omarchy_linux-aurora-k114s.efi"; echo $?)" 0
ok "the menu gains the saved block and default_entry 1; the dangling r3b entry stays" \
  "$(diff "$W/conf.win" "$E/limine.conf" | grep -c '^<') $(def) $(grep -c '//linux-k114s-r3b' "$E/limine.conf")" "1 1 1"
out=$($R status --esp-dir "$E" 2>&1)
has "window, after restore-repair: status reads entry 1, the repair entry (as after P4b's restore)" "$out" "Limine default entry:  1 -> Omarchy K114s repair r1 (trackpad fix B) (entry 1)"
has "window, after restore-repair: the repair entry is back" "$out" "Limine repair entry: yes"


# --- after D9 (docs/r3-display-d5-d9.md): the display Stage 2 configured, r3b.b1 the default, r3a and the fallbacks kept --------
mkesp display; before=$(sum "$E"); gpuf=$B/promotion/boot-ctxr-gpu.bin
out=$(RP status --esp-dir "$E" 2>&1)
has "D9: status names the display Stage 2 (a loader this tool knows)" "$out" "Stage 2 (boot-ctxr):   r3-display (test)"
has "D9: status reads the r3b default as entry 3" "$out" "Omarchy/linux-k114s-r3b -> linux-k114s-r3b (entry 3)"
ok "D9: status wrote nothing" "$(sum "$E")" "$before"
out=$($R status --esp-dir "$E" 2>&1); has "D9: without the test constants the real tool does not know the synthetic loader" "$out" "Stage 2 (boot-ctxr):   unknown"
out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1); has "D9: stage2 r3-gpu rolls the display Stage 2 back" "$out" "Stage 2 is now: r3-gpu"
ok "D9: it wrote the bundle's file over the loader bytes and the tree beside it, byte for byte" \
  "$(cmp -s "$E/m1n1/boot-ctxr.bin" "$gpuf"; echo $?) $(cmp -s "$E/k114s-repair/k114s.dtb" "$B/promotion/k114s.dtb.gpu"; echo $?)" "0 0"
rest() { (cd "$E" && find . -type f ! -name boot-ctxr.bin ! -name k114s.dtb -exec sha256sum {} + | sort -k2 | sha256sum | cut -c1-16); }
a=$(rest); mkesp display; ok "D9: it touched nothing else (limine.conf, the images, promotion/ on the ESP)" "$a" "$(rest)"
RP stage2 r3-gpu --esp-dir "$E" >/dev/null 2>&1; out=$(RP status --esp-dir "$E" 2>&1)
has "D9: after the rollback status reads the installed loader's Stage 2 (the synthetic file is not the real P file)" "$out" "same-loader-other-trees(1)"
out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1); has "D9: r3-gpu on r3-gpu is a no-op write (the proof run in M9 on the real ESP)" "$out" "Stage 2 is now: r3-gpu"
mkesp display; before=$(sum "$E"); out=$($R stage2 r3-gpu --esp-dir "$E" 2>&1)
has "D9: the real hashes do not accept a synthetic promotion file" "$out" "are not the r3-gpu Stage 2 and tree this tool knows (sha256 9825a103"
ok "D9: and that wrote nothing" "$(sum "$E")" "$before"
mkesp display; echo x >> "$B/promotion/boot-ctxr-gpu.bin"; before=$(sum "$E"); out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1)
has "D9: a promotion file that changed one byte stops" "$out" "are not the r3-gpu Stage 2"; ok "D9: and wrote nothing (changed file)" "$(sum "$E")" "$before"
mkesp display; echo x >> "$B/promotion/k114s.dtb.gpu"; before=$(sum "$E"); out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1)
has "D9: a promotion tree that changed one byte stops" "$out" "are not the r3-gpu Stage 2"; ok "D9: and wrote nothing (changed tree)" "$(sum "$E")" "$before"
mkesp display; rm "$B/promotion/boot-ctxr-gpu.bin"; before=$(sum "$E"); out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1)
has "D9: no promotion file: stops and says what to copy" "$out" "has no boot-ctxr-gpu.bin"; has "D9: it names the step" "$out" "docs/r3-display-d5-d9.md M9"
ok "D9: and wrote nothing (no file)" "$(sum "$E")" "$before"
mkesp display; printf 'neither loader nor tree' > "$E/m1n1/boot-ctxr.bin"; before=$(sum "$E"); out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1)
has "D9: a live Stage 2 with no known loader is not replaced" "$out" "the live Stage 2 is not one this bundle knows"; ok "D9: and wrote nothing (unknown live file)" "$(sum "$E")" "$before"
# a rebuilt display file: the pin loader and its U-Boot tail, but another tree
mkesp display; python3 -I -c '
import sys; f = sys.argv[1] + "/m1n1/boot-ctxr.bin"; d = open(f, "rb").read(); i = d.index(b"\xd0\x0d\xfe\xed")
open(f, "wb").write(d[:i] + d[i:].replace(b"bright", b"brighT"))' "$E"
out=$(RP status --esp-dir "$E" 2>&1); has "D9: a rebuilt display file on the pin loader reads as the pin loader with another tree" "$out" "pin-loader-other-trees(1)"
out=$(RP stage2 r3-gpu --esp-dir "$E" 2>&1); has "D9: and can be rolled back too" "$out" "Stage 2 is now: r3-gpu"
mkesp display; out=$(RP stage2 r1 --esp-dir "$E" 2>&1); has "D9: stage2 r1 also rolls the loader back" "$out" "Stage 2 is now: r1"
ok "D9: r1's file replaced the pin loader's" "$(cmp -s "$E/m1n1/boot-ctxr.bin" "$B/payload/boot-ctxr-k114s-r1.bin"; echo $?)" 0
mkesp display; out=$($R default k114s --esp-dir "$E" 2>&1); has "D9: default k114s puts r3a back as the default from macOS" "$out" "Default boot entry changed"; ok "D9: the path is written" "$(def)" "Omarchy/linux-k114s"
mkesp display; before=$(sum "$E"); out=$($R default aurora --esp-dir "$E" 2>&1); has "D9: default aurora stops (its image is off the ESP)" "$out" "has no entry Omarchy/linux-aurora"
ok "D9: and wrote nothing (default aurora)" "$(sum "$E")" "$before"
out=$(RF $WINDOW_FREE restore-repair --check --esp-dir "$E" 2>&1); has "D9: restore-repair --check is short of space with nothing to remove (as in the window)" "$out" "NOT ENOUGH, and no omarchy_linux-aurora.efi to remove"
ok "D9: --check wrote nothing" "$(sum "$E")" "$before"
mkesp display; rm "$E/EFI/Linux/omarchy_linux-k114s-r3b.efi"; out=$(RF 181000000 restore-repair --esp-dir "$E" 2>&1)
has "D9: with the r3b image removed by hand first, restore-repair works" "$out" "Restored the repair entry as entry 1"
ok "D9: restore-repair leaves the display Stage 2 alone (the way back names stage2 r3-gpu first)" "$(RP status --esp-dir "$E" 2>&1 | grep -c 'Stage 2 (boot-ctxr):   r3-display (test)')" 1
# --- the Stage 2 configured since 2026-11-23 (issue #234): Aura b13 (another loader) and the aurora9 U-Boot tail --------------
# A replica ESP holding it: a synthetic loader and tail, the K114s tree. The real hashes are in KNOWN_LOADERS and
# KNOWN_TRAILERS (checked below); the JSON the Linux side keeps on the ESP is what lets the tool read the synthetic ones.
mkb13() { # the ESP of layout $1 with the b13 Stage 2; $W/known.json lists its loader and tail
  mkesp "$1"; python3 -I - "$E" "$W/known.json" <<'PY'
import gzip, hashlib, json, sys
h = lambda b: hashlib.sha256(b).hexdigest(); f = sys.argv[1] + "/m1n1/boot-ctxr.bin"; d = open(f, "rb").read()
i = d.index(b"\xd0\x0d\xfe\xed"); tree = d[i:i + int.from_bytes(d[i + 4:i + 8], "big")]
loader, tail = b"B13LDR", gzip.compress(b"aurora9-uboot", mtime=0)
open(f, "wb").write(loader + tree + tail)
json.dump({"loaders": [{"name": "aura-b13", "bytes": len(loader), "sha256": h(loader)}],
           "trailers": [{"name": "aurora9", "sha256": h(tail)}]}, open(sys.argv[2], "w"))
PY
}
RJ() { # RJ <known.json content or "-"> args...: the tool with the ESP known-loaders.json set to that file
  local j=$1; shift; if [ "$j" != - ]; then cp "$j" "$E/k114s-repair/known-loaders.json"; fi; $R "$@" --esp-dir "$E" 2>&1; }
mkb13 after; before=$(sum "$E")
out=$($R status --esp-dir "$E" 2>&1); has "b13: with no list of loaders the Stage 2 is unknown (the failure of issue 234)" "$out" "Stage 2 (boot-ctxr):   unknown"
has "b13: and status says the ESP has no known-loaders.json" "$out" "known-loaders.json: *absent"
out=$($R stage2 r1 --esp-dir "$E" 2>&1); has "b13: stage2 refuses to replace an unknown Stage 2" "$out" "not one this bundle knows"; ok "b13: and wrote nothing" "$(sum "$E")" "$before"
out=$(RJ "$W/known.json" status); has "b13: with the ESP known-loaders.json status names the loader" "$out" "Stage 2 (boot-ctxr):   aura-b13-loader-other-trees(1)"
has "b13: and counts its entries" "$out" "known-loaders.json: *1 loaders, 1 U-Boot tails"
b13=$(sum "$E"); cp "$E/m1n1/boot-ctxr.bin" "$W/b13.bin"
out=$($R rollback stage2 --esp-dir "$E" 2>&1); has "b13: rollback stage2 works on it" "$out" "Rolled back: m1n1/boot-ctxr.bin"
ok "b13: it put the backed-up Stage 2 back" "$(cmp -s "$E/m1n1/boot-ctxr.bin" "$E/k114s-repair/backup-before-r1/m1n1/boot-ctxr.bin"; echo $?)" 0
cp "$W/b13.bin" "$E/m1n1/boot-ctxr.bin"
out=$($R stage2 r1 --esp-dir "$E" 2>&1); has "b13: stage2 r1 replaces it" "$out" "Stage 2 is now: r1"
ok "b13: with the bundle r1 file" "$(cmp -s "$E/m1n1/boot-ctxr.bin" "$B/payload/boot-ctxr-k114s-r1.bin"; echo $?)" 0
# the digest checks stay: a loader or a tail that is not listed is not known, whatever else is
python3 -I - "$W/known.json" "$W" <<'PY'
import json, sys
k = json.load(open(sys.argv[1])); w = sys.argv[2]
json.dump({"loaders": k["loaders"]}, open(w + "/j-loader-only.json", "w")); json.dump({"trailers": k["trailers"]}, open(w + "/j-tail-only.json", "w"))
k["loaders"][0]["sha256"] = k["loaders"][0]["sha256"][:-1] + ("0" if k["loaders"][0]["sha256"][-1] != "0" else "1"); json.dump(k, open(w + "/j-wrong-hash.json", "w"))
k["loaders"][0]["sha256"] = "not hex"; json.dump(k, open(w + "/j-bad-entry.json", "w"))
open(w + "/j-damaged.json", "w").write("{not json")
PY
mkb13 after
for c in j-loader-only j-tail-only j-wrong-hash j-bad-entry; do mkb13 after; before=$(sum "$E")
  out=$(RJ "$W/$c.json" status); has "b13: $c.json leaves the Stage 2 unknown" "$out" "Stage 2 (boot-ctxr):   unknown"
  out=$($R stage2 r1 --esp-dir "$E" 2>&1); has "b13: $c.json: stage2 stops" "$out" "STOPPED"
  ok "b13: $c.json: the Stage 2 was not replaced" "$(cmp -s "$E/m1n1/boot-ctxr.bin" "$B/payload/boot-ctxr-k114s-r1.bin"; echo $?)" 1; done
mkb13 after; out=$(RJ "$W/j-damaged.json" status); has "b13: a damaged known-loaders.json is ignored, status still runs" "$out" "known-loaders.json: *damaged, ignored"
has "b13: and the Stage 2 stays unknown" "$out" "Stage 2 (boot-ctxr):   unknown"
# a malformed entry beside valid ones is dropped on its own: the valid loader and tail still make the Stage 2 known
python3 -I - "$W/known.json" "$W" <<'PY2'
import json, sys
k = json.load(open(sys.argv[1])); w = sys.argv[2]
k["loaders"].append({"name": "broken"}); k["loaders"].append("not a dict"); k["trailers"].append({"sha256": 5})
json.dump(k, open(w + "/j-mixed.json", "w"))
PY2
mkb13 after; out=$(RJ "$W/j-mixed.json" status); has "b13: a malformed entry beside valid ones keeps the valid ones" "$out" "Stage 2 (boot-ctxr):   aura-b13-loader-other-trees(1)"
has "b13: and counts only the valid entries" "$out" "known-loaders.json: *1 loaders, 1 U-Boot tails"
# the built-in lists are the second source: the same Stage 2 is known without the file when the tool carries a loader and tail
BI() { python3 -I -c '
import json, sys; sys.path.insert(0, sys.argv[1]); import k114s_repair as r
k = json.load(open(sys.argv[2])); r.KNOWN_LOADERS += tuple((e["name"], e["bytes"], e["sha256"]) for e in k["loaders"])
r.KNOWN_TRAILERS += tuple((e["name"], e["sha256"]) for e in k["trailers"])
try: sys.exit(r.main(["k114s-repair"] + sys.argv[3:]))
except r.Stop as stop: print("k114s-repair: STOPPED: %s" % stop); sys.exit(1)' "$B/tools" "$W/known.json" "$@"; }
mkb13 after; out=$(BI status --esp-dir "$E" 2>&1); has "b13: built into the tool, it is known with no file on the ESP" "$out" "Stage 2 (boot-ctxr):   aura-b13-loader-other-trees(1)"
# the tool built-in entries: the b13 and b15 loaders (3,932,160 bytes each), the pin loader and the aurora9 tail
ok "the built-in loaders and U-Boot tails are the pin loader, b13, b15, b18, b21, b21-r69, b21.3, aurora9 and aurora12" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
print(" ".join("%s:%d:%s" % (n, z, d[:8]) for n, z, d in r.KNOWN_LOADERS), " ".join("%s:%s" % (n, d[:8]) for n, d in r.KNOWN_TRAILERS), r.KNOWN_LOADERS[1][2], r.KNOWN_TRAILERS[0][1])')" \
  "pin:4063232:beceb683 aura-b13:3932160:4742dd6a aura-b15:3932160:788277b6 aura-b18:3850240:8bddf13b aura-b21:4161536:8a734aa9 aura-b21-r69:4161536:0c4704ad aura-b21.3:4079616:1529967e aurora9:6ee8bd9f aurora12:25817df4 4742dd6a11884e25c7817616a6a14ace98f82cf292904c58220545e77babe994 6ee8bd9f81e5d409973b6f5cab69d67aa2ff292e0f570e3d97dd69e722b667af"
ok "no built-in loader name collides with the manifest \"installed\" (promoted_payload tests for it)" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r; print(sorted(n for n, _, _ in r.KNOWN_LOADERS).count("installed"))')" 0
# the tool's own constants, and the real files when the build area is here
ok "the tool's r3-gpu hashes are the promoted GPU Stage 2 and tree (docs/r3a-promotion.md P1), and it names the D9 file" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
print(r.PROMOTED_STAGE2["r3-gpu"][2][:8], r.PROMOTED_STAGE2["r3-gpu"][3][:8], r.KNOWN_LOADERS[0][1], r.KNOWN_LOADERS[0][2][:8], r.KNOWN_LOADERS[0][0], sorted(k[:8] for k in r.LOCAL_STAGE2))')" \
  "9825a103 2c870ba9 4063232 beceb683 pin ['26e16231', '5164bb1e', '8c26139f', '90b35137', '9825a103', 'c30439d9', 'f7058caf']"
BR=${K114S_BUILD_ROOT:-$HOME/k114s-build}/integrate; PIN=$BR/release-display-trials/aura-pin/m1n1.bin; D5S2=$BR/release-display-d5/stage2/boot-ctxr-disp-bl.bin
if [ -s "$PIN" ]; then ok "the pin loader's length and hash are those of the built loader file" "$(wc -c < "$PIN" | tr -d ' ') $(sha256sum "$PIN" | cut -c1-64)" \
  "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r; print(r.KNOWN_LOADERS[0][1], r.KNOWN_LOADERS[0][2])')"
else echo "SKIP the pin loader file is not in this build area"; fi
if [ -s "$D5S2" ] && [ -s "$PIN" ]; then
  ok "the real D9 Stage 2 splits at the pin loader's length, one tree, and its tail is the one the manifest's installed loader files carry" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
d = open(sys.argv[1], "rb").read(); m = r.json.load(open(sys.argv[2]))
hit = r.split_known(d, m); print(hit[0], len(hit[2]), r.sha(hit[2][0])[:8], r.sha(hit[3])[:8], r.stage2_state(d, m))' "$D5S2" "$H/../../manifests/payload-r1.json")" \
    "pin 1 5b6b83c8 9d8dc11e r3-display (pin loader + brightness tree, not in this bundle)"
else echo "SKIP the real D9 Stage 2 is not in this build area"; fi

# --- kernel V stopped between the new image and its record (issue #473) -----------------------------------------------
# mkswap: the before layout with the original image back and a real r1 repair as apply leaves it, built by the tool from
# a synthetic PE (.uname, .linux, .initrd) and synthetic kernels, modules and firmware in the bundle.
mkswap() {
  mkesp before; mkdir -p "$E/k114s-repair/r2c"
  python3 -I - "$B" "$E" <<'PY'
import hashlib, json, os, struct, sys
B, E = sys.argv[1:3]; sys.path.insert(0, B + "/tools"); import k114s_repair as r
h = lambda b: hashlib.sha256(b).hexdigest(); w = lambda p, d: open(p, "wb").write(d)
def uki(sections, falign=512, salign=4096):
    head = bytearray(1024); head[:2] = b"MZ"; struct.pack_into("<I", head, 0x3C, 0x40)
    struct.pack_into("<4sHH", head, 0x40, b"PE\0\0", 0xAA64, len(sections)); struct.pack_into("<H", head, 0x54, 0xF0)
    struct.pack_into("<H", head, 0x58, 0x20B); struct.pack_into("<II", head, 0x58 + 32, salign, falign)
    body, va = b"", salign
    for i, (name, data) in enumerate(sections):
        rsize = -(-len(data) // falign) * falign
        struct.pack_into("<8sIIII", head, 0x58 + 0xF0 + 40 * i, name, len(data), va, rsize, len(head) + len(body))
        body += data.ljust(rsize, b"\0"); va += -(-len(data) // salign) * salign
    struct.pack_into("<II", head, 0x58 + 56, va, len(head))
    return bytes(head) + body
w(E + "/" + r.UKI, uki([(b".uname", r.KVER.encode() + b"\0"), (b".linux", b"the original kernel"), (b".initrd", b"initrd")]))
for v in r.VARIANTS:
    w(B + "/payload/" + r.VARIANTS[v][0], b"MZ" + bytes(0x36) + b"ARMd" + b"kernel " + v.encode())
    w(B + "/payload/" + r.VARIANTS[v][1], b"module " + v.encode())
w(B + "/payload/k114s-ftab.bin", b"ftab")
m = json.load(open(B + "/manifest.json")); m["linux"] = {}; m["original_kernel_sha256"] = h(b"the original kernel")
m["payload"] = {n: h(open(B + "/payload/" + n, "rb").read()) for n in os.listdir(B + "/payload")}
json.dump(m, open(B + "/manifest.json", "w"))
image, record = r.build_repair_uki(open(E + "/" + r.UKI, "rb").read(), "r1", m)
w(E + "/" + r.REPAIR_UKI, image)
for name, data in r.linux_files(m, "r1", record).items():
    w(E + "/" + r.LINUX_DIR + "/" + name, data)
title = "/" + r.VARIANTS["r1"][2]
menu = open(E + "/" + r.LIMINE).read().replace(title + "\n", title + "\n  comment: " + r.VARIANTS["r1"][3] + " The original entry is below, unchanged.\n")
w(E + "/" + r.LIMINE, menu.encode()); w(E + "/" + r.APPLIED, json.dumps({"variant": "r1"}).encode())
PY
}
rec=$E/k114s-repair/r2c/repair-uki.txt
mkswap
out=$($R status --esp-dir "$E" 2>&1); has "swap fixture: status reads the r1 repair image" "$out" "repair UKI on ESP:     r1; Limine repair entry: yes"
before=$(sum "$E"); out=$($R kernel r1 --esp-dir "$E" 2>&1)
ok "swap fixture: kernel r1 over a finished r1 says already and writes nothing" "$(grep -c 'already r1' <<< "$out") $(sum "$E")" "1 $before"
out=$(INTERRUPT_KERNEL_RECORD=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
ok "kernel r1a stopped after the image, before the record: the image is r1a, the record and menu r1" \
  "$? $(grep -c '^variant r1$' "$rec") $(grep -c 'trackpad fix B' "$E/limine.conf")" "86 1 1"
out=$($R status --esp-dir "$E" 2>&1); has "the stopped swap's image carries r1a" "$out" "repair UKI on ESP:     r1a"
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair accepts the stopped swap's image as the tool's own r1a build" "$out" "Default boot entry changed"; ok "and makes it the default" "$(def)" 1
out=$($R kernel r1a --esp-dir "$E" 2>&1); has "kernel r1a again finishes the stopped swap" "$out" "Repair kernel is now: r1a"
has "status after the finished swap: r1a" "$out" "repair UKI on ESP:     r1a; Limine repair entry: yes"
ok "the record names r1a and the image as it is" \
  "$(grep -c '^variant r1a$' "$rec") $(grep -c "^uki EFI/Linux/omarchy_linux-aurora-k114s.efi $(wc -c < "$repair") $(sha256sum "$repair" | cut -d' ' -f1)\$" "$rec")" "1 1"
ok "the menu names r1a only, and the default stays" \
  "$(grep -c '^/Omarchy K114s repair r1a (trackpad fix A)$' "$E/limine.conf") $(grep -c 'trackpad fix B' "$E/limine.conf") $(def)" "1 0 1"
ok "the Linux-side files are r1a's and match SHA256SUMS" \
  "$(LC_ALL=C ls "$E/k114s-repair/r2c" | tr '\n' ' ')$(cd "$E/k114s-repair/r2c" && sha256sum -c --quiet SHA256SUMS; echo $?)" "SHA256SUMS hid-magicmouse-r1a.ko repair-uki.txt 0"
ok "APPLIED records r1a once" "$(python3 -c 'import json, sys; a = json.load(open(sys.argv[1])); print(a["variant"], [x["kernel"] for x in a["history"]])' "$E/k114s-repair/applied-r2c.json")" "r1a ['r1a']"
before=$(sum "$E"); out=$($R kernel r1a --esp-dir "$E" 2>&1)
ok "once finished, kernel r1a says already and writes nothing" "$(grep -c 'already r1a' <<< "$out") $(sum "$E")" "1 $before"
out=$($R kernel r1 --esp-dir "$E" 2>&1); has "and kernel r1 swaps back" "$out" "repair UKI on ESP:     r1; Limine repair entry: yes"
mkswap; out=$(INTERRUPT_KERNEL_IMAGE=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
ok "kernel r1a stopped after removing the old image: no image, the menu and record still r1" \
  "$? $(test -e "$repair"; echo $?) $(grep -c '^variant r1$' "$rec") $(grep -c 'trackpad fix B' "$E/limine.conf")" "86 1 1 1"
before=$(sum "$E"); out=$($R default repair --esp-dir "$E" 2>&1)
ok "there default repair refuses the missing image and writes nothing" "$(grep -c 'is not on the ESP, so the repair entry cannot start' <<< "$out") $(sum "$E")" "1 $before"
out=$($R kernel r1a --esp-dir "$E" 2>&1); has "and kernel r1a finishes the swap" "$out" "repair UKI on ESP:     r1a; Limine repair entry: yes"
ok "the record, menu and Linux-side files are then r1a's, with no staged copies left" \
  "$(grep -c '^variant r1a$' "$rec") $(grep -c 'trackpad fix B' "$E/limine.conf") $(find "$E" -name '*.k114s-new' | wc -l) $(cd "$E/k114s-repair/r2c" && sha256sum -c --quiet SHA256SUMS; echo $?)" "1 0 0 0"
out=$($R default repair --esp-dir "$E" 2>&1); has "and default repair then works" "$out" "Default boot entry changed"
mkswap; out=$(INTERRUPT_KERNEL_RECORD=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
printf 'x' >> "$repair"; before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
ok "default repair still refuses a changed image that is no known build" "$(grep -c "does not match the ESP's record" <<< "$out") $(sum "$E")" "1 $before"
out=$($R kernel r1a --esp-dir "$E" 2>&1)
ok "kernel r1a does not finish a swap over a changed image, and says why" "$(grep -c "not this bundle's build of it" <<< "$out") $(sum "$E")" "1 $before"
for bad in "printf x >> $B/payload/k114s-ftab.bin" "printf 'not a PE' > $E/EFI/Linux/omarchy_linux-aurora.efi"; do
  mkswap; out=$(INTERRUPT_KERNEL_RECORD=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1); eval "$bad"; before=$(sum "$E")
  out=$($R default repair --esp-dir "$E" 2>&1)
  ok "default repair refuses with the record message when no known build can be made ($bad)" \
    "$(grep -c "does not match the ESP's record.*; nothing written" <<< "$out") $(grep -c Traceback <<< "$out") $(sum "$E")" "1 0 $before"
  [[ $bad != *ftab* ]] || has "the refusal over a bad bundle payload names it" "$out" "does not match the ESP's record (no build of this bundle to check it against: bundle file payload/k114s-ftab.bin does not match manifest.json); nothing written"
done

# --- kernel V on a tight ESP (issue #478): the threshold computed as the tool does, from its own helpers -------------
# swapfree V: "threshold staged image old" for  kernel V  on $E in 4 KiB clusters, as RF fakes them. The tool refuses
# below the threshold; at it, RF's replica (which refuses any write it has no room for) must let the whole swap through.
swapfree() { python3 -I - "$B" "$E" "$1" <<'PY'
import json, sys, time
B, E, v = sys.argv[1:4]; sys.path.insert(0, B + "/tools"); import k114s_repair as r
esp, m, C = r.Esp(E).open(), r.manifest(), 4096
uki, record = r.build_repair_uki(esp.get(r.UKI), v, m)
writes = [(r.LINUX_DIR + "/" + n, len(d)) for n, d in r.linux_files(m, v, record).items()]
lines = esp.get(r.LIMINE).decode().split("\n"); at = next(i for i, l in enumerate(lines) if l in r.REPAIR_TITLES)
lines[at:at + 2] = ["/" + r.VARIANTS[v][2], "  comment: " + r.VARIANTS[v][3] + " The original entry is below, unchanged."]
writes.append((r.LIMINE, len("\n".join(lines).encode())))
applied = json.loads(esp.get(r.APPLIED))
if applied.get("variant") != v:
    applied["variant"] = v; applied.setdefault("history", []).append({"kernel": v, "at": time.strftime("%Y-%m-%dT%H:%M:%S%z")})
    writes.append((r.APPLIED, len(json.dumps(applied, indent=1).encode())))
staged = sum(esp.write_space(rel, size, C) for rel, size in writes)
old = r.clusters(len(esp.get(r.REPAIR_UKI)), C) if esp.has(r.REPAIR_UKI) else 0
image = esp.write_space(r.REPAIR_UKI, len(uki), C) if r.repair_variant(esp, m) != v else 0
print(max(staged, staged + image - old) + r.RESERVE, staged, image, old)
PY
}
NOSPACE='not enough free space on the ESP to swap the repair kernel; nothing written'
staged_left() { find "$E" -name '*.k114s-new' | wc -l | tr -d ' '; }
variant_applied() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["variant"])' "$E/k114s-repair/applied-r2c.json"; }
linux_side() { echo "$(LC_ALL=C ls "$E/k114s-repair/r2c" | tr '\n' ' ')$(cd "$E/k114s-repair/r2c" && sha256sum -c --quiet SHA256SUMS; echo $?)"; }
tight() { # $1: label. Below the threshold refuses with nothing written; at it, the swap completes with nothing staged left
  local before; before=$(sum "$E")
  out=$(RF "$((T - 4096))" kernel r1a --esp-dir "$E" 2>&1)
  ok "$1: one cluster below the threshold kernel r1a refuses and writes nothing" "$(grep -c "$NOSPACE" <<< "$out") $(sum "$E")" "1 $before"
  out=$(RF "$T" kernel r1a --esp-dir "$E" 2>&1)
  ok "$1: at the threshold kernel r1a completes, nothing staged left" "$(grep -c 'Repair kernel is now: r1a' <<< "$out") $(staged_left)" "1 0"
}
mkswap; read -r T staged image old <<< "$(swapfree r1a)"
ok "tight ESP, fresh swap: five files to stage, one cluster each" "$staged" 20480
tight "tight ESP, fresh swap"
mkswap; out=$(INTERRUPT_KERNEL_RECORD=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1); read -r T staged image old <<< "$(swapfree r1a)"
ok "tight ESP, rerun after a stop before the record: the five stale copies cover every file, and the image is written" \
  "$(staged_left) $staged $image $T" "5 0 0 $REPAIR_RESERVE"
tight "tight ESP, rerun after a stop before the record"
mkswap; out=$(INTERRUPT_KERNEL_IMAGE=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1); read -r T staged image old <<< "$(swapfree r1a)"
ok "tight ESP, rerun after a stop with no image: only the new image needs room, and no old one is reclaimed" \
  "$(staged_left) $staged $old $((T - image))" "5 0 0 $REPAIR_RESERVE"
tight "tight ESP, rerun after a stop with no image"

# --- kernel V refuses an original image that is not the one the repair is built from (issue #480) ---------------------
other_original() { # $1 $2: text in the original image and its replacement (no longer); $3: the refusal
  local before
  mkswap; rm "$repair"
  python3 -I -c 'import sys; path, old, new = sys.argv[1:4]; d = open(path, "rb").read(); assert d.count(old.encode()) == 1 and len(new) <= len(old)
open(path, "wb").write(d.replace(old.encode(), new.encode().ljust(len(old), b"\0")))' "$E/EFI/Linux/omarchy_linux-aurora.efi" "$1" "$2"
  before=$(sum "$E"); out=$($R kernel r1a --esp-dir "$E" 2>&1)
  ok "with no repair image and another original image ($2), kernel r1a refuses and writes nothing" \
    "$(grep -c "$3; nothing written" <<< "$out") $(sum "$E")" "1 $before"
}
other_original 7.3.0-17.v272-4-ARCH 7.9.9-99-NEWER "the installed kernel is 7.9.9-99-NEWER, not 7.3.0-17.v272-4-ARCH: this repair is built for that exact kernel"
other_original "the original kernel" "a rebuilt kernel!" "the installed UKI does not carry the original v272-4 kernel image"
mkswap; python3 -I -c 'import sys; p = sys.argv[1]; d = open(p, "rb").read(); open(p, "wb").write(d.replace(b"7.3.0-17.v272-4-ARCH", b"7.9.9-99-NEWER".ljust(20, b"\0")))' "$E/EFI/Linux/omarchy_linux-aurora.efi"
before=$(sum "$E"); out=$($R kernel r1a --esp-dir "$E" 2>&1)
ok "with the r1 image in place, a swap over a NEWER original image refuses too" "$(grep -c 'is 7.9.9-99-NEWER, not .*; nothing written' <<< "$out") $(sum "$E")" "1 $before"
out=$($R kernel r1 --esp-dir "$E" 2>&1)
ok "but kernel r1 on that consistent r1 ESP still says already and writes nothing" "$(grep -c 'already r1$' <<< "$out") $(sum "$E")" "1 $before"

# --- same-variant kernel V: already on a consistent ESP whatever the bundle's Linux-side files are now -----------------
mkswap; before=$(sum "$E"); mkdir -p "$B/linux"; printf 'a later bundle file' > "$B/linux/extra.txt"
python3 -I -c 'import hashlib, json, sys; p = sys.argv[1]; m = json.load(open(p)); m["linux"] = {"extra.txt": hashlib.sha256(b"a later bundle file").hexdigest()}; json.dump(m, open(p, "w"))' "$B/manifest.json"
printf 'stale' > "$E/k114s-repair/r2c/hid-magicmouse-r1a.ko.k114s-new"; printf 'stale' > "$E/k114s-repair/applied-r2c.json.k114s-new"
out=$($R kernel r1 --esp-dir "$E" 2>&1)
ok "kernel r1 on a consistent r1 ESP says already though the bundle has another Linux-side file" "$(grep -c 'already r1$' <<< "$out")" 1
ok "and removes the stale staged copies an interrupted swap left, nothing else" \
  "$(staged_left) $(grep -c 'removed the stale staged copy' <<< "$out") $(sum "$E")" "0 2 $before"
rm -r "$B/linux"

# --- back to the old variant after a stopped swap, and stops after the record is published (issue #478) --------------
for stop in INTERRUPT_KERNEL_RECORD INTERRUPT_KERNEL_IMAGE; do
  mkswap; out=$(export "$stop=1"; RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
  out=$($R kernel r1 --esp-dir "$E" 2>&1)
  ok "kernel r1 after a stopped r1a swap ($stop): r1 everywhere, no staged copy left, the sums match" \
    "$(grep -c 'repair UKI on ESP:     r1; Limine repair entry: yes' <<< "$out") $(grep -c '^variant r1$' "$rec") $(grep -c 'trackpad fix B' "$E/limine.conf") $(variant_applied) $(staged_left) $(linux_side)" \
    "1 1 1 r1 0 SHA256SUMS hid-magicmouse-r1.ko repair-uki.txt 0"
done
for name in hid-magicmouse-r1a.ko limine.conf applied-r2c.json; do
  mkswap; out=$(INTERRUPT_KERNEL_PUBLISH=$name RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
  ok "kernel r1a stopped after the record, before $name: the record names r1a" "$? $(grep -c '^variant r1a$' "$rec")" "86 1"
  out=$($R default repair --esp-dir "$E" 2>&1); has "there default repair accepts the image by the record (before $name)" "$out" "Default boot entry changed"
  out=$($R kernel r1a --esp-dir "$E" 2>&1)
  ok "and kernel r1a finishes the swap (before $name), not 'already'" \
    "$(grep -c 'Repair kernel is now: r1a' <<< "$out") $(grep -c 'trackpad fix B' "$E/limine.conf") $(variant_applied) $(staged_left) $(linux_side)" \
    "1 0 r1a 0 SHA256SUMS hid-magicmouse-r1a.ko repair-uki.txt 0"
done

# --- a repair image cut short in its PE header, with a stale record: clean refusals, no traceback ---------------------
mkswap; out=$(INTERRUPT_KERNEL_RECORD=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
python3 -I -c 'import sys; open(sys.argv[1], "r+b").truncate(48)' "$repair"; before=$(sum "$E")
out=$($R default repair --esp-dir "$E" 2>&1)
ok "default repair refuses a truncated repair image by the record, writing nothing" \
  "$(grep -c "does not match the ESP's record; nothing written" <<< "$out") $(grep -c Traceback <<< "$out") $(sum "$E")" "1 0 $before"
for c in status "kernel r1a"; do
  out=$($R $c --esp-dir "$E" 2>&1); ok "'$c' over the truncated image: no traceback, nothing written" "$(grep -c Traceback <<< "$out") $(sum "$E")" "0 $before"
done

# --- the refusals a stopped swap can meet name  kernel <variant>  ----------------------------------------------------
mkswap; out=$(INTERRUPT_KERNEL_IMAGE=1 RF 1000000000 kernel r1a --esp-dir "$E" 2>&1)
out=$($R default repair --esp-dir "$E" 2>&1)
has "default repair over the missing image names kernel <variant>" "$out" "Run  kernel <variant>  again if a swap was interrupted, or use  restore-repair"
mkswap; out=$(INTERRUPT_KERNEL_PUBLISH=hid-magicmouse-r1a.ko RF 1000000000 kernel r1a --esp-dir "$E" 2>&1); before=$(sum "$E")
out=$($R restore-repair --esp-dir "$E" 2>&1)
ok "restore-repair with a bundle image the r1a record does not name says to rerun kernel <variant>, writing nothing" \
  "$(grep -c "is not the repair image the ESP's record names.*If a  kernel <variant>  swap was interrupted, run it again instead" <<< "$out") $(sum "$E")" "1 $before"

# --- promoted ESP with offloaded vendorfw/firmware.tar (absent from ESP, firmware.cpio + manifest.txt kept) ------------
mkesp window
rm -- "$E/vendorfw/firmware.tar" </dev/null
before=$(sum "$E")
out=$($R status --esp-dir "$E" 2>&1)
ok "offloaded tar on promoted ESP: status succeeds" "$?" 0
has "offloaded tar on promoted ESP: reports offloaded status" "$out" "offloaded to Linux root"
ok "offloaded tar on promoted ESP: status writes nothing" "$(sum "$E")" "$before"
out=$($R stage2 r1 --esp-dir "$E" 2>&1)
ok "offloaded tar on promoted ESP: stage2 succeeds" "$? $(grep -c 'STOPPED' <<< "$out")" "0 0"
out=$($R default k114s --esp-dir "$E" 2>&1)
ok "offloaded tar on promoted ESP: default k114s succeeds" "$? $(grep -c 'STOPPED' <<< "$out")" "0 0"
mkesp window
rm -- "$E/vendorfw/firmware.tar" "$E/vendorfw/firmware.cpio" </dev/null
out=$($R status --esp-dir "$E" 2>&1)
ok "missing firmware.cpio on promoted ESP still stops" "$? $(grep -c 'the ESP has no vendorfw/firmware.cpio' <<< "$out")" "1 1"
# Pre-promotion original ESP without repair/promoted/configured markers still requires firmware.tar (matches test-macos-tool E7).
mkesp before
rm -- "$E/vendorfw/firmware.tar" "$E/EFI/Linux/omarchy_linux-k114s.efi" "$E/EFI/Linux/omarchy_linux-aurora-k114s.efi" </dev/null
printf 'original kernel stand-in' > "$E/EFI/Linux/omarchy_linux-aurora.efi"
out=$($R status --esp-dir "$E" 2>&1)
ok "pre-promotion ESP missing firmware.tar still stops" "$? $(grep -c 'the ESP has no vendorfw/firmware.tar' <<< "$out")" "1 1"

# --- the tool the Mac has before this change (911d43e9, commit 364598e) does not find the promoted ESP ----------------
if O=$(git -C "$H" show 364598e:macos/tools/k114s_repair.py 2>/dev/null); then
  mkesp after; printf '%s\n' "$O" > "$B/tools/k114s_repair.py"; before=$(sum "$E")
  for c in status "stage2 r1" "default repair"; do out=$($R $c --esp-dir "$E" 2>&1); has "OLD tool '$c' stops on the promoted ESP" "$out" "STOPPED"; done
  ok "the old tool wrote nothing" "$(sum "$E")" "$before"
else echo "SKIP old-tool case (commit 364598e not in this clone)"; fi
echo "macOS tool (promoted ESP) tests: $pass passed, $fail failed"; [ "$fail" = 0 ]
