#!/bin/bash
# Tests for linux/vendor-firmware: archive, extract, offload, and guard behaviors.
#   usage: test-vendor-firmware.sh [LINUX_DIR]
set -u
. "$(dirname "$0")/lib.sh" "${1:-}"

VF=$L/vendor-firmware
ok "vendor-firmware is executable in the repository" "$(test -x "$VF"; echo $?)" 0
ok "vendor-firmware parses with bash -n" "$(bash -n "$VF" 2>&1)" ""

d=$BASE/vf
mkdir -p "$d"

make_tar() {
  local out=$1 name=$2 content=$3 src
  src=$(mktemp -d "$d/src.XXXXXX")
  mkdir -p "$src/vendor"
  printf '%s\n' "$content" > "$src/vendor/$name"
  tar -cf "$out" -C "$src" vendor
  rm -rf "$src"
}

run_vf() {
  K114S_NO_MOUNTCHECK=1 K114S_FIRMWARE_PENDING=$1 bash "$VF" "$2" "$3" "$4" "$5" "$6"
}

# (a) changed tar is archived, extracted, stamped, flagged, and incoming deleted
t=$d/case-a; mkdir -p "$t/esp" "$t/lib" "$t/dest" "$t/run"
make_tar "$t/esp/firmware.tar" fw.bin "v1"
out=$(run_vf "$t/absent-pending" "$t/esp/firmware.tar" "$t/lib/archive.tar" "$t/dest" "$t/lib/stamp" "$t/run/changed" 2>&1)
ok "changed tar extracts and reports" "$out" "Vendor firmware extracted from the Linux archive."
ok "changed tar is archived to Linux root" "$(test -s "$t/lib/archive.tar"; echo $?)" 0
ok "changed tar payload is extracted" "$(cat "$t/dest/vendor/fw.bin")" "v1"
ok "changed tar removes incoming copy" "$(test -e "$t/esp/firmware.tar"; echo $?)" 1
ok "changed tar writes changed marker" "$(test -e "$t/run/changed"; echo $?)" 0
ok "changed tar aligns stamp mtime with archive" "$(stat -c %Y "$t/lib/archive.tar")" "$(stat -c %Y "$t/lib/stamp")"

# (b) identical incoming tar is removed without re-extracting
cp -p "$t/lib/archive.tar" "$t/esp/firmware.tar"
rm -f "$t/dest/vendor/fw.bin"
out=$(run_vf "$t/absent-pending" "$t/esp/firmware.tar" "$t/lib/archive.tar" "$t/dest" "$t/lib/stamp" "$t/run/changed" 2>&1)
ok "identical tar prints unchanged" "$out" "Vendor firmware unchanged."
ok "identical tar does not re-extract when stamp is current" "$(test -e "$t/dest/vendor/fw.bin"; echo $?)" 1
ok "identical tar still removes incoming copy" "$(test -e "$t/esp/firmware.tar"; echo $?)" 1
ok "identical tar clears changed marker" "$(test -e "$t/run/changed"; echo $?)" 1

# (c) absent incoming and current archive is an idempotent no-op
out=$(run_vf "$t/absent-pending" "$t/esp/firmware.tar" "$t/lib/archive.tar" "$t/dest" "$t/lib/stamp" "$t/run/changed" 2>&1)
ok "absent incoming is an idempotent no-op" "$out" "Vendor firmware unchanged."

# (d) corrupt incoming leaves existing archive, stamp, and incoming intact and exits non-zero
printf 'not a tar archive' > "$t/esp/firmware.tar"
before_sha=$(sha256sum "$t/lib/archive.tar" | cut -d' ' -f1)
out=$(run_vf "$t/absent-pending" "$t/esp/firmware.tar" "$t/lib/archive.tar" "$t/dest" "$t/lib/stamp" "$t/run/changed" 2>&1); rc=$?
ok "corrupt incoming fails non-zero" "$([ "$rc" -ne 0 ] && echo fail || echo pass)" "fail"
ok "corrupt incoming is left untouched" "$(cat "$t/esp/firmware.tar")" "not a tar archive"
ok "corrupt incoming preserves prior archive" "$(sha256sum "$t/lib/archive.tar" | cut -d' ' -f1)" "$before_sha"
ok "corrupt incoming preserves stamp" "$(test -e "$t/lib/stamp"; echo $?)" 0

# (e) read-only dest fails extraction and leaves incoming intact
t_ro=$d/case-e; mkdir -p "$t_ro/esp" "$t_ro/lib" "$t_ro/dest" "$t_ro/run"
make_tar "$t_ro/esp/firmware.tar" fw.bin "v2"
chmod 0555 "$t_ro/dest"
out=$(run_vf "$t_ro/absent-pending" "$t_ro/esp/firmware.tar" "$t_ro/lib/archive.tar" "$t_ro/dest" "$t_ro/lib/stamp" "$t_ro/run/changed" 2>&1); rc=$?
chmod 0755 "$t_ro/dest"
ok "read-only dest fails non-zero" "$([ "$rc" -ne 0 ] && echo fail || echo pass)" "fail"
ok "read-only dest leaves incoming tar intact" "$(test -s "$t_ro/esp/firmware.tar"; echo $?)" 0
ok "read-only dest leaves stamp absent" "$(test -e "$t_ro/lib/stamp"; echo $?)" 1

# (f) /dev/null as arg 5 succeeds without touching /dev/null
t_dev=$d/case-f; mkdir -p "$t_dev/esp" "$t_dev/lib" "$t_dev/dest"
make_tar "$t_dev/esp/firmware.tar" fw.bin "v3"
out=$(run_vf "$t_dev/absent-pending" "$t_dev/esp/firmware.tar" "$t_dev/lib/archive.tar" "$t_dev/dest" "$t_dev/lib/stamp" /dev/null 2>&1); rc=$?
ok "/dev/null changed arg succeeds" "$rc:$out" "0:Vendor firmware extracted from the Linux archive."
ok "/dev/null remains a character device" "$(test -c /dev/null; echo $?)" 0

# (g) the marker of a failed asahi-fwupdate emits a warning on stderr
t_pend=$d/case-g; mkdir -p "$t_pend/esp" "$t_pend/lib" "$t_pend/dest" "$t_pend/run"
: > "$t_pend/pending"
err_out=$(run_vf "$t_pend/pending" "$t_pend/esp/firmware.tar" "$t_pend/lib/archive.tar" "$t_pend/dest" "$t_pend/lib/stamp" "$t_pend/run/changed" 2>&1 >/dev/null); rc=$?
ok "pending marker succeeds with warning on stderr" "$rc:$(printf '%s' "$err_out" | grep -c 'the last asahi-fwupdate failed')" "0:1"

# (h) unpacked files that differ from the archive: stops with a message, keeps the copy on the EFI partition
t_cmp=$d/case-h; mkdir -p "$t_cmp/esp" "$t_cmp/lib" "$t_cmp/dest" "$t_cmp/bin"
make_tar "$t_cmp/esp/firmware.tar" fw.bin "v4"
printf '#!/bin/sh\n[ "$1" != --compare ] || exit 1\nexec %s "$@"\n' "$(command -v tar)" > "$t_cmp/bin/tar"; chmod +x "$t_cmp/bin/tar"
out=$(PATH=$t_cmp/bin:$PATH run_vf "$t_cmp/absent-pending" "$t_cmp/esp/firmware.tar" "$t_cmp/lib/archive.tar" "$t_cmp/dest" "$t_cmp/lib/stamp" /dev/null 2>&1); rc=$?
ok "a failed comparison says so" "$rc:$(grep -c 'does not match' <<< "$out")" "1:1"
ok "a failed comparison keeps the incoming copy and writes no stamp" "$(test -s "$t_cmp/esp/firmware.tar"; echo $?) $(test -e "$t_cmp/lib/stamp"; echo $?)" "0 1"

# hook structure checks
ok "00 hook runs PreTransaction before space guards" "$(grep -c -x -E 'When = PreTransaction|Exec = /usr/local/lib/omarchy-k114s/vendor-firmware|Target = \*' "$L/00-k114s-vendor-firmware.hook")" 3
ok "00 hook has no AbortOnFail" "$(grep -c 'AbortOnFail' "$L/00-k114s-vendor-firmware.hook")" 0
ok "02 hook runs PostTransaction before patch/initramfs hooks" "$(grep -c -x -E 'When = PostTransaction|Exec = /usr/local/lib/omarchy-k114s/vendor-firmware|Target = \*' "$L/02-k114s-vendor-firmware.hook")" 3
ok "02 hook has no AbortOnFail" "$(grep -c 'AbortOnFail' "$L/02-k114s-vendor-firmware.hook")" 0
ok "30-k114s-archive.conf matches service drop-in shape" "$(grep -c -x -E 'ConditionPathExists=\|/boot/efi/vendorfw/firmware\.tar|ConditionPathExists=\|/var/lib/omarchy/k114s-firmware\.tar' "$L/30-k114s-archive.conf")" 2

finish "vendor-firmware archive and offload checks"
