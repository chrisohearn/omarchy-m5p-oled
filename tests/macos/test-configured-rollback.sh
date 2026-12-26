#!/bin/bash
# The macOS way back to the configured Stage 2 set (docs/macos-repair.md): `rollback stage2` and `rollback configured` put back
# k114s-repair/configured/{boot-ctxr.bin,k114s.dtb} when the pair is one the tool lists (CONFIGURED_SETS) and the Stage 2 is
# exactly <listed loader> <that tree> <listed U-Boot tail>, and spend an armed aura-try first. With that folder present,
# rollback stage2 never falls back to the pre-r1 backup. A whole spare takes priority over that backup too.
# A synthetic bundle and ESP in the promoted layout (two K114s UKIs, no repair entry): no payload, no Apple files, no root.
# The tool's real pins are checked for consistency only; the synthetic set is injected through a wrapper.
#   usage: test-configured-rollback.sh
set -u
H=$(cd "$(dirname "$0")" && pwd); W=$(mktemp -d "${TMPDIR:-/tmp}/k114s-configured-test.XXXXXX") || exit 1; trap 'rm -rf -- "$W"' EXIT
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
has() { if printf '%s' "$2" | grep -q -- "$3"; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: lacks [$3]: $(printf '%s' "$2" | tail -3)"; fi; }
lacks() { if printf '%s' "$2" | grep -q -- "$3"; then fail=$((fail+1)); echo "FAIL $1: has [$3]"; else pass=$((pass+1)); echo "PASS $1"; fi; }
sum() { (cd "$1" && find . -type f -exec sha256sum {} + | sort -k2 | sha256sum | cut -c1-16); }
B=$W/bundle; E=$W/esp; C=$W/consts.json
mkdir -p "$B/tools"
cp "$H"/../../macos/tools/k114s_repair.py "$H"/../../macos/tools/k114s_esp_tool.py "$B/tools/"
# Run the tool with the synthetic loaders, tails and sets added (and, with TEST_FREE, a fixed free-space reading).
cat > "$W/run.py" <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[1])
import k114s_repair as r
c = json.load(open(sys.argv[2]))
r.KNOWN_LOADERS = r.KNOWN_LOADERS + tuple(tuple(x) for x in c["loaders"])
r.KNOWN_TRAILERS = r.KNOWN_TRAILERS + tuple(tuple(x) for x in c["trailers"])
r.CONFIGURED_SETS = tuple(tuple(x) for x in c["sets"])
if os.environ.get("TEST_FREE"):
    r.Esp.free = lambda self: int(os.environ["TEST_FREE"])
try:
    sys.exit(r.main(["k114s_repair.py"] + sys.argv[3:]))
except r.Stop as stop:
    print("k114s-repair: STOPPED: %s" % stop)
    sys.exit(1)
PY
R() { python3 -I "$W/run.py" "$B/tools" "$C" "$@" --esp-dir "$E" 2>&1; }

mkesp() { # $1: set (a good configured set) | damaged | unlisted | mismatch | none
  rm -rf -- "$E"; mkdir -p "$E/EFI/Linux" "$E/m1n1" "$E/vendorfw" "$E/k114s-repair/backup-before-r1/m1n1"
  python3 -I - "$B" "$E" "$C" "$1" <<'PY'
import gzip, hashlib, io, json, os, struct, sys, tarfile
B, E, C, layout = sys.argv[1:5]; h = lambda b: hashlib.sha256(b).hexdigest()
w = lambda p, d: (os.makedirs(os.path.dirname(p), exist_ok=True), open(p, "wb").write(d))
def fdt(tag):
    strs = b"compatible\0tag\0"; val = b"apple,k114s\0apple,t6050\0"
    st = struct.pack(">II", 1, 0) + struct.pack(">III", 3, len(val), 0) + val + b"\0" * (-len(val) % 4)
    st += struct.pack(">III", 3, len(tag), 11) + tag + b"\0" * (-len(tag) % 4) + struct.pack(">II", 2, 9)
    off = 40 + 16; total = off + len(st) + len(strs)
    return struct.pack(">10I", 0xd00dfeed, total, off, off + len(st), 40, 17, 16, 0, len(strs), len(st)) + b"\0" * 16 + st + strs
# the bundle's own loader and tail (manifest "installed"/"bundle"), the pre-r1 trial1 file
prefix, trailer = b"AURA", gzip.compress(b"u-boot", mtime=0)
d_trial1 = fdt(b"trial1"); trial1 = prefix + d_trial1 + trailer
os.makedirs(B + "/payload", exist_ok=True)
w(B + "/payload/boot-ctxr-k114s-trial1.bin", trial1); w(B + "/payload/t6050-k114s-trial1.dtb", d_trial1)
payload = {n: h(open(B + "/payload/" + n, "rb").read()) for n in os.listdir(B + "/payload")}
json.dump({"stage2_sha256": {"trial1": h(trial1), "image-combined": h(b"image-combined")}, "payload": payload,
           "original_kernel_sha256": "x", "aura_prefix_bytes": 4, "aura_prefix_sha256": h(prefix),
           "uboot_trailer_sha256": h(trailer)}, open(B + "/manifest.json", "w"))
# today's configured set: loader "B18LOADER" + tree "stageb" + tail "u-boot-12"; the trial: loader "B21LOADER!" + tree "r3p"
b18, b21, tail12 = b"B18LOADER", b"B21LOADER!", gzip.compress(b"u-boot-12", mtime=0)
d_stageb, d_r3p = fdt(b"stageb"), fdt(b"r3p")
configured, trial = b18 + d_stageb + tail12, b21 + d_r3p + tail12
sets = [["test-set", h(configured), h(d_stageb), "test-b18", "test-tail12"]]
if layout == "mismatch":   # a listed pair whose Stage 2 carries another tree than the listed one
    configured = b18 + d_r3p + tail12; sets = [["test-set", h(configured), h(d_stageb), "test-b18", "test-tail12"]]
json.dump({"loaders": [["test-b18", len(b18), h(b18)], ["test-b21", len(b21), h(b21)]], "trailers": [["test-tail12", h(tail12)]],
           "sets": sets, "b18": h(b18), "configured": h(b18 + d_stageb + tail12), "stageb": h(d_stageb), "trial": h(trial),
           "r3p": h(d_r3p), "trial1": h(trial1), "trial1_tree": h(d_trial1)}, open(C, "w"))
# live: the trial file is the configured Stage 2 (a promotion that failed), its tree pinned, the image's boot.bin
w(E + "/m1n1/boot-ctxr.bin", trial); w(E + "/k114s-repair/k114s.dtb", d_r3p); w(E + "/m1n1/boot.bin", b"image-combined")
w(E + "/m1n1/boot-ctxr-b21-trial.bin", trial)
w(E + "/aura-try", b"armed\nm1n1/boot-ctxr-b21-trial.bin\n")
if layout != "none":
    d = E + "/k114s-repair/configured"
    w(d + "/boot-ctxr.bin", configured + (b"x" if layout == "damaged" else b""))
    w(d + "/k114s.dtb", fdt(b"other") if layout == "unlisted" else d_stageb)
for name in ("omarchy_linux-k114s.efi", "omarchy_linux-k114s-r3b.efi"):
    w(E + "/EFI/Linux/" + name, name.encode())
tf = io.BytesIO(); t = tarfile.open(fileobj=tf, mode="w"); i = tarfile.TarInfo("apple/tpmtfw-k114s.bin"); i.size = 3
t.addfile(i, io.BytesIO(b"abc")); t.close()
w(E + "/vendorfw/firmware.tar", tf.getvalue()); w(E + "/vendorfw/firmware.cpio", b"cpio"); w(E + "/vendorfw/manifest.txt", b"m")
k, r = hashlib.blake2b(b"omarchy_linux-k114s.efi").hexdigest(), hashlib.blake2b(b"omarchy_linux-k114s-r3b.efi").hexdigest()
w(E + "/limine.conf", ("timeout: 5\ndefault_entry: Omarchy/linux-k114s-r3b\n/+Omarchy\ncomment: Omarchy\n"
                       "  //linux-k114s\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-k114s.efi#%s\n"
                       "  //linux-k114s-r3b\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-k114s-r3b.efi#%s\n" % (k, r)).encode())
bk = E + "/k114s-repair/backup-before-r1"
w(bk + "/m1n1/boot-ctxr.bin", trial1); w(bk + "/limine.conf", b"default_entry: 2\n/Omarchy\n  //linux-aurora\n")
json.dump({"files": {"m1n1/boot-ctxr.bin": h(trial1), "limine.conf": h(open(bk + "/limine.conf", "rb").read())}},
          open(bk + "/backup.json", "w"))
PY
}
k() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$C" "$1"; }
h() { sha256sum "$1" | cut -c1-64; }

# --- the tool's real pins are consistent with each other ------------------------------------------------------------
ok "the real configured set names a listed loader and tail, and its sizes add up to the configured Stage 2" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
name, s2, tree, loader, tail = r.CONFIGURED_SETS[0]
l = [x for x in r.KNOWN_LOADERS if x[0] == loader][0]; t = [x for x in r.KNOWN_TRAILERS if x[0] == tail][0]
print(name, s2[:8], tree[:8], l[1], l[2][:8], t[1][:8], l[1] + 250918 + 400969)')" "stage-b-20261209 26e16231 d7602874 3850240 8bddf13b 25817df4 4502127"
ok "the configured Stage 2 is named in status by its hash" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
print(r.LOCAL_STAGE2["26e16231569dc6e615d6fc29ae077938118d0dbe568f8eb4a4ca7db8831d1d27"].split()[0])')" "stage-b-20261209"

ok "the b21 configured set (2026-12-15) and the b21.r69 loader are listed, and status names the b21 Stage 2" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
name, s2, tree, loader, tail = r.CONFIGURED_SETS[1]
l = [x for x in r.KNOWN_LOADERS if x[0] == loader][0]; n = [x for x in r.KNOWN_LOADERS if x[0] == "aura-b21-r69"][0]
print(name, s2[:8], tree[:8], loader, tail, n[1], n[2][:8], r.LOCAL_STAGE2[s2].split()[0], r.LOCAL_STAGE2["f7058caf211aa29949a3b2d40d24e73b96f6131648e8a0a1d8dbcce162456b0a"].split()[0])')" "stage-b-b21-20261215 c30439d9 4a481d02 aura-b21 aurora12 4161536 0c4704ad stage-b-b21-20261215 aura-b21-r69"
ok "the signed aura b21.3 loader is listed, and status names its Stage 2" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
n = [x for x in r.KNOWN_LOADERS if x[0] == "aura-b21.3"][0]
print(n[1], n[2][:8], r.LOCAL_STAGE2["8c26139f1d9e85ab38e2dadf04fcf1a0f698b38e3cc62d804683d11c2259b4cd"].split()[0])')" "4079616 1529967e stage-b-b21.3-20261218"
ok "the b21.3 configured set (2026-12-18) is listed with its loader, tree and tail, and its sizes add up" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
name, s2, tree, loader, tail = r.CONFIGURED_SETS[2]
l = [x for x in r.KNOWN_LOADERS if x[0] == loader][0]
print(name, s2[:8], tree[:8], loader, tail, l[1] + 254801 + 400969, len(r.CONFIGURED_SETS))')" "stage-b-b21.3-20261218 8c26139f aa4590f3 aura-b21.3 aurora12 4735386 4"
ok "the b23.3 configured set (2026-12-24) is listed with its loader, tree and tail, and its sizes add up" "$(cd "$B/tools" && python3 -I -c 'import sys; sys.path.insert(0, "."); import k114s_repair as r
name, s2, tree, loader, tail = r.CONFIGURED_SETS[3]
l = [x for x in r.KNOWN_LOADERS if x[0] == loader][0]
print(name, s2[:8], tree[:8], loader, tail, l[1], l[2][:8], l[1] + 254801 + 400969, r.LOCAL_STAGE2[s2].split()[0])')" "stage-b-b23.3-20261224 95dab5ac aa4590f3 aura-b23.3 aurora12 4177920 2dcf7e23 4833690 stage-b-b23.3-20261224"
ok "the Stage 2, tree and loader in use match the full hashes in pins/sources.json" "$(python3 -I -c 'import json, sys
sys.path.insert(0, sys.argv[1]); import k114s_repair as r
use = json.load(open(sys.argv[2]))["in_use"]
loaders = {name: sha for name, size, sha in r.KNOWN_LOADERS}
for name, stage2, tree, loader, tail in r.CONFIGURED_SETS:
    if (stage2, tree, loaders[loader]) == (use["loader"]["stage2_sha256"], use["device_tree"]["sha256"], use["loader"]["override_sha256"]):
        print(name, tail, r.LOCAL_STAGE2[stage2].split()[0])' \
  "$B/tools" "$H/../../pins/sources.json")" "stage-b-b23.3-20261224 aurora12 stage-b-b23.3-20261224"

# --- a failed promotion, aura-try armed: rollback stage2 restores the configured set, not pre-r1 ---------------------
mkesp set
out=$(R status); has "status reads the live trial-loader Stage 2 as a known loader" "$out" "test-b21-loader-other-trees(1)"
out=$(R rollback stage2)
has "rollback stage2 names the configured set" "$out" "Rolled back to the configured Stage 2 set test-set"
has "rollback stage2 spends aura-try first" "$out" "aura-try (spent)"
ok "rollback stage2 writes the configured Stage 2" "$(h "$E/m1n1/boot-ctxr.bin")" "$(k configured)"
ok "rollback stage2 writes the configured pinned tree" "$(h "$E/k114s-repair/k114s.dtb")" "$(k stageb)"
ok "aura-try is spent and keeps its path line" "$(cat "$E/aura-try")" "$(printf 'spent\nm1n1/boot-ctxr-b21-trial.bin')"
has "status reads the restored file as the configured set's loader" "$out" "test-b18-loader-other-trees(1)"
has "it says which loader and tree Linux needs before a package may rebuild Stage 2" "$(tr '\n' ' ' <<< "$out")" \
  "docs/macos-repair.md.*m1n1-ctxr.bin.*: test-b18, sha256 $(k b18 | cut -c1-8).*omarchy-k114s/k114s.dtb.*: sha256 $(k stageb | cut -c1-8)"
ok "the trial file itself is left alone" "$(h "$E/m1n1/boot-ctxr-b21-trial.bin")" "$(k trial)"
before=$(sum "$E"); out=$(R rollback configured)
has "a second run finds everything in place" "$out" "already in place, nothing written"; ok "and writes nothing" "$(sum "$E")" "$before"

# --- rollback configured on the same layout; an armed marker is spent even when the files already match -------------
mkesp set; out=$(R rollback configured); has "rollback configured restores" "$out" "Rolled back to the configured Stage 2 set test-set"
printf 'armed\nm1n1/boot-ctxr-b21-trial.bin\n' > "$E/aura-try"; out=$(R rollback configured)
has "an armed marker is spent even when the files already match" "$out" "aura-try (spent)"
ok "aura-try reads spent" "$(sed -n 1p "$E/aura-try")" spent

# --- refusals write nothing and never fall back to pre-r1 ------------------------------------------------------------
for layout in damaged unlisted mismatch; do
  mkesp $layout; before=$(sum "$E")
  for c in "rollback stage2" "rollback configured"; do
    out=$(R $c); has "$layout: '$c' stops" "$out" "STOPPED"; ok "$layout: '$c' writes nothing" "$(sum "$E")" "$before"
  done
  has "$layout: rollback stage2 says it never falls back to pre-r1" "$(R rollback stage2)" "never falls back to the pre-r1 backup"
  ok "$layout: aura-try stays as it was (nothing written)" "$(sed -n 1p "$E/aura-try")" armed
done
mkesp damaged; has "damaged: the reason is the unlisted pair" "$(R rollback configured)" "a pair this tool does not list"
mkesp mismatch; has "mismatch: a listed pair whose Stage 2 carries another tree is refused" "$(R rollback configured)" "is not the test-set set this tool knows"

# --- a renewal of the set that was cut short: the copy of the set before it (configured.prev/) is the way back ----------
prev() { mkesp set; cp -r "$E/k114s-repair/configured" "$E/k114s-repair/configured.prev"; (cd "$E/k114s-repair/configured" && eval "$1"); }
for damage in "cp ../../m1n1/boot-ctxr-b21-trial.bin boot-ctxr.bin" "cp ../k114s.dtb k114s.dtb" "rm k114s.dtb" "rm boot-ctxr.bin" ": > k114s.dtb" "rm -r ../configured"; do
  for c in "rollback stage2" "rollback configured"; do
    prev "$damage"; out=$(R status)
    has "'$damage': status names the copy, and the problem" "$out" "rescue set:            test-set, the PREVIOUS set, from k114s-repair/configured.prev/ (rollback stage2 restores it). PROBLEM: k114s-repair/configured/ "
    out=$(R $c); ok "'$damage': '$c' restores the copy and spends aura-try" \
      "$? $(h "$E/m1n1/boot-ctxr.bin") $(h "$E/k114s-repair/k114s.dtb") $(sed -n 1p "$E/aura-try")" "0 $(k configured) $(k stageb) spent"
  done
done
prev "rm k114s.dtb"; rm -- "$E/m1n1/boot-ctxr.bin" "$E/m1n1/boot.bin" "$E/k114s-repair/backup-before-r1/backup.json"
out=$(R rollback stage2); ok "the copy also identifies a partition without its Stage 2 and boot.bin" "$? $(h "$E/m1n1/boot-ctxr.bin")" "0 $(k configured)"
prev "rm k114s.dtb"; echo x >> "$E/k114s-repair/configured.prev/k114s.dtb"; before=$(sum "$E")
for c in "rollback stage2" "rollback configured"; do
  out=$(R $c); ok "with neither pair whole '$c' stops and writes nothing" "$? $(grep -c 'STOPPED: .*configured/ is incomplete.*Nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
done
prev ":"; echo x >> "$E/k114s-repair/configured.prev/k114s.dtb"; out=$(R status)
has "a damaged copy does not matter while the set itself is whole" "$out" "rescue set:            test-set (rollback stage2 restores it)"

# --- low space refuses before writing --------------------------------------------------------------------------------
mkesp set; before=$(sum "$E"); out=$(TEST_FREE=1000 R rollback configured)
has "low space stops" "$out" "Nothing written"; ok "low space writes nothing" "$(sum "$E")" "$before"
out=$(TEST_FREE=1500000 R rollback configured); rc=$?
ok "1.5 MB free is enough for these two small files" "$rc $(h "$E/m1n1/boot-ctxr.bin")" "0 $(k configured)"

# --- without the folder: rollback configured stops, rollback stage2 keeps its old (pre-r1) behaviour ----------------
mkesp none; before=$(sum "$E"); out=$(R rollback configured)
has "no folder: rollback configured stops" "$out" "absent"; ok "no folder: nothing written" "$(sum "$E")" "$before"
out=$(R rollback stage2); has "no folder: rollback stage2 still restores the pre-r1 backup" "$out" "Rolled back: m1n1/boot-ctxr.bin"
ok "no folder: that is trial1" "$(h "$E/m1n1/boot-ctxr.bin")" "$(k trial1)"

# --- a missing live Stage 2 with only the configured set (no pre-r1 backup) is still found and restored -------------
mkesp set; rm -- "$E/m1n1/boot-ctxr.bin" "$E/k114s-repair/backup-before-r1/backup.json"
out=$(R status); has "status alone does not accept an ESP without its Stage 2" "$out" "not an Omarchy ESP"
out=$(R rollback stage2); has "rollback stage2 finds the ESP by the verified configured set" "$out" "Rolled back to the configured Stage 2 set test-set"
ok "and writes the configured Stage 2" "$(h "$E/m1n1/boot-ctxr.bin")" "$(k configured)"
mkesp damaged; rm -- "$E/m1n1/boot-ctxr.bin" "$E/k114s-repair/backup-before-r1/backup.json"; before=$(sum "$E")
out=$(R rollback stage2); has "a damaged set does not make an ESP without its Stage 2 recognisable" "$out" "not an Omarchy ESP"
ok "and nothing is written" "$(sum "$E")" "$before"

# --- offloaded vendorfw/firmware.tar (absent from ESP) still allows status, rollback stage2, and rollback configured --
mkesp set; rm -- "$E/vendorfw/firmware.tar" </dev/null
out=$(R status); rc=$?
ok "offloaded tar: status succeeds" "$rc" 0
has "offloaded tar: status reports offloaded firmware" "$out" "offloaded to Linux root"
lacks "offloaded tar: status does not report STOPPED" "$out" "STOPPED"
out=$(R rollback stage2); rc=$?
ok "offloaded tar: rollback stage2 succeeds" "$rc" 0
lacks "offloaded tar: rollback stage2 prints no STOPPED" "$out" "STOPPED"
ok "offloaded tar: rollback stage2 writes configured Stage 2" "$(h "$E/m1n1/boot-ctxr.bin")" "$(k configured)"
mkesp set; rm -- "$E/vendorfw/firmware.tar" </dev/null
out=$(R rollback configured); rc=$?
ok "offloaded tar: rollback configured succeeds" "$rc" 0
lacks "offloaded tar: rollback configured prints no STOPPED" "$out" "STOPPED"
ok "offloaded tar: rollback configured writes configured Stage 2" "$(h "$E/m1n1/boot-ctxr.bin")" "$(k configured)"

# --- a rollback that worked says so, whatever else is wrong on the partition; status shows what is wrong -------------
for damage in "rm vendorfw/firmware.cpio" "rm vendorfw/manifest.txt" "rm m1n1/boot.bin" "rm -r vendorfw" \
    "printf x > vendorfw/firmware.tar" "printf '# \\377\\n' >> limine.conf"; do
  mkesp set; (cd "$E" && eval "$damage")
  gone=; [[ $damage != rm* ]] || gone=${damage##* }; [ "$gone" != vendorfw ] || gone=vendorfw/firmware.cpio
  out=$(R rollback stage2); rc=$?
  ok "'$damage': rollback stage2 restores the set and ends well" \
    "$rc $(h "$E/m1n1/boot-ctxr.bin") $(grep -c -e STOPPED -e Traceback <<< "$out")" "0 $(k configured) 0"
  has "'$damage': rollback stage2 says it worked" "$out" "Rolled back to the configured Stage 2 set test-set"
  [ -z "$gone" ] || has "'$damage': and names the missing file" "$out" "PROBLEM: the ESP has no $gone"
  out=$(R status); rc=$?
  case $damage in
    "rm m1n1/boot.bin" | "rm -r vendorfw")   # only the rollback accepts such a partition
      ok "'$damage': status stops" "$rc $(grep -c 'not an Omarchy ESP' <<< "$out")" "1 1" ;;
    *) ok "'$damage': status shows the state; a missing file makes it exit 1" \
         "$rc $(grep -c 'Limine default entry:  Omarchy/linux-k114s-r3b -> linux-k114s-r3b' <<< "$out") $(grep -c Traceback <<< "$out")" "$([ -z "$gone" ]; echo $?) 1 0" ;;
  esac
done
mkesp damaged; rm -- "$E/m1n1/boot.bin"; before=$(sum "$E"); out=$(R rollback stage2)
ok "without boot.bin only a set that verifies is accepted; nothing written" "$(grep -c 'not an Omarchy ESP' <<< "$out") $(sum "$E")" "1 $before"
mkesp set; rm -- "$E/m1n1/boot.bin"; before=$(sum "$E")
for c in "stage2 trial1" "default k114s"; do
  out=$(R $c); ok "without boot.bin '$c' still refuses and writes nothing" "$(grep -c 'not an Omarchy ESP' <<< "$out") $(sum "$E")" "1 $before"
done

# --- status says whether rollback stage2 would work ------------------------------------------------------------------
for layout in set damaged unlisted mismatch none; do
  mkesp $layout; out=$(R status)
  case $layout in
    set) want="rescue set:            test-set (rollback stage2 restores it)" ;;
    damaged | unlisted) want="rescue set:            NOT USABLE: .*a pair this tool does not list" ;;
    mismatch) want="rescue set:            NOT USABLE: .*is not the test-set set this tool knows" ;;
    none) want="rescue set:            NONE: k114s-repair/configured/ is absent; rollback stage2 would restore the pre-r1 backup" ;;
  esac
  has "status names the rescue set ($layout)" "$out" "$want"
done

# --- both kernel slots can be made the default -----------------------------------------------------------------------
def() { sed -n 's/^default_entry: //p' "$E/limine.conf"; }
mkesp set; cp "$E/limine.conf" "$W/menu"
out=$(R default k114s); ok "default k114s" "$? $(def)" "0 Omarchy/linux-k114s"
out=$(R default k114s-r3b); ok "default k114s-r3b goes back" "$? $(def)" "0 Omarchy/linux-k114s-r3b"
ok "and the menu is the one before" "$(cmp "$W/menu" "$E/limine.conf" && echo same)" same
echo x >> "$E/EFI/Linux/omarchy_linux-k114s-r3b.efi"; R default k114s > /dev/null; before=$(sum "$E")
out=$(R default k114s-r3b); ok "default k114s-r3b refuses an image that does not match its hash" "$(grep -c 'does not match its hash' <<< "$out") $(sum "$E")" "1 $before"
mkesp set; printf '# \377\n' >> "$E/limine.conf"; before=$(sum "$E")
out=$(R default k114s); ok "default does not rewrite a menu that is not valid text" "$(grep -c 'STOPPED: limine.conf is not valid UTF-8.*nothing written' <<< "$out") $(sum "$E")" "1 $before"

# --- which partition: a broken external disk is skipped, a broken internal one stops the tool ------------------------
mkesp set
cat > "$W/disks.py" <<'PY'
import os, plistlib, subprocess, sys
sys.path.insert(0, sys.argv[1]); import k114s_repair as r
parts = {d: (where, state) for d, where, state in (line.split() for line in sys.argv[3].splitlines())}
def run(*command):
    if command[0].endswith("sysctl"):
        return b"K114s"
    verb, device = command[1], command[-1]
    if verb == "list":
        return plistlib.dumps({"AllDisksAndPartitions": [{"Partitions": [{"Content": "EFI", "DeviceIdentifier": d} for d in parts]}]})
    where, state = parts[device]
    if verb == "info":
        info = {} if where == "unknown" else {"Internal": where == "internal"}
        return plistlib.dumps(dict(info, MountPoint="/Volumes/EFI") if state == "nounmount" else info)
    if state == "no" + verb:
        raise subprocess.CalledProcessError(1, command, stderr=("%s did not %s" % (device, verb)).encode())
    if verb == "mount":
        point = command[command.index("-mountPoint") + 1]; os.rmdir(point); os.symlink(sys.argv[2], point)
    return b""
r.run, r.os.geteuid = run, lambda: 0
r.Esp._unmount = lambda self, device, point: os.unlink(point)
try:
    esp = r.Esp().open(False); print("chose", esp.device); esp.close()
except (r.Stop, subprocess.CalledProcessError) as stop:
    print("STOPPED:", stop)
PY
disks() { python3 -I "$W/disks.py" "$B/tools" "$E" "$(printf '%s\n' "$@")" 2>&1; } # each argument: DEVICE internal|external|unknown ok|nomount|nounmount
for state in nomount nounmount; do
  out=$(disks "disk0s4 internal ok" "disk4s1 external $state")
  ok "an external disk that is $state is skipped, and the skip is shown" "$(grep -c 'skipped disk4s1' <<< "$out") $(tail -1 <<< "$out")" "1 chose disk0s4"
  for where in internal unknown; do
    out=$(disks "disk0s4 $where $state" "disk4s1 external ok")
    has "a partition that is $state and $where stops the tool, though an external one fits" "$(tail -1 <<< "$out")" "STOPPED: could not mount disk0s4"
  done
done
out=$(disks "disk0s4 internal ok" "disk4s1 external ok"); has "two Omarchy partitions still stop the tool" "$out" "expected exactly one Omarchy ESP, found 2"

echo "macOS tool (configured Stage 2 rollback) tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
