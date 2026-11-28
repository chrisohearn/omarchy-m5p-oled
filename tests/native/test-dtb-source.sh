#!/bin/bash
# Prove the two integration wrappers use their requested source and tunables.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -r -- "$scratch" </dev/null' EXIT

build=$scratch/build
kernel=$scratch/kernel
apple=$kernel/arch/arm64/boot/dts/apple
fixture=$scratch/integration
mkdir -p "$build" "$apple" "$kernel/scripts/dtc/include-prefixes" "$kernel/include" "$fixture/dts" "$fixture/build"
: > "$build/env.sh"
cp "$repo"/build/{build-dtb.sh,build-r3a-dtb.sh} "$fixture/build/"
export K114S_BUILD_ROOT=$build
unset K114S_PMP_TUNABLES

name=t6050-k114s-synthetic
printf '/dts-v1/; / { model = "kernel fallback"; };\n' > "$apple/$name.dts"
printf '/dts-v1/; / { model = "other integration tree"; };\n' > "$fixture/dts/t6050-k114s-other.dts"
printf '#define FIXTURE_MODEL "kernel tunables"\n' > "$apple/t6050-k114s-pmp-tunables.dtsi"
printf '#define FIXTURE_MODEL "explicit tunables"\n' > "$scratch/override.dtsi"

native() { "$repo/build/native/k114s-dtb" "$fixture/dts" "$name" "$1" "$kernel"; }
r3a() { "$fixture/build/build-r3a-dtb.sh" "$kernel" "$name" "$1"; }
must_refuse() {
  local output=$1
  shift
  if "$@" "$output" >"$scratch/build.log" 2>&1 || [[ -e $output/$name.dtb ]]; then
    echo "FAIL: $* accepted a missing input" >&2
    return 1
  fi
}
must_build() {
  local output=$1 model=$2
  shift 2
  "$@" "$output" >/dev/null
  [[ $(fdtget "$output/$name.dtb" / model) == "$model" ]] || {
    echo "FAIL: $* did not select $model" >&2
    return 1
  }
}

must_refuse "$scratch/missing-native" native
must_refuse "$scratch/missing-r3a" r3a
cat >"$fixture/dts/$name.dts" <<'DTS'
/dts-v1/;
#include "t6050-k114s-pmp-tunables.dtsi"
/ { model = FIXTURE_MODEL; };
DTS
must_build "$scratch/native" 'kernel tunables' native
must_build "$scratch/r3a" 'kernel tunables' r3a
K114S_PMP_TUNABLES=$scratch/missing.dtsi must_refuse "$scratch/missing-tunables" r3a
K114S_PMP_TUNABLES=$scratch/override.dtsi must_build "$scratch/override" 'explicit tunables' r3a
echo "DTB wrapper source checks passed."
