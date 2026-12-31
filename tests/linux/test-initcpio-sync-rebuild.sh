#!/bin/bash
# Exercise the patched settings-upgrade hook with a fake root and stub rebuilds.
#   usage: test-initcpio-sync-rebuild.sh [OMARCHY_BOOT_SYNC_INITCPIO]
set -u
here=$(cd "$(dirname "$0")" && pwd)
patch_file=$here/../../patches/omarchy/0007-initcpio-sync-rebuilds-only-k114s-images.patch
base=${patch_file%.patch}.base/bin/omarchy-boot-sync-initcpio
src=${1:-$base}
! grep -qs '^# K114s local change:' "$src" || src=$base   # a file that already has the patch

t=$(mktemp -d "${TMPDIR:-/tmp}/k114s-initcpio-sync.XXXXXX") || exit 1
trap 'rm -r -- "$t" </dev/null' EXIT
root=$t/root
f=$root/usr/bin/omarchy-boot-sync-initcpio
guard=$root/etc/boot/hooks/pre.d/00-k114s-boot-rebuild-guard
state=$root/var/lib/omarchy/initcpio.sha256
mkdir -p "$root/usr/bin" "$root/usr/share/plymouth/themes/omarchy" "$root/usr/lib/modules/test" \
  "$root/etc/mkinitcpio.conf.d" "$(dirname "$guard")" "$t/stub" || exit 1
cp "$src" "$f" || exit 1
patch -p1 -d "$root/usr" -F0 -s < "$patch_file" || exit 1
bash -n "$f" || exit 1
chmod +x "$f" || exit 1

install -m755 "$here/../../linux/00-k114s-boot-rebuild-guard" "$guard" || exit 1
printf 'linux-aurora\n' > "$root/usr/lib/modules/test/pkgbase"
touch "$root/usr/lib/modules/test/modules.builtin"
printf 'apple,k114s\0apple,t6050\0' > "$t/k114s"
printf 'apple,j714s\0' > "$t/other"
printf 'HOOKS+=(omarchy-test)\n' > "$root/etc/mkinitcpio.conf.d/test.conf"

cat > "$t/stub/pacman" <<'S'
#!/bin/bash
[[ $# -eq 2 && $1 == -Qqo && -f $2 ]] || exit 1
case $OWNERSHIP in
  stock-only)
    printf '%s\n' linux-aurora
    exit 0
    ;;
  partial)
    printf '%s\n' linux-k114s-r3b
    exit 1
    ;;
esac
printf '%s\n' linux-aurora linux-k114s linux-k114s-r3b linux-k114s-r3b
S
cat > "$t/stub/omarchy-boot-backend" <<'S'
#!/bin/bash
[[ $# -eq 1 && $1 == --managed ]] || exit 1
[[ $BACKEND != broken ]] || { echo 'boot state is unreadable' >&2; exit 1; }
[[ -z $BACKEND ]] || printf '%s\n' "$BACKEND"
S
cat > "$t/stub/omarchy-boot-rebuild" <<'S'
#!/bin/bash
printf '%s:%s:%s\n' "${K114S_PLYMOUTH_MIN_FREE:-unset}" "$#" "$*" >> "$LOG"
[[ ${1:-} != "$FAIL_KERNEL" ]]
S
chmod +x "$t/stub/"* || exit 1

fail=0; pass=0
ok() {
  if [[ $2 == "$3" ]]; then
    pass=$((pass+1)); echo "PASS $1"
  else
    fail=$((fail+1)); printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
  fi
}

# run MACHINE [mac-boot|bare|--record]; without a second argument, the pacman hook.
run() {
  local -a command=(bash "$f" --pacman-hook)
  case ${2:-} in
    mac-boot) command=(bash "$here/../../linux/k114s-mac-boot-initramfs") ;;
    bare) command=(bash "$f") ;;
    --record) command=(bash "$f" --record) ;;
  esac
  : > "$t/log"
  env -i PATH="$t/stub:/usr/bin:/bin" OMARCHY_INITCPIO_ROOT="$root" \
    K114S_DT_COMPATIBLE="$t/$1" LOG="$t/log" BACKEND="${BACKEND-limine}" \
    FAIL_KERNEL="${FAIL_KERNEL:-no-failure}" OWNERSHIP="${OWNERSHIP:-complete}" \
    K114S_INITCPIO_SYNC="$f" OMARCHY_INITCPIO_STATE="$state" \
    OMARCHY_BOOT_MODULES="${MODULES:-$root/usr/lib/modules}" \
    "${command[@]}" >"$t/out" 2>"$t/err"
}
log() { paste -sd, "$t/log"; }
saved_hash() { cat "$state" 2>/dev/null; }
input_hash() {
  env -i PATH=/usr/bin:/bin OMARCHY_INITCPIO_ROOT="$root" \
    K114S_DT_COMPATIBLE="$t/$1" bash "$f" --print-hash
}

budget=$((88080384 + $(du -sb "$root/usr/share/plymouth/themes/omarchy" | cut -f1)))
calls="$budget:1:linux-k114s,$budget:1:linux-k114s-r3b"

FAIL_KERNEL=linux-k114s-r3b run k114s; rc=$?
ok "K114s: second rebuild fails and no initial hash is written" \
  "$rc:$(test -e "$state" && echo present):$(log)" "1::$calls"
ok "K114s: names the failed kernel" "$(grep -c 'Could not rebuild the linux-k114s-r3b boot image' "$t/err")" 1

run k114s; rc=$?
expected=$(input_hash k114s) || exit 1
ok "K114s: only installed K114s kernels are rebuilt, one per call, with a space budget" "$rc:$(log)" "0:$calls"
ok "K114s: success records the input hash" "$(saved_hash)" "$expected"
OWNERSHIP=partial run k114s; rc=$?
ok "K114s: unchanged hash skips rebuilds even if the ownership query would fail" "$rc:$(log)" "0:"

printf 'HOOKS+=(omarchy-changed)\n' > "$root/etc/mkinitcpio.conf.d/test.conf"
OWNERSHIP=stock-only run k114s; rc=$?
ok "K114s: inventory with no K114s kernels prevents rebuild and keeps the previous hash" \
  "$rc:$(saved_hash):$(log):$(grep -c 'No linux-k114s kernel is installed' "$t/err")" "1:$expected::1"

OWNERSHIP=partial run k114s; rc=$?
ok "K114s: partial ownership query prevents rebuild and keeps the previous hash" \
  "$rc:$(saved_hash):$(log)" "1:$expected:"
ok "K114s: reports an incomplete inventory" "$(grep -c 'complete kernel package inventory' "$t/err")" 1
run k114s; rc=$?
expected=$(input_hash k114s) || exit 1
ok "K114s: healthy retry rebuilds both kernels and records the changed hash" \
  "$rc:$(saved_hash):$(log)" "0:$expected:$calls"

printf 'HOOKS+=(omarchy-changed-again)\n' > "$root/etc/mkinitcpio.conf.d/test.conf"
FAIL_KERNEL=linux-k114s-r3b run k114s; rc=$?
ok "K114s: failure after an input change keeps the previous hash" "$rc:$(saved_hash):$(log)" "1:$expected:$calls"
for backend in '' none broken systemd-boot $'limine\nsystemd-boot'; do
  for mode in pacman-hook bare; do
    BACKEND=$backend run k114s "$mode"; rc=$?
    ok "K114s $mode: refuses a backend that is '${backend//$'\n'/ }' and keeps the previous hash" \
      "$rc:$(saved_hash):$(log):$(grep -c 'not Limine alone' "$t/err")" "1:$expected::1"
    # Omarchy's updater looks for this line, which only the pacman hook prints.
    [[ $mode == pacman-hook ]] && want=1 || want=0
    ok "K114s $mode: a refusal prints the pacman hook failure line $want times" \
      "$(grep -c '^omarchy-boot-sync-initcpio: pacman hook failed$' "$t/err")" "$want"
  done
done
mkdir "$t/no-kernels"
MODULES=$t/no-kernels run k114s; rc=$?
ok "K114s: no installed kernels is refused, not skipped, and keeps the previous hash" \
  "$rc:$(saved_hash):$(log):$(grep -c 'complete kernel package inventory' "$t/err")" "1:$expected::1"
chmod -x "$guard"
run k114s; rc=$?
ok "K114s: disabled guard prevents rebuild and preserves the previous hash" \
  "$rc:$(saved_hash):$(log):$(grep -c 'guard is missing or disabled' "$t/err")" "1:$expected::1"

for backend in '' none; do
  BACKEND=$backend run other; rc=$?
  ok "other Mac: backend '$backend' exits quietly and keeps the previous hash" \
    "$rc:$(saved_hash):$(log):$(cat "$t/err")" "0:$expected::"
done
MODULES=$t/no-kernels run other; rc=$?
ok "other Mac: no installed kernels exits quietly and keeps the previous hash" \
  "$rc:$(saved_hash):$(log):$(cat "$t/err")" "0:$expected::"
BACKEND=broken run other; rc=$?
ok "other Mac: a failing backend fails the hook, as Omarchy ships it" \
  "$rc:$(saved_hash):$(log):$(grep -c 'pacman hook failed' "$t/err")" "1:$expected::1"
run other; rc=$?
expected=$(input_hash other) || exit 1
ok "other Mac: stock bare rebuild and hash update" "$rc:$(log):$(saved_hash)" "0:unset:0::$expected"

# --record is Omarchy's own on every machine: it saves the hash and never rebuilds.
for machine in k114s other; do
  printf 'before\n' > "$state"
  for backend in '' none; do
    BACKEND=$backend run "$machine" --record; rc=$?
    ok "$machine --record: backend '$backend' exits quietly and writes nothing" \
      "$rc:$(saved_hash):$(log):$(cat "$t/err")" "0:before::"
  done
  MODULES=$t/no-kernels run "$machine" --record; rc=$?
  ok "$machine --record: no installed kernels exits quietly and writes nothing" \
    "$rc:$(saved_hash):$(log):$(cat "$t/err")" "0:before::"
  BACKEND=broken run "$machine" --record; rc=$?
  ok "$machine --record: a failing backend is an error and writes nothing" \
    "$rc:$(saved_hash):$(log):$(grep -c 'pacman hook failed' "$t/err")" "1:before::0"
  run "$machine" --record; rc=$?
  ok "$machine --record: saves this machine's hash without a rebuild" \
    "$rc:$(saved_hash):$(log)" "0:$(input_hash "$machine"):"
done

chmod +x "$guard"
run k114s
mac_input=usr/lib/omarchy/initcpio/omarchy-mac-encrypt
mkdir -p "$(dirname "$root/$mac_input")"
printf 'mac-boot v1\n' > "$root/$mac_input"
printf 'HOOKS+=(omarchy-shared-transaction)\n' > "$root/etc/mkinitcpio.conf.d/test.conf"
run k114s; rc=$?
ok "combined update: the settings hook rebuilds both kernels" "$rc:$(log)" "0:$calls"
printf '%s\n' "$mac_input" | run k114s mac-boot; rc=$?
ok "combined update: the second hook skips the already recorded inputs" "$rc:$(log)" "0:"

other_hash=$(input_hash other) || exit 1
previous=$(saved_hash)
printf 'mac-boot v2\n' > "$root/$mac_input"
ok "other Mac: a mac-boot-only change leaves its hash alone" "$(input_hash other)" "$other_hash"
printf '%s\n' "$mac_input" | FAIL_KERNEL=linux-k114s-r3b run k114s mac-boot; rc=$?
ok "mac-boot-only update: a failed rebuild keeps the previous hash" "$rc:$(log):$(saved_hash)" "1:$calls:$previous"
printf '%s\n' "$mac_input" | run k114s mac-boot; rc=$?
ok "mac-boot-only update: a healthy retry rebuilds and records both kernels" "$rc:$(log):$(saved_hash)" "0:$calls:$(input_hash k114s)"
run k114s; rc=$?
ok "settings hook also skips after the mac-boot hook records the inputs" "$rc:$(log)" "0:"

for input in etc/mkinitcpio.conf.d/00-omarchy-hooks.conf etc/mkinitcpio.conf.d/omarchy_compression.conf \
  etc/mkinitcpio.conf.d/92-omarchy-mac-cpufreq.conf \
  etc/initcpio/install/custom usr/lib/initcpio/install/custom \
  usr/lib/omarchy/initcpio/support/.defaults usr/lib/udev/rules.d/90-omarchy-mac-kbd-backlight.rules \
  usr/share/omarchy/default/splash/splash.lua usr/share/omarchy/default/splash/ui/panel.lua; do
  mkdir -p "$(dirname "$root/$input")"
  printf 'new input\n' > "$root/$input"
  run k114s mac-boot; rc=$?
  ok "mac-boot-only update: $input changes the shared hash" "$rc:$(log)" "0:$calls"
done

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
