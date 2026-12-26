#!/bin/bash
# k114s-qemu-smoke's verdict on the serial output of a stand-in QEMU.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
w=$(mktemp -d) || exit 1
trap 'rm -rf -- "$w"' EXIT
mkdir -p "$w"/{bin,logs} "$w"/obj/{arch/arm64/boot,include/config}
echo image > "$w/obj/arch/arm64/boot/Image"
echo 7.3.0-fixture > "$w/obj/include/config/kernel.release"
echo "B=$w" > "$w/env.sh"
printf '#!/bin/sh\necho sh\n' > "$w/bin/busybox"
cat > "$w/bin/qemu-system-aarch64" <<'QEMU'
#!/bin/bash
while [[ $1 != -initrd ]]; do shift; done
zstd -dc -- "$2" | cpio --quiet -i --to-stdout init | grep -q K114S-QEMU-SHELL || exit 9
printf '%s\n' "$SERIAL"
exec sleep "$HANG"
QEMU
chmod +x "$w/bin/"*

failures=0
check() { # WHAT EXPECTED-EXIT SERIAL-OUTPUT [SECONDS-TO-HANG]
  local rc=0 limit=60
  [[ -z ${4:-} ]] || limit=1   # only the hanging case may run out of time
  PATH="$w/bin:$PATH" TMPDIR=$w K114S_BUILD_ROOT=$w K114S_QEMU_TIMEOUT=$limit SERIAL=$3 HANG=${4:-0} \
    "$repo/build/native/k114s-qemu-smoke" shell "$w/obj" > "$w/log" 2>&1 || rc=$?
  [[ $rc == "$2" ]] || { echo "FAIL $1: exit $rc, not $2"; sed 's/^/  | /' "$w/log"; failures=$((failures + 1)); }
}
good=$'K114S-QEMU-SHELL release=7.3.0-fixture version=#1\n[    1.0] DEBUG: a harmless line\nK114S-QEMU-SHELL end'
check 'a good boot' 0 "$good"
check 'a boot that never reached the end' 1 "${good%$'\n'*}"
check 'another kernel' 1 "${good/7.3.0-fixture/7x3x0-fixture}"
check 'a kernel BUG' 1 "[    0.5] BUG: kernel NULL pointer dereference"$'\n'"$good"
check 'a kernel Oops' 1 "[    0.5] Internal error: Oops: 0000000096000004"$'\n'"$good"
check 'QEMU that does not stop' 1 "$good" 30
(( failures == 0 )) && echo "QEMU smoke test: all cases passed" || exit 1
