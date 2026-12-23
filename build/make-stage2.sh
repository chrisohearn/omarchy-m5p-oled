#!/bin/sh
# Join a loader, one K114s device tree and U-Boot into a Stage 2 file, the way update-m1n1 and
# linux/update-boot-ctxr-k114s do. Needs no root and never writes to the EFI partition.
# usage: build/make-stage2.sh TREE.dtb OUT.bin [LOADER_DIR]      m1n1.bin and u-boot-nodtb.bin are in LOADER_DIR
# gzip stores the name and date of u-boot-nodtb.bin in the result. So the same package gives the same bytes as the file
# in use, and rebuilding that one first proves the inputs.
set -eu
dtb=${1:?usage: make-stage2.sh TREE.dtb OUT.bin [DIR]}; out=${2:?OUT.bin}; dir=${3:-/usr/lib/asahi-boot}
m1n1=$dir/m1n1.bin; uboot=$dir/u-boot-nodtb.bin
[ -s "$m1n1" ] && [ -s "$uboot" ] || { echo "make-stage2: $m1n1 or $uboot missing" >&2; exit 1; }
magic=$(od -An -tx1 -N4 "$dtb" | tr -d ' \n')
[ "$magic" = d00dfeed ] || { echo "make-stage2: $dtb is not a device tree blob" >&2; exit 1; }
size=$(od -An -tu1 -j4 -N4 "$dtb" | awk '{print (($1*256+$2)*256+$3)*256+$4}')
[ "$size" -eq "$(stat -c %s "$dtb")" ] || { echo "make-stage2: $dtb is not exactly one device tree" >&2; exit 1; }
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if ! nodes=$("$here/../linux/k114s-fdt" "$dtb" find compatible:apple,k114s) ||
   ! printf '%s\n' "$nodes" | grep -Fxq /; then
  echo "make-stage2: $dtb does not identify apple,k114s at the root" >&2
  exit 1
fi
tmp=$(mktemp "$out.XXXXXX"); trap 'rm -f "$tmp"' EXIT
{ cat "$m1n1"; cat "$dtb"; gzip -c "$uboot"; } > "$tmp"
total=$(stat -c %s "$tmp")
[ "$total" -le 16777216 ] || { echo "make-stage2: $total bytes exceed Aura's 16 MiB slot" >&2; exit 1; }
mv -f "$tmp" "$out"; trap - EXIT
p=$(stat -Lc %s "$m1n1")
echo "stage2   $(sha256sum "$out" | cut -c1-64)  $total bytes  $out"
echo "prefix   $(head -c "$p" "$out" | sha256sum | cut -c1-64)  ($p bytes, Aura)"
echo "tree     $(sha256sum "$dtb" | cut -c1-64)  ($size bytes)"
echo "trailer  $(tail -c +$((p + size + 1)) "$out" | sha256sum | cut -c1-64)  (gzip U-Boot)"
