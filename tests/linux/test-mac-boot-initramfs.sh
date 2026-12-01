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
ok "the hook keeps every trigger of the original" "$(grep -c '^Target = ' "$h")" 12
ok "the hook runs the K114s action after the transaction" "$(grep -c -x -E 'Exec = /usr/local/lib/omarchy-k114s/k114s-mac-boot-initramfs|When = PostTransaction' "$h")" 2
if [ -f /usr/share/libalpm/hooks/91-omarchy-mac-boot-initramfs.hook ]; then
  ok "same triggers as the installed original" "$(diff <(grep '^Target = ' /usr/share/libalpm/hooks/91-omarchy-mac-boot-initramfs.hook) <(grep '^Target = ' "$h"))" ""
fi
finish "omarchy-mac-boot initramfs override"
