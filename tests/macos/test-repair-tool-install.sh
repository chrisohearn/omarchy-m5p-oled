#!/bin/bash
# tools/k114s-repair-tool-install on a replica ESP (a folder): the repair tool copy and k114s-repair/known-loaders.json,
# and that the macOS tool then reads the Stage 2 the list describes. Synthetic loader and tail, no root, no real ESP.
#   usage: test-repair-tool-install.sh
set -u
H=$(cd "$(dirname "$0")" && pwd); R=$H/../..; W=$(mktemp -d "${TMPDIR:-/tmp}/k114s-install-test.XXXXXX") || exit 1; trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
has() { if printf '%s' "$2" | grep -q -- "$3"; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: lacks [$3]: $(printf '%s' "$2" | tail -3)"; fi; }
sum() { (cd "$1" && find . -type f -exec sha256sum {} + | sort -k2 | sha256sum | cut -c1-16); }
E=$W/esp; L=$W/loader.bin; I="python3 -B -I $R/tools/k114s-repair-tool-install --esp $E --loader $L"
mkesp() { # $1: the loader bytes, $2: the U-Boot payload
  rm -rf "$E"; mkdir -p "$E/m1n1" "$E/k114s-repair/promotion"; printf '%s' "$1" > "$L"
  python3 -I - "$E" "$L" "$2" <<'PY'
import gzip, struct, sys
E, L, ub = sys.argv[1:4]
strs = b"compatible\0"; val = b"apple,k114s\0apple,t6050\0"
st = struct.pack(">II", 1, 0) + struct.pack(">III", 3, len(val), 0) + val + b"\0" * (-len(val) % 4) + struct.pack(">II", 2, 9)
off = 56; tree = struct.pack(">10I", 0xd00dfeed, off + len(st) + len(strs), off, off + len(st), 40, 17, 16, 0, len(strs), len(st)) + b"\0" * 16 + st + strs
open(E + "/m1n1/boot-ctxr.bin", "wb").write(open(L, "rb").read() + tree + gzip.compress(ub.encode()))
PY
}
mkesp B13LDR aurora9-uboot
out=$($I --check 2>&1); has "--check says both files will be written" "$out" "will be written"; ok "--check wrote nothing" "$(find "$E/k114s-repair" -type f | wc -l | tr -d ' ')" 0
# Matching digests must not let malformed entries stand in for the configured loader and trailer.
python3 -I - "$E" "$L" <<'PYFIXTURE'
from pathlib import Path
import hashlib, json, sys
esp, loader = map(Path, sys.argv[1:])
data = (esp / "m1n1/boot-ctxr.bin").read_bytes()
digest = hashlib.sha256(loader.read_bytes()).hexdigest()
tail = hashlib.sha256(data[data.index(b"\x1f\x8b"):]).hexdigest()
known = {
    "loaders": [
        {"name": "bad loader", "bytes": 6, "sha256": digest},
        {"name": "aura-bool", "bytes": True, "sha256": digest},
        {"name": "aura-bad-digest", "bytes": 6, "sha256": "G" * 64},
        {"name": "aura-wrong-size", "bytes": 7, "sha256": digest},
        None,
    ],
    "trailers": [{"name": "bundle", "sha256": tail}, "invalid"],
}
(esp / "k114s-repair/known-loaders.json").write_text(json.dumps(known))
PYFIXTURE
out=$($I 2>&1); has "install says the tool's hash" "$out" "repair tool:  k114s-repair/promotion/k114s_repair.py  sha256 $(sha256sum "$R/macos/tools/k114s_repair.py" | cut -c1-64)"
ok "the ESP copy is the repository tool, byte for byte" "$(cmp -s "$E/k114s-repair/promotion/k114s_repair.py" "$R/macos/tools/k114s_repair.py"; echo $?)" 0
ok "the list drops malformed entries, keeps the valid one and adds the configured loader and tail" "$(python3 -I -c 'import json, sys; k = json.load(open(sys.argv[1])); print([(e["name"], e["bytes"]) for e in k["loaders"]], len(k["trailers"]))' "$E/k114s-repair/known-loaders.json")" "[('aura-wrong-size', 7), ('aura-$(sha256sum "$L" | cut -c1-8)', 6)] 1"
ok "no temporary file is left" "$(find "$E" -name '.*k114s-new' | wc -l | tr -d ' ')" 0
s=$(sum "$E"); out=$($I 2>&1); has "a second run says up to date" "$out" "up to date"; ok "and changes nothing" "$(sum "$E")" "$s"
# the tool the ESP now carries reads the Stage 2 through the list (no bundle needed beyond a manifest): a throw-away bundle folder
B=$W/bundle; mkdir -p "$B/tools"; cp "$R"/macos/tools/k114s_esp_tool.py "$E/k114s-repair/promotion/k114s_repair.py" "$B/tools/"
python3 -I -c 'import json, sys; json.dump({"stage2_sha256": {}, "payload": {}, "original_kernel_sha256": "x", "aura_prefix_bytes": 4, "aura_prefix_sha256": "0" * 64, "uboot_trailer_sha256": "0" * 64}, open(sys.argv[1], "w"))' "$B/manifest.json"
out=$(python3 -I - "$B/tools" "$E" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1]); import k114s_repair as r
class Esp:   # the part of the ESP class the Stage 2 reading uses, over the folder
    def __init__(self, root): self.root = root
    def has(self, rel): import os; return os.path.exists(self.root + "/" + rel)
    def get(self, rel): return open(self.root + "/" + rel, "rb").read()
e = Esp(sys.argv[2]); m = json.load(open(sys.argv[1] + "/../manifest.json"))
print(r.stage2_state(e.get("m1n1/boot-ctxr.bin"), m, e), r.stage2_state(e.get("m1n1/boot-ctxr.bin"), m))
PY
); ok "the copied tool reads it with the list and not without" "$out" "aura-$(sha256sum "$L" | cut -c1-8)-loader-other-trees(1) unknown"
# a new tool, a new Stage 2: the old tool copy is kept, the list grows and keeps the first entries
echo "# older copy" >> "$E/k114s-repair/promotion/k114s_repair.py"; old=$(sha256sum < "$E/k114s-repair/promotion/k114s_repair.py")
out=$($I 2>&1); ok "an older copy on the ESP is replaced" "$(cmp -s "$E/k114s-repair/promotion/k114s_repair.py" "$R/macos/tools/k114s_repair.py"; echo $?)" 0
ok "and kept as .prev" "$(sha256sum < "$E/k114s-repair/promotion/k114s_repair.py.prev")" "$old"
first=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["loaders"][-1]["sha256"])' "$E/k114s-repair/known-loaders.json")
mkesp B15LDRX aurora10-uboot; mkdir -p "$E/k114s-repair"; python3 -I -c 'import json, sys, hashlib; h = lambda b: hashlib.sha256(b).hexdigest()
json.dump({"loaders": [{"name": "aura-old", "bytes": 6, "sha256": sys.argv[1]}], "trailers": []}, open(sys.argv[2], "w"))' "$first" "$E/k114s-repair/known-loaders.json"
out=$($I 2>&1)
ok "a new Stage 2 adds its entries and keeps the earlier one" "$(python3 -I -c 'import json, sys; k = json.load(open(sys.argv[1])); print(len(k["loaders"]), k["loaders"][0]["name"], len(k["trailers"]))' "$E/k114s-repair/known-loaders.json")" "2 aura-old 1"
# refusals write nothing
for case in "wrong loader" "no tree" "no esp" "damaged list"; do
  mkesp B13LDR aurora9-uboot
  case $case in
    "wrong loader") printf 'OTHER!' > "$L" ;;
    "no tree") printf 'B13LDRnot a tree' > "$E/m1n1/boot-ctxr.bin" ;;
    "no esp") rm "$E/m1n1/boot-ctxr.bin" ;;
    "damaged list") echo '{not json' > "$E/k114s-repair/known-loaders.json" ;;
  esac
  s=$(sum "$E"); out=$($I 2>&1); code=$?
  ok "$case: stops" "$code" 1; has "$case: says nothing written" "$out" "nothing written"; ok "$case: wrote nothing" "$(sum "$E")" "$s"
done

# --- --configured: the rescue set follows the Stage 2 in use, only when asked and only when that pair is listed --------
# rs.py runs the installer, and the macOS tool on the same folder, with two sets listed: "new-set" is the fixture's Stage 2 in
# use (loader "B21LDR", its tree and tail), "old-set" the pair in $W/old. CUT=N makes the N-th rename fail, ROT=PATH spoils
# that file after its rename, FREE=N is the free space.
cat > "$W/rs.py" <<'PY'
import contextlib, hashlib, importlib.machinery, importlib.util, io, os, shutil, sys, types
repo, top, command = sys.argv[1], sys.argv[2], sys.argv[3:]
esp = top + "/esp"
spec = importlib.util.spec_from_loader("install", importlib.machinery.SourceFileLoader("install", repo + "/tools/k114s-repair-tool-install"))
install = importlib.util.module_from_spec(spec); spec.loader.exec_module(install)
r, h, read = install.repair, lambda b: hashlib.sha256(b).hexdigest(), install.read
def pair(folder):
    return tuple(read(folder + name) if os.path.exists(folder + name) else None for name in ("/boot-ctxr.bin", "/k114s.dtb"))
new, old = (read(esp + "/m1n1/boot-ctxr.bin"), read(top + "/new.dtb")), pair(top + "/old")
whole = {new: "new", old: "old", (None, None): "none"}
tail = new[0][6 + len(new[1]):]
r.KNOWN_LOADERS += (("new-loader", 6, h(new[0][:6])), ("old-loader", 6, h(old[0][:6])))
r.KNOWN_TRAILERS += (("tail", h(tail)),)
r.CONFIGURED_SETS += (("old-set", h(old[0]), h(old[1]), "old-loader", "tail"),)
if not os.environ.get("UNLISTED"):
    r.CONFIGURED_SETS += (("new-set", h(new[0]), h(new[1]), "new-loader", "tail"),)
r.manifest = lambda: {"stage2_sha256": {}, "payload": {}, "original_kernel_sha256": "x", "aura_prefix_bytes": 4,
                      "aura_prefix_sha256": "0" * 64, "uboot_trailer_sha256": "0" * 64}

os.sync = lambda: None   # no test needs the whole computer's disks written
os.fsync = lambda number: None

def rollback(disk):
    """What the macOS tool's  rollback stage2  puts back on a copy of DISK whose live Stage 2 and pinned tree are broken."""
    mac = top + "/mac"
    shutil.rmtree(mac, ignore_errors=True); shutil.copytree(disk, mac)
    live = [mac + "/m1n1/boot-ctxr.bin", mac + "/k114s-repair/k114s.dtb"]
    for path in live:
        install.write_whole(path, b"broken")
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            r.main(["k114s_repair.py", "rollback", "stage2", "--esp-dir", mac])
    except r.Stop as stop:
        return "nothing (%s)" % stop
    return whole.get(tuple(map(read, live)), "a mixed pair")

def renew(disk, cut):
    """--configured on DISK in a process of its own that dies before its CUT-th change to a file. Its exit status."""
    child = os.fork()
    if child:
        return os.waitstatus_to_exitcode(os.waitpid(child, 0)[1])
    changes, unsaved, swapping = 0, False, False
    def step():
        nonlocal changes
        changes += 1
        if changes == cut:
            os._exit(9)
    def counted(function):
        def call(*args, **keys):
            nonlocal unsaved, swapping
            if function is replace and os.path.basename(os.path.dirname(args[1])) == "configured":
                if unsaved and not swapping:   # FAT keeps no order between changes that are not on the disk yet
                    os._exit(7)
                swapping = True
            step()
            function(*args, **keys)
            unsaved = True
        return call
    def opened(path, mode="r"):
        if "w" in mode:
            step()
        stream = open(path, mode)
        if "w" in mode:
            step()   # the file is there, and empty
        return stream
    def synced():
        nonlocal unsaved
        unsaved = False
    replace = os.replace
    for name in ("replace", "mkdir", "rmdir", "unlink", "remove", "fsync"):
        setattr(os, name, counted(getattr(os, name)))
    install.open, os.sync = opened, synced
    status = 8
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            status = install.main(["--esp", disk, "--configured"])
    finally:
        os._exit(status)

if command[0] == "cuts":   # cut the power before every single change
    disk, results, cut, status = top + "/disk", {}, 0, 9
    while status == 9:
        cut += 1
        shutil.rmtree(disk, ignore_errors=True); shutil.copytree(esp, disk)
        status = renew(disk, cut)
        got = rollback(disk)
        if got not in ("old", "new"):
            print("cut %d: rollback stage2 restores %s" % (cut, got))
        results[got] = results.get(got, 0) + 1
        again = renew(disk, 0)
        done = whole.get(pair(disk + "/k114s-repair/configured")), os.path.exists(disk + "/k114s-repair/configured.new")
        if (again, done, rollback(disk)) != (0, ("new", False), "new"):
            print("cut %d: a second run ends with %s %s" % (cut, again, done))
    print("exit %d, more than 15 cuts: %s, restored: %s" % (status, cut > 15, " ".join(sorted(results))))
elif command[0] == "rollback":
    print(rollback(esp))
elif command[0] == "pair":
    print(whole.get(pair(esp + "/k114s-repair/" + command[1]), "mixed"))
else:
    rename, count = os.replace, [0]
    def replace(source, target):
        count[0] += 1
        if str(count[0]) == os.environ.get("CUT"):
            raise OSError(5, "simulated write error")
        rename(source, target)
        if target.endswith(os.environ.get("ROT", "no such file")):
            with open(target, "ab") as stream:
                stream.write(b"rot")
    os.replace = replace
    if os.environ.get("FREE"):
        os.statvfs = lambda path: types.SimpleNamespace(f_bavail=int(os.environ["FREE"]), f_frsize=1)
    sys.exit(install.main(["--esp", esp] + command))
PY
RS() { python3 -B -I "$W/rs.py" "$R" "$W" "$@" 2>&1; }
S=$E/k114s-repair/configured
left() { find "$E" -name '*.new' -o -name '*k114s-new' | wc -l | tr -d ' '; }
build() { # a listed Stage 2 in use with its pinned tree, the tool copy already installed, and the older listed set as rescue set
  mkesp B21LDR aurora12-uboot; mkdir -p "$S" "$W/old" "$E/EFI/Linux"; echo k > "$E/EFI/Linux/omarchy_linux-k114s.efi"
  printf 'default_entry: 1\n/K114s\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-k114s.efi\n' > "$E/limine.conf"
  python3 -I - "$E" "$W" <<'PY'
import sys
esp, top = sys.argv[1:]
data = open(esp + "/m1n1/boot-ctxr.bin", "rb").read()
tree = data[6:6 + int.from_bytes(data[10:14], "big")]; tail = data[6 + len(tree):]
older = tree[:28] + b"\0\0\0\1" + tree[32:]   # another boot_cpuid_phys: a tree as good as the other one, and not the same
for path in (esp + "/k114s-repair/k114s.dtb", top + "/new.dtb"):
    open(path, "wb").write(tree)
for folder in (esp + "/k114s-repair/configured", top + "/old"):
    open(folder + "/boot-ctxr.bin", "wb").write(b"B18LDR" + older + tail); open(folder + "/k114s.dtb", "wb").write(older)
PY
}
mkset() { rm -r "$E"; cp -r "$W/${1:-with-tool}" "$E"; }
build; cp -r "$E" "$W/no-tool"; RS --loader "$L" > /dev/null; cp -r "$E" "$W/with-tool"
mkset no-tool; out=$(RS --loader "$L"); ok "a normal run leaves the rescue set as it was" "$? $(RS pair configured)" "0 old"
has "and names it" "$out" "rescue set:   old-set (rollback stage2 restores it)"
printf x >> "$S/boot-ctxr.bin"; out=$(RS --loader "$L"); has "or says that it is not usable" "$out" "rescue set:   NOT USABLE: .*a pair this tool does not list"
out=$(RS --loader "$L" --check); has "--check says so too" "$out" "rescue set:   NOT USABLE"
rm -r "$S"; RS --loader "$L" > /dev/null; ok "a normal run does not create a rescue set" "$(test -e "$S"; echo $?)" 1
mkset no-tool; before=$(sum "$E"); out=$(RS --configured)
ok "--configured refuses before the tool copy on the ESP is this one" "$? $(grep -c 'without --configured first.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
mkset; before=$(sum "$E"); out=$(RS --configured --check)
ok "--configured --check names the set and writes nothing" "$? $(grep -c 'new-set.*will be written' <<< "$out") $(sum "$E")" "0 1 $before"
has "and says which set it keeps a copy of" "$out" "kept:         old-set  (will be copied to k114s-repair/configured.prev/ first)"
out=$(RS --configured); ok "--configured writes the set in use and keeps the old one; nothing staged is left" \
  "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new old 0"
has "and says what rollback stage2 restores now" "$out" "rescue set:   new-set (rollback stage2 restores it)"
ok "and it does" "$(RS rollback)" new
before=$(sum "$E"); out=$(RS --configured); ok "a second run is up to date" "$? $(grep -c 'up to date' <<< "$out") $(sum "$E")" "0 1 $before"
rm -r "$S" "$S.prev"; out=$(RS --configured); ok "--configured creates a missing set" "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new none 0"
mkset; before=$(sum "$E"); out=$(UNLISTED=1 RS --configured)
ok "a Stage 2 the tool does not list never becomes the rescue set" "$? $(grep -c 'does not list.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
mkset; printf x >> "$E/k114s-repair/k114s.dtb"; before=$(sum "$E"); out=$(RS --configured)
ok "nor does one whose pinned tree is another file" "$? $(grep -c 'nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
mkset; before=$(sum "$E"); out=$(FREE=$(((2 << 20) + $(cat "$W/new.dtb" "$E/m1n1/boot-ctxr.bin" | wc -c))) RS --configured)
ok "without room for the copy of the old set nothing is written" "$? $(grep -c 'too little free space.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
for file in configured.new/boot-ctxr.bin configured.prev/k114s.dtb; do
  mkset; out=$(ROT=$file RS --configured)
  ok "$file does not read back: the old set stays in place" "$? $(grep -c 'old set is still in place' <<< "$out") $(RS pair configured) $(left)" "1 1 old 0"
done
for cut in 1 2 3 4 5; do
  mkset; out=$(CUT=$cut RS --configured); rc=$?
  ok "rename $cut of 6 fails: the old set is still whole" "$rc $(RS pair configured) $(RS rollback)" "1 old old"
done
mkset; out=$(CUT=6 RS --configured); rc=$?
ok "the last rename fails, between the two files: rollback stage2 restores the old set from its copy" "$rc $(RS pair configured) $(RS rollback)" "1 mixed old"
has "and the run says so" "$out" "Run this again. Until then the rescue set is: old-set, the PREVIOUS set, from k114s-repair/configured.prev/"
has "and so does the next one" "$(RS --loader "$L" --check)" "rescue set:   old-set, the PREVIOUS set, .*PROBLEM: k114s-repair/configured/ holds .* a pair this tool does not list"
cp -r "$E" "$W/half"
out=$(RS --configured); ok "and running it again finishes, and the copy of the old set is still there" \
  "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new old 0"

# The power goes before each change to a file in turn. The macOS tool must always find a whole pair, old or new, and a second
# run must finish. It starts from an old set, from one with the copy an earlier renewal left, and from a half-renewed one.
all="exit 0, more than 15 cuts: True, restored: new old"
mkset; ok "power cut at any step: rollback stage2 restores a whole pair" "$(RS cuts)" "$all"
cp -r "$S" "$S.prev"; ok "the same with an earlier copy in the way" "$(RS cuts)" "$all"
rm -r "$E"; mv "$W/half" "$E"; ok "the same while the copy is the only whole pair" "$(RS cuts)" "$all"

echo "macOS tool ESP copy and Stage 2 list tests: $pass passed, $fail failed"; [ "$fail" = 0 ]
