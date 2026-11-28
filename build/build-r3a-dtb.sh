#!/bin/bash
# usage: build-r3a-dtb.sh KTREE NAME OUTDIR
# Builds dts/NAME.dts of this repository against the device tree includes of the kernel source tree
# KTREE (the r3a tree), without writing into KTREE: a scratch tree of links and copies is made under
# OUTDIR, then build/build-dtb.sh runs on it. Prints the sha256 of OUTDIR/NAME.dtb.
set -euo pipefail
K=$(readlink -f "$1"); N=$2; O=$3; here=$(cd "$(dirname "$0")/.." && pwd)
source_dts=$here/dts/$N.dts
[[ $N =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ && -f $source_dts && -r $source_dts ]] || {
  printf 'build-r3a-dtb: missing or unreadable integration source %s\n' "$source_dts" >&2
  exit 1
}
if [[ -v K114S_PMP_TUNABLES && ( ! -f $K114S_PMP_TUNABLES || ! -r $K114S_PMP_TUNABLES ) ]]; then
  printf 'build-r3a-dtb: missing or unreadable K114S_PMP_TUNABLES file %s\n' "$K114S_PMP_TUNABLES" >&2
  exit 1
fi
mkdir -p "$O"; S=$(mktemp -d "$O/stage.XXXXXX"); trap 'rm -rf "$S"' EXIT
mkdir -p "$S/scripts/dtc" "$S/arch/arm64/boot/dts"
ln -s "$K/scripts/dtc/include-prefixes" "$S/scripts/dtc/include-prefixes"
ln -s "$K/include" "$S/include"
cp -r "$K/arch/arm64/boot/dts/apple" "$S/arch/arm64/boot/dts/apple"
for f in "$here"/dts/t6050-k114s-*; do cp -f "$f" "$S/arch/arm64/boot/dts/apple/"; done
cp -f "$source_dts" "$S/arch/arm64/boot/dts/apple/"
if [[ -v K114S_PMP_TUNABLES ]]; then
  cp -f "$K114S_PMP_TUNABLES" "$S/arch/arm64/boot/dts/apple/t6050-k114s-pmp-tunables.dtsi"
fi
"$here/build/build-dtb.sh" "$S" "$N" "$O"
sha256sum "$O/$N.dtb"
