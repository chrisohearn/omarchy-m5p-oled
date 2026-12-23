#!/bin/bash
# Compile one device tree of a kernel source tree the way the kernel does, without building the kernel.
# usage: [DTC=/path/to/dtc] build/build-dtb.sh KTREE NAME OUTDIR      result: OUTDIR/NAME.dtb; needs clang and dtc
set -euo pipefail
K=$1; N=$2; O=$3; DTC=${DTC:-dtc}
apple=$K/arch/arm64/boot/dts/apple
mkdir -p "$O"
# The warnings the kernel turns off. A dtc that no longer knows one of them stops at its name, so pass only the known ones.
flags=()
for w in unit_address_vs_reg avoid_unnecessary_addr_size alias_paths graph_child_address simple_bus_reg unique_unit_address interrupt_provider; do
  if echo '/dts-v1/; / { };' | "$DTC" -Wno-"$w" -O dtb -o /dev/null - 2>/dev/null; then flags+=(-Wno-"$w"); fi
done
clang -E -nostdinc -I "$K/scripts/dtc/include-prefixes" -I "$K/include" -I "$apple" -undef -D__DTS__ \
  -x assembler-with-cpp -o "$O/$N.dts.tmp" "$apple/$N.dts"
"$DTC" -O dtb -o "$O/$N.dtb" -b 0 -i "$apple" "${flags[@]}" "$O/$N.dts.tmp"
