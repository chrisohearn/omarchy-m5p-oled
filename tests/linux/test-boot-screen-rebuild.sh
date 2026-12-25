#!/bin/bash
# A new boot screen: Omarchy's own omarchy-update-boot-splash (tests/fixtures/, from omarchy-dev, or the file named by $1)
# calls omarchy-boot-rebuild without a kernel name. Patch 0009 must turn that into one guarded rebuild per K114s kernel, so
# the command needs no patch of its own (0006 was retired for that reason). Stubs cover the initcpio hook list, the kernel
# packages, Omarchy's backend and the EFI space, and model Limine's lock.
#   usage: test-boot-screen-rebuild.sh [OMARCHY_UPDATE_BOOT_SPLASH]
set -u
here=$(cd "$(dirname "$0")" && pwd); repo=$here/../..
patch_file=$repo/patches/omarchy/0009-default-boot-rebuild-only-k114s-images.patch
splash=${1:-$repo/tests/fixtures/omarchy-update-boot-splash}
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got '$2' want '$3'"; fi; }
[ -f "$splash" ] || { echo "FAIL: $splash does not exist"; exit 1; }
t=$(mktemp -d "${TMPDIR:-/tmp}/k114s-boot-screen.XXXXXX") || exit 1; trap 'rm -r -- "$t" </dev/null' EXIT
mkdir -p "$t/usr/bin" "$t/stub" "$t/modules/test"; touch "$t/modules/test/modules.builtin"
cp "${patch_file%.patch}.base/bin/omarchy-boot-rebuild" "$t/usr/bin/"
patch -p1 -d "$t/usr" -F0 -s -f < "$patch_file" || { echo "FAIL: 0009 does not apply"; exit 1; }
ok "Omarchy's boot screen command is not patched here" "$(grep -c 'K114s' "$splash")" 0
sed 's#/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard#$GUARD#g' "$t/usr/bin/omarchy-boot-rebuild" > "$t/stub/omarchy-boot-rebuild"
sed 's#/run/lock/boot-partition.lock#"$LOCK"#; s#/proc/device-tree/compatible#"$K114S_DT_COMPATIBLE"#' \
  "$repo/linux/00-k114s-boot-rebuild-guard" > "$t/guard"
chmod +x "$t/guard"

cat > "$t/stub/bash" <<'S'
#!/usr/bin/bash
# The boot screen command asks bash for the configured hooks; everything else is a real script.
[[ $1 == -c ]] || exec /usr/bin/bash "$@"
printf ' %s \n' "${HOOKS_RESULT-omarchy-splash}"
S
cat > "$t/stub/id" <<'S'
#!/usr/bin/bash
echo 0
S
cat > "$t/stub/mkinitcpio" <<'S'
#!/usr/bin/bash
echo "mkinitcpio $*" >> "$LOG"
S
cat > "$t/stub/limine-mkinitcpio" <<'S'
#!/usr/bin/bash
echo "limine-mkinitcpio $*" >> "$LOG"
export HOOK_CALLER=limine-mkinitcpio-install
exec 200>"$LOCK"
# The installed Limine installer continues to the hook even on a mutex timeout.
flock -n 200 || echo 'mutex timed out' >> "$LOG"
"$GUARD" || exit 2
if [[ ${RACE:-} == yes ]]; then competing-writer; fi
echo "rebuilt ${1:-everything}" >> "$LOG"
S
cat > "$t/stub/competing-writer" <<'S'
#!/usr/bin/bash
# Simulate a snapshot sync or package rebuild arriving just after the space read.
export HOOK_CALLER=limine-snapper-sync
unset K114S_PLYMOUTH_MIN_FREE
exec 200>"$LOCK"
flock -n 200 || true
if "$GUARD" 2>/dev/null; then
  echo 'competing writer got in' >> "$LOG"
else
  echo 'competing writer blocked' >> "$LOG"
fi
S
cat > "$t/stub/omarchy-boot-sync-initcpio" <<'S'
#!/usr/bin/bash
echo "sync $*" >> "$LOG"
S
cat > "$t/stub/du" <<'S'
#!/usr/bin/bash
printf '%s\t%s\n' "${SPLASH:-174225}" "$2"
S
cat > "$t/stub/omarchy-boot-backend" <<'S'
#!/usr/bin/bash
echo "${BACKEND-limine}"
S
cat > "$t/stub/mountpoint" <<'S'
#!/usr/bin/bash
[ "${MOUNTED:-yes}" = yes ]
S
cat > "$t/stub/pacman" <<'S'
#!/usr/bin/bash
[ "$1" = -Qqo ] || exit 1
printf '%s\n' linux-aurora linux-k114s linux-k114s-r3b linux-k114s-r3b
S
cat > "$t/stub/df" <<'S'
#!/usr/bin/bash
# FREE is one value per call (the last repeats); DF_RC makes df fail as after an I/O error.
n=$(grep -c '^df$' "$LOG"); echo df >> "$LOG"
set -- $FREE; i=$(( n + 1 > $# ? $# : n + 1 )); printf 'Avail\n%s\n' "${!i:-}"
if [[ ${RACE:-} == yes ]]; then competing-writer; fi
exit ${DF_RC:-0}
S
chmod +x "$t/stub/"*
printf 'apple,k114s\0apple,t6050\0' > "$t/k114s"; printf 'apple,j714s\0apple,t6050\0' > "$t/other"
run() { # dt free [NAME=VALUE...] -> status; the log is $t/log
  local dt=$1 free=$2; shift 2
  : > "$t/log"
  env -i PATH="$t/stub:/usr/bin:/bin" LOG="$t/log" LOCK="$t/lock" GUARD="$t/guard" K114S_DT_COMPATIBLE="$t/$dt" \
    OMARCHY_BOOT_MODULES="$t/modules" FREE="$free" "$@" /usr/bin/bash "$splash" </dev/null >"$t/out" 2>"$t/err"
}
rebuilt() { grep '^rebuilt ' "$t/log" | paste -sd,; }
both='rebuilt linux-k114s,rebuilt linux-k114s-r3b'
room=123527168

run k114s $room HOOKS_RESULT=base; rc=$?
ok "splash hook absent: no rebuild" "$rc:$(wc -l < "$t/log")" "0:0"
run k114s $room RACE=yes; rc=$?
ok "K114s: rebuilds only the K114s kernels, one at a time, once each" "$rc:$(rebuilt)" "0:$both"
ok "K114s: a contender cannot enter during or after df before either write" \
  "$(grep -E '^(df|competing writer|rebuilt)' "$t/log" | paste -sd,)" \
  "df,competing writer blocked,competing writer blocked,rebuilt linux-k114s,df,competing writer blocked,competing writer blocked,rebuilt linux-k114s-r3b"
( exec 201>"$t/lock"; flock -n 201 && run k114s $room ); rc=$?
ok "K114s, Limine's mutex times out: refuses before df or rebuild" \
  "$rc:$(grep -c 'mutex timed out' "$t/log"):$(grep -Ec '^df$|^rebuilt ' "$t/log"):$(cat "$t/out" "$t/err" | grep -c 'lock is busy or unavailable')" "1:1:0:1"
chmod -x "$t/guard"; run k114s $room; rc=$?; chmod +x "$t/guard"
ok "K114s, guard missing or disabled: refuses before Limine starts" \
  "$rc:$(grep -c 'limine-mkinitcpio' "$t/log"):$(grep -c 'guard is missing or disabled' "$t/err")" "1:0:1"
run k114s 44000000; rc=$?
ok "K114s, low space: exit 1, nothing rebuilt" "$rc:$(rebuilt)" "1:"
run k114s ''; rc=$?
ok "K114s, unreadable space: exit 1, nothing rebuilt" "$rc:$(rebuilt)" "1:"
run k114s "$room 44000000"; rc=$?
ok "K114s, room for only the first image: rebuilds it, then refuses" "$rc:$(rebuilt)" "1:rebuilt linux-k114s"
run k114s $room DF_RC=1; rc=$?
ok "K114s, df fails: exit 1, nothing rebuilt" "$rc:$(rebuilt)" "1:"
run k114s $room SPLASH=40000000; rc=$?
ok "K114s, a 40 MB splash: needs the guard's minimum plus the theme, refuses at 123.5 MB" \
  "$rc:$(rebuilt):$(cat "$t/out" "$t/err" | grep -c 'needs 128080384 bytes')" "1::1"
run k114s $room MOUNTED=no; rc=$?
ok "K114s, EFI partition not mounted: exit 1, nothing rebuilt" "$rc:$(rebuilt)" "1:"
run other 44000000 BACKEND=none; rc=$?
ok "other Mac, no boot backend: Omarchy's own mkinitcpio -P" "$rc:$(grep mkinitcpio "$t/log")" "0:mkinitcpio -P"
run other 44000000; rc=$?
ok "other Mac: Omarchy's own rebuild of everything" "$rc:$(grep mkinitcpio "$t/log")" "0:limine-mkinitcpio "

echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
