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
# a new tool, a new Stage 2: the old tool copy is kept, the list grows and keeps the first entries. An older version of this repository puts the
# older copy there. Then that copy, or a new one, is damaged in ways that Python does not mind, and in one that it does.
O=$W/older; T=$E/k114s-repair/promotion/k114s_repair.py; mkdir -p "$O/macos" "$O/tools"; cp -r "$R/macos/tools" "$O/macos/"; cp "$R/tools/k114s-repair-tool-install" "$O/tools/"
echo "# older" >> "$O/macos/tools/k114s_repair.py"; old=$(sha256sum < "$O/macos/tools/k114s_repair.py")
older() { rm -f "$T" "$T.prev" "$E/k114s-repair/known-loaders.json"; python3 -B -I "$O/tools/k114s-repair-tool-install" --esp "$E" --loader "$L" > /dev/null; }
tools() { echo "$(cmp -s "$T" "$R/macos/tools/k114s_repair.py"; echo $?) $(sha256sum < "$T.prev")"; }
older; out=$($I 2>&1); ok "an older copy on the ESP is replaced, and kept as .prev" "$(tools)" "0 $old"; has "and the run says so" "$out" "is kept as .prev"
for damage in 'printf rot >> "$T"' 'echo "# more" >> "$T"' 'sed -i "s/^RESERVE = 8/RESERVE = 0/" "$T"' 'truncate -s 40000 "$T"'; do
  eval "$damage"; out=$($I 2>&1); ok "a damaged copy never replaces a good .prev ($damage)" "$(tools)" "0 $old"; has "and the run says so" "$out" "is not kept: it is damaged"
done
older; printf rot >> "$T"; $I > /dev/null 2>&1; ok "a copy that was damaged after it was installed is not kept at all" "$(cmp "$T" "$R/macos/tools/k114s_repair.py" 2>&1; ls "$T.prev" 2>&1 | grep -c 'No such file')" 1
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
import contextlib, functools, hashlib, importlib.machinery, importlib.util, io, os, re, shutil, sys, types
repo, top, command = sys.argv[1], sys.argv[2], sys.argv[3:]
spec = importlib.util.spec_from_loader("install", importlib.machinery.SourceFileLoader("install", repo + "/tools/k114s-repair-tool-install"))
install = importlib.util.module_from_spec(spec); spec.loader.exec_module(install)
install.whole_tool = functools.lru_cache(None)(install.whole_tool)   # the same few files are parsed thousands of times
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
    return sum(cluster if data is None else -(-len(data) // cluster) * cluster for data in disk.values())

first, old, oldest = load(top + "/esp"), pair(load(top + "/old"), ""), pair(load(top + "/oldest"), "")
with open(top + "/new.dtb", "rb") as stream:
    new = (first[LIVE[0]], stream.read())
name_of = {new: "new", old: "old", oldest: "oldest", (None, None): "none"}
for name, (stage2, tree) in (("old", old), ("oldest", oldest), ("new", new))[:2 if os.environ.get("UNLISTED") else 3]:
    at = stage2.index(tree)
    r.KNOWN_LOADERS += ((name + "-loader", at, h(stage2[:at])),)
    r.CONFIGURED_SETS += ((name + "-set", h(stage2), h(tree), name + "-loader", "tail"),)
r.KNOWN_TRAILERS += (("tail", h(new[0][new[0].index(new[1]) + len(new[1]):])),)
r.manifest = lambda: {"stage2_sha256": {}, "payload": {}, "original_kernel_sha256": "x", "aura_prefix_bytes": 4,
                      "aura_prefix_sha256": "0" * 64, "uboot_trailer_sha256": "0" * 64}
cluster = 4096
size = int(os.environ.get("FREE", 176200000)) + used(first)
def statvfs(folder):
    taken = sum(cluster * len(folders) + sum(-(-os.path.getsize(path + "/" + name) // cluster) * cluster for name in files)
                for path, folders, files in os.walk(folder))
    return types.SimpleNamespace(f_bavail=(size - taken) // cluster, f_frsize=cluster)
os.statvfs = statvfs

# While moments is a list, every change to a file first adds the disk as it is: what a power cut at that moment leaves.
# With together set, a '._' file goes when its file goes, as in macOS.
moments, unsaved, problems, together = None, False, [], False
def changing(function):
    def call(*args, **keys):
        global unsaved
        if moments is not None:
            if function is replace and os.path.dirname(args[1]).endswith(SET) and unsaved and pair(load(work), SET) in (new, old, oldest):
                problems.append("a whole pair in use is changed before its copy is on the disk")   # FAT keeps no order
            moments.append(load(work))
        result = function(*args, **keys)
        unsaved = unsaved or function is not fsync
        if together and function.__name__ == "remove" and os.path.exists(companion := "%s/._%s" % os.path.split(args[0])):
            function(companion)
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
os.fsync, os.sync, install.open, r.open = fsync, synced, opened, opened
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
def run_rollback(disk):
    return run(disk, r.main, "k114s_repair.py", "rollback", "stage2", "--esp-dir", work)
def rollback(disk):
    """The macOS tool's  rollback stage2  on DISK with a broken live Stage 2 and pinned tree: the set it puts back, and the disk."""
    status, said, _, after = run_rollback({**disk, **dict.fromkeys(LIVE, b"broken")})
    return name_of.get(tuple(after[path] for path in LIVE), "a mixed pair") if status == 0 else "nothing: " + said.strip(), after
def wrong(disk, moment=""):
    """What is wrong after a renewal that says it worked."""
    live = tuple(disk[path] for path in LIVE)
    left = set(disk) - set(first) - {folder + name for folder in (SET, SPARE) for name in ("",) + FILES}
    return [text for text, bad in (("the set is not the pair in use", pair(disk, SET) != live), ("left behind: %s" % sorted(left), left),
            ("the spare is %s" % name_of.get(pair(disk, SPARE), "not whole"), pair(disk, SPARE) not in (new, old, oldest))) if bad]

def left_by(paths):
    """The names that a run of the tools may leave beside PATHS when it is cut short."""
    return {"%s/%s%s.k114s-new" % (os.path.dirname(path), before, os.path.basename(path)) for path in paths for before in ("", "._")}
def boundary(disk, act, reserve, own, ways=((),)):
    """ACT, which writes no other files than OWN, on DISK with exactly RESERVE left at its worst moment, once more after that, and with one
    cluster less; or, if there is nothing to write, with no room at all. What an earlier run left beside OWN must make no difference.
    What is wrong, and the disks that a power cut could leave."""
    global size
    size = 1 << 40
    clean = {path: data for path, data in disk.items() if path not in left_by(own)}
    _, _, cuts, end = act(clean)
    goal = end
    enough, told = max(map(used, [clean, *cuts, end])) + -(-reserve // cluster) * cluster, "%d-byte clusters, " % cluster
    size, bad = enough if end != clean else used(disk), []
    for more in ways:
        status, said, cuts, end = act(disk, *more)
        if status or size - max(map(used, [end, *cuts])) < min(reserve, size - used(disk)):
            bad.append("%sjust enough %s: %d, %d free, %s" % (told, more, status, size - max(map(used, [end, *cuts])), said[-90:]))
    if end != goal:
        bad.append("%sjust enough: it ends with other files: %s" % (told, sorted(path for path in {*end, *goal} if end.get(path, 0) != goal.get(path, 0))))
    status, said, changes, after = act(end)
    if status or changes or after != end:
        bad.append("%sjust enough, and once more: %d, %s" % (told, status, said[-90:]))
    size = enough - cluster
    for more in ways if end != clean else ():
        status, said, changes, after = act(disk, *more)
        if status != 1 or "nothing written" not in said.lower() or changes or after != disk:
            bad.append("%sone too few %s: %d, %s" % (told, more, status, said[-90:]))
    size = enough
    return bad, cuts
def install_space(disk, *options):
    own = [folder + name for folder in (SET, SPARE) for name in FILES] + ["/" + name for name in (install.TOOL_DST, install.TOOL_DST + ".prev", r.KNOWN_JSON)]
    return boundary(disk, lambda disk, *more: run(disk, install.main, "--esp", work, *options, *more), MINIMUM, own, (["--check"], []))

def report(count, bad):
    print("%s, wrong: %d" % (count, len(bad)), *sorted(bad)[:4], sep="\n" if bad else "")

copy = top + "/copy"   # before-renewal-DATE in the repair folder
def undo(disk, *arguments):
    """Take a renewal back with the macOS tool."""
    return run(disk, r.main, "k114s_repair.py", "rescue-set", *(arguments or ("old-set", copy)), "--esp-dir", work)
half = lambda data: data[:len(data) // 2]
def whole(disk):
    return pair(disk, SET) in (new, old, oldest) or pair(disk, SPARE) in (new, old, oldest)

if command[0] == "everywhere":
    # From the disk as it is, follow every way on: the power goes before any change, the macOS tool rolls back, the renewal is taken
    # back, and each time a renewal is tried again. All of that can be cut short in turn.
    todo, seen, allowed, bad = [first], {}, [], {}
    lay({"/configured": None, **{"/configured" + name: data for name, data in zip(FILES, old)}}, copy)
    while todo:
        disk = todo.pop()
        if (key := frozenset(disk.items())) in seen:
            continue
        seen[key], after = rollback(disk)
        status, said, cuts, end = renew(disk)
        back, answer, back_cuts, back_end = undo(disk)
        allowed += [(frozenset(cut.items()), (seen[key], name_of.get(tuple(disk[path] for path in LIVE)))) for cut in cuts]
        for text in ([] if seen[key] in name_of.values() else ["rollback stage2 restores " + seen[key][:60]]) + \
                (wrong(end) if status == 0 else ["a renewal ends with %s" % said.strip()[-90:]]) + \
                ([] if (back, pair(back_end, SET), pair(back_end, SPARE)) == (0, old, old) else ["taken back, not both folders hold the old set"]):
            bad[text] = bad.get(text, 0) + 1
        todo += [after, end, *cuts, back_end, *back_cuts]
    if any(seen[cut] not in names for cut, names in allowed):
        problems.append("a power cut leaves neither the set that was there nor the one in use")
    for text, count in sorted(bad.items()):
        print("%d of %d disks: %s" % (count, len(seen), text))
    print("more than 30 disks: %s%s" % (len(seen) > 30, "".join("; " + p for p in sorted(set(problems)))))
elif command[0] == "damaged":
    # Every kind of set in use, of spare and of copy in macOS: whole, another set, mixed, half-written, damaged, not all there. With one whole
    # old set among the three, taking the renewal back must end with it in both folders, and a power cut must leave a whole set if there
    # was one. With none, nothing is written.
    kinds = {"new": new, "old": old, "oldest": oldest, "mixed": (new[0], old[1]), "the other mix": (old[0], new[1]), "half a Stage 2": (half(old[0]), old[1]),
             "half a tree": (old[0], half(old[1])), "one wrong byte in the Stage 2": (old[0][:-1] + b"?", old[1]), "one wrong byte in the tree": (old[0], old[1][:-1] + b"?"),
             "zeros": (bytes(len(old[0])), bytes(len(old[1]))), "swapped": old[::-1], "empty files": (b"", b""), "no tree": (old[0], None), "no Stage 2": (None, old[1]),
             "an empty folder": (None, None), "no folder": None}
    def put(where, kind):
        return {} if kind is None else {where: None, **{where + name: data for name, data in zip(FILES, kind) if data is not None}}
    beside = {path: data for path, data in first.items() if not path.startswith(SET)}
    small = {**{path: data for path, data in beside.items() if "promotion" not in path}, "/m1n1/boot.bin": b"x", "/vendorfw": None}
    bad, tried, taken_back, refused, cut_count = set(), {}, 0, 0, 0
    for copy_name, in_copy in kinds.items():
        lay({"/other": None, **put("/configured", in_copy)}, copy)
        for set_name, in_set in kinds.items():
            for spare_name, in_spare in kinds.items():
                start, names = {**small, **put(SET, in_set), **put(SPARE, in_spare)}, "%s, spare %s, copy %s" % (set_name, spare_name, copy_name)
                status, said, cuts, end = undo(start)
                if old not in (in_copy, in_set, in_spare):
                    refused += 1
                    if status != 1 or "Nothing written" not in said or cuts or end != start:
                        bad.add("%s: is not refused: %d %s" % (names, status, said[-90:]))
                    continue
                taken_back += 1
                if status or end != {**small, **put(SET, old), **put(SPARE, old)}:
                    bad.add("%s: ends %d with %s and %s: %s" % (names, status, *[name_of.get(pair(end, where), "no whole set") for where in (SET, SPARE)], said[-90:]))
                for cut in cuts:
                    cut_count += 1
                    if whole(start) and not whole(cut):
                        bad.add("%s: cut short, it leaves no whole set" % names)
                    key = in_copy == old, frozenset(cut.items())
                    if key not in tried:
                        tried[key] = undo(cut)
                    if tried[key][0] or tried[key][3] != {**small, **put(SET, old), **put(SPARE, old)}:
                        bad.add("%s: a second try ends %d: %s" % (names, tried[key][0], tried[key][1][-90:]))
            if copy_name == "old":
                for spare_name, in_spare in kinds.items():
                    status, said, _, end = renew({**beside, **put(SET, in_set), **put(SPARE, in_spare)})
                    if status or wrong(end):
                        bad.add("%s, spare %s: a renewal ends with %s %s" % (set_name, spare_name, said[-90:], wrong(end)))
    # Without the folder, with a wrong name, and without the partition.
    lay(put("/configured", old), copy)
    renewed, done = {**small, **put(SET, new), **put(SPARE, old)}, {**small, **put(SET, old), **put(SPARE, old)}
    for what, disk, arguments, good in (("no folder", renewed, ["old-set"], 0), ("no such folder", renewed, ["old-set", copy + "/none"], 0),
                                        ("already done", done, ["old-set", copy], 0), ("a set that is nowhere", renewed, ["oldest-set", copy], 1),
                                        ("an unknown name", renewed, ["old", copy], 1), ("no name", renewed, [""], 1), ("no partition", {"/other": None}, ["old-set", copy], 1)):
        status, said, cuts, end = undo(disk, *arguments)
        if status != good or end != (disk if good else done) or (what == "already done" and (cuts or "nothing written" not in said)):
            bad.add("%s: ends %d: %s" % (what, status, said[-90:]))
    print("%d taken back, %d refused, more than 5000 cuts: %s, wrong: %d" % (taken_back, refused, cut_count > 5000, len(bad)), *sorted(bad)[:4], sep="\n" if bad else "")
elif command[0] == "space":
    # How low the free space gets, measured, for three sizes of cluster. Then the power goes at every moment, and rollback and a
    # second run must still have their room.
    bad = []
    for cluster in (512, 32768, 4096):
        wrong_here, cuts = install_space(first, "--configured")
        bad += wrong_here
    lowest = lambda disks: size - max(map(used, disks))
    for number, disk in enumerate(cuts):
        restored, after = rollback(disk)
        if restored not in ("old", "new"):
            bad.append("cut %d: rollback stage2 restores %s" % (number, restored))
        larger = max(0, used(after) - used(disk))   # the older Stage 2 is the larger one: that space the rollback took, not the renewal
        for what, disk, more in (("a second run", disk, 0), ("a second run after the rollback", after, larger)):
            size += more
            preview, (status, said, changes, end) = renew(disk, "--check")[0], renew(disk)
            if (preview, status, wrong(end)) != (0, 0, []) or lowest([disk, *changes, end]) < MINIMUM:
                bad.append("cut %d: %s: %s %s %s, lowest %d: %s" % (number, what, preview, status, wrong(end), lowest([disk, *changes, end]), said.strip()[-90:]))
            size -= more
    report("more than 12 cuts: %s" % (len(cuts) > 12), bad)
elif command[0] == "mac-space":
    # Both commands of the macOS tool on the smallest disk they accept, for three sizes of cluster: from no folder at all, from folders that are
    # missing, replaced or half replaced, and with what a renewal that was cut short left. Then the power goes at every moment, and the same
    # command must finish on the same disk, and keep the reserve on the smallest one that it accepts then. Also with the '._' file that macOS may put
    # beside a temporary one, whether that one is still there or not. Files that only look like those stay.
    lay({"/configured": None, **{"/configured" + name: data for name, data in zip(FILES, old)}}, copy)
    def put(where, stage2, tree):
        return {where: None, **{where + name: data for name, data in zip(FILES, (stage2, tree)) if data is not None}}
    bare = {path: data for path, data in first.items() if not path.startswith("/k114s-repair") and path != "/limine.conf"}
    others = {"/other.k114s-new": b"o", "/limine.conf.k114s-new": b"o", "/._boot-ctxr.bin.k114s-new": b"o", "/vendorfw/._k114s.dtb.k114s-new": b"o", "/vendorfw/._notes": b"o"}
    bare.update({"/m1n1/boot.bin": b"x", "/vendorfw": None, "/limine.conf": first["/limine.conf"], **others})
    small, half_new = {**bare, "/k114s-repair": None, LIVE[1]: new[1]}, {SET + FILES[0] + r.STAGED: new[0][:len(new[0]) // 2]}
    undos = [bare, small, *({**small, **more} for more in (
        put(SET, *new), {**put(SET, *new), **put(SPARE, *new)}, {**put(SET, *new), **put(SPARE, *oldest)}, {**put(SET, *oldest), **put(SPARE, *old)}, put(SPARE, *new),
        put(SET, *old), {**put(SET, *old), **put(SPARE, *oldest)}, put(SET, new[0], old[1]), put(SET, None, old[1]), {**put(SET, *old), **put(SPARE, *old)},
        {**put(SET, *old), **put(SPARE, *old), **half_new}, {**put(SET, *old), **put(SPARE, *oldest), **half_new}))]
    armed, no_live = {r.TRIAL_MARKER: b"armed\nm1n1/trial.bin\n"}, {path: data for path, data in small.items() if not path.startswith("/m1n1") and path not in LIVE}
    armed = {"/" + path: data for path, data in armed.items()}
    rollbacks = [{**small, **put(SET, *old)}, {**small, **put(SET, *old), **armed}, {**small, **put(SPARE, *oldest)}, {**no_live, **put(SET, *old)}, {**small, **put(SET, *new), **armed},
                 {**small, **put(SET, *new)}, {**small, **put(SET, *old), LIVE[0] + r.STAGED: new[0][:len(new[0]) // 2]}]
    bad, count = [], 0
    share = int(command[1])   # three processes share the starting points
    for what, act, starts, own in (("rescue-set", undo, undos, [folder + name for folder in (SPARE, SET) for name in FILES]), ("rollback stage2", run_rollback, rollbacks, [*LIVE, *armed])):
        for number, start in list(enumerate(starts))[share::3]:
            for cluster in (512, 32768, 4096):
                wrong_here, cuts = boundary(start, act, r.ROLLBACK_RESERVE, own)
                goal, first_size = act(start)[3], size
                if not others.items() <= goal.items():
                    wrong_here.append("a file of something else is gone")
                for cut in cuts:
                    small_files = {path: bytes(100) for path in left_by(own) if "/._" in path and os.path.dirname(path) in cut}
                    beside = {path: data for path, data in small_files.items() if path.replace("/._", "/") in cut}
                    for left, together in ((cut, False), ({**cut, **beside}, False), ({**cut, **beside}, True), ({**cut, **small_files}, False)):
                        count, size = count + 1, first_size
                        status, said, _, end = act(left)
                        if status or end != goal:
                            wrong_here.append("%d-byte clusters: a second try ends %d %s: %s" % (cluster, status, sorted(set(end) ^ set(goal)), said.strip()[-120:]))
                        if cluster == 4096:
                            wrong_here += ["after a cut: " + text for text in boundary(left, act, r.ROLLBACK_RESERVE, own)[0]]
                together = False
                bad += ["%s %d: %s" % (what, number, text) for text in wrong_here]
    report("more than 300 cuts: %s" % (count > 300), set(bad))
elif command[0] == "tool-space":
    # The same for the run that only puts the tool there: with no tool yet, with an older one of the same size, with one before that too,
    # and without the folder; and again from every disk that a power cut leaves. The tool and its list are always whole. The tool that was
    # there is kept if the list has its hash, or if there is no .prev; a damaged one never replaces a .prev, also when Python can read it.
    TOOL, LIST, PREV = "/" + install.TOOL_DST, "/" + r.KNOWN_JSON, "/" + install.TOOL_DST + ".prev"
    with open(repo + "/macos/tools/k114s_repair.py", "rb") as stream:
        now = stream.read()
    before, earlier = now[:-1] + b"#", now[:5000]
    listed = {LIST: b'{"tool": "%s", "loaders": [], "trailers": []}' % h(before).encode()}
    options, others = ("--loader", os.environ["LOADER"]), {"/k114s-repair/other.k114s-new": b"o", "/k114s-repair/configured/._notes": b"o", "/m1n1/boot-ctxr.bin.k114s-new": b"o"}
    one_bit = lambda tool: tool[:3000] + bytes([tool[3000] ^ 1]) + tool[3001:]
    first.update(others)
    starts = [(first, None), ({**first, TOOL: before}, before), ({**first, TOOL: before, **listed}, before), ({**first, TOOL: before, PREV: earlier, LIST: b"{}"}, earlier),
              ({**first, TOOL: before, PREV: earlier, **listed}, before), ({**first, TOOL: before, PREV: before}, before), ({**first, TOOL: now, PREV: before}, before),
              ({path: data for path, data in first.items() if path != os.path.dirname(TOOL)}, None),
              ({**first, TOOL: one_bit(before), PREV + ".k114s-new": before[:8192], **listed}, None), ({**first, TOOL: one_bit(before), PREV: earlier, PREV + ".k114s-new": before[:8192], **listed}, earlier)]
    exact = len(starts)
    end_lines = now.index(b'\nif __name__ == "__main__":')
    readable = [now[:end_lines], b"", before + b"rot", before + b"\n# more\n", before.replace(b"RESERVE = 8", b"RESERVE = 0"), before.replace(b"Python 3.9", b"Python 3.8")]
    for damaged in readable:
        compile(damaged, "tool", "exec")
    for damaged in readable + [now[:40000], bytes(len(now)), now[:50000] + bytes(4096) + now[54096:], now[:50000] + b"\xff" + now[50001:]]:
        starts += [({**first, TOOL: damaged, PREV: earlier}, earlier), ({**first, TOOL: damaged, PREV: earlier, **listed}, earlier), ({**first, TOOL: damaged, **listed}, None)]
    bad, count, act, share = [], 0, lambda disk: run(disk, install.main, "--esp", work, *options), int(command[1])   # as above
    for number, (start, kept) in list(enumerate(starts))[share::3]:
        for cluster in (512, 32768, 4096) if number < exact else ():
            bad += install_space(start, *options)[0]
        if number >= exact:
            size = 1 << 40
        _, _, cuts, end = act(start)
        if end.get(TOOL) != now or not end.get(LIST) or end.get(PREV) != kept or not others.items() <= end.items():
            bad.append("start %d: the run does not end with the tool, its list and the good tool before it" % number)
        for cut in cuts:
            count += 1
            if cut.get(TOOL) not in (start.get(TOOL), now) or cut.get(LIST) not in (start.get(LIST), end.get(LIST)):
                bad.append("a power cut leaves half a tool or half a list")
            if cut.get(PREV) not in (start.get(PREV), kept):
                bad.append("a power cut leaves a damaged older tool")
            if number < exact:
                bad += install_space(cut, *options)[0]
            status, said, _, after = act(cut)
            if status or after != end:
                bad.append("start %d: a second run after a cut ends %d: %s" % (number, status, sorted(path for path in {*after, *end} if after.get(path) != end.get(path))))
            if number < exact and cut.get(TOOL):   # one bit of the tool that is there changes before the second run
                bad += ["after a cut, and a damaged tool: " + text for text in install_space({**cut, TOOL: one_bit(cut[TOOL])}, *options)[0]]
            if cut.get(TOOL) and cut.get(PREV):   # or more of it
                tight, size = size, 1 << 40
                status, said, _, after = act({**cut, TOOL: cut[TOOL] + b"rot"})
                size = tight
                if status or (after.get(TOOL), after.get(PREV)) != (now, cut[PREV]):
                    bad.append("start %d: a second run with a damaged tool ends %d, .prev kept: %s" % (number, status, after.get(PREV) == cut[PREV]))
    # What one kind of run leaves when it is cut short makes no difference to the other kind either.
    size = 1 << 40
    installed = act(first)[3]
    for cut in run(installed, install.main, "--esp", work, "--configured")[2][share::3]:
        bad += ["a renewal that was cut short, then the tool: " + text for text in install_space({**cut, TOOL: one_bit(now)}, *options)[0]]
        size = 1 << 40
    for cut in act({**first, TOOL: before})[2][share::3]:
        if cut[TOOL] == now:
            bad += ["the tool, cut short, then a renewal: " + text for text in install_space({**cut, PREV + ".k114s-new": before[:8192]}, "--configured")[0]]
            size = 1 << 40
    report("more than 80 cuts: %s" % (count > 80), set(bad))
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
out=$(FREE=95050000 RS --loader "$L"); ok "a normal run keeps 95 MB free too" "$? $(grep -c 'free.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
{ cat "$R/macos/tools/k114s_repair.py"; echo '# older'; } > "$E/k114s-repair/promotion/k114s_repair.py"; rm -f "$E/k114s-repair/known-loaders.json"; cp -r "$E" "$W/older-tool"
for case in "CUT=1" "CUT=2" "CUT=3" "ROT=k114s-repair/promotion/k114s_repair.py"; do
  mkset older-tool; out=$(export "$case"; RS --loader "$L"); rc=$?
  ok "a normal run with a write error ($case) says so and leaves nothing half-written" "$rc $(grep -c 'stopped (.*Run this again' <<< "$out") $(left)" "1 1 0"
  RS --loader "$L" > /dev/null; ok "and running it again finishes, with the older tool as .prev" "$? $(tools)" "0 0 $(sha256sum < "$W/older-tool/k114s-repair/promotion/k114s_repair.py")"
done
# The tool is 22 clusters large, and for a moment there are two more of it. 95,178,752 bytes would leave 94,998,528.
mkset no-tool; { head -c -1 "$R/macos/tools/k114s_repair.py"; echo '#'; } | head -c "$(stat -c %s "$R/macos/tools/k114s_repair.py")" > "$E/k114s-repair/promotion/k114s_repair.py"; before=$(sum "$E")
clusters=$(( (2 * (($(stat -c %s "$R/macos/tools/k114s_repair.py") + 4095) / 4096) + 23194) * 4096 ))
for option in --check ""; do
  out=$(FREE=$((clusters - 4096)) RS --loader "$L" $option)
  ok "a normal run counts whole clusters (${option:-no --check})" "$? $(grep -c 'free.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
done
out=$(FREE=$clusters RS --loader "$L"); ok "and with one cluster more it runs" "$?" 0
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

# However often it is cut short, rolled back or taken back: a whole pair to restore, and a renewal that says it worked leaves two whole
# pairs. It starts from an old set alone, and from one with a spare from an earlier renewal.
part() { # part NAME COMMAND...: run it beside the others, on a copy
  mkdir "$W/$1"; cp -r "$E" "$W/old" "$W/oldest" "$W/new.dtb" "$W/$1/"; LOADER=${LOADER:-$L} python3 -B -I "$W/rs.py" "$R" "$W/$1" "${@:2}" > "$W/$1/out" 2>&1 &
}
mkset; part alone everywhere
part damaged damaged
cp -r "$W/oldest" "$S.prev"; part spare everywhere
mkset no-tool; cp "$L" "$W/small.bin"; for share in 0 1 2; do LOADER=$W/small.bin part tool$share tool-space $share; done
build 9000 40000 5000 52000 9000 30000 200   # sizes of a few clusters each
for share in 0 1 2; do part mac$share mac-space $share; done

# The same with the real sizes (docs/k114s-boot.md): the free space never goes below the space guard's 95 MB.
build 400969 4079616 254801 4161536 255700 3850240 250918
ok "the real sizes" "$(stat -c %s "$E/m1n1/boot-ctxr.bin" "$W"/old*/boot-ctxr.bin | tr '\n' ' ')" "4735386 4818205 4502127 "
RS --loader "$L" > /dev/null; cp -r "$E" "$W/real"; before=$(sum "$E")
for option in --check ""; do
  mkset real; out=$(FREE=12288000 RS --configured $option); ok "with 12 MB free nothing is written (${option:-no --check})" "$? $(grep -c 'free.*nothing written' <<< "$out") $(sum "$E")" "1 1 $before"
done
good="more than 12 cuts: True, wrong: 0"
mkset real; part real-alone space
cp -r "$W/oldest" "$S.prev"; part real-spare space
wait
all="more than 30 disks: True"
ok "power cuts, rollbacks and taking it back in any order: always a whole set, and in the end a whole spare" "$(cat "$W/alone/out")" "$all"
ok "the same with an older set as spare" "$(cat "$W/spare/out")" "$all"
ok "taking a renewal back, with every kind of set in use, spare and copy in macOS" "$(cat "$W/damaged/out")" "721 taken back, 3375 refused, more than 5000 cuts: True, wrong: 0"
ok "the space a renewal needs, and a rollback and a second run after every cut" "$(cat "$W/real-alone/out")" "$good"
ok "the same with an older set as spare" "$(cat "$W/real-spare/out")" "$good"
ok "the space a normal run needs, a second run after every cut, and never a damaged tool over the good one before it" "$(cat "$W"/tool[012]/out)" "$(printf 'more than 80 cuts: True, wrong: 0\n%.0s' 1 2 3)"
ok "the space that rescue-set and rollback stage2 need, and a second try after every cut on the same disk" "$(cat "$W"/mac[012]/out)" "$(printf 'more than 300 cuts: True, wrong: 0\n%.0s' 1 2 3)"

echo "macOS tool ESP copy and Stage 2 list tests: $pass passed, $fail failed"; [ "$fail" = 0 ]
