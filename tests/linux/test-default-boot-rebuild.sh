#!/bin/bash
# Exercise patch 0009 against its packaged base (or the stock script passed as $1).
# All rebuilds, package queries and EFI space reads use stubs.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$here/../..
patch_file=$repo/patches/omarchy/0009-default-boot-rebuild-only-k114s-images.patch
src=${1:-${patch_file%.patch}.base/bin/omarchy-boot-rebuild}
t=$(mktemp -d "${TMPDIR:-/tmp}/k114s-default-rebuild.XXXXXX") || exit 1
trap 'rm -r -- "$t" </dev/null' EXIT
guard=$t/00-k114s-boot-rebuild-guard
mkdir -p "$t/usr/bin" "$t/stub" "$t/modules/test" || exit 1
touch "$t/modules/test/modules.builtin" || exit 1
cp "$src" "$t/usr/bin/omarchy-boot-rebuild" || exit 1
patch -p1 -d "$t/usr" -F0 -s -f < "$patch_file" || exit 1
sed 's#/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard#$GUARD#' \
  "$t/usr/bin/omarchy-boot-rebuild" > "$t/rebuild" || exit 1
bash -n "$t/rebuild" || exit 1
sed 's#/run/lock/boot-partition.lock#"$LOCK"#; s#/proc/device-tree/compatible#"$K114S_DT_COMPATIBLE"#' \
  "$repo/linux/00-k114s-boot-rebuild-guard" > "$guard" || exit 1

cat > "$t/stub/id" <<'S'
#!/bin/bash
[[ $# == 1 && $1 == -u ]] || exit 1
printf '%s\n' "$TEST_UID"
S
cat > "$t/stub/omarchy-boot-backend" <<'S'
#!/bin/bash
[[ $# == 1 && $1 == --managed ]] || exit 1
printf '%s\n' "$BACKEND"
S
cat > "$t/stub/pacman" <<'S'
#!/bin/bash
[[ $# == 2 && $1 == -Qqo && -f $2 ]] || exit 1
printf '%s\n' $PACKAGES
exit "$INVENTORY_STATUS"
S
cat > "$t/stub/du" <<'S'
#!/bin/bash
[[ $1 == -sb && $2 == /usr/share/omarchy/default/splash ]] || exit 1
printf '174225\t%s\n' "$2"
S
cat > "$t/stub/mountpoint" <<'S'
#!/bin/bash
[[ $1 == -q && $2 == /boot/efi ]]
S
cat > "$t/stub/df" <<'S'
#!/bin/bash
printf 'Avail\n%s\n' "$FREE"
S
cat > "$t/stub/limine-mkinitcpio" <<'S'
#!/bin/bash
printf '%s:%s:%s\n' "${K114S_PLYMOUTH_MIN_FREE:-unset}" "$#" "$*" >> "$LOG"
export HOOK_CALLER=limine-mkinitcpio-install
exec 200>"$LOCK"
flock -n 200 || exit 2
if [[ -x $GUARD ]]; then "$GUARD" || exit 2; fi
if [[ -n $FAIL_KERNEL && ${1:-} == "$FAIL_KERNEL" ]]; then
  echo 'mkinitcpio failed for kernel test'
fi
S
cat > "$t/stub/omarchy-boot-sync-initcpio" <<'S'
#!/bin/bash
printf 'sync %s\n' "$*" >> "$LOG"
S
chmod +x "$t/stub/"* "$guard" || exit 1
printf 'apple,k114s\0apple,t6050\0' > "$t/k114s"
printf 'apple,j714s\0apple,t6050\0' > "$t/other"

pass=0; fail=0
ok() {
  if [[ $2 == "$3" ]]; then
    pass=$((pass+1)); echo "PASS $1"
  else
    fail=$((fail+1)); printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
  fi
}

run() {
  local dt=$1
  shift
  : > "$t/log"
  env -i PATH="$t/stub:/usr/bin:/bin" K114S_DT_COMPATIBLE="$t/$dt" \
    OMARCHY_BOOT_MODULES="$t/modules" LOG="$t/log" GUARD="$guard" LOCK="$t/lock" \
    BACKEND="${BACKEND:-limine}" FREE="${FREE:-123527168}" FAIL_KERNEL="${FAIL_KERNEL:-}" \
    INVENTORY_STATUS="${INVENTORY_STATUS:-0}" TEST_UID="${TEST_UID:-0}" \
    PACKAGES="${PACKAGES:-linux-aurora linux-k114s-r3b linux-k114s linux-k114s-r3b}" \
    bash "$t/rebuild" "$@" </dev/null >"$t/out" 2>"$t/err"
}
log() { paste -sd, "$t/log"; }

budget=$((88080384 + 174225))
first="$budget:1:linux-k114s"
both="$first,$budget:1:linux-k114s-r3b"
run k114s; rc=$?
ok "K114s: one guarded rebuild per installed K114s package, then record initcpio state" \
  "$rc:$(log)" "0:$both,sync --record"
FREE=48000000 run k114s; rc=$?
ok "K114s: Limine's pre-build hook refuses low space on the first call" \
  "$rc:$(log):$(grep -c 'too full' "$t/out")" "1:$first:1"
FAIL_KERNEL=linux-k114s run k114s; rc=$?
ok "K114s: stops on a failed build even if Limine exits zero" "$rc:$(log)" "1:$first"
PACKAGES=linux-aurora run k114s; rc=$?
ok "K114s: no eligible kernel fails without calling Limine" \
  "$rc:$(log):$(grep -c 'No linux-k114s kernel' "$t/err")" "1::1"
INVENTORY_STATUS=1 run k114s; rc=$?
ok "K114s: a partial ownership query fails without calling Limine" \
  "$rc:$(log):$(grep -c 'complete kernel package inventory' "$t/err")" "1::1"
BACKEND=$'limine\nsystemd-boot' run k114s; rc=$?
ok "K114s: refuses a dual-backend rebuild" \
  "$rc:$(log):$(grep -c 'requires Limine as the only managed boot backend' "$t/err")" "1::1"
TEST_UID=1000 run k114s; rc=$?
ok "K114s: refuses delegation to Limine's privilege escalation, which can drop the guard budget" \
  "$rc:$(log):$(grep -c 'Run sudo omarchy-boot-rebuild' "$t/err")" "1::1"

mv "$guard" "$t/held-guard" || exit 1
run k114s; rc=$?
ok "K114s: missing guard fails before invoking Limine" \
  "$rc:$(log):$(grep -c 'guard is missing or disabled' "$t/err")" "1::1"
run k114s linux-aurora linux-k114s-r3b; rc=$?
ok "K114s: explicit kernel arguments pass through as a single call" \
  "$rc:$(log)" "0:unset:2:linux-aurora linux-k114s-r3b"
run other; rc=$?
ok "other Mac: unchanged bare rebuild and initcpio state record" "$rc:$(log)" "0:unset:0:,sync --record"

echo "passed $pass, failed $fail"
[[ $fail == 0 ]]
