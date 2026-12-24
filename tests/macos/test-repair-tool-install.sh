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
import contextlib, hashlib, importlib.machinery, importlib.util, io, os, re, shutil, subprocess, sys, types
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

def boundary(disk, *options):
    """The installer on DISK with exactly the minimum left at its worst moment, and with one cluster less. What is wrong, and the
    disks that a power cut could leave."""
    global size
    size = 1 << 40
    clean = {path: data for path, data in disk.items() if not path.endswith(".k114s-new")}   # it removes those of a cut run first
    _, _, cuts, end = run(clean, install.main, "--esp", work, *options)
    enough = max(map(used, [clean, *cuts, end])) + -(-MINIMUM // cluster) * cluster
    size, bad = enough, []
    for more in (["--check"], []):
        status, said, cuts, end = run(disk, install.main, "--esp", work, *options, *more)
        if status or size - max(map(used, [end, *cuts])) < min(MINIMUM, size - used(disk)):
            bad.append("%d-byte clusters, just enough %s: %d, %d free, %s" % (cluster, more, status, size - max(map(used, [end, *cuts])), said[-90:]))
    size = enough - cluster
    for more in (["--check"], []) if end != clean else ():
        status, said, changes, after = run(disk, install.main, "--esp", work, *options, *more)
        if status != 1 or "nothing written" not in said or changes or after != disk:
            bad.append("%d-byte clusters, one too few %s: %d, %s" % (cluster, more, status, said[-90:]))
    size = enough
    return bad, cuts

def report(count, bad):
    print("%s, wrong: %d" % (count, len(bad)), *sorted(bad)[:4], sep="\n" if bad else "")

# The commands of a step on docs/macos-repair.md, run in a folder that stands for the repair folder in macOS. With a folder to WATCH, it
# is kept as it is before every command that can change it, and with every file empty and half-written.
SHELL = """
sync() { :; }
[ -n "$WATCH" ] || return
moment() { command cp -r "$WATCH" "$SNAPS/$EPOCHREALTIME"; }
before() { case $1 in *">"*) moment ;; "cd "*|"cmp "*|"echo "*|"["*|"for "*|to=*|saved=*|sha256sum*|sync) ;; *) moment ;; esac; }
cat() { local half=$(($(stat -c %s "$1") / 2)); moment; head -c $half "$1"; moment; tail -c +$((half + 1)) "$1"; }
cp() { # FILE... FOLDER as it is, and -R FOLDER... FOLDER file by file
  [ "$1" = -R ] || { command cp "$@"; return; }
  local to=${@: -1} from file
  for from in "${@:2:$#-2}"; do mkdir "$to/${from##*/}"; for file in "$from"/*; do cat "$file" > "$to/${from##*/}/${file##*/}"; done; done
}
trap 'before "$BASH_COMMAND"' DEBUG
"""
mac, snaps = top + "/mac", top + "/snaps"
def on_the_page(begin, watch):
    """(exit status, what it said, the folder WATCH at every moment). WATCH can be ""."""
    with open(repo + "/docs/macos-repair.md", encoding="utf-8") as page:
        text = page.read().split(begin)[1].split("```sh\n")[1].split("```")[0]
    text = "\n".join(line for line in text.split("\n") if not re.search("diskutil|k114s_repair.py|k114s-repair status", line))
    for old_text, new_text in (("sudo ", ""), ("sh -ec", "bash -ec"), ("shasum -a 256", "sha256sum"), ("/Volumes/EFI", work), ("/boot/efi", work),
                               ("before-renewal-DATE", next((name for name in os.listdir(mac) if name.startswith("before")), "none"))):
        text = text.replace(old_text, new_text)
    shutil.rmtree(snaps, ignore_errors=True); os.mkdir(snaps)
    with open(top + "/shell", "w") as stream:
        stream.write(SHELL)
    done = subprocess.run(["bash", "-c", text], cwd=mac, env={**os.environ, "BASH_ENV": top + "/shell", "WATCH": watch, "SNAPS": snaps},
                          capture_output=True, text=True)
    return done.returncode, done.stdout + done.stderr, [load(snaps + "/" + name) for name in sorted(os.listdir(snaps))]
def save(disk):
    """Step 2: the copy in the repair folder. Every state of that folder, the finished one last."""
    lay(disk, work); shutil.rmtree(mac, ignore_errors=True); os.mkdir(mac)
    status, said, states = on_the_page("2. In macOS, copy the tool", mac)
    if status or load(work) != disk:
        print("the copy was not made: %d %s" % (status, said[-200:]))
    return [*states, load(mac)]
undone = {}
def undo(disk, watch=True):
    """Take a renewal back, with the copy in the repair folder: (exit status, what it said, the disks a power cut could leave, the end)."""
    inside = lambda some: {path: data for path, data in some.items() if path.startswith(SET)}
    beside = lambda some: {path: data for path, data in some.items() if not path.startswith(SET)}
    outside = beside(disk)
    if (key := (watch, frozenset(inside(disk).items()))) not in undone:
        lay(disk, work)
        status, said, states = on_the_page("**Take a renewal back.**", work if watch else "")
        states.append(load(work))
        if any(beside(state) != outside for state in states):
            problems.append("taking a renewal back changes something else")
        undone[key] = status, said, [dict(state) for state in {frozenset(inside(state).items()) for state in states}], inside(states[-1])
    status, said, cuts, end = undone[key]
    return status, said, [{**outside, **cut} for cut in cuts], {**outside, **end}
half = lambda data: data[:len(data) // 2]
def whole(disk):
    return pair(disk, SET) in (new, old, oldest) or pair(disk, SPARE) in (new, old, oldest)

if command[0] == "everywhere":
    # From the disk as it is, follow every way on: the power goes before any change, the macOS tool rolls back, the renewal is taken
    # back, and each time a renewal is tried again. All of that can be cut short in turn.
    todo, seen, allowed, bad = [first], {}, [], {}
    save(first)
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
    print("more than 100 disks: %s%s" % (len(seen) > 100, "".join("; " + p for p in sorted(set(problems)))))
elif command[0] == "damaged":
    # Spares no renewal leaves, beside every kind of set: another set, half a file, one file, an empty folder, nothing. Taking the renewal
    # back must end with both folders right, and while the set in use is whole a power cut must leave a whole one.
    kinds = {"new": new, "old": old, "oldest": oldest, "mixed": (new[0], old[1]), "the other mix": (old[0], new[1]), "half a Stage 2": (half(old[0]), old[1]),
             "half a tree": (old[0], half(old[1])), "empty files": (b"", b""), "no tree": (old[0], None), "no Stage 2": (None, old[1]),
             "an empty folder": (None, None), "no folder": None}
    def put(where, kind):
        return {} if kind is None else {where: None, **{where + name: data for name, data in zip(FILES, kind) if data is not None}}
    save(first)
    rest, bad, count = {path: data for path, data in first.items() if not path.startswith(SET)}, set(), 0
    for set_name, in_set in kinds.items():
        for spare_name, in_spare in kinds.items():
            start, count = {**rest, **put(SET, in_set), **put(SPARE, in_spare)}, count + 1
            status, said, cuts, end = undo(start)
            for cut in [*cuts, end]:
                again = undo(cut, watch=False)
                if (again[0], pair(again[3], SET), pair(again[3], SPARE)) != (0, old, old):
                    bad.add("%s, spare %s: a second try leaves %s and %s" % (set_name, spare_name, *[name_of.get(pair(again[3], where), "no whole set") for where in (SET, SPARE)]))
                if not whole(cut) and (pair(start, SET) in (new, old, oldest) or pair(start, SPARE) == old):
                    bad.add("%s, spare %s: cut short, it leaves no whole set" % (set_name, spare_name))
            if status or (pair(end, SET), pair(end, SPARE)) != (old, old):
                bad.add("%s, spare %s: ends %d with %s and %s" % (set_name, spare_name, status, *[name_of.get(pair(end, where), "no whole set") for where in (SET, SPARE)]))
            status, said, _, end = renew(start)
            if status or wrong(end):
                bad.add("%s, spare %s: a renewal ends with %s %s" % (set_name, spare_name, said[-90:], wrong(end)))
    report("%d disks" % count, bad | set(problems))
elif command[0] == "copies":
    # A copy that was cut short or damaged later: either it brings back the whole old set, or nothing is written.
    copies, bad, used_copies = save(first), set(), 0
    finished, start = copies[-1], {**first, **{SET + name: data for name, data in zip(FILES, new)}}
    for path, data in finished.items():
        if data:
            copies += [{**finished, path: half(data)}, {**finished, path: data[:-1] + b"?"}, {other: finished[other] for other in finished if other != path}]
    for number, copy in enumerate(copies):
        undone.clear(); lay(copy, mac)
        status, said, cuts, end = undo(start)
        used_copies += status == 0
        if (pair(end, SET), pair(end, SPARE)) != (old, old) if status == 0 else any(cut != start for cut in [*cuts, end]):
            bad.add("copy %d: ends %d and leaves %s and %s" % (number, status, *[name_of.get(pair(end, where), "no whole set") for where in (SET, SPARE)]))
    if not 0 < used_copies < len(copies) - 10:
        bad.add("%d of %d copies were accepted" % (used_copies, len(copies)))
    undone.clear(); lay(finished, mac)
    status, said, cuts, end = undo({"/other": None})   # nothing is mounted there
    if status == 0 or any(cut != {"/other": None} for cut in [*cuts, end]):
        bad.add("without the partition it still writes: %d" % status)
    report("more than 20 copies: %s" % (len(copies) > 20), bad | set(problems))
elif command[0] == "space":
    # How low the free space gets, measured, for three sizes of cluster. Then the power goes at every moment, and rollback and a
    # second run must still have their room.
    bad = []
    for cluster in (512, 32768, 4096):
        wrong_here, cuts = boundary(first, "--configured")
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
elif command[0] == "tool-space":
    # The same for the run that only puts the tool there: with no tool yet, with an older one of the same size, with one before that too,
    # and without the folder; and again from every disk that a power cut leaves. The tool and its list are always whole, and the
    # tool that was there is kept.
    TOOL, LIST = "/" + install.TOOL_DST, "/" + r.KNOWN_JSON
    with open(repo + "/macos/tools/k114s_repair.py", "rb") as stream:
        now = stream.read()
    before, earlier = now[:-1] + b"#", now[:5000]
    options = ("--loader", os.environ["LOADER"])
    starts = [first, {**first, TOOL: before}, {**first, TOOL: before, TOOL + ".prev": earlier, LIST: b"{}"}, {**first, TOOL: before, TOOL + ".prev": before},
              {path: data for path, data in first.items() if path != os.path.dirname(TOOL)}]
    bad, count = [], 0
    for start in starts:
        for cluster in (512, 32768, 4096):
            wrong_here, cuts = boundary(start, *options)
            bad += wrong_here
        _, _, _, end = run(start, install.main, "--esp", work, *options)
        if end.get(TOOL) != now or not end.get(LIST) or end.get(TOOL + ".prev") != start.get(TOOL):
            bad.append("the run does not end with the tool, its list and the tool before it")
        for cut in cuts:
            count += 1
            if cut.get(TOOL) not in (start.get(TOOL), now) or cut.get(LIST) not in (start.get(LIST), end.get(LIST)):
                bad.append("a power cut leaves half a tool or half a list")
            bad += boundary(cut, *options)[0]
            status, said, _, after = run(cut, install.main, "--esp", work, *options)
            if status or after != end:
                bad.append("a second run after a cut ends %d: %s" % (status, sorted(path for path in {*after, *end} if after.get(path) != end.get(path))))
    report("more than 50 cuts: %s" % (count > 50), set(bad))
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
printf '# older\n' > "$E/k114s-repair/promotion/k114s_repair.py"; rm "$E/k114s-repair/known-loaders.json"; cp -r "$E" "$W/older-tool"
for case in "CUT=1" "CUT=2" "CUT=3" "ROT=k114s-repair/promotion/k114s_repair.py"; do
  mkset older-tool; out=$(export "$case"; RS --loader "$L"); rc=$?
  ok "a normal run with a write error ($case) says so and leaves nothing half-written" "$rc $(grep -c 'stopped (.*Run this again' <<< "$out") $(left)" "1 1 0"
  RS --loader "$L" > /dev/null; ok "and running it again finishes" "$? $(cmp "$E/k114s-repair/promotion/k114s_repair.py" "$R/macos/tools/k114s_repair.py" 2>&1)" "0 "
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
part() { # part NAME COMMAND: run it beside the others, on a copy
  mkdir "$W/$1"; cp -r "$E" "$W/old" "$W/oldest" "$W/new.dtb" "$W/$1/"; LOADER=${LOADER:-$L} python3 -B -I "$W/rs.py" "$R" "$W/$1" "$2" > "$W/$1/out" 2>&1 &
}
mkset; part alone everywhere
part damaged damaged
cp -r "$W/oldest" "$S.prev"; part spare everywhere; part copies copies
mkset no-tool; cp "$L" "$W/small.bin"; LOADER=$W/small.bin part tool tool-space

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
all="more than 100 disks: True"
ok "power cuts, rollbacks and taking it back in any order: always a whole set, and in the end a whole spare" "$(cat "$W/alone/out")" "$all"
ok "the same with an older set as spare" "$(cat "$W/spare/out")" "$all"
ok "taking a renewal back with a stale, half-written or missing spare" "$(cat "$W/damaged/out")" "144 disks, wrong: 0"
ok "a copy in macOS that is damaged or not finished is never used" "$(cat "$W/copies/out")" "more than 20 copies: True, wrong: 0"
ok "the space a renewal needs, and a rollback and a second run after every cut" "$(cat "$W/real-alone/out")" "$good"
ok "the same with an older set as spare" "$(cat "$W/real-spare/out")" "$good"
ok "the space a normal run needs, and a second run after every cut" "$(cat "$W/tool/out")" "more than 50 cuts: True, wrong: 0"

echo "macOS tool ESP copy and Stage 2 list tests: $pass passed, $fail failed"; [ "$fail" = 0 ]
