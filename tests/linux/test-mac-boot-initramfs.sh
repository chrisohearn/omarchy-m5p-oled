#!/bin/bash
# k114s-mac-boot-initramfs delegates to the shared hash without altering its state.
#   usage: test-mac-boot-initramfs.sh [LINUX_DIR]
set -u
. "$(dirname "$0")/r3-lib.sh" "${1:-}"
d=$BASE/mbi; mkdir -p "$d"
cat > "$d/sync" <<'S'
#!/bin/bash
# K114s local change: both initramfs hooks share this hash.
printf "%s state=%s\n" "$*" "$([ -e "$OMARCHY_INITCPIO_STATE" ] && echo kept || echo dropped)"
S
chmod +x "$d/sync"
echo x > "$d/state"
run() { K114S_INITCPIO_SYNC=$1 OMARCHY_INITCPIO_STATE=$d/state bash "$L/k114s-mac-boot-initramfs"; }
ok "the shared sync decides and the previous hash is kept" "$(run "$d/sync")" "--pacman-hook state=kept"
sed 's/# K114s local change:.*/# Old patch: rebuild_k114s/' "$d/sync" > "$d/legacy"
chmod +x "$d/legacy"
got=$(run "$d/legacy" 2>/dev/null; echo "code=$?")
ok "a sync without the shared K114s hash is refused" "$got" "code=1"
h=$L/91-omarchy-mac-boot-initramfs.hook
# Pin the package trigger for replica hosts without omarchy-mac-boot.
trigger() { awk '/^\[Action\]$/ { exit } NF && !/^[[:space:]]*#/' "$1"; }
expected='[Trigger]
Type = Path
Operation = Install
Operation = Upgrade
Target = etc/mkinitcpio.conf.d/00-omarchy-hooks.conf
Target = etc/mkinitcpio.conf.d/omarchy_*.conf
Target = etc/mkinitcpio.conf.d/90-omarchy-mac.conf
Target = etc/mkinitcpio.conf.d/91-omarchy-mac-encrypt.conf
Target = etc/mkinitcpio.conf.d/92-omarchy-mac-cpufreq.conf
Target = etc/mkinitcpio.conf.d/92-omarchy-mac-hid.conf
Target = etc/mkinitcpio.conf.d/92-omarchy-mac-kbd-backlight.conf
Target = etc/mkinitcpio.conf.d/92-omarchy-mac-pmp.conf
Target = etc/mkinitcpio.conf.d/92-omarchy-mac-display-gate.conf
Target = etc/mkinitcpio.conf.d/93-omarchy-mac-plymouth.conf
Target = etc/mkinitcpio.conf.d/94-omarchy-mac-vconsole.conf
Target = usr/lib/udev/rules.d/90-omarchy-mac-kbd-backlight.rules
Target = etc/initcpio/install/*
Target = usr/lib/initcpio/install/*
Target = usr/lib/omarchy/initcpio/*'
ok "the hook keeps the omarchy-mac-boot 20261213-1 trigger" "$(trigger "$h")" "$expected"
ok "the hook runs the K114s action after the transaction" "$(grep -c -x -E 'Exec = /usr/local/lib/omarchy-k114s/k114s-mac-boot-initramfs|When = PostTransaction' "$h")" 2
original=/usr/share/libalpm/hooks/${h##*/}
if [ -f "$original" ]; then
  ok "same triggers as the installed original" "$(diff <(trigger "$original") <(trigger "$h"))" ""
fi
finish "omarchy-mac-boot initramfs override"
