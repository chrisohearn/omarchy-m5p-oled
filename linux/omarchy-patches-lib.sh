# K114s (omarchy-m5p-oled): shared by omarchy-patches-apply and omarchy-patches-install.
# The caller sets ROOT (empty on the machine itself) and defines say().

have_patch() { command -v patch >/dev/null 2>&1; }

# Flush files, or directories' entries, to disk. A power loss after a rename reached the disk but
# before the renamed file's data did leaves an empty file in its place (#453). So a file is
# flushed before a rename publishes it, and its directory after.
flush() { (( $# == 0 )) || sync -- "$@"; }

# The empty files a power loss during an install can leave: an installed patch, its applied
# record, or a file in its base folder. None is ever empty when intact (.records is, by design).
damaged_state() (
  dir=$1
  [[ -d $dir ]] || exit 0
  shopt -s nullglob globstar dotglob
  for f in "$dir"/*.patch "$dir"/*.applied "$dir"/*.base/**; do
    [[ -f $f && ! -L $f && ! -s $f ]] && printf '%s\n' "$f"
  done
  exit 0
)

# Patch paths are relative to /usr: a/bin/omarchy-... for Omarchy's bin/, and
# a/share/omarchy/shell/... for its shell/, which installs as /usr/share/omarchy/shell.
# Whole patch or nothing, no fuzz, no .orig or .rej files.
patch_tree() {
  local p=$1 tree=$2
  shift 2
  patch -p1 -d "$tree" -F0 -s -f --no-backup-if-mismatch -r - "$@" < "$p" >/dev/null 2>&1
}
run_patch() { patch_tree "$1" "$ROOT/usr" "${@:2}"; }
is_in() { run_patch "$1" -R --dry-run; }
fits() { run_patch "$1" -N --dry-run; }

# The files a patch changes, relative to /usr.
patch_files() (
  set -o pipefail
  sed -n 's#^+++ b/\([^[:space:]]*\).*#\1#p' "$1" | LC_ALL=C sort -u
)

# The sha256 the Omarchy package (omarchy, or omarchy-dev on Edge) or omarchy-mac (the Apple Silicon
# platform data), or the settings package for the greetd Lua and default menu JSONC files only.
shipped_sha() {
  local m
  local -a manifests=(
    "$ROOT"/var/lib/pacman/local/omarchy-[0-9]*/mtree
    "$ROOT"/var/lib/pacman/local/omarchy-dev-[0-9]*/mtree
    "$ROOT"/var/lib/pacman/local/omarchy-mac-[0-9]*/mtree
  )
  case $1 in
    share/omarchy/default/splash/greeter.lua|share/omarchy/default/omarchy/omarchy-menu.jsonc)
      manifests+=("$ROOT"/var/lib/pacman/local/omarchy-settings-[0-9]*/mtree
                  "$ROOT"/var/lib/pacman/local/omarchy-settings-dev-[0-9]*/mtree) ;;
  esac
  for m in "${manifests[@]}"; do
    [[ -f $m ]] || continue
    zcat -f "$m" 2>/dev/null | awk -v p="./usr/$1" '$1 == p {
      for (i = 2; i <= NF; i++) if ($i ~ /^sha256digest=/) { sub(/^sha256digest=/, "", $i); print $i; exit } }'
  done | head -n 1
}

# What says a patch's change was made here: written beside the patch when the applier applies
# it, it lists each file the patch touches with the package's sha256 of that file at that moment
# ("-" for a file no package records, such as one the patch creates). While every one of those
# is still the package's current record, the package has not replaced the files since, so the
# change in them is this machine's, however many patches share a file. Once the package has
# installed a different version of any of them, a change found in them is the package's own.
marker() { printf '%s.applied\n' "${1%.patch}"; }
baselines() {
  local f s
  while read -r f; do
    s=$(shipped_sha "$f")
    printf '%s %s\n' "$f" "${s:--}" || return 1
  done <<< "$1"
}
record_applied() {
  local m tmp
  m=$(marker "$1")
  tmp=$(mktemp -- "${1%.patch}.record.XXXXXX") || return 1
  if baselines "$2" > "$tmp" && flush "$tmp" && mv -fT -- "$tmp" "$m"; then
    flush "${m%/*}" || true
    return 0
  fi
  rm -f -- "$tmp"
  return 1
}
applied_here() {
  local record actual expected
  record=$(marker "$1")
  [[ -f $record ]] || return 1
  actual=$(cat "$record") && expected=$(baselines "$2") || return 2
  [[ $actual == "$expected" ]]
}

# Compare the patch targets to the Omarchy package's bytes, for legacy adoption and to recognize
# stock files restored by a reinstall of the same package.
origin() {
  local f want n=0 same=0 unknown=0
  while read -r f; do
    n=$((n + 1))
    want=$(shipped_sha "$f")
    if [[ -z $want || ! -f $ROOT/usr/$f ]]; then unknown=$((unknown + 1)); continue; fi
    [[ $(sha256sum "$ROOT/usr/$f" | cut -c1-64) == "$want" ]] && same=$((same + 1))
  done <<< "$1"
  if (( unknown || n == 0 )); then echo unknown
  elif (( same == n )); then echo shipped
  elif (( same == 0 )); then echo ours
  else echo mixed; fi
}

# Take an installed patch out of the files, but only where its change was made here. When the
# Omarchy package's own files carry the same change (it merged the fix), they are left as they are.
# Returns 1 when an owned reversal cannot be completed or the ownership cannot be read.
take_out() {
  local p=$1 name files ownership=0 result=noop
  name=$(basename "$p" .patch)
  if ! files=$(patch_files "$p") || [[ -z $files ]]; then
    say "$name: cannot read patch targets; nothing taken out"
    return 1
  fi
  applied_here "$p" "$files" || ownership=$?
  if (( ownership > 1 )); then
    say "$name: cannot read the applied record; nothing taken out"
    return 1
  fi
  if (( ownership == 0 )); then
    if is_in "$p"; then
      result=$(exact_patch "$p" rev "$files")
    elif [[ $(origin "$files") != shipped ]]; then
      # A failed presence probe does not prove an owned patch is out.
      result=$(three_way "$p" rev write "$files")
    fi
  elif is_in "$p" || in_by_merge "$p" "$files"; then
    if [[ -f $(marker "$p") ]]; then
      # Kept: it goes on saying that the package's files carry this change.
      say "$name: the Omarchy package has replaced these files since and its own carry this change; left as they are"
    else
      say "$name: no record that this change was made here; left as it is. Reinstall the Omarchy package to restore its files."
    fi
    return 0
  fi
  case $result in
    clean) say "$name: taken out" ;;
    noop) say "$name: not in the files; nothing to take out" ;;
    stuck\ *)
      say "$name: could not take it out or put the files back. Copies of the originals are in ${result#stuck }/. Reinstall the Omarchy package to restore its files."
      return 1 ;;
    *)
      say "$name: incomplete reversal ($result); kept the installed patch and applied record for retry"
      return 1 ;;
  esac
  rm -f "$(marker "$p")"
}

# A patch without a record, because the records were lost or the first version of this tool kept none: adopt it when its
# change is in the files, exactly or by a merge, and every file it touches differs from the package's own. Then the
# change was made here. Run once, by migrate.
adopt() {
  local p=$1 files
  [[ -f $(marker "$p") ]] && return 0
  files=$(patch_files "$p") && [[ -n $files ]] || { say "cannot read patch targets in $p"; return 1; }
  is_in "$p" || in_by_merge "$p" "$files" || return 0
  [[ $(origin "$files") == ours ]] || return 0
  record_applied "$p" "$files" || return 1
  say "$(basename "$p" .patch): recorded as applied here"
}

# Once per install: adopt what the first version of this tool applied, then mark the install as
# keeping records, so that a later run never adopts a change the package itself ships.
migrate() {
  local dest=$1 p
  [[ -d $dest && ! -e $dest/.records ]] || return 0
  for p in "$dest"/*.patch; do [[ ! -f $p ]] || adopt "$p" || return 1; done
  : > "$dest/.records" && flush "$dest"
}

# A patch's NAME.base/, when it has one, must hold every file the patch changes, and the patch
# must apply to them exactly: it is what the three-way merge takes the change from.
check_base() {
  local w rc files
  [[ -d $(base_dir "$1") ]] || return 0
  files=$(patch_files "$1") && [[ -n $files ]] || { echo "has an unreadable patch target list"; return 1; }
  have_merge || { echo "has a base folder, but git (for git merge-file) is not installed"; return 1; }
  w=$(mktemp -d "${TMPDIR:-/tmp}/k114s-omarchy-merge.XXXXXX") || return 1
  merge_sides "$1" "$w" "$files"; rc=$?; rm -rf "$w"
  (( rc == 0 )) || { echo "has a base folder that does not match it (a file missing, or the patch does not apply to it exactly)"; return 1; }
}

# A patch may only change files the Omarchy package (omarchy, omarchy-dev or omarchy-mac) installed: none it creates or deletes (a
# file it created could later collide with one the package ships), nothing the package database
# has no record of.
check_targets() {
  local p=$1 f files
  if grep -qE '^(---|[+][+][+]) /dev/null' "$p"; then echo "creates or deletes a file"; return 1; fi
  files=$(patch_files "$p") || { echo "has an unreadable patch target list"; return 1; }
  [[ -n $files ]] || { echo "changes no file"; return 1; }
  while read -r f; do
    [[ -n $(shipped_sha "$f") ]] || { echo "changes $f, which none of omarchy, omarchy-dev and omarchy-mac installed (settings only qualifies for the greeter Lua and default menu JSONC)"; return 1; }
  done <<< "$files"
}

# Three-way merge. A patch may come with NAME.base/, a copy (paths relative to /usr) of each file
# it changes as it was in the Omarchy build the patch was written for. When Omarchy has since
# changed lines near the patch's, so that it no longer applies exactly, git merge-file carries
# the patch's change (base -> base with the patch) into the current files instead. Any overlap
# with Omarchy's own change is a conflict: then nothing is written.
base_dir() { printf '%s.base\n' "${1%.patch}"; }
same_base() {
  local old new f files
  old=$(base_dir "$1"); new=$(base_dir "$2")
  [[ ! -d $old && ! -d $new ]] && return 0
  [[ -d $old && -d $new ]] || return 1
  # Only the patch targets participate in the merge.
  files=$(patch_files "$1") && [[ -n $files ]] || return 1
  while read -r f; do
    cmp -s -- "$old/$f" "$new/$f" || return 1
  done <<< "$files"
}
have_merge() { command -v git >/dev/null 2>&1; }

# Fills $2/base and $2/new (base with the patch applied exactly). 1: no base or no git; 2: the
# base does not match the patch (a file is missing, or the patch does not apply to it exactly).
merge_sides() {
  local p=$1 w=$2 files=$3 b f
  b=$(base_dir "$p")
  [[ -d $b ]] && have_merge || return 1
  mkdir -p "$w/base" "$w/new" || return 2
  while read -r f; do
    [[ -f $b/$f ]] || return 2
    mkdir -p "$(dirname "$w/base/$f")" "$(dirname "$w/new/$f")" &&
      cp "$b/$f" "$w/base/$f" && cp "$b/$f" "$w/new/$f" || return 2
  done <<< "$files"
  patch_tree "$p" "$w/new" -N || return 2
}

# After making a complete copy of the files to be written, publish the new bytes in place.
# The installed files keep their inodes, modes and ownership. A failed write or record rename
# rolls back the writes, including the one that failed. A pending recovery link keeps those
# copies discoverable until all writes and the ownership record are complete.
write_overlay() {
  local p=$1 dir=$2 w=$3 files=$4 f record= backup recovery rescue state=clean
  local -a changed=() written=()
  while read -r f; do
    cmp -s "$w/out/$f" "$ROOT/usr/$f" && continue
    if ! mkdir -p "$(dirname "$w/keep/$f")" || ! cp -- "$ROOT/usr/$f" "$w/keep/$f"; then
      echo failed
      return
    fi
    changed+=("$f")
  done <<< "$files"

  if [[ $dir == fwd ]]; then
    if ! record=$(mktemp -- "${p%.patch}.record.XXXXXX") || ! baselines "$files" > "$record"; then
      [[ -z $record ]] || rm -f -- "$record"
      echo failed
      return
    fi
  fi
  recovery=${p%.patch}.write-recovery
  [[ $dir != rev ]] || recovery=${p%.patch}.undo-recovery
  if ! mkdir -p "$w/keep" || ! backup=$(cd -- "$w/keep" && pwd -P) || ! ln -sT -- "$backup" "$recovery"; then
    [[ -z $record ]] || rm -f -- "$record"
    echo failed
    return
  fi
  for f in "${changed[@]}"; do
    written+=("$f")
    cat "$w/out/$f" > "$ROOT/usr/$f" || { state=failed; break; }
  done
  # The new bytes and their record reach the disk before the record says the change is in place.
  if [[ $state == clean ]] && ! flush "${written[@]/#/$ROOT/usr/}" ${record:+"$record"}; then state=failed; fi
  if [[ -n $record ]]; then
    if [[ $state == clean ]]; then
      if mv -fT -- "$record" "$(marker "$p")"; then flush "${p%/*}" || true; else state=failed; fi
    fi
    rm -f -- "$record"
  fi
  if [[ $state == failed ]]; then
    for f in "${written[@]}"; do
      cmp -s "$w/keep/$f" "$ROOT/usr/$f" || cat "$w/keep/$f" > "$ROOT/usr/$f" 2>/dev/null || state=stuck
    done
  fi
  if [[ $state != stuck ]] && ! rm -f -- "$recovery"; then state=stuck; fi
  if [[ $state == stuck ]]; then
    if rescue=$(mktemp -d -- "${p%.patch}.rescue.XXXXXX" 2>/dev/null) &&
       cp -R -- "$w/keep/." "$rescue/" 2>/dev/null &&
       rescue=$(cd -- "$rescue" && pwd -P) &&
       ln -sT -- "$rescue" "$rescue/.location" && mv -fT -- "$rescue/.location" "$recovery"; then
      state="stuck $rescue"
    else
      [[ -z $rescue ]] || rm -rf -- "$rescue" </dev/null
      state="stuck $backup"
    fi
  fi
  echo "$state"
}

# Stage a complete exact apply or reversal. GNU patch never writes the installed files.
exact_patch() {
  local p=$1 dir=$2 files=$3 flag=-N w f result=failed
  [[ $dir != rev ]] || flag=-R
  w=$(mktemp -d "${TMPDIR:-/tmp}/k114s-omarchy-exact.XXXXXX") || { echo failed; return; }
  while read -r f; do
    if ! mkdir -p "$(dirname "$w/out/$f")" || ! cp -- "$ROOT/usr/$f" "$w/out/$f"; then
      rm -r -- "$w" </dev/null
      echo failed
      return
    fi
  done <<< "$files"
  if patch_tree "$p" "$w/out" "$flag"; then result=$(write_overlay "$p" "$dir" "$w" "$files"); fi
  if [[ $result != "stuck "*/keep ]]; then rm -r -- "$w" </dev/null; fi
  echo "$result"
}

# three_way PATCH fwd|rev check|write TARGETS: merges the patch's change (fwd: base -> new) or its
# reversal (rev: new -> base) into the files under $ROOT/usr. Prints one of
#   nobase    no NAME.base/ (or no git): no three-way merge possible
#   badbase   NAME.base/ does not match the patch
#   conflict  the change overlaps Omarchy's own change to those lines; nothing written
#   partial   the merge would change the files, but taking the change out again would not give
#             them back exactly: part of it is already there (Omarchy shipped some hunks, in this
#             file or another). Nothing written: a later take-out would remove Omarchy's part too
#   noop      the merge leaves every file as it is (the change is already there, or already out)
#   clean     the merge is clean and changes the files; written with "write"
#   failed    a write failed; every file written so far was put back as it was
#   stuck DIR a write failed and putting a file back failed too; DIR holds the originals:
#             a fresh NAME.rescue.XXXXXX/ beside the patch, or the kept workspace if the copy fails
three_way() {
  local p=$1 dir=$2 mode=$3 files=$4 w f from to rc state=noop todo=0
  w=$(mktemp -d "${TMPDIR:-/tmp}/k114s-omarchy-merge.XXXXXX") || { echo nobase; return; }
  merge_sides "$p" "$w" "$files"; rc=$?
  if (( rc == 1 )); then echo nobase; rm -rf "$w"; return; fi
  if (( rc == 2 )); then echo badbase; rm -rf "$w"; return; fi
  if [[ $dir == fwd ]]; then from=base to=new; else from=new to=base; fi
  while read -r f; do
    [[ -f $ROOT/usr/$f ]] || { state=conflict; break; }
    mkdir -p "$(dirname "$w/out/$f")"
    if ! git merge-file -p -q "$ROOT/usr/$f" "$w/$from/$f" "$w/$to/$f" > "$w/out/$f" 2>/dev/null; then
      state=conflict; break
    fi
    cmp -s "$w/out/$f" "$ROOT/usr/$f" || todo=1
  done <<< "$files"
  if [[ $state != conflict ]] && (( todo )); then
    state=clean
    # The merge must be undoable: taking the change out of the result again gives back every
    # file exactly as it is now. If not, part of the change is already in them.
    while read -r f; do
      git merge-file -p -q "$w/out/$f" "$w/$to/$f" "$w/$from/$f" 2>/dev/null | cmp -s - "$ROOT/usr/$f" ||
        { state=partial; break; }
    done <<< "$files"
  fi
  if [[ $state == clean && $mode == write ]]; then state=$(write_overlay "$p" "$dir" "$w" "$files"); fi
  if [[ $state != "stuck "*/keep ]]; then rm -r -- "$w" </dev/null; fi
  echo "$state"
}
# The patch's change is in the files, found by merging rather than by reversing it exactly.
in_by_merge() { [[ $(three_way "$1" fwd check "$2") == noop ]]; }
