#!/bin/bash
# Exercise check-package.sh using ELF module fixtures and real modinfo and depmod.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
checker=${1:-$here/../../packaging/linux-k114s/check-package.sh}
scratch=$(mktemp -d)
trap 'rm -r -- "$scratch" </dev/null' EXIT
release=1.0-k114s-r3a-ARCH
package=$scratch/package
modules=$package/usr/lib/modules/$release
mkdir -p "$modules/kernel" "$modules/dtbs" "$package/usr/share/linux-k114s" "$scratch/bin"
# Avoid querying the host's installed kernels.
printf '#!/bin/sh\nexit 1\n' > "$scratch/bin/pacman"
chmod +x "$scratch/bin/pacman"
printf 'pkgname = linux-k114s\npkgbase = linux-k114s\npkgver = 1.0-1\n' > "$package/.PKGINFO"
printf 'linux-k114s\n' > "$modules/pkgbase"
printf 'Linux version %s (fixture)\n' "$release" > "$modules/vmlinuz"
printf 'kernel/good.ko:\n' > "$modules/modules.dep"
printf 'kernel/builtin.ko\n' > "$modules/modules.builtin"
printf 'kernel/good.ko\nkernel/second.ko\n' > "$modules/modules.order"
: > "$modules/modules.builtin.modinfo"
: > "$package/usr/share/linux-k114s/config-$release"
while IFS= read -r name; do printf 'fixture DTB\n' > "$modules/dtbs/$name"; done < "$(dirname "$checker")/dtbs.list"
module() {
  local path=$1 magic=${2:-}
  {
    printf '__attribute__((section(".modinfo"),used)) static const char license[] = "license=GPL";\n'
    if [[ -n $magic ]]; then
      printf '__attribute__((section(".modinfo"),used)) static const char version[] = "vermagic=%s SMP";\n' "$magic"
    fi
  } | "${CC:-cc}" -c -x c - -o "$path"
}
module "$modules/kernel/good.ko" "$release"
real_modinfo=$(command -v modinfo)
for test_case in matching missing wrong interrupted; do
  case $test_case in
    matching) module "$modules/kernel/second.ko" "$release" ;;
    missing) module "$modules/kernel/second.ko" ;;
    wrong) module "$modules/kernel/second.ko" 2.0-ARCH ;;
    interrupted)
      module "$modules/kernel/second.ko" "$release"
      cat > "$scratch/bin/modinfo" <<'SH'
#!/bin/bash
if [[ ${!#} == */second.ko ]]; then
  "$REAL_MODINFO" "$@"
  exit 1
fi
exec "$REAL_MODINFO" "$@"
SH
      chmod +x "$scratch/bin/modinfo" ;;
  esac
  bsdtar -cf "$scratch/test.pkg.tar" -C "$package" .PKGINFO usr
  rc=0
  REAL_MODINFO=$real_modinfo PATH="$scratch/bin:$PATH" bash "$checker" "$scratch/test.pkg.tar" linux-aurora "$scratch/no-symvers" > "$scratch/out" 2>&1 || rc=$?
  if [[ $test_case == matching ]]; then
    [[ $rc == 0 ]] && grep -Fq '2 modules, all with vermagic' "$scratch/out" || { cat "$scratch/out"; exit 1; }
  elif [[ $rc != 1 ]] || ! grep -Eq '^FAIL .*second\.ko.*vermagic' "$scratch/out"; then
    cat "$scratch/out"
    exit 1
  fi
  printf 'PASS kernel package vermagic: %s\n' "$test_case"
done
