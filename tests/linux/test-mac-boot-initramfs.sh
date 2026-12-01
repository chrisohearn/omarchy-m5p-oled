#!/bin/bash
# k114s-mac-boot-initramfs: the K114s action for omarchy-mac-boot's initramfs hook. Paths inside
# Omarchy's hashed inputs leave the recorded hash alone (the sync decides); any other path drops it
# so the sync rebuilds. The sync is a stand-in that records what it saw.
#   usage: test-mac-boot-initramfs.sh [LINUX_DIR]
set -u
. "$(dirname "$0")/r3-lib.sh" "${1:-}"
d=$BASE/mbi; mkdir -p "$d"
cat > "$d/sync" <<'S'
#!/bin/bash
# stand-in for the patched sync: rebuild_k114s
printf "%s state=%s\n" "$*" "$([ -e "$OMARCHY_INITCPIO_STATE" ] && echo kept || echo dropped)"
S
chmod +x "$d/sync"
run() { echo x > "$d/state"; printf '%s\n' "$@" | K114S_INITCPIO_SYNC=$d/sync OMARCHY_INITCPIO_STATE=$d/state bash "$L/k114s-mac-boot-initramfs"; }
ok "an omarchy-settings channel build (etc/initcpio/install/omarchy-kms): the hash decides" "$(run etc/initcpio/install/omarchy-kms)" "--pacman-hook state=kept"
ok "a changed mkinitcpio drop-in: the hash decides" "$(run etc/mkinitcpio.conf.d/90-omarchy-mac.conf usr/lib/initcpio/install/omarchy-x)" "--pacman-hook state=kept"
ok "omarchy-mac-boot's encrypt scripts (outside the hash): rebuild" "$(run etc/initcpio/install/omarchy-kms usr/lib/omarchy/initcpio/omarchy-mac-encrypt)" "--pacman-hook state=dropped"
ok "a non-Omarchy install hook: rebuild" "$(run usr/lib/initcpio/install/asahi)" "--pacman-hook state=dropped"
ok "the keyboard backlight rule: rebuild" "$(run usr/lib/udev/rules.d/90-omarchy-mac-kbd-backlight.rules)" "--pacman-hook state=dropped"
mkdir -p "$d/locked"; echo x > "$d/locked/state"; chmod 555 "$d/locked"
if [ -e "$d/locked/state" ] && ! rm -f "$d/locked/state" 2>/dev/null; then
  got=$(echo usr/lib/initcpio/install/asahi | K114S_INITCPIO_SYNC=$d/sync OMARCHY_INITCPIO_STATE=$d/locked/state bash "$L/k114s-mac-boot-initramfs" 2>/dev/null; echo "code=$?")
  ok "a state file that cannot be dropped stops the hook before the sync" "$got" "code=1"
fi
chmod 755 "$d/locked"
grep -v rebuild_k114s "$d/sync" > "$d/stock"; chmod +x "$d/stock"
got=$(echo etc/initcpio/install/omarchy-kms | K114S_INITCPIO_SYNC=$d/stock OMARCHY_INITCPIO_STATE=$d/state bash "$L/k114s-mac-boot-initramfs" 2>/dev/null; echo "code=$?")
ok "a sync without the K114s rebuild (patch 0007 missing) is refused" "$got" "code=1"
h=$L/91-omarchy-mac-boot-initramfs.hook
ok "the hook keeps every trigger of the original" "$(grep -c '^Target = ' "$h")" 12
ok "the hook runs the K114s action with the targets" "$(grep -c -x -E 'Exec = /usr/local/lib/omarchy-k114s/k114s-mac-boot-initramfs|NeedsTargets|When = PostTransaction' "$h")" 3
if [ -f /usr/share/libalpm/hooks/91-omarchy-mac-boot-initramfs.hook ]; then
  ok "same triggers as the installed original" "$(diff <(grep '^Target = ' /usr/share/libalpm/hooks/91-omarchy-mac-boot-initramfs.hook) <(grep '^Target = ' "$h"))" ""
fi
finish "omarchy-mac-boot initramfs override"
