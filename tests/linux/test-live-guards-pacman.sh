#!/bin/bash
# The installed update guards under a real pacman, in a throwaway system: the shipped hooks, the shipped scripts and
# small stand-in packages. It shows what pacman does with our hooks, not that a Mac boots.
set -u
cd "$(dirname "$0")/../.." || exit 1
if [[ -z ${K114S_SANDBOX:-} ]]; then
  sandbox=(bwrap --unshare-all --uid 0 --gid 0 --cap-add ALL --die-with-parent --ro-bind /usr /usr
    --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 --proc /proc --dev /dev --ro-bind "$PWD" /repo --chdir /repo
    --setenv K114S_SANDBOX 1 --setenv TMPDIR /tmp --setenv LC_ALL C)
  for folder in /tmp /etc /var /run /boot /boot/efi /usr/local /usr/lib/modules /usr/share/libalpm; do sandbox+=(--tmpfs "$folder"); done
  "${sandbox[@]}" pacman --version >/dev/null 2>&1 || { echo "live guards, real pacman: no pacman or no user namespaces here"; exit 77; }
  exec "${sandbox[@]}" bash tests/linux/test-live-guards-pacman.sh
fi

pass=0 fail=0
ok() { # ok NAME GOT WANT
  if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL %s\n  got  [%s]\n  want [%s]\n' "$1" "$2" "$3"; fi
}
lib=/usr/local/lib/omarchy-k114s hooks=/etc/pacman.d/hooks scripts=/usr/share/libalpm/scripts
mkdir -p $lib $hooks $scripts /usr/share/libalpm/hooks /var/lib/pacman /var/log /var/cache/pacman/pkg /etc/omarchy-k114s
install -m 755 linux/{hold-guard,esp-space-guard,vendor-firmware,k114s-uki-install} $lib/
install -m 644 linux/{00-k114s-hold-guard,00-k114s-vendor-firmware,01-k114s-esp-space,02-k114s-vendor-firmware}.hook $hooks/
echo uboot-aurora > $lib/holds.list
refresh() { # a channel refresh: a plain template over pacman.conf, then our hook
  printf '[options]\nArchitecture = auto\nSigLevel = Never\nLocalFileSigLevel = Never\n' > /etc/pacman.conf
  bash linux/apply-holds >/dev/null
}
refresh

package() { # package NAME VERSION [TREE]: a package with the files in TREE, or with one file of its own; prints its path
  local tree=${3:-} file=/tmp/$1-$2-any.pkg.tar
  [[ $tree ]] || { tree=$(mktemp -d); mkdir -p "$tree/opt"; echo "$2" > "$tree/opt/$1"; }
  printf '%s\n' "pkgname = $1" "pkgver = $2" 'arch = any' 'size = 1' 'builddate = 1' > "$tree/.PKGINFO"
  (cd "$tree" && bsdtar -cf "$file" .PKGINFO *) && echo "$file"
}
install_package() { pacman -U --noconfirm "$(package "$@")" 2>&1; }
version() { pacman -Q "$1" 2>/dev/null | cut -d' ' -f2; }

# --- the hold guard ---
touch /etc/omarchy-k114s/allow-coupled-update
install_package uboot-aurora 1-1 >/dev/null; install_package firefox 1-1 >/dev/null
ok "with the marker the packages go in" "$(version uboot-aurora) $(version firefox)" "1-1 1-1"
rm /etc/omarchy-k114s/allow-coupled-update
out=$(install_package uboot-aurora 2-1); rc=$?
ok "an upgrade of a boot package is stopped before anything changes" "$rc $(grep -c 'hold guard: stopped' <<< "$out") $(version uboot-aurora)" "1 1 1-1"
pacman -Rdd --noconfirm uboot-aurora >/dev/null 2>&1
ok "a removal of a boot package is stopped" "$? $(version uboot-aurora)" "1 1-1"
install_package firefox 2-1 >/dev/null
ok "other packages are upgraded" "$? $(version firefox)" "0 2-1"
for name in linux-k114s linux-k114s-r3b aura limine mkinitcpio omarchy-dev omarchy-settings-dev speakerguardd-v2; do
  install_package $name 1-1 >/dev/null; install_package $name 2-1 >/dev/null
  ok "$name: upgraded" "$? $(version $name)" "0 2-1"
  out=$(pacman -Rdd --noconfirm $name 2>&1); rc=$?
  ok "$name: its removal is stopped" "$rc $(grep -c 'hold guard: stopped' <<< "$out") $(version $name)" "1 1 2-1"
done

# --- the 90 hooks: a new limine-mkinitcpio-hook package, which owns the generic one ---
generic=90-mkinitcpio-install.hook apple=90-mkinitcpio-apple-install.hook
touch /etc/omarchy-k114s/allow-coupled-update
tree=$(mktemp -d); mkdir -p "$tree$hooks"; echo '# from the old package' > "$tree$hooks/$generic"
install_package limine-mkinitcpio-hook 1-1 "$tree" >/dev/null
install -m 644 linux/$generic linux/$apple $hooks/
echo '# from the new package' > "$tree$hooks/$generic"
install_package limine-mkinitcpio-hook 2-1 "$tree" >/dev/null
ok "the package's new hook does not replace ours, it lands beside it" \
  "$(version limine-mkinitcpio-hook) $(cmp -s $hooks/$generic linux/$generic && cat $hooks/$generic.pacnew)" "2-1 # from the new package"

# limine-apple-gate runs the command behind it on a Mac, or with --not-mac on any other computer; here it only writes down the call
printf '#!/bin/sh\n{ echo "$*"; cat; } > "/run/gate$(echo "$1" | tr / _)"\n' > $scripts/limine-apple-gate
chmod 755 $scripts/limine-apple-gate
device_trees() { # a package with a new device tree, which both 90 hooks react to
  local tree; tree=$(mktemp -d); mkdir -p "$tree/boot/dtbs"; echo "$1" > "$tree/boot/dtbs/new.dtb"
  install_package device-trees "$1" "$tree"
}
kernel() { # kernel NAME RELEASE
  local tree; tree=$(mktemp -d); mkdir -p "$tree/usr/lib/modules/$2"; echo x > "$tree/usr/lib/modules/$2/modules.builtin"
  install_package "$1" 3-1 "$tree" >/dev/null
}
out=$(device_trees 1-1)
ok "with a K114s kernel missing, no image is built" "$(grep -c 'expected one installed kernel for linux-k114s$' <<< "$out")" 1
kernel linux-k114s 7.3.0-backup; kernel linux-k114s-r3b 7.3.0-main; kernel linux-aurora 7.3.0-stock
rm -f /run/gate*; device_trees 2-1 >/dev/null
ok "a new device tree rebuilds the two K114s images, never the stock kernel's" "$(cat /run/gate_usr*)" "$scripts/limine-mkinitcpio-install
usr/lib/modules/7.3.0-backup/modules.builtin
usr/lib/modules/7.3.0-main/modules.builtin"
ok "the generic hook asks for --not-mac" "$(head -n 1 /run/gate--not-mac)" "--not-mac $scripts/limine-mkinitcpio-install"

# --- after a channel refresh ---
refresh
tree=$(mktemp -d); notch=/usr/share/libalpm/hooks/91-omarchy-mac-notch-initramfs.hook
mkdir -p "$tree${notch%/*}"; echo '# would rebuild the boot images' > "$tree$notch"
install_package omarchy-mac 1-1 "$tree" >/dev/null
ok "omarchy-mac's own image rebuild is not unpacked" "$(version omarchy-mac) $([[ -e $notch ]] && echo unpacked)" "1-1 "

echo "live guards, real pacman: $pass passed, $fail failed"
((fail == 0))
