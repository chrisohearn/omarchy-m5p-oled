#!/bin/bash
# The build area's helpers without network: setup.sh --helpers copies them, fetch-alarm-pkg only unpacks verified packages.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
w=$(mktemp -d) || exit 1
trap 'rm -rf -- "$w"' EXIT
fail() { echo "FAIL $*"; exit 1; }

mkdir "$w/bin"
for tool in curl git rustup; do printf '#!/bin/sh\necho "%s was called" >&2\nexit 1\n' $tool > "$w/bin/$tool"; done
chmod +x "$w/bin/"*
PATH="$w/bin:$PATH" K114S_BUILD_ROOT=$w/area "$repo/build/native/setup.sh" --helpers > "$w/log" 2>&1 || { cat "$w/log"; fail 'setup.sh --helpers'; }
cmp "$repo/build/native/env.sh" "$w/area/env.sh"
for helper in "$w"/area/bin/*; do cmp "$repo/build/native/${helper##*/}" "$helper"; [[ -x $helper ]] || fail "$helper is not executable"; done
[[ -x $w/area/bin/kmake && -x $w/area/bin/k114s-qemu-smoke ]] || fail 'the main helpers are missing'

# a mirror with one package in core: its name has a plus sign, its file name a colon
mkdir -p "$w"/mirror/{extra,core} "$w"/{package/usr/bin,extra/other-1-1,core/a++-2:1-1} "$w/out"
echo tool > "$w/package/usr/bin/tool"; echo x > "$w/package/.PKGINFO"
file=a++-2:1-1-aarch64.pkg.tar.xz
tar -cJf "$w/mirror/core/$file" --force-local -C "$w/package" .PKGINFO usr
describe() { printf '%%FILENAME%%\n%s\n\n%%SHA256SUM%%\n%s\n' "$file" "$1" > "$w/core/a++-2:1-1/desc"; tar -czf "$w/mirror/core/core.db" -C "$w/core" a++-2:1-1; }
touch "$w/extra/other-1-1/desc"; tar -czf "$w/mirror/extra/extra.db" -C "$w/extra" other-1-1
fetch() { MIRROR=file://$w/mirror "$repo/build/native/fetch-alarm-pkg" "$w/out/$1" "$2" > "$w/log" 2>&1; }
describe "$(sha256sum < "$w/mirror/core/$file" | cut -d' ' -f1)"
fetch good a++ || { cat "$w/log"; fail 'a good package was refused'; }
[[ -f $w/out/good/usr/bin/tool && ! -e $w/out/good/.PKGINFO ]] || fail 'the package was not unpacked as expected'
! fetch missing a+ || fail 'an unknown package was accepted'
describe "$(printf '0%.0s' {1..64})"
! fetch bad a++ || fail 'a package with the wrong checksum was accepted'
[[ ! -e $w/out/bad ]] || fail 'a package with the wrong checksum was unpacked'
echo 'build area helpers: all cases passed'
