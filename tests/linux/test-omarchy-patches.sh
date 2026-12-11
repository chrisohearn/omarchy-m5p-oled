#!/bin/bash
# Fake-root tests of linux/omarchy-patches-install, linux/omarchy-patches-apply and their hook.
#   usage: test-omarchy-patches.sh LINUX_DIR [OMARCHY_SRC]
# OMARCHY_SRC, if given, is an omacom/omarchy checkout at the revision the machine runs; the real
# patches in patches/omarchy/ are then checked to apply to it without fuzz, and to come out again.
set -u
L=$(cd "$1" && pwd); P=$(cd "$L/../patches/omarchy" && pwd); INSTALL=$L/omarchy-patches-install
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got '$2' want '$3'"; fi; }
BASE=$(mktemp -d "${TMPDIR:-/tmp}/k114s-omarchy-patches-test.XXXXXX") || exit 1
BASE=$(cd -- "$BASE" && pwd) || exit 1
trap 'rm -rf "$BASE"' EXIT

# "Omarchy" scripts as the package ships them, and the package database's record of them.
orig() { mkdir -p "$1/usr/bin"
  printf '#!/bin/bash\n# one\nkey=user\necho "$key"\n# end\n' > "$1/usr/bin/omarchy-a"
  printf '#!/bin/bash\n# two\ncache=user\necho "$cache"\n# end\n' > "$1/usr/bin/omarchy-b"
  printf 'one\n' > "$1/usr/bin/omarchy-c"
  printf 'a\nb\nc\nd\n' > "$1/usr/bin/omarchy-x"
  chmod 755 "$1"/usr/bin/omarchy-*; }
fixed() { sed -i 's/^key=user$/key=user-org/' "$1/usr/bin/omarchy-a"; sed -i 's/^cache=user$/cache=user-org/' "$1/usr/bin/omarchy-b"; }
shipped() { # record the files now under $1/usr (but /usr/local) as what the package installed
  local d=$1/var/lib/pacman/local/omarchy-dev-1-1 f; mkdir -p "$d"
  (cd "$1" && find usr -path usr/local -prune -o -type f -print | LC_ALL=C sort) | while read -r f; do
    echo "./$f time=1.0 size=$(stat -c %s "$1/$f") sha256digest=$(sha256sum "$1/$f" | cut -c1-64)"; done | gzip > "$d/mtree"; }
# A patch in Omarchy's tree layout (a/bin/...) between two versions of one file.
mkpatch() { local out=$1 file=$2; mkdir -p "$BASE/mp"; printf "$3" > "$BASE/mp/old"; printf "$4" > "$BASE/mp/new"
  diff -u "$BASE/mp/old" "$BASE/mp/new" | sed "1s#^--- .*#--- a/bin/$file#; 2s#^+++ .*#+++ b/bin/$file#" > "$out"; }
SRC=$BASE/src; mkdir -p "$SRC" "$BASE/a" "$BASE/b"; orig "$BASE/a"; orig "$BASE/b"; fixed "$BASE/b"
{ echo "A test fix. Free text before the diff is ignored by patch."; echo
  for f in omarchy-a omarchy-b; do diff -u "$BASE/a/usr/bin/$f" "$BASE/b/usr/bin/$f" | sed "1s#^--- .*#--- a/bin/$f#; 2s#^+++ .*#+++ b/bin/$f#"; done; } > "$SRC/0001-test.patch"
sumof() { cat "$1/usr/bin/omarchy-a" "$1/usr/bin/omarchy-b" | sha256sum | cut -c1-64; }
ORIG=$(sumof "$BASE/a"); FIXED=$(sumof "$BASE/b")
mk() { local r; r=$(mktemp -d "$BASE/root.XXXXXX"); orig "$r"; shipped "$r"; echo "$r"; }
inst() { K114S_ROOT=$1 K114S_OMARCHY_PATCHES_SRC=${2:-$SRC} bash "$INSTALL" "${@:3}" 2>&1; }
apply() { K114S_ROOT=$1 bash "$1/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1; }
leftovers() { find "$1/usr" \( -name '*.orig' -o -name '*.rej' \) | wc -l | tr -d ' '; }
x() { tr '\n' ' ' < "$1/usr/bin/omarchy-x"; }
installed() { (cd "$1/usr/local/lib/omarchy-k114s/omarchy-patches" && ls *.patch 2>/dev/null) | tr '\n' ' '; }
markers() { (cd "$1/usr/local/lib/omarchy-k114s/omarchy-patches" && ls *.applied 2>/dev/null) | tr '\n' ' '; }

r=$(mk); out=$(inst "$r"); rc=$?
ok "install: succeeds" "$rc" 0
ok "install: fix applied" "$(sumof "$r")" "$FIXED"
ok "install: reports applied" "$(grep -c '0001-test: applied' <<<"$out")" 1
ok "install: modes kept" "$(stat -c %a "$r/usr/bin/omarchy-a" "$r/usr/bin/omarchy-b" | tr '\n' ' ')" "755 755 "
ok "install: hook in place" "$(test -f "$r/etc/pacman.d/hooks/03-k114s-omarchy-patches.hook" && echo yes)" yes
ok "install: applier and its library" "$(test -x "$r/usr/local/lib/omarchy-k114s/omarchy-patches-apply" && test -f "$r/usr/local/lib/omarchy-k114s/omarchy-patches-lib.sh" && echo yes)" yes
ok "install: no .orig or .rej" "$(leftovers "$r")" 0
ok "install: applied-here record written" "$(markers "$r")" "0001-test.applied "
out=$(apply "$r"); ok "again: in place" "$(grep -c '0001-test: in place' <<<"$out")" 1
ok "again: files unchanged" "$(sumof "$r")" "$FIXED"
out=$(inst "$r"); ok "reinstall: in place, unchanged" "$(grep -c 'in place' <<<"$out"):$(sumof "$r")" "1:$FIXED"

# An Omarchy update puts the shipped files back; the hook's run re-applies the fix.
orig "$r"; out=$(apply "$r"); rc=$?
ok "after update: re-applied" "$rc:$(sumof "$r")" "0:$FIXED"

# Omarchy changes the lines the fix touches: nothing written, reported, transaction not failed.
orig "$r"; sed -i 's/^key=user$/key=account/' "$r/usr/bin/omarchy-a"; changed=$(sumof "$r")
out=$(apply "$r"); rc=$?
ok "changed upstream: exit 0" "$rc" 0
ok "changed upstream: reported" "$(grep -c 'does not fit this Omarchy build' <<<"$out")" 1
ok "changed upstream: nothing written (the other file too)" "$(sumof "$r")" "$changed"
ok "changed upstream: no .orig or .rej" "$(leftovers "$r")" 0

# Context changed within fuzz range: still refused, no fuzzy application.
orig "$r"; sed -i 's/^# end$/# finish/' "$r/usr/bin/omarchy-b"; fuzzy=$(sumof "$r")
out=$(apply "$r"); ok "fuzz needed: refused, nothing written" "$(grep -c 'does not fit' <<<"$out"):$(sumof "$r")" "1:$fuzzy"

# Three-way merge: the same patch with a base folder (the files it was written for).
M=$BASE/merge; mkdir -p "$M/0001-test.base/bin"; cp "$SRC/0001-test.patch" "$M/"
cp "$BASE/a/usr/bin/omarchy-a" "$BASE/a/usr/bin/omarchy-b" "$M/0001-test.base/bin/"
NOTES=$BASE/notes; NOTIFY=$BASE/notify; printf '#!/bin/bash\nprintf "%%s|%%s\\n" "$1" "$2" >> %s\n' "$NOTES" > "$NOTIFY"; chmod 755 "$NOTIFY"
applyn() { : > "$NOTES"; K114S_NOTIFY_CMD=$NOTIFY K114S_ROOT=$1 bash "$1/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1; }
# The notification command is never run as root, so its checks only hold for a normal user.
nok() { if [ "$(id -u)" = 0 ]; then echo "SKIP $1 (root: the notification command is not run)"; else ok "$@"; fi; }
r=$(mk); out=$(inst "$r" "$M"); ok "merge: install with a base succeeds, applied exactly" "$?:$(sumof "$r")" "0:$FIXED"
ok "merge: base folder installed" "$(test -f "$r/usr/local/lib/omarchy-k114s/omarchy-patches/0001-test.base/bin/omarchy-a" && echo yes)" yes
out=$(applyn "$r"); nok "merge: exact fit raises no notification" "$(wc -c < "$NOTES" | tr -d ' ')" 0
# Omarchy changes a context line next to the fix (the fuzz case above): merged, not refused.
orig "$r"; sed -i 's/^# end$/# finish/' "$r/usr/bin/omarchy-b"; shipped "$r"
out=$(applyn "$r"); ok "merge: nearby change merged" "$(grep -c '0001-test: applied by a three-way merge' <<<"$out"):$(tr '\n' ' ' < "$r/usr/bin/omarchy-b")" "1:#!/bin/bash # two cache=user-org echo \"\$cache\" # finish "
nok "merge: no notification" "$(wc -c < "$NOTES" | tr -d ' ')" 0
ok "merge: no .orig or .rej" "$(leftovers "$r")" 0
out=$(applyn "$r"); ok "merge: next run says in place" "$(grep -c '0001-test: in place (merged' <<<"$out")" 1
ok "merge: modes kept" "$(stat -c %a "$r/usr/bin/omarchy-b")" 755
out=$(inst "$r" "$M" --undo); ok "merge: undo takes the merged change out, keeps Omarchy's" "$(grep -c '0001-test: taken out' <<<"$out"):$(tr '\n' ' ' < "$r/usr/bin/omarchy-b")" "1:#!/bin/bash # two cache=user echo \"\$cache\" # finish "

# Refresh the same patch bytes with a changed base, then with no base.
nearby_root() { local r; r=$(mk); sed -i 's/^# end$/# finish/' "$r/usr/bin/omarchy-b"; shipped "$r"; echo "$r"; }
newbase=$BASE/newbase; cp -r "$M" "$newbase"
printf '# an extra line in the base\n' >> "$newbase/0001-test.base/bin/omarchy-a"
r=$(nearby_root); before=$(sumof "$r"); out=$(inst "$r" "$M")
ok "base-only refresh fixture: installed by three-way merge" "$(grep -c 'applied by a three-way merge' <<<"$out")" 1
out=$(inst "$r" "$M")
ok "unchanged base: merged patch stays in place" "$(grep -c 'in place (merged' <<<"$out"):$(grep -c 'taken out' <<<"$out")" "1:0"
out=$(inst "$r" "$newbase"); rc=$?
ok "changed base: reverses the old merge and applies the new one" "$rc:$(grep -c 'taken out' <<<"$out"):$(grep -c 'applied by a three-way merge' <<<"$out")" "0:1:1"
out=$(inst "$r" "$newbase" --undo)
ok "changed base: undo restores packaged bytes" "$?:$(sumof "$r")" "0:$before"
r=$(nearby_root); inst "$r" "$M" >/dev/null
out=$(inst "$r" "$SRC"); rc=$?
ok "removed base: reverses the old merge before replacing the base" "$rc:$(grep -c 'taken out' <<<"$out"):$(sumof "$r")" "0:1:$before"
out=$(inst "$r" "$SRC" --undo)
ok "removed base: undo leaves packaged bytes" "$?:$(sumof "$r")" "0:$before"

# Base generation accepts a uniquely fitting direction and leaves an existing base alone
# if a zero-context insertion fits both ways.
encoder=$L/../tools/omarchy-patch-base
encoded=$BASE/encoded; mkdir -p "$encoded"; cp "$SRC/0001-test.patch" "$encoded/"
for version in a b; do
  out=$("$encoder" "$encoded/0001-test.patch" "$BASE/$version/usr" 2>&1); rc=$?
  diff -r "$M/0001-test.base" "$encoded/0001-test.base" >/dev/null
  ok "base encoding from fixture $version: stores packaged bytes" "$rc:$?" "0:0"
done
printf 'one\ninserted\n' > "$BASE/b/usr/bin/omarchy-c"
diff -U0 --label a/bin/omarchy-c --label b/bin/omarchy-c \
  "$BASE/a/usr/bin/omarchy-c" "$BASE/b/usr/bin/omarchy-c" > "$encoded/0002-insert.patch"
out=$("$encoder" "$encoded/0002-insert.patch" "$BASE/a/usr" 2>&1)
ok "zero-context insertion: a unique fit encodes the shipped file" "$?:$(cat "$encoded/0002-insert.base/bin/omarchy-c")" "0:one"
out=$("$encoder" "$encoded/0002-insert.patch" "$BASE/b/usr" 2>&1); rc=$?
ok "ambiguous insertion: refused before replacing the base" "$rc:$(grep -c 'both applies and reverses' <<<"$out"):$(cat "$encoded/0002-insert.base/bin/omarchy-c")" "1:1:one"

# Omarchy changes the very line the fix changes: a conflict. Nothing written, and a notification.
r=$(mk); inst "$r" "$M" >/dev/null; orig "$r"; sed -i 's/^key=user$/key=account/' "$r/usr/bin/omarchy-a"; shipped "$r"; changed=$(sumof "$r")
out=$(applyn "$r"); ok "merge conflict: reported, nothing written (the other file too)" "$(grep -c 'three-way merge from its base conflicts' <<<"$out"):$(sumof "$r")" "1:$changed"
nok "merge conflict: one notification naming the patch" "$(wc -l < "$NOTES" | tr -d ' '):$(grep -c '0001-test: Omarchy changed the same lines' "$NOTES")" "1:1"
# Without a base folder, a patch that no longer fits is also notified.
r=$(mk); inst "$r" >/dev/null; orig "$r"; sed -i 's/^key=user$/key=account/' "$r/usr/bin/omarchy-a"
out=$(applyn "$r"); nok "no base, does not fit: notified" "$(grep -c '0001-test: Omarchy changed those lines' "$NOTES")" 1
# A write that fails part-way (the second file read-only; root ignores the mode) puts back the first.
if [ "$(id -u)" != 0 ]; then
  r=$(mk); inst "$r" "$M" >/dev/null; orig "$r"; sed -i 's/^# end$/# finish/' "$r/usr/bin/omarchy-a" "$r/usr/bin/omarchy-b"; shipped "$r"
  before=$(sumof "$r"); chmod 444 "$r/usr/bin/omarchy-b"; out=$(applyn "$r"); rc=$?; chmod 755 "$r/usr/bin/omarchy-b"
  ok "merge write fails: exit 0, reported, both files as they were" "$rc:$(grep -c 'could not write the three-way merge' <<<"$out"):$(sumof "$r")" "0:1:$before"
  nok "merge write fails: notified" "$(grep -c '0001-test: failed while applying' "$NOTES")" 1
fi
# Inject a failed write and a failed restore, including when the suite runs as root.
shim=$BASE/shim; mkdir -p "$shim"
printf '#!/bin/bash\ncase "$1" in */out/bin/omarchy-b|*/keep/bin/omarchy-a) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v cat)" > "$shim/cat"
printf '#!/bin/bash\nif [[ ${FAIL_RESCUE_COPY:-} == 1 && ${*: -1} == *.rescue.*/ ]]; then exit 1; fi\nexec %s "$@"\n' "$(command -v cp)" > "$shim/cp"
chmod 755 "$shim/cat" "$shim/cp"
rescue_path() { sed -n 's#.*Copies of the originals are in \(.*\)/\. Reinstall.*#\1#p' <<<"$1"; }
backup=$BASE/backup; mkdir -p "$backup/bin"
r=$(mk); inst "$r" "$M" >/dev/null; orig "$r"; sed -i 's/^# end$/# finish/' "$r/usr/bin/omarchy-b"; shipped "$r"
cp "$r"/usr/bin/omarchy-{a,b} "$backup/bin/"
d=$r/usr/local/lib/omarchy-k114s/omarchy-patches/0001-test.rescue
mkdir -p "$d/bin"; printf 'stale\n' > "$d/bin/omarchy-a"
out=$(PATH=$shim:$PATH apply "$r"); rc=$?; w=$(rescue_path "$out")
ok "stuck apply: hook succeeds and reports a new rescue directory" "$rc:$( [[ $w == "$d".* && -d $w ]] && echo yes )" "0:yes"
diff -r "$backup" "$w" >/dev/null 2>&1
ok "stuck apply: exact originals at the reported path, older rescue preserved" "$?:$(cat "$d/bin/omarchy-a")" "0:stale"

# Both rescue locations must be usable from a different working directory.
mkdir -p "$BASE/relative-tmp" "$BASE/retry"
for fail_copy in 0 1; do
  r=$(nearby_root); inst "$r" "$M" >/dev/null
  cp "$r"/usr/bin/omarchy-{a,b} "$backup/bin/"
  d=$r/usr/local/lib/omarchy-k114s/omarchy-patches
  if (( fail_copy )); then
    kind=workspace
    expected="$BASE/relative-tmp/k114s-omarchy-merge.*/keep"
  else
    kind=directory
    expected="$d/0001-test.rescue.*"
  fi
  out=$(cd "$BASE" && PATH=$shim:$PATH FAIL_RESCUE_COPY=$fail_copy TMPDIR=relative-tmp inst "${r##*/}" "$M" --undo)
  rc=$?; w=$(rescue_path "$out")
  ok "stuck undo ($kind): fails and reports the retained originals" "$rc:$( [[ $w == $expected && -d $w ]] && echo yes )" "1:yes"
  recovery=$d/0001-test.undo-recovery
  ok "stuck undo ($kind): recovery link resolves to the reported path" \
    "$( [[ -d $recovery && $(readlink -- "$recovery") == "$w" ]] && echo yes )" yes
  diff -r "$backup" "$w" >/dev/null 2>&1
  ok "stuck undo ($kind): originals match and applied record survives" "$?:$(markers "$r")" "0:0001-test.applied "
  damaged=$(sumof "$r")
  ok "stuck undo ($kind): the injected restore failure damaged a target" "$(cmp -s "$backup/bin/omarchy-a" "$r/usr/bin/omarchy-a"; echo "$?")" 1

  out=$(cd "$BASE/retry" && inst "../${r##*/}" "$M" --undo); rc=$?; retry_path=$(rescue_path "$out")
  ok "undo retry ($kind): fails and reports the same originals" "$rc:$retry_path" "1:$w"
  diff -r "$backup" "$retry_path" >/dev/null 2>&1
  ok "undo retry ($kind): keeps original copies, patch, record and current bytes" \
    "$?:$(test -f "$d/0001-test.patch" && echo yes):$(test -f "$d/0001-test.applied" && echo yes):$(sumof "$r")" "0:yes:yes:$damaged"
done
# Omarchy ships the fix in one file and changes only context in the other: nothing is written,
# and --undo leaves Omarchy's own fix alone.
r=$(mk); inst "$r" "$M" >/dev/null; orig "$r"; sed -i 's/^key=user$/key=user-org/' "$r/usr/bin/omarchy-a"; sed -i 's/^# end$/# finish/' "$r/usr/bin/omarchy-b"; shipped "$r"
before=$(sumof "$r"); out=$(applyn "$r")
ok "partly shipped: reported, nothing written" "$(grep -c '0001-test: Omarchy ships part of this change' <<<"$out"):$(sumof "$r")" "1:$before"
nok "partly shipped: notified" "$(grep -c '0001-test: Omarchy ships part of it now' "$NOTES")" 1
out=$(inst "$r" "$M" --undo); ok "partly shipped, undo: Omarchy's fix kept, nothing changed" "$(sumof "$r")" "$before"
y() { tr '\n' ' ' < "$1/usr/bin/omarchy-y"; }
# Two hunks in one file: Omarchy ships the first and changes context near the second. Taking the
# merged change out again would remove Omarchy's hunk too, so nothing is written.
two=$BASE/two; mkdir -p "$two/0001-two.base/bin"
mkpatch "$two/0001-two.patch" omarchy-y '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' '1\nTWO\n3\n4\n5\n6\n7\n8\n9\n10\nELEVEN\n12\n'
printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' > "$two/0001-two.base/bin/omarchy-y"
r=$(mk); printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"; inst "$r" "$two" >/dev/null
# (git merge-file treats changes on adjacent lines as a conflict, so Omarchy's lie three lines away.)
printf '1\nTWO\n3\n4\n5\n6\n7\neight\n9\n10\n11\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"
out=$(applyn "$r"); ok "partly shipped in one file: reported, nothing written" "$(grep -c '0001-two: Omarchy ships part of this change' <<<"$out"):$(y "$r")" "1:1 TWO 3 4 5 6 7 eight 9 10 11 12 "
out=$(inst "$r" "$two" --undo); ok "partly shipped in one file, undo: Omarchy's hunk kept" "$(y "$r")" "1 TWO 3 4 5 6 7 eight 9 10 11 12 "
# Two hunks, Omarchy changes context near both and ships neither: merged, and undo gives Omarchy's file.
r=$(mk); printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"; inst "$r" "$two" >/dev/null
printf '1\n2\n3\n4\nfive\n6\n7\neight\n9\n10\n11\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"
out=$(applyn "$r"); ok "two hunks, context changed: merged" "$(y "$r")" "1 TWO 3 4 five 6 7 eight 9 10 ELEVEN 12 "
out=$(inst "$r" "$two" --undo); ok "two hunks, context changed, undo: Omarchy's file" "$(y "$r")" "1 2 3 4 five 6 7 eight 9 10 11 12 "
# A base folder that does not match its patch is refused by the installer.
bad=$BASE/badbase; cp -r "$M" "$bad"; sed -i 's/^key=user$/key=other/' "$bad/0001-test.base/bin/omarchy-a"
r=$(mk); out=$(inst "$r" "$bad"); ok "bad base: install refused, nothing applied" "$?:$(grep -c 'base folder that does not match' <<<"$out"):$(sumof "$r")" "1:1:$ORIG"

# Omarchy merges the fix: its package installs the fixed files. Nothing is written, the hook says
# to retire the patch, and neither --undo nor a refresh without it takes Omarchy's fix out.
merged() { local r; r=$(mk); inst "$r" >/dev/null; orig "$r"; fixed "$r"; shipped "$r"; echo "$r"; }
r=$(merged); touch -d '2001-01-01' "$r/usr/bin/omarchy-a"
out=$(apply "$r"); ok "upstream merged: says retire" "$(grep -c 'Omarchy ships this change itself now' <<<"$out")" 1
ok "upstream merged: not rewritten" "$(stat -c %Y "$r/usr/bin/omarchy-a")" "$(date -d '2001-01-01' +%s)"
out=$(inst "$r" "$SRC" --undo); rc=$?
ok "upstream merged, undo: succeeds" "$rc" 0
ok "upstream merged, undo: Omarchy's fix kept" "$(sumof "$r")" "$FIXED"
ok "upstream merged, undo: says why" "$(grep -c 'its own carry this change' <<<"$out")" 1
other=$BASE/other; mkdir -p "$other"; mkpatch "$other/0002-other.patch" omarchy-c 'one\n' 'two\n'
r=$(merged); out=$(inst "$r" "$other"); rc=$?
ok "upstream merged, retired: Omarchy's fix kept" "$rc:$(sumof "$r")" "0:$FIXED"
ok "upstream merged, retired: forgotten" "$(installed "$r")" "0002-other.patch "

# Two patches share a file and Omarchy merges only one of them: the other is still re-applied,
# the merged one is reported for retirement, and neither --undo nor retiring it strips Omarchy's fix.
share=$BASE/share; mkdir -p "$share"
mkpatch "$share/0001-ours.patch" omarchy-y '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' '1\nTWO\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n'
mkpatch "$share/0002-merged.patch" omarchy-y '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\nELEVEN\n12\n'
y() { tr '\n' ' ' < "$1/usr/bin/omarchy-y"; }
sharedroot() { local r; r=$(mk); printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"; inst "$r" "$share" >/dev/null
  printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\nELEVEN\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"; echo "$r"; }
r=$(sharedroot); out=$(apply "$r")
ok "shared file, one merged: ours re-applied" "$(tr '\n' ' ' < "$r/usr/bin/omarchy-y")" "1 TWO 3 4 5 6 7 8 9 10 ELEVEN 12 "
ok "shared file, one merged: merged one reported" "$(grep -c '0002-merged: Omarchy ships this change itself now' <<<"$out")" 1
out=$(inst "$r" "$share" --undo); ok "shared file, undo: only ours taken out" "$(tr '\n' ' ' < "$r/usr/bin/omarchy-y")" "1 2 3 4 5 6 7 8 9 10 ELEVEN 12 "
r=$(sharedroot); apply "$r" >/dev/null; keep=$BASE/keep; mkdir -p "$keep"; cp "$share/0001-ours.patch" "$keep/"
out=$(inst "$r" "$keep"); ok "shared file, merged one retired: Omarchy's fix kept" "$(tr '\n' ' ' < "$r/usr/bin/omarchy-y")" "1 TWO 3 4 5 6 7 8 9 10 ELEVEN 12 "
ok "shared file, merged one retired: its record gone" "$(markers "$r")" "0001-ours.applied "

# Omarchy already ships one of two patches on a shared file: later refreshes never adopt it,
# and --undo leaves Omarchy's change in.
r=$(mk); printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\nELEVEN\n12\n' > "$r/usr/bin/omarchy-y"; shipped "$r"
out=$(inst "$r" "$share"); ok "already shipped: reported, not recorded" "$(grep -c '0002-merged: Omarchy ships' <<<"$out"):$(markers "$r")" "1:0001-ours.applied "
out=$(inst "$r" "$share"); ok "already shipped, second refresh: still not adopted" "$(grep -c 'recorded as applied' <<<"$out"):$(markers "$r")" "0:0001-ours.applied "
out=$(inst "$r" "$share" --undo); ok "already shipped, undo: Omarchy's change kept" "$(tr '\n' ' ' < "$r/usr/bin/omarchy-y")" "1 2 3 4 5 6 7 8 9 10 ELEVEN 12 "

# Only files the Omarchy package installed may be changed: no created or deleted files.
newf=$BASE/newf; mkdir -p "$newf"; printf 'hello\n' > "$BASE/mp/created"
diff -u /dev/null "$BASE/mp/created" | sed "1s#^--- .*#--- /dev/null#; 2s#^+++ .*#+++ b/bin/omarchy-new#" > "$newf/0001-new.patch"
r=$(mk); out=$(inst "$r" "$newf"); rc=$?
ok "creates a file: refused, nothing installed" "$rc:$(test -e "$r/usr/bin/omarchy-new" && echo there || echo gone):$(test -e "$r/etc/pacman.d/hooks/03-k114s-omarchy-patches.hook" && echo hook || echo nohook)" "1:gone:nohook"
out=$(inst "$r" "$newf" --undo)
ok "refused first install: leaves no installation to undo" "$?:$(grep -c 'nothing to undo' <<<"$out")" "1:1"
foreign=$BASE/foreign; mkdir -p "$foreign"; mkpatch "$foreign/0001-foreign.patch" omarchy-unowned 'a\n' 'b\n'
r=$(mk); printf 'a\n' > "$r/usr/bin/omarchy-unowned"; out=$(inst "$r" "$foreign"); rc=$?
ok "file no package installed: refused" "$rc:$(grep -c 'none of omarchy, omarchy-dev and omarchy-mac installed' <<<"$out")" "1:1"
# The settings package cannot authorize a patch outside the greeter Lua.
r=$(mk); d=$r/var/lib/pacman/local/omarchy-settings-dev-1-1; mkdir -p "$d"
echo "./usr/bin/omarchy-unowned time=1.0 size=2 sha256digest=$(printf 'a\n' | sha256sum | cut -c1-64)" | gzip > "$d/mtree"
printf 'a\n' > "$r/usr/bin/omarchy-unowned"; out=$(inst "$r" "$foreign"); rc=$?
ok "file of another omarchy package: refused" "$rc:$(cat "$r/usr/bin/omarchy-unowned")" "1:a"
# The only settings-package patch target is greetd's Lua, with a recorded package digest.
r=$(mk); d=$r/var/lib/pacman/local/omarchy-settings-dev-1-1
greeter=share/omarchy/default/splash/greeter.lua
patches=$BASE/greeter-src; mkdir "$patches" "$d" -p "$r/usr/${greeter%/*}"
patch_file=$(printf '%s\n' "$P"/0008-*.patch)
cp -r "$patch_file" "${patch_file%.patch}.base" "$patches/"
cp "${patch_file%.patch}.base/$greeter" "$r/usr/$greeter"
echo "./usr/$greeter sha256digest=$(sha256sum < "$r/usr/$greeter" | cut -c1-64)" | gzip > "$d/mtree"
out=$(inst "$r" "$patches"); rc=$?
ok "settings greeter Lua applies and records ownership" \
  "$rc:$(grep -c 'cm_enabled = false' "$r/usr/$greeter"):$(markers "$r")" "0:1:0008-k114s-greetd-colour.applied "
out=$(inst "$r" "$patches" --undo); rc=$?
ok "settings greeter Lua undoes to stock" \
  "$rc:$(cmp -s "${patch_file%.patch}.base/$greeter" "$r/usr/$greeter" && echo stock)" "0:stock"
# The settings package also authorizes the default menu JSONC for factory-reset suppression.
r=$(mk); d=$r/var/lib/pacman/local/omarchy-settings-dev-1-1
menu=share/omarchy/default/omarchy/omarchy-menu.jsonc
patches=$BASE/menu-src; mkdir "$patches" "$d" -p "$r/usr/${menu%/*}"
patch_file=$(printf '%s\n' "$P"/0010-*.patch)
cp -r "$patch_file" "${patch_file%.patch}.base" "$patches/"
cp "${patch_file%.patch}.base/$menu" "$r/usr/$menu"
echo "./usr/$menu sha256digest=$(sha256sum < "$r/usr/$menu" | cut -c1-64)" | gzip > "$d/mtree"
out=$(inst "$r" "$patches"); rc=$?
ok "settings menu JSONC applies and records ownership" \
  "$rc:$(grep -c 'apple,k114s' "$r/usr/$menu"):$(markers "$r")" "0:1:0010-factory-reset-menu-off-on-k114s-until-qualified.applied "
out=$(inst "$r" "$patches" --undo); rc=$?
ok "settings menu JSONC undoes to stock" \
  "$rc:$(cmp -s "${patch_file%.patch}.base/$menu" "$r/usr/$menu" && echo stock)" "0:stock"
# A file omarchy-mac owns (the platform data and audio rules): accepted, and applied.
r=$(mk); d=$r/var/lib/pacman/local/omarchy-mac-1-1; mkdir -p "$d"
echo "./usr/bin/omarchy-unowned time=1.0 size=2 sha256digest=$(printf 'a\n' | sha256sum | cut -c1-64)" | gzip > "$d/mtree"
printf 'a\n' > "$r/usr/bin/omarchy-unowned"; out=$(inst "$r" "$foreign"); rc=$?
ok "file of omarchy-mac: accepted and applied" "$rc:$(cat "$r/usr/bin/omarchy-unowned")" "0:b"
# A sibling package whose name starts with omarchy-mac (omarchy-mac-boot) is not omarchy-mac: refused.
r=$(mk); d=$r/var/lib/pacman/local/omarchy-mac-boot-20261104-1; mkdir -p "$d"
echo "./usr/bin/omarchy-unowned time=1.0 size=2 sha256digest=$(printf 'a\n' | sha256sum | cut -c1-64)" | gzip > "$d/mtree"
printf 'a\n' > "$r/usr/bin/omarchy-unowned"; out=$(inst "$r" "$foreign"); rc=$?
ok "file of omarchy-mac-boot: refused (not matched by the omarchy-mac glob)" "$rc:$(cat "$r/usr/bin/omarchy-unowned")" "1:a"

# Applied by the first version of this tool (no records): the next run adopts it, once.
legacy() { local r; r=$(mk); inst "$r" >/dev/null; rm -f "$r"/usr/local/lib/omarchy-k114s/omarchy-patches/{*.applied,.records}; echo "$r"; }
r=$(legacy); out=$(inst "$r"); ok "first version: adopted on refresh" "$(grep -c 'recorded as applied here' <<<"$out"):$(markers "$r")" "1:0001-test.applied "
out=$(inst "$r" "$SRC" --undo); ok "adopted: undo takes it out" "$(sumof "$r")" "$ORIG"
r=$(legacy); out=$(inst "$r" "$SRC" --undo); ok "first version, straight to undo: taken out" "$(grep -c 'taken out' <<<"$out"):$(sumof "$r")" "1:$ORIG"
# A refused install on a first-version install leaves it unmigrated, so it is adopted later.
r=$(legacy); out=$(inst "$r" "$newf"); ok "refused refresh: first version left unmigrated" "$(markers "$r"):$(test -e "$r/usr/local/lib/omarchy-k114s/omarchy-patches/.records" && echo marked || echo unmarked)" ":unmarked"

# A power loss during an install left every installed patch, base copy and record empty (#453).
# The hook and the installer refuse that state, and the documented recovery restores it.
D=usr/local/lib/omarchy-k114s/omarchy-patches
truncated() {
  local r f; r=$(mk); inst "$r" "$M" >/dev/null
  for f in "$r/$D"/*.patch "$r/$D"/*.applied "$r/$D"/.records "$r/$D"/*.base/bin/*; do : > "$f"; done
  echo "$r"
}
r=$(truncated)
out=$(applyn "$r"); rc=$?
ok "truncated state: hook exits 0, writes nothing and says why" \
  "$rc:$(sumof "$r"):$(grep -c 'installed state .* is damaged' <<<"$out"):$(grep -c 'cannot read patch targets' <<<"$out")" "0:$FIXED:1:0"
ok "truncated state: hook lists each empty file (patch, record, two base copies)" "$(grep -c "^  $r/$D/" <<<"$out")" 4
nok "truncated state: one notification" "$(wc -l < "$NOTES" | tr -d ' ')" 1
out=$(inst "$r" "$M"); rc=$?
ok "truncated state: refresh refused, nothing changed" \
  "$rc:$(sumof "$r"):$(grep -c 'is damaged' <<<"$out"):$(stat -c %s "$r/$D/0001-test.patch")" "1:$FIXED:1:0"
out=$(inst "$r" "$M" --undo); rc=$?
ok "truncated state: undo refused, nothing changed" "$rc:$(sumof "$r"):$(grep -c 'is damaged' <<<"$out")" "1:$FIXED:1"
# The recovery in docs/omarchy-patches.md: restore the patches and bases, drop the empty records.
cp "$M/0001-test.patch" "$r/$D/"; rm -r "$r/$D/0001-test.base"; cp -r "$M/0001-test.base" "$r/$D/"
rm "$r/$D/0001-test.applied" "$r/$D/.records"
out=$(inst "$r" "$M"); rc=$?
ok "recovered: install records the fix again and keeps it" "$rc:$(sumof "$r"):$(markers "$r")" "0:$FIXED:0001-test.applied "
out=$(inst "$r" "$M" --undo); ok "recovered: undo gives the shipped files" "$?:$(sumof "$r")" "0:$ORIG"

# Durability: staged files reach the disk before a rename publishes them, applied files and
# their record before the record is renamed into place, and each folder after its renames.
# sync and mv log to one file, so the order is checked as well as the calls.
synclog=$BASE/sync.log; spy=$BASE/sync-spy; mkdir -p "$spy"
printf '#!/bin/bash\nfor a; do printf "sync %%s\\n" "$a"; done >> %s\nexec %s "$@"\n' "$synclog" "$(command -v sync)" > "$spy/sync"
printf '#!/bin/bash\nprintf "mv %%s\\n" "${@: -2:1}" >> %s\nexec %s "$@"\n' "$synclog" "$(command -v mv)" > "$spy/mv"
chmod 755 "$spy/sync" "$spy/mv"
first() { grep -n -m1 -E "$1" "$synclog" | cut -d: -f1; }
after() { grep -n -E "$1" "$synclog" | cut -d: -f1 | awk -v n="$2" '$1 > n { print; exit }'; }
r=$(mk); : > "$synclog"; out=$(PATH=$spy:$PATH inst "$r" "$M"); rc=$?
s_patch=$(first '^sync .*/\.refresh\.[^/]*/0001-test\.patch$'); m_patch=$(first '^mv .*/\.refresh\.[^/]*/0001-test\.patch$')
s_base=$(first '^sync .*/\.refresh\.[^/]*/0001-test\.base/bin/omarchy-a$'); m_base=$(first '^mv .*/\.refresh\.[^/]*/0001-test\.base$')
ok "durable install: staged patch and base copy flushed before their renames" \
  "$rc:$( [[ -n $s_patch && -n $m_patch && -n $s_base && -n $m_base ]] && (( s_patch < m_patch && s_base < m_base )) && echo ordered)" "0:ordered"
m_hook=$(first '^mv .*/03-k114s-omarchy-patches\.hook$')
ok "durable install: the patch folder and hooks folder flushed after the renames" \
  "$( [[ -n $m_patch && -n $m_hook && -n $(after "^sync $r/$D\$" "$m_patch") && -n $(after "^sync $r/etc/pacman.d/hooks\$" "$m_hook") ]] && echo ordered)" ordered
s_a=$(first "^sync $r/usr/bin/omarchy-a\$"); s_rec=$(first '^sync .*/0001-test\.record\.'); m_rec=$(first '^mv .*/0001-test\.record\.')
ok "durable apply: applied file and record flushed before the record's rename, folder after" \
  "$( [[ -n $s_a && -n $s_rec && -n $m_rec ]] && (( s_a < m_rec && s_rec < m_rec )) && [[ -n $(after "^sync $r/$D\$" "$m_rec") ]] && echo ordered)" ordered

# Retiring: a refresh without the patch takes it out first. The last one is retired with --undo.
r=$(mk); inst "$r" >/dev/null; empty=$BASE/empty; mkdir -p "$empty"
out=$(inst "$r" "$empty"); rc=$?
ok "no patches in source: refused" "$rc" 1
ok "no patches in source: points at --undo" "$(grep -c -- '--undo' <<<"$out")" 1
ok "no patches in source: fix still in" "$(sumof "$r")" "$FIXED"
out=$(inst "$r" "$other"); rc=$?
ok "retire: succeeds" "$rc" 0
ok "retire: old fix taken out" "$(sumof "$r")" "$ORIG"
ok "retire: old patch forgotten" "$(installed "$r")" "0002-other.patch "
ok "retire: new fix applied" "$(cat "$r/usr/bin/omarchy-c")" two
out=$(inst "$r"); ok "switch back: first fix in, second out" "$(sumof "$r"):$(cat "$r/usr/bin/omarchy-c")" "$FIXED:one"

# Stacked patches on neighbouring lines of one file: 0001 b->B, 0002 c->C with B as context.
stack=$BASE/stack; mkdir -p "$stack"
mkpatch "$stack/0001-p.patch" omarchy-x 'a\nb\nc\nd\n' 'a\nB\nc\nd\n'
mkpatch "$stack/0002-q.patch" omarchy-x 'a\nB\nc\nd\n' 'a\nB\nC\nd\n'
r=$(mk); inst "$r" "$stack" >/dev/null; ok "stacked: both applied" "$(x "$r")" "a B C d "
out=$(inst "$r" "$other"); ok "stacked, both retired: file as shipped" "$(x "$r")" "a b c d "
ok "stacked, both retired: only the new one installed" "$(installed "$r")" "0002-other.patch "
changed=$BASE/changed; mkdir -p "$changed"
mkpatch "$changed/0001-p.patch" omarchy-x 'a\nb\nc\nd\n' 'a\nBB\nc\nd\n'
mkpatch "$changed/0002-q.patch" omarchy-x 'a\nBB\nc\nd\n' 'a\nBB\nC\nd\n'
r=$(mk); inst "$r" "$stack" >/dev/null; out=$(inst "$r" "$changed")
ok "stacked, lower changed: old out, new in, upper back" "$(x "$r")" "a BB C d "
# A new patch that sorts below an installed one it overlaps.
upper=$BASE/upper; mkdir -p "$upper"; mkpatch "$upper/0002-q.patch" omarchy-x 'a\nb\nc\nd\n' 'a\nb\nC\nd\n'
r=$(mk); inst "$r" "$upper" >/dev/null; ok "new lower patch: upper alone first" "$(x "$r")" "a b C d "
out=$(inst "$r" "$stack"); ok "new lower patch: both in, in order" "$(x "$r")" "a B C d "
out=$(inst "$r" "$stack" --undo); ok "stacked, undo: file as shipped" "$(x "$r")" "a b c d "

# Undo puts the shipped files back and removes everything installed.
r=$(mk); inst "$r" >/dev/null; out=$(inst "$r" "$SRC" --undo); rc=$?
ok "undo: succeeds" "$rc" 0
ok "undo: files as shipped" "$(sumof "$r")" "$ORIG"
ok "undo: hook, applier, library and patches gone" "$(find "$r/etc" "$r/usr/local" -type f | wc -l | tr -d ' ')" 0
out=$(inst "$r" "$SRC" --undo); rc=$?; ok "undo twice: refused" "$rc" 1
r=$(mk); inst "$r" >/dev/null; orig "$r"; out=$(inst "$r" "$SRC" --undo); rc=$?
ok "undo after an update: succeeds, files as shipped" "$rc:$(sumof "$r")" "0:$ORIG"
r=$(mk); out=$(K114S_ROOT=$r bash "$INSTALL" bogus 2>&1); rc=$?; ok "unknown argument: refused" "$rc" 1

# The Limine guard follows the install, retirement and undo of the patches that use it.
r=$(mk); boot_src=$BASE/boot-src; mkdir "$boot_src"
boot_patch=$(printf '%s\n' "$P"/0006-*.patch)
cp "$SRC/0001-test.patch" "$boot_patch" "$boot_src/"
cp -r "${boot_patch%.patch}.base" "$boot_src/"
cp "${boot_patch%.patch}.base/bin/omarchy-update-boot-splash" "$r/usr/bin/"
shipped "$r"
guard=$r/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard
out=$(inst "$r" "$boot_src"); rc=$?
ok "0006: installs the executable Limine guard and applies the patch" \
  "$rc:$(test -x "$guard" && cmp -s "$guard" "$L/${guard##*/}" && echo yes):$(grep -c '0006-.*: applied' <<<"$out")" "0:yes:1"
out=$(inst "$r"); rc=$?
ok "0006: retiring the patch removes the guard" "$rc:$(test ! -e "$guard" && echo yes)" "0:yes"
out=$(inst "$r" "$boot_src") && out=$(inst "$r" "$boot_src" --undo); rc=$?
ok "0006: undo removes the guard" "$rc:$(test ! -e "$guard" && echo yes)" "0:yes"

# Edge r8584 replaces the command that the installed 0006 patched.
r=$(mk); boot_old_src=$BASE/boot-old; mkdir "$boot_old_src"
cp "$SRC/0001-test.patch" "$boot_old_src/"
printf 'old splash\n' > "$r/usr/bin/omarchy-plymouth-set"
mkpatch "$boot_old_src/${boot_patch##*/}" omarchy-plymouth-set 'old splash\n' 'guarded old splash\n'
shipped "$r"
out=$(inst "$r" "$boot_old_src"); rc=$?
ok "0006 migration: patched the old command" "$rc:$(cat "$r/usr/bin/omarchy-plymouth-set")" "0:guarded old splash"
rm -- "$r/usr/bin/omarchy-plymouth-set"
cp "${boot_patch%.patch}.base/bin/omarchy-update-boot-splash" "$r/usr/bin/"
shipped "$r"
out=$(inst "$r" "$boot_src"); rc=$?
ok "0006 migration: refresh applies to the replacement and leaves the old command absent" \
  "$rc:$(grep -c '0006-.*: applied' <<<"$out"):$(test ! -e "$r/usr/bin/omarchy-plymouth-set" && echo absent)" "0:1:absent"

r=$(mk); initcpio_src=$BASE/initcpio-src; mkdir "$initcpio_src"
initcpio_patch=$(printf '%s\n' "$P"/0007-*.patch)
cp "$SRC/0001-test.patch" "$initcpio_patch" "$initcpio_src/"
cp -r "${initcpio_patch%.patch}.base" "$initcpio_src/"
cp "${initcpio_patch%.patch}.base/bin/omarchy-boot-sync-initcpio" "$r/usr/bin/"
shipped "$r"
guard=$r/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard
out=$(inst "$r" "$initcpio_src"); rc=$?
ok "0007 without 0006: installs the executable Limine guard and applies the patch" \
  "$rc:$(test -x "$guard" && cmp -s "$guard" "$L/${guard##*/}" && echo yes):$(grep -c '0007-.*: applied' <<<"$out")" "0:yes:1"
out=$(inst "$r"); rc=$?
ok "0007: retiring the patch removes the guard and restores the shipped script" \
  "$rc:$(test ! -e "$guard" && cmp -s "$r/usr/bin/omarchy-boot-sync-initcpio" "${initcpio_patch%.patch}.base/bin/omarchy-boot-sync-initcpio" && echo yes)" "0:yes"

mbh=$r/etc/pacman.d/hooks/91-omarchy-mac-boot-initramfs.hook mba=$r/usr/local/lib/omarchy-k114s/k114s-mac-boot-initramfs
out=$(inst "$r" "$initcpio_src"); rc=$?
ok "0007: installs the omarchy-mac-boot initramfs hook and its executable action" \
  "$rc:$(cmp -s "$mbh" "$L/${mbh##*/}" && test -x "$mba" && cmp -s "$mba" "$L/${mba##*/}" && echo yes)" "0:yes"
out=$(inst "$r"); rc=$?
ok "0007 retired: the hook and its action go with it" "$rc:$(test ! -e "$mbh" && test ! -e "$mba" && echo yes)" "0:yes"
out=$(inst "$r" "$initcpio_src") && out=$(inst "$r" "$initcpio_src" --undo); rc=$?
ok "0007: undo removes the hook and its action" "$rc:$(test ! -e "$mbh" && test ! -e "$mba" && echo yes)" "0:yes"
mkdir -p "${mbh%/*}"; printf '[Trigger]\n# local\n' > "$mbh"; local_sum=$(sha256sum < "$mbh")
out=$(inst "$r" "$initcpio_src"); rc=$?
ok "0007: a local hook of that name is refused, kept, and nothing changes" \
  "$rc:$(grep -c 'local file this installer did not write' <<<"$out"):$(sha256sum < "$mbh" | cut -c1-16):$(test ! -e "$mba" && echo none)" "1:1:${local_sum:0:16}:none"
out=$(inst "$r" "$initcpio_src" --undo 2>&1); ok "0007: undo never deletes a local hook of that name" "$(sha256sum < "$mbh" | cut -c1-16)" "${local_sum:0:16}"
rm -f -- "$mbh"

r=$(mk); rebuild_src=$BASE/rebuild-src; mkdir "$rebuild_src"
rebuild_patch=$(printf '%s\n' "$P"/0009-*.patch)
cp "$rebuild_patch" "$rebuild_src/"
cp -r "${rebuild_patch%.patch}.base" "$rebuild_src/"
rebuild_base=${rebuild_patch%.patch}.base/bin/omarchy-boot-rebuild
cp "$rebuild_base" "$r/usr/bin/"
shipped "$r"
guard=$r/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard
out=$(inst "$r" "$rebuild_src"); rc=$?
ok "0009 alone: installs the executable Limine guard and applies the patch" \
  "$rc:$(test -x "$guard" && cmp -s "$guard" "$L/${guard##*/}" && echo yes):$(grep -c '0009-.*: applied' <<<"$out")" "0:yes:1"
out=$(inst "$r" "$rebuild_src" --undo); rc=$?
ok "0009: undo removes the guard and restores the shipped script" \
  "$rc:$(test ! -e "$guard" && cmp -s "$r/usr/bin/omarchy-boot-rebuild" "$rebuild_base" && echo yes)" "0:yes"
inst "$r" "$rebuild_src" >/dev/null
shipped "$r"
out=$(inst "$r" "$rebuild_src" --undo); rc=$?
ok "0009: undo keeps the guard when the package owns a script that still uses it" \
  "$rc:$(test -x "$guard" && grep -Fq "${guard##*/}" "$r/usr/bin/omarchy-boot-rebuild" && echo yes)" "0:yes"

# A valid base-only refresh must stage all replacements before taking out the old set.
refresh_old=$BASE/refresh-old; cp -r "$boot_src" "$refresh_old"
cp -r "$M/0001-test.base" "$refresh_old/"
refresh_new=$BASE/refresh-new; cp -r "$refresh_old" "$refresh_new"
cp "$newbase/0001-test.base/bin/omarchy-a" "$refresh_new/0001-test.base/bin/"
r=$(nearby_root)
cp "${boot_patch%.patch}.base/bin/omarchy-update-boot-splash" "$r/usr/bin/"
shipped "$r"
out=$(inst "$r" "$refresh_old"); rc=$?
ok "refresh fixture: both the merged patch and the boot patch applied" \
  "$rc:$(grep -cE '000(1|6)-.*: applied' <<<"$out")" "0:2"
applied_sum=$(sumof "$r")
boot_sum=$(sha256sum < "$r/usr/bin/omarchy-update-boot-splash")
refresh_snapshot() {
  tar --sort=name --mtime=@0 -cf - -C "$1" usr etc | sha256sum
}
installed_snapshot=$(refresh_snapshot "$r")
refresh_shim=$BASE/refresh-shim; mkdir "$refresh_shim"
cat > "$refresh_shim/install" <<'SH'
#!/bin/bash
tool=${0##*/}
if [[ $tool == chmod ]]; then
  if [[ $2 == u=rwX,go=rX ]]; then path=${*: -1}; else path=; fi
else
  path=${*: -2:1}; path=${path%/.}
fi
if [[ $tool:${path##*/} == "$FAIL_REFRESH_SOURCE" ]]; then
  echo "injected refresh failure: $FAIL_REFRESH_SOURCE" >&2
  exit 1
fi
PATH=${PATH#*:} exec "$tool" "$@"
SH
chmod 755 "$refresh_shim/install"
ln -s install "$refresh_shim/cp"
ln -s install "$refresh_shim/chmod"
for fault in install:0001-test.patch "install:${boot_patch##*/}" cp:0001-test.base chmod:0001-test.base \
    install:omarchy-patches-lib.sh install:03-k114s-omarchy-patches.hook install:00-k114s-boot-rebuild-guard; do
  trial=$(mktemp -d "$BASE/refresh.XXXXXX"); cp -a "$r/." "$trial/"
  out=$(PATH=$refresh_shim:$PATH FAIL_REFRESH_SOURCE=$fault inst "$trial" "$refresh_new"); rc=$?
  ok "refresh $fault: refused with installed sources, records, and targets intact" \
    "$rc:$(grep -cF "injected refresh failure: $fault" <<<"$out"):$(refresh_snapshot "$trial")" "1:1:$installed_snapshot"
  # Simulate the package replacing its files. Run the installed hook's applier directly.
  orig "$trial"; sed -i 's/^# end$/# finish/' "$trial/usr/bin/omarchy-b"
  cp "${boot_patch%.patch}.base/bin/omarchy-update-boot-splash" "$trial/usr/bin/"
  out=$(apply "$trial"); rc=$?
  ok "after $fault: the installed hook reapplies both fixes" \
    "$rc:$(grep -cE '000(1|6)-.*: applied' <<<"$out"):$(sumof "$trial"):$(sha256sum < "$trial/usr/bin/omarchy-update-boot-splash")" \
    "0:2:$applied_sum:$boot_sum"
done
if [[ $(id -u) != 0 ]]; then
  trial=$(mktemp -d "$BASE/refresh.XXXXXX"); cp -a "$r/." "$trial/"
  patch_dir=$trial/usr/local/lib/omarchy-k114s/omarchy-patches
  chmod a-w "$patch_dir"
  denied_snapshot=$(refresh_snapshot "$trial")
  out=$(inst "$trial" "$refresh_new"); rc=$?
  ok "unwritable patch directory: refused with installed sources, records, and targets intact" \
    "$rc:$(refresh_snapshot "$trial")" "1:$denied_snapshot"
  chmod u+w "$patch_dir"
fi

# An ownership record that cannot be published must leave package files untouched.
r=$(mk)
set_dir=$r/usr/local/lib/omarchy-k114s/omarchy-patches
mkdir -p "$set_dir"
name=${initcpio_patch##*/}; name=${name%.patch}
mkdir "$set_dir/$name.applied"
cp "${initcpio_patch%.patch}.base/bin/omarchy-boot-sync-initcpio" "$r/usr/bin/"
shipped "$r"
boot_script=$r/usr/bin/omarchy-boot-sync-initcpio
stock_hash=$(sha256sum < "$boot_script")
record_src=$BASE/boot-record; mkdir "$record_src"; cp "$initcpio_patch" "$record_src/"
output=$(inst "$r" "$record_src"); rc=$?
ok "unwritable applied record: package bytes are untouched and the failure is visible" \
  "$rc:$(sha256sum < "$boot_script"):$(grep -ci 'failed while applying' <<<"$output")" "0:$stock_hash:1"
rmdir "$set_dir/$name.applied"
output=$(apply "$r")
ok "cleared record failure: retry applies and owns the patch" \
  "$(grep -c "$name: applied" <<<"$output"):$(markers "$r")" "1:$name.applied "
output=$(inst "$r" "$record_src" --undo); rc=$?
ok "boot patch undo: restore stock bytes before removing the guard" \
  "$rc:$(sha256sum < "$boot_script"):$(test ! -e "$r/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard" && echo removed)" \
  "0:$stock_hash:removed"

# An older unrecorded boot patch still needs its guard after undo leaves the script in place.
r=$(mk)
cp "${initcpio_patch%.patch}.base/bin/omarchy-boot-sync-initcpio" "$r/usr/bin/"
shipped "$r"
inst "$r" "$record_src" >/dev/null
rm -f "$r/usr/local/lib/omarchy-k114s/omarchy-patches/$name.applied"
output=$(inst "$r" "$record_src" --undo); rc=$?
ok "legacy unrecorded boot patch: undo leaves the installed guard with its caller" \
  "$rc:$(grep -Fc 'kept the Limine guard' <<<"$output"):$(test -x "$r/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard" && echo yes)" \
  "0:1:yes"

# Exact apply and reverse use a replica with targets in different directories. An unwritable
# destination directory makes the original GNU patch leave the first change written.
if [[ $(id -u) != 0 ]]; then
  exact_src=$BASE/exact-src; mkdir "$exact_src"
  sed 's#\([ab]\)/bin/omarchy-b#\1/share/overlay-fixture/omarchy-b#g' "$SRC/0001-test.patch" > "$exact_src/0001-test.patch"
  r=$(mk); mkdir -p "$r/usr/share/overlay-fixture"
  mv "$r/usr/bin/omarchy-b" "$r/usr/share/overlay-fixture/"
  shipped "$r"
  exact_hash() { sha256sum < <(cat "$r/usr/bin/omarchy-a" "$r/usr/share/overlay-fixture/omarchy-b"); }
  before=$(exact_hash)
  chmod a-w "$r/usr/share/overlay-fixture" "$r/usr/share/overlay-fixture/omarchy-b"
  output=$(inst "$r" "$exact_src"); rc=$?
  ok "exact apply write failure: restores the whole patch and leaves no record" \
    "$rc:$(exact_hash):$(markers "$r")" "0:$before:"
  chmod u+w "$r/usr/share/overlay-fixture" "$r/usr/share/overlay-fixture/omarchy-b"
  output=$(apply "$r")
  ok "exact apply retries from packaged bytes" "$(grep -c '0001-test: applied' <<<"$output")" 1
  patched=$(exact_hash)
  chmod a-w "$r/usr/share/overlay-fixture" "$r/usr/share/overlay-fixture/omarchy-b"
  output=$(inst "$r" "$exact_src" --undo); rc=$?
  ok "exact reverse write failure: restores both target files and keeps the record" \
    "$rc:$(exact_hash):$(markers "$r")" "1:$patched:0001-test.applied "
  chmod u+w "$r/usr/share/overlay-fixture" "$r/usr/share/overlay-fixture/omarchy-b"
  output=$(inst "$r" "$exact_src" --undo); rc=$?
  ok "exact reverse retries from patched bytes" "$rc:$(exact_hash)" "0:$before"
fi

# The target list is inspected once. A short successful-looking prefix followed by a read error
# must never authorize a partial write or cause undo to drop the patch and its ownership record.
short_read=$BASE/short-patch-read; mkdir "$short_read"
real_sed=$(command -v sed)
cat > "$short_read/sed" <<'SH'
#!/bin/bash
if [[ $1 == -n && ${!#} == */omarchy-patches/0001-test.patch && $2 == s\#^+++* ]]; then
  if [[ $FAIL_TARGET_READ == always || -e $TARGET_SCAN ]]; then
    echo bin/omarchy-a
    exit 2
  fi
  : > "$TARGET_SCAN"
fi
exec "$REAL_SED" "$@"
SH
chmod +x "$short_read/sed"
r=$(mk); inst "$r" >/dev/null; orig "$r"; shipped "$r"
out=$(PATH=$short_read:$PATH REAL_SED=$real_sed FAIL_TARGET_READ=always TARGET_SCAN=$BASE/scan apply "$r")
ok "target-list read error: apply keeps all package bytes and reports the failure" \
  "$?:$(sumof "$r"):$(grep -c 'cannot read patch targets' <<< "$out")" "0:$ORIG:1"
scan=$BASE/apply-scan
out=$(PATH=$short_read:$PATH REAL_SED=$real_sed FAIL_TARGET_READ=repeat TARGET_SCAN=$scan apply "$r")
ok "apply uses the same verified list for writing and ownership" \
  "$?:$(sumof "$r"):$(markers "$r"):$(grep -c ': applied' <<< "$out")" "0:$FIXED:0001-test.applied :1"
out=$(PATH=$short_read:$PATH REAL_SED=$real_sed FAIL_TARGET_READ=always TARGET_SCAN=$BASE/scan inst "$r" "$SRC" --undo)
ok "target-list read error: undo preserves both patched files and their ownership record" \
  "$?:$(sumof "$r"):$(markers "$r"):$(grep -c 'cannot read patch targets' <<< "$out")" "1:$FIXED:0001-test.applied :1"
scan=$BASE/undo-scan
out=$(PATH=$short_read:$PATH REAL_SED=$real_sed FAIL_TARGET_READ=repeat TARGET_SCAN=$scan inst "$r" "$SRC" --undo)
ok "undo uses its verified list to reverse every target" "$?:$(sumof "$r")" "0:$ORIG"

# Without GNU patch: the hook writes nothing and says so; the installer refuses.
nopatch=$BASE/nopatch; mkdir -p "$nopatch"
for t in bash basename dirname cat cmp cut gzip zcat awk sed sort head id install mkdir rm sha256sum env tr; do ln -s "$(command -v $t)" "$nopatch/$t"; done
r=$(mk); inst "$r" >/dev/null; orig "$r"
out=$(PATH=$nopatch K114S_ROOT=$r "$nopatch/bash" "$r/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1); rc=$?
ok "no patch tool: hook exits 0, writes nothing" "$rc:$(sumof "$r")" "0:$ORIG"
ok "no patch tool: says so" "$(grep -c 'GNU patch is not installed' <<<"$out")" 1
out=$(PATH=$nopatch K114S_ROOT=$r K114S_OMARCHY_PATCHES_SRC=$SRC "$nopatch/bash" "$INSTALL" --undo 2>&1); rc=$?
ok "no patch tool: installer refuses" "$rc:$(grep -c 'GNU patch is not installed' <<<"$out")" "1:1"

# A real 0007 merge whose exact reversal does not fit must keep everything needed to retry.
nogit=$BASE/no-git
cp -a "$nopatch" "$nogit"
for t in patch cp mktemp mv rmdir ln grep sync; do ln -s "$(command -v "$t")" "$nogit/$t"; done
merge_src=$BASE/initcpio-merge; mkdir "$merge_src"
cp "$initcpio_patch" "$merge_src/"
cp -r "${initcpio_patch%.patch}.base" "$merge_src/"
for fault in conflict no-git; do
  r=$(mk)
  boot_script=$r/usr/bin/omarchy-boot-sync-initcpio
  sed '/^  local hash=\$1 dir tmp$/s/$/ # package comment/' \
    "${initcpio_patch%.patch}.base/bin/omarchy-boot-sync-initcpio" > "$boot_script"
  shipped "$r"
  cp "$boot_script" "$BASE/initcpio-stock"
  output=$(inst "$r" "$merge_src"); rc=$?
  ok "0007 $fault fixture: installed by three-way merge" \
    "$rc:$(grep -c '0007-.*: applied by a three-way merge' <<<"$output")" "0:1"
  cp "$boot_script" "$BASE/initcpio-merged"
  undo_path=$PATH
  if [[ $fault == conflict ]]; then
    sed -i '/^write_state() {/s/$/ # nearby edit/' "$boot_script"
  else
    undo_path=$nogit
  fi
  snapshot=$(refresh_snapshot "$r")
  output=$(PATH=$undo_path inst "$r" "$merge_src" --undo); rc=$?
  ok "0007 $fault: incomplete undo keeps the script, patch, base, records, hooks and helpers" \
    "$rc:$(grep -c '0007-.*: incomplete reversal' <<<"$output"):$(refresh_snapshot "$r")" "1:1:$snapshot"

  [[ $fault != conflict ]] || cp "$BASE/initcpio-merged" "$boot_script"
  output=$(inst "$r" "$merge_src" --undo); rc=$?
  ok "0007 $fault: retry restores the exact shipped bytes and removes both hooks" \
    "$rc:$(cmp -s "$boot_script" "$BASE/initcpio-stock"; echo "$?"):$(find "$r/etc" "$r/usr/local" -type f | wc -l)" "0:0:0"
done
# Reinstalling the same package restores its bytes without changing the ownership baseline.
inst "$r" "$merge_src" >/dev/null
cp "$BASE/initcpio-stock" "$boot_script"
output=$(PATH=$nogit inst "$r" "$merge_src" --undo); rc=$?
ok "0007 restored by the package: undo succeeds without Git and leaves the stock bytes" \
  "$rc:$(cmp -s "$boot_script" "$BASE/initcpio-stock"; echo "$?"):$(test ! -e "$r/usr/local/lib/omarchy-k114s/omarchy-patches" && echo removed)" \
  "0:0:removed"

# The hook runs the installed applier after the Omarchy package changes, never before.
H=$L/03-k114s-omarchy-patches.hook
ok "hook: Exec is the installed applier" "$(sed -n 's/^Exec = //p' "$H")" /usr/local/lib/omarchy-k114s/omarchy-patches-apply
ok "hook: after the transaction" "$(sed -n 's/^When = //p' "$H")" PostTransaction
ok "hook: watched package names" "$(sed -n 's/^Target = //p' "$H" | tr '\n' ' ')" "omarchy omarchy-dev omarchy-mac omarchy-settings omarchy-settings-dev "
ok "hook: cannot abort a transaction" "$(grep -c AbortOnFail "$H")" 0

# The real patches against the Omarchy revision this machine runs.
if [ -n "${2:-}" ]; then
  # Omarchy's bin/ installs as /usr/bin and its shell/ as /usr/share/omarchy/shell.
  O=$BASE/omarchy; mkdir -p "$O/usr/share/omarchy"; cp -a "$2/bin" "$O/usr/bin"
  [ -d "$2/shell" ] && cp -a "$2/shell" "$O/usr/share/omarchy/shell"
  [ -d "$2/default/splash" ] && cp -a "$2/default" "$O/usr/share/omarchy/default"
  shipped "$O"
  # Patches to omarchy-mac's files (0004) have no counterpart in an omacom/omarchy tree.
  R=$BASE/real; mkdir -p "$R"; real_count=0
  for p in "$P"/*.patch; do
    n=$(basename "$p"); mac_missing=""; unexpected=""
    while read -r f; do
      [ -f "$O/usr/$f" ] && continue
      case "$n:$f" in
        0004-omarchy-mac-k-board-audio-names.patch:share/omarchy-platform/audio.json|\
        0004-omarchy-mac-k-board-audio-names.patch:bin/omarchy-audio-asahi-mic-map|\
        0004-omarchy-mac-k-board-audio-names.patch:share/pipewire/pipewire.conf.d/asahi-device-names.conf|\
        0004-omarchy-mac-k-board-audio-names.patch:share/wireplumber/wireplumber.conf.d/asahi-audio-no-suspend.conf)
          mac_missing=$f ;;
        *) unexpected=$f; break ;;
      esac
    done < <(sed -n 's#^+++ b/\([^[:space:]]*\).*#\1#p' "$p" | LC_ALL=C sort -u)
    if [ -n "$unexpected" ]; then ok "real $n: target $unexpected exists" missing present; continue; fi
    if [ -n "$mac_missing" ]; then echo "SKIP real $n: $mac_missing belongs to omarchy-mac"; continue; fi
    cp "$p" "$R/"; [ -d "${p%.patch}.base" ] && cp -r "${p%.patch}.base" "$R/"
    real_count=$((real_count + 1))
    patch -p1 -d "$O/usr" -F0 -s -f --dry-run < "$p" >/dev/null 2>&1; ok "real $n: applies without fuzz" "$?" 0
  done
  out=$(K114S_ROOT=$O K114S_OMARCHY_PATCHES_SRC=$R bash "$INSTALL" 2>&1); ok "real patches: install succeeds" "$?" 0
  ok "real patches: all applied" "$(grep -c ': applied' <<<"$out")" "$real_count"
  for f in "$O"/usr/bin/omarchy-agent-*; do head -1 "$f" | grep -q python && { python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$f" || ok "real: $(basename "$f") parses" 1 0; }; done
  for f in "$O"/usr/share/omarchy/shell/plugins/*/*.qml; do
    [ -x /usr/lib/qt6/bin/qmllint ] || break
    # qmllint reports a syntax error as a "Warning: ... [syntax]" line and exits 255. It also
    # exits 255 on pristine upstream files, because outside the shell it cannot resolve imports
    # such as qs.Commons, so only [syntax] lines fail this check. Any other non-zero status
    # (a crash, or a linter that cannot run) still fails it.
    lint=$(/usr/lib/qt6/bin/qmllint "$f" 2>&1); lrc=$?
    syntax=$(grep -c '\[syntax\]' <<<"$lint")
    if [ "$syntax" != 0 ] || { [ "$lrc" != 0 ] && [ "$lrc" != 255 ]; }; then
      ok "real: $(basename "$f") lints with no syntax error (syntax lines:exit)" "$syntax:$lrc" "0:0"
    fi
  done
  out=$(K114S_ROOT=$O K114S_OMARCHY_PATCHES_SRC=$R bash "$INSTALL" --undo 2>&1)
  same=same; diff -r "$2/bin" "$O/usr/bin" >/dev/null || same=differs
  [ -d "$2/shell" ] && { diff -r "$2/shell" "$O/usr/share/omarchy/shell" >/dev/null || same=differs; }
  [ -d "$2/default" ] && { diff -r "$2/default" "$O/usr/share/omarchy/default" >/dev/null || same=differs; }
  ok "real patches: undo gives the shipped files" "$same" same
  ok "real patches: no .orig or .rej" "$(leftovers "$O")" 0
fi

echo "omarchy patches tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
