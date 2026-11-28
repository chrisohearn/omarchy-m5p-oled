#!/bin/bash
# Exercise the installed modules CLI with a synthetic kernel and a stand-in for QEMU.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
fixture=$(mktemp -d)
trap 'rm -r -- "$fixture" </dev/null' EXIT

obj=$fixture/obj
mkdir -p "$fixture"/{bin,logs,custom} "$obj"/{arch/arm64/boot,include/config,source}
printf 'synthetic image\n' > "$obj/arch/arm64/boot/Image"
printf '7.3.0-fixture\n' > "$obj/include/config/kernel.release"
cp "$repo/build/native/k114s-qemu-smoke" "$fixture/bin/"
cp "$repo/build/qemu-test-init" "$fixture/qemu-test-init"
wrapper=$fixture/bin/k114s-qemu-smoke
shipped_init=$fixture/module-probe
cp "$repo/build/qemu-test-init" "$shipped_init"
env_init=$shipped_init
custom_init=$fixture/custom/qemu-test-init
cat > "$custom_init" <<'INIT'
#!/usr/bin/bash
echo 'K114S-TEST end' > /dev/kmsg
INIT
derived_init=$fixture/custom/derived-init
head -n 2 "$repo/build/qemu-test-init" > "$derived_init"
tail -n +2 "$custom_init" >> "$derived_init"
cat > "$fixture/env.sh" <<'ENV'
B=$K114S_BUILD_ROOT
kmake() { :; }
ENV

cat > "$fixture/bin/qemu-system-aarch64" <<'QEMU'
#!/bin/bash
set -euo pipefail
while [[ $1 != -initrd ]]; do shift; done
zstd -dc -- "$2" | cpio --quiet -i --to-stdout init | cmp -s -- "$SMOKE_INIT" -
printf 'unfiltered serial diagnostic\n' >&2
printf '%s\n' "$SMOKE_SERIAL"
if [[ $SMOKE_QEMU_EXIT == timeout ]]; then
  exec sleep 30
fi
exit "$SMOKE_QEMU_EXIT"
QEMU

export SMOKE_REAL_TEE
SMOKE_REAL_TEE=$(command -v tee)
cat > "$fixture/bin/tee" <<'TEE'
#!/bin/bash
set -e
"$SMOKE_REAL_TEE" "$@"
exit "$SMOKE_TEE_EXIT"
TEE
chmod +x "$fixture/bin/"{qemu-system-aarch64,tee}

check() {
  local label=$1 qemu_exit=$2 expected=$3 serial=$4 tee_exit=${5:-0} init_arg=${6:-}
  local output=$fixture/$label.out log=$fixture/$label.log status=0
  local log_override=$log
  if [[ $label == emulator-error ]]; then
    log_override=
    log=$fixture/logs/qemu-smoke-failed.log
  fi

  PATH="$fixture/bin:$PATH" TMPDIR="$fixture" K114S_BUILD_ROOT="$fixture" \
    K114S_QEMU_TIMEOUT=2 K114S_QEMU_LOG="$log_override" K114S_QEMU_TEST_INIT="$env_init" \
    SMOKE_QEMU_EXIT="$qemu_exit" SMOKE_SERIAL="$serial" SMOKE_TEE_EXIT="$tee_exit" \
    SMOKE_INIT="${init_arg:-$env_init}" \
    "$wrapper" modules "$obj" "$init_arg" > "$output" 2>&1 || status=$?

  if [[ $status != "$expected" ]]; then
    cat "$output" >&2
    printf '%s: expected exit %s, got %s\n' "$label" "$expected" "$status" >&2
    exit 1
  fi
  if [[ $expected == 0 ]]; then
    grep -Fq 'k114s-qemu-smoke: PASS (modules run completed' "$output"
  else
    grep -Fq 'k114s-qemu-smoke: FAIL' "$output"
  fi
  cmp "$log" <(printf 'unfiltered serial diagnostic\n%s\n' "$serial")
  if grep -Fxq 'unfiltered serial diagnostic' "$output"; then
    printf '%s: unfiltered serial leaked into the console output\n' "$label" >&2
    exit 1
  fi
  printf '%s: wrapper exit %s (expected %s)\n' "$label" "$status" "$expected"
}

begin='K114S-TEST begin release=7.3.0-fixture version=#1 SMP PREEMPT'
summary='K114S-TEST modprobe ok=1 failed=1'
failed='K114S-TEST failed: fixture_driver'
end='K114S-TEST end'
complete=$(printf '[    1.000000] %s\r\n[    1.100000][   T1] %s\r\n[    1.200000] %s\r\n[    1.300000] %s\r\n' "$begin" "$summary" "$failed" "$end")

check success 0 0 "$complete"
check all-loads-failed 0 0 "$begin"$'\nK114S-TEST modprobe ok=0 failed=1\n'"$end"
check emulator-error 1 1 "$complete"
check emulator-timeout timeout 1 "$complete"
check missing-marker 0 1 "$begin"$'\n'"$summary"
check tee-error 0 1 "$complete" 1
check wrong-release 0 1 "${complete/7.3.0-fixture/7x3x0-fixture}"
check zero-attempts 0 1 "$begin"$'\nK114S-TEST modprobe ok=0 failed=0\n'"$end"
check end-only-shipped 0 1 "$end"
check end-only-custom 0 0 "$end" 0 "$custom_init"
env_init="$derived_init" check end-only-derived-custom 0 0 "$end"
env_init="$derived_init" check end-only-explicit-shipped 0 1 "$end" 0 "$shipped_init"
wrapper="$repo/build/native/k114s-qemu-smoke" check end-only-source-shipped 0 1 "$end"

grep -Fq "$summary" "$fixture/success.out"
grep -Fq "$failed" "$fixture/success.out"
grep -Fq 'K114S-TEST modprobe ok=0 failed=1' "$fixture/all-loads-failed.out"
grep -Fq 'QEMU/timeout exit=1, tee exit=0' "$fixture/emulator-error.out"
grep -Fq 'QEMU/timeout exit=124, tee exit=0' "$fixture/emulator-timeout.out"
grep -Fq 'QEMU/timeout exit=0, tee exit=1' "$fixture/tee-error.out"
