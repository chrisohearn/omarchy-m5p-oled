#!/bin/bash
# Exercise the module comparison CLI with synthetic AArch64 relocatable objects.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
compare=${1:-$repo/build/native/k114s-cmp-modules}
fixture=$(mktemp -d)
trap 'rm -r -- "$fixture" </dev/null' EXIT
export K114S_BUILD_ROOT=$fixture
export K114S_JOBS=2
touch "$fixture/env.sh"
obj=$fixture/obj
installed=$fixture/installed
mkdir -p "$obj" "$installed/"{kernel,updates} "$fixture/bin"

assemble() {
  local output=$1 call=$2 data=$3 addend=$4 offset=$5
  {
    if [[ ${6:-} == debug ]]; then
      printf '.section .comment,""\n.asciz "fixture compiler"\n'
      printf '.section .debug_fixture,""\n.quad debug_target\n'
    fi
    cat <<ASM
.text
bl $call
.data
.quad $data + $addend
.quad defined_target
.section .text.extra,"ax"
.space $offset
.globl defined_target
defined_target:
ret
ASM
    if [[ ${6:-} == bytes ]]; then
      printf '.data\n.byte 1\n'
    fi
  } | llvm-mc -triple=aarch64-linux-gnu -filetype=obj -o "$output"
}

assemble "$fixture/base.ko" call_a data_a 8 4
assemble "$fixture/call.ko" call_b data_a 8 4
assemble "$fixture/data.ko" call_a data_b 8 4
assemble "$fixture/addend.ko" call_a data_a 16 4
assemble "$fixture/defined.ko" call_a data_a 8 8
assemble "$fixture/bytes.ko" call_a data_a 8 4 bytes
assemble "$fixture/debug.ko" call_a data_a 8 4 debug
llvm-strip --strip-debug -o "$fixture/stripped.ko" "$fixture/debug.ko"

failures=0
run_compare() {
  status=0
  "$compare" "$obj" "$installed" > "$fixture/stdout" 2> "$fixture/stderr" || status=$?
}

fail() {
  printf '%s (exit %s)\n' "$1" "$status" >&2
  cat "$fixture/stdout" "$fixture/stderr" >&2
  failures=$((failures + 1))
}

for module in same call data addend defined bytes debug stripped override new; do
  cp "$fixture/base.ko" "$obj/$module.ko"
done
cp "$fixture/base.ko" "$installed/kernel/same.ko"
cp "$fixture/base.ko" "$installed/kernel/gone.ko"
for module in call data addend defined bytes debug stripped; do
  cp "$fixture/$module.ko" "$installed/kernel/$module.ko"
done
cp "$fixture/call.ko" "$installed/kernel/override.ko"
cp "$fixture/base.ko" "$installed/updates/override.ko"

run_compare
if [[ $status != 0 ]] ||
   ! grep -Fxq 'DIFF(.text) call.ko' "$fixture/stdout" ||
   ! grep -Fxq 'DIFF(.data) data.ko' "$fixture/stdout" ||
   ! grep -Fxq 'DIFF(.data) addend.ko' "$fixture/stdout" ||
   ! grep -Fxq 'DIFF(.data) defined.ko' "$fixture/stdout" ||
   ! grep -Fxq 'DIFF(.data) bytes.ko' "$fixture/stdout" ||
   ! grep -Fxq 'NEW new.ko' "$fixture/stdout" ||
   ! grep -Fxq 'GONE gone.ko' "$fixture/stdout" ||
   ! grep -Eq '(^| )SAME=4( |$)' "$fixture/stdout"; then
  fail 'expected code and data differences and four equivalent modules'
fi

assemble_relocations() {
  local output=$1 relocation
  shift
  {
    printf '.data\n'
    for relocation in "$@"; do
      printf '.reloc %s\n' "$relocation"
    done
    printf '.space 16\n'
  } | llvm-mc -triple=aarch64-linux-gnu -filetype=obj -o "$output"
}

# The write at offset 4 overlaps both 8-byte writes. The writes at 0 and 8
# can trade places with one another, but neither can cross the write at 4.
low='0, R_AARCH64_ABS64, low_target'
high='8, R_AARCH64_ABS64, high_target'
middle='4, R_AARCH64_ABS64, middle_target'
for module in reordered overlap; do
  assemble_relocations "$obj/$module.ko" "$low" "$high" "$middle"
done
assemble_relocations "$installed/kernel/reordered.ko" "$high" "$low" "$middle"
assemble_relocations "$installed/kernel/overlap.ko" "$low" "$middle" "$high"

run_compare
if [[ $status != 0 ]] ||
   grep -Fq ' reordered.ko' "$fixture/stdout" ||
   ! grep -Fxq 'DIFF(.data) overlap.ko' "$fixture/stdout" ||
   ! grep -Eq '(^| )SAME=5( |$)' "$fixture/stdout"; then
  fail 'expected only the reordered overlapping writes to differ'
fi

expect_error() {
  local reason=$1 diagnostic=$2
  if [[ $status == 0 ]] || ! grep -Fq "$diagnostic" "$fixture/stderr" ||
     grep -Eq '^totals:|^SAME ' "$fixture/stdout"; then
    fail "$reason should fail visibly without an equality verdict"
  fi
}

printf 'invalid build object\n' > "$obj/invalid.ko"
printf 'invalid installed object\n' > "$installed/kernel/invalid.ko"
run_compare
expect_error 'invalid objects' 'invalid.ko'
rm "$installed/kernel/invalid.ko"
run_compare
expect_error 'invalid new object' 'invalid.ko'
rm "$obj/invalid.ko"

head -c 80 "$fixture/base.ko" > "$installed/updates/override.ko"
run_compare
expect_error 'truncated update override' 'override.ko'
cp "$fixture/base.ko" "$installed/updates/override.ko"

chmod 000 "$installed/kernel/same.ko"
if [[ ! -r $installed/kernel/same.ko ]]; then
  run_compare
  expect_error 'unreadable installed object' 'same.ko'
fi
chmod 600 "$installed/kernel/same.ko"

export REAL_LLVM_READOBJ
REAL_LLVM_READOBJ=$(command -v llvm-readobj)
cat > "$fixture/bin/llvm-readobj" <<'INSPECT'
#!/bin/bash
set -e
"$REAL_LLVM_READOBJ" "$@"
printf 'fixture inspection diagnostic\n' >&2
exit "$FIXTURE_INSPECT_STATUS"
INSPECT
chmod +x "$fixture/bin/llvm-readobj"
PATH="$fixture/bin:$PATH" FIXTURE_INSPECT_STATUS=3 run_compare
expect_error 'LLVM failure' 'fixture inspection diagnostic'
PATH="$fixture/bin:$PATH" FIXTURE_INSPECT_STATUS=0 run_compare
expect_error 'LLVM warning with exit zero' 'fixture inspection diagnostic'

# Change only the report for valid fixtures. The comparator must check a
# relocation's complete footprint even when the reader gives no diagnostic.
cat > "$fixture/bin/llvm-readobj" <<'INSPECT'
#!/bin/bash
set -eo pipefail
"$REAL_LLVM_READOBJ" "$@" | python3 -c '
import json
import os
import sys

kind = os.environ["FIXTURE_RELOC"]
objects = json.load(sys.stdin)
for obj in objects:
    sections = [entry["Section"] for entry in obj["Sections"]]
    for section in sections:
        for entry in section["Relocations"]:
            relocation = entry["Relocation"]
            if relocation["Type"]["Name"] == kind:
                target = sections[section["Info"]]
                relocation["Offset"] = target["Size"] - (4 if kind.endswith("ABS64") else 0)
json.dump(objects, sys.stdout)
'
INSPECT
for kind in R_AARCH64_CALL26 R_AARCH64_ABS64; do
  PATH="$fixture/bin:$PATH" FIXTURE_RELOC=$kind run_compare
  expect_error 'out-of-section relocation' "$kind relocation extends past"
done

if ((failures)); then
  exit 1
fi
printf 'module comparison fixture passed\n'
