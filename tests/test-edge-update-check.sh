#!/bin/bash
# Test of the part of tools/k114s-edge-update-check that decides whether an Omarchy update may go ahead: do our patches
# still fit the new package? Uses made-up packages of the stock files. No network, no pacman, no root. No arguments.
set -u
export LC_ALL=C
repo=$(cd "$(dirname "$0")/.." && pwd); w=$(mktemp -d) || exit 1; trap 'rm -rf -- "$w"' EXIT
pass=0 fail=0
export PATH=$w/bin:$PATH PYTHONDONTWRITEBYTECODE=1
mkdir -p "$w/bin" "$w/tool/tools" "$w/tool/patches" "$w/installed"
printf '#!/bin/sh\necho /nonexistent/\n' > "$w/bin/pacman-conf"; chmod +x "$w/bin/pacman-conf"
# the tool itself, with the installed folder moved and check_patches as its only command
sed -e "s#/usr/local/lib/omarchy-k114s/omarchy-patches#$w/installed/omarchy-patches#" -e '/^case \${1:-} in$/,$d' \
  "$repo/tools/k114s-edge-update-check" > "$w/tool/tools/check"
echo 'check_patches "$@"' >> "$w/tool/tools/check"
grep -q "$w/installed" "$w/tool/tools/check" || { echo "FAIL the tool no longer names the installed folder as this test expects"; exit 1; }
ln -s "$repo/linux" "$w/tool/linux"; cp -r "$repo/patches/omarchy" "$w/tool/patches/"
fresh() { # a Mac that has this repo's patches, and new packages with the stock files
  rm -rf -- "$w/installed/"* "$w/stock"; mkdir -p "$w/stock/usr"
  cp -r "$repo/patches/omarchy" "$w/installed/omarchy-patches"
  cp "$repo/linux/omarchy-patches-apply" "$repo/linux/omarchy-patches-lib.sh" "$w/installed/"
  for base in "$repo"/patches/omarchy/*.base; do cp -r "$base/." "$w/stock/usr/"; done
}
check() { # check WANTED-EXIT WORDS PACKAGE NAME
  local out rc work; work=$(mktemp -d "$w/work.XXXXXX")
  bsdtar -cf "$w/new.pkg.tar" -C "$w/stock" usr
  out=$(bash "$w/tool/tools/check" "$w/new.pkg.tar" "$work" "$3" 2>&1); rc=$?
  if (( rc == $1 )) && grep -Fq -- "$2" <<< "$out"; then pass=$((pass + 1))
  else fail=$((fail + 1)); echo "FAIL $4: exit $rc, wanted $1 and '$2'"; tail -5 <<< "$out" | sed 's/^/     /'; fi
}
bin=$w/stock/usr/bin
fresh
check 0 '0005-factory-reset-off-on-k114s-until-qualified: applied' omarchy-dev 'stock files: every patch fits'
check 0 '0010-factory-reset-menu-off-on-k114s-until-qualified: applied' omarchy-settings-dev 'stock settings files: every patch fits'
sed -i '2i # a new comment near the top' "$bin/omarchy-boot-rebuild"
check 0 '0009-default-boot-rebuild-only-k114s-images: applied' omarchy-dev 'Omarchy changed another part of a file'
fresh; seq 200 > "$bin/omarchy-boot-rebuild"
check 1 '0009-default-boot-rebuild-only-k114s-images did not pass' omarchy-dev 'Omarchy rewrote the lines a patch changes'
fresh; rm "$bin/omarchy-boot-rebuild"
check 1 'missing a patch target' omarchy-dev 'Omarchy dropped a file a patch changes'
fresh; echo >> "$w/installed/omarchy-patches/0009-default-boot-rebuild-only-k114s-images.patch"
check 1 'differs from the installed patch' omarchy-dev 'the Mac has another version of a patch'
fresh; echo >> "$w/installed/omarchy-patches/0009-default-boot-rebuild-only-k114s-images.base/bin/omarchy-boot-rebuild"
check 1 'differs from the installed patch base' omarchy-dev 'the Mac has another version of a stock file'
fresh; echo >> "$w/installed/omarchy-patches-apply"
check 1 'differs from the installed patch applier' omarchy-dev 'the Mac has another version of the applier'
fresh; echo 'if' >> "$bin/omarchy-update-boot-splash"
check 2 'syntax error' omarchy-dev 'a patched script that does not parse'
echo "edge update check: $pass passed, $fail failed"
(( fail == 0 ))
