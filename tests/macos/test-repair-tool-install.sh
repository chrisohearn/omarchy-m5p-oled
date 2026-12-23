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
# rs.py runs the installer, and the macOS tool on the same folder, with three sets listed: "new" is the fixture's Stage 2 in use
# with its tree, "old" and "oldest" the pairs in $W/old and $W/oldest. CUT=N makes the N-th rename fail, ROT=PATH spoils that file after its rename, FREE=N is
# the free space at the start, on a partition with 4096-byte clusters like the Mac's.
cat > "$W/rs.py" <<'PY'
import contextlib, hashlib, importlib.machinery, importlib.util, io, os, re, shutil, sys, types
repo, top, command = sys.argv[1], sys.argv[2], sys.argv[3:]
spec = importlib.util.spec_from_loader("install", importlib.machinery.SourceFileLoader("install", repo + "/tools/k114s-repair-tool-install"))
install = importlib.util.module_from_spec(spec); spec.loader.exec_module(install)
r, h, MINIMUM = install.repair, lambda b: hashlib.sha256(b).hexdigest(), int(re.search(r"MIN_FREE=(\d+)", open(repo + "/linux/01-k114s-esp-space.hook").read())[1])
FILES, SET, SPARE = ("/boot-ctxr.bin", "/k114s.dtb"), "/k114s-repair/configured", "/k114s-repair/configured.prev"
LIVE = ("/m1n1/boot-ctxr.bin", "/k114s-repair/k114s.dtb")

def load(folder):
    """A disk: the bytes of every file in FOLDER by its path, and None for a folder."""
    disk = {}
    for path, folders, files in os.walk(folder):
        disk.update({(path + "/" + name)[len(folder):]: None for name in folders})
        for name in files:
            with open(path + "/" + name, "rb") as stream:
                disk[(path + "/" + name)[len(folder):]] = stream.read()
    return disk
def lay(disk, folder):
    shutil.rmtree(folder, ignore_errors=True); os.mkdir(folder)
    for path, data in sorted(disk.items()):
        if data is None:
            os.mkdir(folder + path)
        else:
            with open(folder + path, "wb") as stream:
                stream.write(data)
def pair(disk, where):
    return tuple(disk.get(where + name) for name in FILES)
def used(disk):
    return sum(4096 if data is None else -(-len(data) // 4096) * 4096 for data in disk.values())

first, old, oldest = load(top + "/esp"), pair(load(top + "/old"), ""), pair(load(top + "/oldest"), "")
new = (first[LIVE[0]], load(top)["/new.dtb"])
name_of = {new: "new", old: "old", oldest: "oldest", (None, None): "none"}
for name, (stage2, tree) in (("old", old), ("oldest", oldest), ("new", new))[:2 if os.environ.get("UNLISTED") else 3]:
    at = stage2.index(tree)
    r.KNOWN_LOADERS += ((name + "-loader", at, h(stage2[:at])),)
    r.CONFIGURED_SETS += ((name + "-set", h(stage2), h(tree), name + "-loader", "tail"),)
r.KNOWN_TRAILERS += (("tail", h(new[0][new[0].index(new[1]) + len(new[1]):])),)
r.manifest = lambda: {"stage2_sha256": {}, "payload": {}, "original_kernel_sha256": "x", "aura_prefix_bytes": 4,
                      "aura_prefix_sha256": "0" * 64, "uboot_trailer_sha256": "0" * 64}
size = int(os.environ.get("FREE", 176200000)) + used(first)
def statvfs(folder):
    taken = sum(4096 * len(folders) + sum(-(-os.path.getsize(path + "/" + name) // 4096) * 4096 for name in files)
                for path, folders, files in os.walk(folder))
    return types.SimpleNamespace(f_bavail=(size - taken) // 4096, f_frsize=4096)
os.statvfs = statvfs

# While moments is a list, every change to a file first adds the disk as it is: what a power cut at that moment leaves.
moments, unsaved, problems = None, False, []
def changing(function):
    def call(*args, **keys):
        global unsaved
        if moments is not None:
            if function is replace and os.path.dirname(args[1]).endswith(SET) and unsaved and pair(load(work), SET) in (new, old, oldest):
                problems.append("a whole pair in use is changed before its copy is on the disk")   # FAT keeps no order
            moments.append(load(work))
        result = function(*args, **keys)
        unsaved = unsaved or function is not fsync
        return result
    return call
def opened(path, mode="r"):
    if "w" in mode and moments is not None:
        moments.append(load(work))
    stream = open(path, mode)
    if "w" in mode and moments is not None:
        moments.append(load(work))   # the file is there, and empty
    return stream
def synced():   # no test needs the whole computer's disks written
    global unsaved
    unsaved = False
work, replace, fsync = top + "/work", os.replace, lambda number: None
os.fsync, os.sync, install.open = fsync, synced, opened
for name in ("replace", "mkdir", "rmdir", "unlink", "remove", "fsync"):
    setattr(os, name, changing(getattr(os, name)))

def run(disk, function, *arguments):
    """FUNCTION on a folder with DISK in it: (exit status, what it said, the disks a power cut could leave, the disk at the end)."""
    global moments, unsaved
    lay(disk, work); moments, unsaved, said = [], False, io.StringIO()
    with contextlib.redirect_stdout(said), contextlib.redirect_stderr(said):
        try:
            status = function([*arguments])
        except (SystemExit, r.Stop) as stop:
            status = stop.code if isinstance(getattr(stop, "code", 1), int) and hasattr(stop, "code") else 1
            print(stop)
    seen, moments = moments, None
    return status, said.getvalue(), seen, load(work)
def renew(disk, *options):
    return run(disk, install.main, "--esp", work, "--configured", *options)
def rollback(disk):
    """The macOS tool's  rollback stage2  on DISK with a broken live Stage 2 and pinned tree: the set it puts back, and the disk."""
    status, said, _, after = run({**disk, **dict.fromkeys(LIVE, b"broken")}, r.main, "k114s_repair.py", "rollback", "stage2", "--esp-dir", work)
    return name_of.get(tuple(after[path] for path in LIVE), "a mixed pair") if status == 0 else "nothing: " + said.strip(), after
def wrong(disk, moment=""):
    """What is wrong after a renewal that says it worked."""
    live = tuple(disk[path] for path in LIVE)
    left = set(disk) - set(first) - {folder + name for folder in (SET, SPARE) for name in ("",) + FILES}
    return [text for text, bad in (("the set is not the pair in use", pair(disk, SET) != live), ("left behind: %s" % sorted(left), left),
            ("the spare is %s" % name_of.get(pair(disk, SPARE), "not whole"), pair(disk, SPARE) not in (new, old, oldest))) if bad]

if command[0] == "everywhere":
    # From the disk as it is, follow every way on: the power goes before any change, the macOS tool rolls back, the set is put back
    # by hand from its copy (and that is cut short), and each time a renewal is tried again, which can be cut short in turn.
    todo, seen, allowed, bad = [first], {}, [], {}
    while todo:
        disk = todo.pop()
        if (key := frozenset(disk.items())) in seen:
            continue
        seen[key], after = rollback(disk)
        status, said, cuts, end = renew(disk)
        allowed += [(frozenset(cut.items()), (seen[key], name_of.get(tuple(disk[path] for path in LIVE)))) for cut in cuts]
        for text in ([] if seen[key] in name_of.values() else ["rollback stage2 restores " + seen[key][:60]]) + \
                (wrong(end) if status == 0 else ["a renewal ends with %s" % said.strip()[-90:]]):
            bad[text] = bad.get(text, 0) + 1
        todo += [after, end, *cuts]
        if pair(end, SPARE) in (new, old, oldest):
            boot, tree = pair(end, SPARE)
            by_hand = [{SET + FILES[1]: tree}, {SET + FILES[1]: tree, SET + FILES[0]: b""}, {SET + FILES[1]: tree, SET + FILES[0]: boot}]
            todo += [{**end, **change} for change in by_hand]
    if any(seen[cut] not in names for cut, names in allowed):
        problems.append("a power cut leaves neither the set that was there nor the one in use")
    for text, count in sorted(bad.items()):
        print("%d of %d disks: %s" % (count, len(seen), text))
    print("more than 25 disks: %s%s" % (len(seen) > 25, "".join("; " + p for p in sorted(set(problems)))))
elif command[0] == "space":
    # How low the free space gets, measured. With exactly the minimum left at that moment the renewal must run, with one cluster
    # less it must not start. Then the power goes at every moment, and rollback and a second run must still have their room.
    lowest = lambda disks: size - max(map(used, disks))
    status, said, cuts, end = renew(first)
    need = size - used(first) - lowest([*cuts, end])
    print("needs less than 11 MB: %s" % (need < 11e6))
    size = used(first) + MINIMUM // 4096 * 4096 + 4096 + need
    runs = [renew(first, "--check")[0], renew(first)[0]]
    size -= 4096
    for options in (["--check"], []):
        status, said, changes, end = renew(first, *options)
        runs.append("%d %s" % (status, "nothing written" in said and not changes and end == first))
    print("enough:", *runs[:2], "- one cluster too few:", *runs[2:])
    size += 4096
    bad = set()
    for cut, disk in enumerate(cuts):
        restored, after = rollback(disk)
        if restored not in ("old", "new"):
            bad.add("cut %d: rollback stage2 restores %s" % (cut, restored))
        larger = max(0, used(after) - used(disk))   # the older Stage 2 is the larger one: that space the rollback took, not the renewal
        for what, disk, more in (("a second run", disk, 0), ("a second run after the rollback", after, larger)):
            size += more
            preview, (status, said, changes, end) = renew(disk, "--check")[0], renew(disk)
            if (preview, status, wrong(end)) != (0, 0, []) or lowest([disk, *changes, end]) < MINIMUM:
                bad.add("cut %d: %s: %s %s %s, lowest %d: %s" % (cut, what, preview, status, wrong(end), lowest([disk, *changes, end]), said.strip()[-90:]))
            size -= more
    print("more than 12 cuts: %s, that end badly: %d" % (len(cuts) > 12, len(bad)), *sorted(bad)[:3], sep="\n" if bad else "")
elif command[0] == "rollback":
    print(rollback(first)[0])
elif command[0] == "pair":
    print(name_of.get(pair(first, "/k114s-repair/" + command[1]), "mixed"))
else:
    count = [0]
    def failing(source, target):
        count[0] += 1
        if str(count[0]) == os.environ.get("CUT"):
            raise OSError(5, "simulated write error")
        replace(source, target)
        if target.endswith(os.environ.get("ROT", "no such file")):
            with open(target, "ab") as stream:
                stream.write(b"rot")
    os.replace = failing
    sys.exit(install.main(["--esp", top + "/esp"] + command))
PY
RS() { python3 -B -I "$W/rs.py" "$R" "$W" "$@" 2>&1; }
S=$E/k114s-repair/configured
left() { find "$E" -name '*.new' -o -name '*k114s-new' | wc -l | tr -d ' '; }
build() { # the bytes of: U-Boot, then loader and tree of the new, old and oldest set. The new one is in use, the old one is the rescue set
  rm -rf "$E" "$W/old" "$W/oldest"; mkdir -p "$E/m1n1" "$E/k114s-repair/promotion" "$S" "$W/old" "$W/oldest" "$E/EFI/Linux"; echo k > "$E/EFI/Linux/omarchy_linux-k114s.efi"
  printf 'default_entry: 1\n/K114s\n  protocol: efi\n  path: boot():/EFI/Linux/omarchy_linux-k114s.efi\n' > "$E/limine.conf"
  python3 -I - "$E" "$W" "$L" "$@" <<'PY'
import gzip, struct, sys
esp, top, loader = sys.argv[1:4]
tail, *sizes = map(int, sys.argv[4:])
def fdt(size, cpu):   # one apple,k114s node, filled up with zeros
    names = b"compatible\0"; value = b"apple,k114s\0apple,t6050\0"
    node = struct.pack(">II", 1, 0) + struct.pack(">III", 3, len(value), 0) + value + b"\0" * (-len(value) % 4) + struct.pack(">II", 2, 9)
    blob = b"\0" * 16 + node + names
    size = max(size, 40 + len(blob))
    return struct.pack(">10I", 0xd00dfeed, size, 56, 56 + len(node), 40, 17, 16, cpu, len(names), len(node)) + blob.ljust(size - 40, b"\0")
inside = max(tail, 100)
while len(uboot := gzip.compress(b"u" * inside, 0, mtime=0)) > max(tail, 100):   # stored, not compressed, to get the size
    inside -= 1
uboot = uboot.ljust(tail, b"\0")
def parts(number):   # a loader and a tree of its own
    begin, tree = (b"B%d" % (21 - number)).ljust(sizes[2 * number], b"L"), fdt(sizes[2 * number + 1], number)
    return begin, begin + tree + uboot, tree
new = parts(0)
files = {loader: new[0], esp + "/m1n1/boot-ctxr.bin": new[1], esp + "/k114s-repair/k114s.dtb": new[2], top + "/new.dtb": new[2]}
for folder, number in ((esp + "/k114s-repair/configured", 1), (top + "/old", 1), (top + "/oldest", 2)):
    _, files[folder + "/boot-ctxr.bin"], files[folder + "/k114s.dtb"] = parts(number)
for path, data in files.items():
    open(path, "wb").write(data)
PY
}
mkset() { rm -r "$E"; cp -r "$W/${1:-with-tool}" "$E"; }
build 0 6 0 6 0 6 0; cp -r "$E" "$W/no-tool"; RS --loader "$L" > /dev/null; cp -r "$E" "$W/with-tool"
mkset no-tool; out=$(RS --loader "$L"); ok "a normal run leaves the rescue set as it was" "$? $(RS pair configured)" "0 old"
has "and names it" "$out" "rescue set:   old-set (rollback stage2 restores it)"
printf x >> "$S/boot-ctxr.bin"; out=$(RS --loader "$L"); has "or says that it is not usable" "$out" "rescue set:   NOT USABLE: .*a pair this tool does not list"
out=$(RS --loader "$L" --check); has "--check says so too" "$out" "rescue set:   NOT USABLE"
rm -r "$S"; RS --loader "$L" > /dev/null; ok "a normal run does not create a rescue set" "$(test -e "$S"; echo $?)" 1
mkset no-tool; before=$(sum "$E"); out=$(RS --configured)
ok "--configured refuses before the tool copy on the ESP is this one" "$? $(grep -c 'without --configured first.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
out=$(FREE=95100000 RS --loader "$L"); ok "a normal run keeps 95 MB free too" "$? $(grep -c 'free.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
mkset; before=$(sum "$E"); out=$(RS --configured --check)
ok "--configured --check names the set and writes nothing" "$? $(grep -c 'new-set.*will be written' <<< "$out") $(sum "$E")" "0 1 $before"
has "and says which set it keeps a copy of" "$out" "spare set:    old-set  (will be written to k114s-repair/configured.prev/ first)"
out=$(RS --configured); ok "--configured writes the set in use and keeps the old one; nothing else is left" \
  "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new old 0"
has "and says what rollback stage2 restores now" "$out" "rescue set:   new-set (rollback stage2 restores it)"
ok "and it does" "$(RS rollback)" new
before=$(sum "$E"); out=$(RS --configured); ok "a second run is up to date" "$? $(grep -c 'up to date' <<< "$out") $(sum "$E")" "0 2 $before"
echo x >> "$S.prev/k114s.dtb"; out=$(RS --configured --check); has "a broken spare is not up to date" "$out" "spare set:    new-set  (will be written"
out=$(RS --configured); ok "and is made whole again" "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new new 0"
rm -r "$S" "$S.prev"; out=$(RS --configured); ok "--configured creates a missing set, and its spare" "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new new 0"
mkset; before=$(sum "$E"); out=$(UNLISTED=1 RS --configured)
ok "a Stage 2 the tool does not list never becomes the rescue set" "$? $(grep -c 'does not list.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
mkset; printf x >> "$E/k114s-repair/k114s.dtb"; before=$(sum "$E"); out=$(RS --configured)
ok "nor does one whose pinned tree is another file" "$? $(grep -c 'nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
for case in "ROT=configured.prev/k114s.dtb 1 old old" "CUT=1 1 old old" "CUT=2 1 old old" "CUT=3 1 old old" "CUT=4 1 mixed old" "ROT=configured/boot-ctxr.bin 1 mixed old"; do
  mkset; out=$(export "${case%% *}"; RS --configured); rc=$?
  ok "a write error (${case%% *}): a whole set stays, and the run says which" \
    "$rc $(RS pair configured) $(RS rollback) $(grep -c 'Run this again. Until then the rescue set is: old-set' <<< "$out") $(left)" "${case#* } 1 0"
done
has "the next run says that it uses the copy" "$(RS --loader "$L" --check)" "rescue set:   old-set, the PREVIOUS set, .*PROBLEM: k114s-repair/configured/ holds .* a pair this tool does not list"
out=$(RS --configured); ok "and running it again finishes, and the copy of the old set is still there" "$? $(RS pair configured) $(RS pair configured.prev) $(left)" "0 new old 0"

# However often it is cut short, rolled back or undone by hand: a whole pair to restore, and a renewal that says it worked leaves
# two whole pairs. It starts from an old set alone, and from one with a spare from an earlier renewal.
part() { # part NAME COMMAND: run it beside the others, on a copy
  mkdir "$W/$1"; cp -r "$E" "$W/old" "$W/oldest" "$W/new.dtb" "$W/$1/"; python3 -B -I "$W/rs.py" "$R" "$W/$1" "$2" > "$W/$1/out" 2>&1 &
}
mkset; part alone everywhere
cp -r "$W/oldest" "$S.prev"; part spare everywhere

# The same with the real sizes (docs/k114s-boot.md): the free space never goes below the space guard's 95 MB.
build 400969 4079616 254801 4161536 255700 3850240 250918
ok "the real sizes" "$(stat -c %s "$E/m1n1/boot-ctxr.bin" "$W"/old*/boot-ctxr.bin | tr '\n' ' ')" "4735386 4818205 4502127 "
RS --loader "$L" > /dev/null; cp -r "$E" "$W/real"; before=$(sum "$E")
for option in --check ""; do
  mkset real; out=$(FREE=12288000 RS --configured $option); ok "with 12 MB free nothing is written (${option:-no --check})" "$? $(grep -c 'free.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
done
good="needs less than 11 MB: True
enough: 0 0 - one cluster too few: 1 True 1 True
more than 12 cuts: True, that end badly: 0"
mkset real; part real-alone space
cp -r "$W/oldest" "$S.prev"; part real-spare space
wait
all="more than 25 disks: True"
ok "power cuts, rollbacks and undo in any order: always a whole set, and in the end a whole spare" "$(cat "$W/alone/out")" "$all"
ok "the same with an older set as spare" "$(cat "$W/spare/out")" "$all"
ok "the space a renewal needs, and a rollback and a second run after every cut" "$(cat "$W/real-alone/out")" "$good"
ok "the same with an older set as spare" "$(cat "$W/real-spare/out")" "$good"

echo "macOS tool ESP copy and Stage 2 list tests: $pass passed, $fail failed"; [ "$fail" = 0 ]
