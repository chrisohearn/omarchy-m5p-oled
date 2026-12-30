#!/bin/bash
# The update guards that are installed on the Mac, run on throwaway files: which package changes are stopped,
# the package holds in pacman.conf, the free space on the EFI partition, and the rebuild of the boot images and Stage 2.
# test-live-guards-pacman.sh repeats the hook tests with a real pacman.
set -u
export LC_ALL=C
T=$(cd "$(dirname "$0")" && pwd); L=$(cd "$T/../../linux" && pwd)
BASE=$(mktemp -d) || exit 1
trap 'rm -rf "$BASE"' EXIT
pass=0 fail=0
ok() { # ok NAME GOT WANT
  if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL %s\n  got  [%s]\n  want [%s]\n' "$1" "$2" "$3"; fi
}

# Would pacman run this hook? As in alpm-hooks(5): one [Trigger] has to name the type, the operation and the target.
hook_runs() { # hook_runs HOOK Package|Path Install|Upgrade|Remove NAME
  local key equals value type='' operations=' ' hit=
  while read -r key equals value; do
    case $key in
      '[Trigger]' | '[Action]')
        [[ $type == "$2" && $operations == *" $3 "* && $hit ]] && return 0
        type='' operations=' ' hit= ;;
      Type) type=$value ;;
      Operation) operations+="$value " ;;
      Target) [[ $4 == $value ]] && hit=1 ;;   # unquoted: a pattern
    esac
  done < "$L/$1"
  return 1
}
action() { sed -n "s/^$2 = //p" "$L/$1"; }   # action HOOK KEY
aborts() { grep -Ec '^(When = PreTransaction|AbortOnFail)$' "$L/$1"; }

# --- hold-guard: what may not be installed, upgraded or removed ---
r=$BASE/hold; mkdir -p "$r/etc/omarchy-k114s"
hold_guard() { printf '%s\n' "$@" | K114S_ROOT=$r sh "$L/hold-guard" 2>&1; }
change() { # change OPERATION PACKAGE: the hook file decides whether the guard sees the package, the guard decides the rest
  if hook_runs 00-k114s-hold-guard.hook Package "$1" "$2" && ! hold_guard "$2" >/dev/null; then echo stopped; else echo passes; fi
}
hook=00-k114s-hold-guard.hook
ok "the hold guard runs before the transaction and can stop it" "$(aborts $hook)$(grep -c '^NeedsTargets$' "$L/$hook") $(action $hook Exec)" \
  "21 /usr/local/lib/omarchy-k114s/hold-guard"
for package in linux-aurora m1n1-aurora uboot-aurora omarchy-aurora-firmware omarchy-mac-boot limine-mkinitcpio-hook; do
  for operation in Install Upgrade Remove; do
    ok "hold guard: $operation $package" "$(change $operation $package)" stopped
  done
done
# The Mac runs on these too. They may be upgraded on purpose (a kernel promotion, the nightly update), never removed by a side effect.
for package in linux-k114s linux-k114s-r3b aura limine mkinitcpio omarchy-dev omarchy-settings-dev speakerguardd-v2; do
  ok "hold guard: Install, Upgrade, Remove $package" "$(change Install $package) $(change Upgrade $package) $(change Remove $package)" "passes passes stopped"
done
ok "hold guard: the stable Omarchy packages may be swapped back for Edge's" "$(change Remove omarchy) $(change Remove omarchy-settings)" "passes passes"
for operation in Install Upgrade Remove; do ok "hold guard: $operation firefox" "$(change $operation firefox)" passes; done
out=$(hold_guard linux-aurora uboot-aurora); rc=$?
ok "a stop names the packages, the way to put the holds back and the way to go ahead" \
  "$rc $(grep -c '^  linux-aurora uboot-aurora$' <<< "$out") $(grep -c 'omarchy-k114s/apply-holds$' <<< "$out") $(grep -c "touch $r/etc/omarchy-k114s/allow-coupled-update$" <<< "$out")" "1 1 1 1"
ok "a stopped removal says how to keep a package the clean-up calls unneeded" "$(hold_guard aura | grep -c 'pacman -D --asexplicit aura$')" 1
: > "$r/etc/omarchy-k114s/allow-coupled-update"
ok "allow-coupled-update lets a deliberate change through" "$(change Upgrade linux-aurora)" passes

# --- apply-holds: the managed block in pacman.conf ---
r=$BASE/holds; lib=$r/usr/local/lib/omarchy-k114s; conf=$r/etc/pacman.conf; mkdir -p "$r/etc" "$lib"
apply_holds() { K114S_ROOT=$r bash "$L/apply-holds" "$@" 2>&1; }
template='# template
[options]
Architecture = auto
[omarchy]
Server = x'
reset() { printf '%s\n' "$template" > "$conf"; }   # what a channel refresh leaves
held() { sed -n 's/^IgnorePkg = //p' "$conf"; }
reset; printf '%s\n' '# a comment' linux-k114s-r3b aura > "$lib/holds.list"
apply_holds >/dev/null
ok "the block goes right under [options]; everything else stays" "$(sed -n '3s/ (.*//p' "$conf") | $(sed '/^# >>> K114s holds/,/^# <<< K114s holds$/d' "$conf")" \
  "# >>> K114s holds | $template"
ok "holds.list is held, one sorted line" "$(held | tr ' ' '\n' | grep -Ex 'aura|linux-k114s-r3b' | tr '\n' ' ')$(held | wc -l)" "aura linux-k114s-r3b 1"
ok "two files that packages own keep their K114s version" "$(sed -n 's/^NoUpgrade = //p' "$conf" | tr '\n' ' ')" \
  "usr/local/lib/omarchy-j714s/update-boot-ctxr etc/pacman.d/hooks/90-mkinitcpio-install.hook "
ok "omarchy-mac's own rebuild of the boot images stays off the disk" "$(grep -c '^NoExtract = usr/share/libalpm/hooks/91-omarchy-mac-notch-initramfs.hook$' "$conf")" 1
before=$(cat "$conf"); apply_holds >/dev/null
ok "a second run changes nothing" "$(cat "$conf")" "$before"
echo extra-package >> "$lib/holds.list"; apply_holds >/dev/null
ok "a longer holds.list replaces the block" "$(held | grep -c -w extra-package) $(grep -c '^# >>> K114s holds' "$conf")" "1 1"
sed -i 's/^Architecture.*/&\nIgnorePkg = own-package/' "$conf"; apply_holds --remove >/dev/null
ok "--remove takes out the block only" "$(cat "$conf")" "${template/auto/auto
IgnorePkg = own-package}"
printf '[core]\n' > "$conf"; apply_holds >/dev/null
ok "no [options] section: refused, file unchanged" "$? $(cat "$conf")" "1 [core]"
reset; printf '%s\n' 'limine ' $'pipewire\r' 'wireplumber # comment' 'speakerguardd-v2 extra' '(typo)' > "$lib/holds.list"; out=$(apply_holds)
ok "names with a blank, a comment or a Windows line end behind them are held" \
  "$(held | tr ' ' '\n' | grep -Ecx 'limine|pipewire|wireplumber|speakerguardd-v2')" 4
ok "text that is not a package name is left out, and reported" "$(held | grep -c 'extra\|typo') $(grep -c 'ignored in holds.list: ' <<< "$out")" "0 2"
for list in missing empty; do
  reset; rm "$lib/holds.list"; [[ $list == missing ]] || echo '# nothing' > "$lib/holds.list"; out=$(apply_holds)
  ok "with holds.list $list, what the Mac boots is still held, with a note" "$(held) $(grep -c 'note: ' <<< "$out")" \
    "aura linux-aurora linux-k114s linux-k114s-r3b uboot-aurora 1"
  touch "$lib/holds.list"
done
reset; apply_holds >/dev/null; sed -i '/^# <<< K114s holds$/d' "$conf"; before=$(cat "$conf")
for argument in '' --remove; do
  out=$(apply_holds $argument); rc=$?
  ok "the block has lost its last line: apply-holds $argument stops instead of deleting the repositories" \
    "$rc $(grep -c 'has no end line' <<< "$out") $([[ $(cat "$conf") == "$before" ]] && echo unchanged)" "1 1 unchanged"
done

# --- esp-space-guard: room on the EFI partition for a new boot image ---
r=$BASE/space; mkdir -p "$r/etc/omarchy-k114s" "$BASE/bin"
printf '#!/bin/sh\nexit ${MOUNTED:-0}\n' > "$BASE/bin/mountpoint"
printf '#!/bin/sh\nprintf "$DF"\nexit ${DF_RC:-0}\n' > "$BASE/bin/df"
chmod +x "$BASE/bin/"*
hook=01-k114s-esp-space.hook
space() { # space FREE_BYTES: run the hook's own command line
  local command; read -ra command <<< "$(action $hook Exec)"
  PATH=$BASE/bin:$PATH K114S_ROOT=$r DF=${DF-"Avail\n$1\n"} "${command[@]/#\/usr\/local\/lib\/omarchy-k114s/"$L"}" 2>&1
}
for operation in Install Upgrade Remove; do
  ok "space guard: runs on $operation of any package" "$(hook_runs $hook Package $operation firefox; echo $?)" 0
done
ok "the space guard runs before the transaction and can stop it" "$(aborts $hook)" 2
ok "space guard: 176 MB free passes" "$(space 176000000; echo $?)" 0
ok "space guard: 96 MB free passes, 94 MB stops" "$(space 96000000; echo $?) $(space 94000000 | grep -c 'space guard: stopped')" "0 1"
ok "space guard: a hook that sets no minimum gets the stricter one, 104 MB" \
  "$(PATH=$BASE/bin:$PATH K114S_ROOT=$r DF='Avail\n104000000\n' sh "$L/esp-space-guard" 2>&1 | grep -c 'space guard: stopped')" 1
for reading in 'Avail\nunknown\n' 'Used\n200000000\n' '1000\n200000000\n' ''; do
  ok "space guard: df says [$reading]" "$(DF=$reading space 0 | grep -c 'could not be measured')" 1
done
ok "space guard: df fails" "$(DF_RC=1 space 200000000 | grep -c 'could not be measured')" 1
: > "$r/etc/omarchy-k114s/allow-low-esp"
ok "allow-low-esp lets a change through with little room" "$(space 1000; echo $?)" 0
ok "but never with the EFI partition not mounted" "$(MOUNTED=1 space 200000000 | grep -c 'is not mounted')" 1

# --- k114s-edge-check: what would the next update change? ---
r=$BASE/edge; mkdir -p "$r/etc" "$r/var/lib/pacman/local" "$r/boot/efi"; echo '[options]' > "$r/etc/pacman.conf"
printf '#!/bin/sh\ncase "$1" in -Sup) printf "%%b" "$PLAN" ;; esac\n' > "$BASE/bin/pacman"; chmod +x "$BASE/bin/pacman"
edge_check() { PATH=$BASE/bin:$PATH K114S_ROOT=$r PLAN=$1 DF="Avail\\n$2\\n" bash "$L/k114s-edge-check" 2>&1; }
out=$(edge_check 'firefox 2-1 extra\n' 176000000); rc=$?
ok "edge check: without holds.list no update is called fine" "$rc $(grep -c 'holds.list is missing' <<< "$out") $(grep -c ' OK: ' <<< "$out")" "1 1 0"
mkdir -p "$r/usr/local/lib/omarchy-k114s"; echo speakerguardd-v2 > "$r/usr/local/lib/omarchy-k114s/holds.list"
ok "edge check: an ordinary update is fine" "$(edge_check 'firefox 2-1 extra\n' 176000000 | tail -n 1 | cut -d: -f2)" " OK"
ok "edge check: an update that changes a package in holds.list is reported" \
  "$(edge_check 'speakerguardd-v2 2-1 omarchy\n' 176000000 | grep -c 'WOULD CHANGE')" 1
list=$r/usr/local/lib/omarchy-k114s/holds.list
printf '# sound\n\nspeakerguardd-v2 # audio\n\talsa-ucm-conf-aurora\t\r\naurora-audio#both at once\nlibpipewire' > "$list"   # no line end
names=$(K114S_ROOT=$r bash "$L/apply-holds" --show); ok "apply-holds reads four names and its own five in a list like that" "$(wc -l <<< "$names")" 9
for package in $names; do
  ok "edge check: $package is held in that list, and an update of it is reported" "$(edge_check "$package 2-1 omarchy\n" 176000000 | grep -c -e 'WOULD CHANGE' -e "^  $package 2-1 omarchy\$" -e ' OK: ')" 3
done
echo '# speakerguardd-v2' > "$list"
ok "edge check: a list with nothing but comments is no list" "$(edge_check 'firefox 2-1 extra\n' 176000000 | grep -c -e 'holds.list is missing' -e ' OK: ')" 1
echo speakerguardd-v2 > "$list"
for package in linux-k114s-r3b aura limine; do
  out=$(edge_check "$package 2-1 omarchy\n" 176000000); rc=$?
  ok "edge check: an update that changes $package is reported, though holds.list does not name it" "$rc $(grep -c "WOULD CHANGE" <<< "$out")" "1 1"
done
ok "edge check: the free space limit is the space guard's" \
  "$(edge_check '' 96000000 | grep -c 'space guard') $(edge_check '' 94000000 | grep -c 'space guard')" "0 1"

# --- the 90 hooks: only the K114s images are rebuilt ---
generic=90-mkinitcpio-install.hook apple=90-mkinitcpio-apple-install.hook
ok "both 90 hooks have the same triggers" "$(sed '/^\[Action\]/,$d' "$L/$generic")" "$(sed '/^\[Action\]/,$d' "$L/$apple")"
ok "the generic hook does nothing on a Mac" "$(action $generic Exec)" \
  "/usr/share/libalpm/scripts/limine-apple-gate --not-mac /usr/share/libalpm/scripts/limine-mkinitcpio-install"
ok "the Apple hook builds the K114s kernels only" "$(action $apple Exec)" /usr/local/lib/omarchy-k114s/k114s-uki-install
for hook in $generic $apple; do
  ok "$hook runs after the transaction, with targets" "$(action $hook When) $(grep -c '^NeedsTargets$' "$L/$hook")" "PostTransaction 1"
  for path in usr/lib/initcpio/hooks/encrypt usr/lib/firmware/apple/x.bin boot/dtbs/x.dtb usr/lib/systemd/systemd-udevd usr/bin/mdadm \
      usr/bin/pdata_tools usr/lib/libcryptsetup.so usr/lib/libp11-kit.so usr/lib/libpcsclite.so usr/lib/modprobe.d/; do
    for operation in Install Upgrade Remove; do ok "$hook: $operation $path" "$(hook_runs $hook Path $operation $path; echo $?)" 0; done
  done
  ok "$hook: a new kernel" "$(hook_runs $hook Path Install usr/lib/modules/7.3.0-ARCH/modules.builtin; echo $?)" 0
  ok "$hook: an unrelated file" "$(hook_runs $hook Path Upgrade usr/bin/firefox; echo $?)" 1
done

# --- update-boot-ctxr-k114s: Stage 2 is rebuilt with the K114s tree, or left alone ---
python3 -I "$T/mkfdt.py" "$BASE/j714s.dtb" j714s
python3 -I "$T/mkfdt.py" "$BASE/pinned.dtb" k114s-full
python3 -I "$T/mkfdt.py" "$BASE/packaged.dtb" k114s-bare
echo loader > "$BASE/loader"; echo U-Boot | gzip -cn > "$BASE/u-boot"
stage2() { # stage2 NAME: a fake system whose packages have just written a new m1n1/boot.bin
  r=$BASE/$1; esp=$r/boot/efi; ctxr=$esp/m1n1/boot-ctxr.bin; lib=$r/usr/local/lib/omarchy-k114s
  mkdir -p "$esp/m1n1" "$esp/k114s-repair" "$r/usr/lib/asahi-boot" "$lib"
  cp "$BASE/loader" "$r/usr/lib/asahi-boot/m1n1.bin"
  cat "$BASE/loader" "$BASE/j714s.dtb" "$BASE/packaged.dtb" "$BASE/u-boot" > "$esp/m1n1/boot.bin"
  cp "$BASE/pinned.dtb" "$esp/k114s-repair/k114s.dtb"
  echo old > "$ctxr"
}
rebuild() { OMARCHY_ROOT=$r K114S_ESP_DT=${ESP_DT:-/nonexistent} K114S_ESP_PARTUUID=${MOUNTED_ESP:-} sh "$L/update-boot-ctxr-k114s" >/dev/null 2>&1; }
result() { # what boot-ctxr.bin is now
  local tree
  for tree in pinned packaged; do
    cat "$BASE/loader" "$BASE/$tree.dtb" "$BASE/u-boot" | cmp -s - "$ctxr" && { echo "loader + $tree tree + U-Boot"; return; }
  done
  cat "$ctxr"
}
refused() { rebuild; ok "Stage 2: $1: refused, the old file stays" "$? $(result)" "1 old"; }

stage2 good; source=$(sha256sum < "$esp/m1n1/boot.bin"); rebuild
ok "Stage 2: the pinned tree replaces the packaged ones" "$? $(result)" "0 loader + pinned tree + U-Boot"
rebuild
ok "Stage 2: a second run gives the same file and leaves nothing else behind" "$? $(result) $(ls -A "$esp/m1n1" | tr '\n' ' ')" \
  "0 loader + pinned tree + U-Boot boot-ctxr.bin boot.bin "
ok "Stage 2: boot.bin is not touched" "$(sha256sum < "$esp/m1n1/boot.bin")" "$source"
: > "$lib/use-packaged-dtb"; rebuild
ok "Stage 2: use-packaged-dtb takes the kernel package's K114s tree" "$? $(result)" "0 loader + packaged tree + U-Boot"
stage2 second-copy; mv "$esp/k114s-repair/k114s.dtb" "$lib/"; rebuild
ok "Stage 2: without the tree on the EFI partition, the copy on the Linux disk is used" "$? $(result)" "0 loader + pinned tree + U-Boot"

stage2 loader-override; echo override > "$r/usr/lib/asahi-boot/m1n1-ctxr.bin"; rebuild
ok "Stage 2: m1n1-ctxr.bin, if it exists, is the loader that is written" \
  "$? $(cat "$r/usr/lib/asahi-boot/m1n1-ctxr.bin" "$BASE/pinned.dtb" "$BASE/u-boot" | cmp - "$ctxr" 2>&1)" "0 "

stage2 no-tree; rm "$esp/k114s-repair/k114s.dtb"; refused "no pinned tree"
stage2 other-tree; cp "$BASE/j714s.dtb" "$esp/k114s-repair/k114s.dtb"; refused "the pinned tree is for another Mac"
stage2 cut-tree; truncate -s -8 "$esp/k114s-repair/k114s.dtb"; refused "the pinned tree is cut short"
stage2 other-loader; echo LOADER > "$r/usr/lib/asahi-boot/m1n1.bin"; refused "boot.bin does not start with the installed loader"
stage2 cut-boot; truncate -s $(($(stat -c %s "$esp/m1n1/boot.bin") - 100)) "$esp/m1n1/boot.bin"; refused "boot.bin ends inside a tree"
stage2 cut-u-boot; truncate -s -9 "$esp/m1n1/boot.bin"; refused "boot.bin ends inside U-Boot"
stage2 settings; echo 'chosen.name=value' >> "$esp/m1n1/boot.bin"; rebuild
ok "Stage 2: loader settings after U-Boot are kept" "$? $(tail -c 18 "$ctxr")" "0 chosen.name=value"
stage2 no-u-boot; cat "$BASE/loader" "$BASE/packaged.dtb" > "$esp/m1n1/boot.bin"; refused "boot.bin has no U-Boot"
stage2 no-boot; rm "$esp/m1n1/boot.bin"; refused "boot.bin is missing"

# --- k114s-booted-esp: is /boot/efi the partition this boot came from? ---
stage2 identity; install -m 755 "$L/k114s-booted-esp" "$lib/"
printf 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee\0' > "$r/esp"; ESP_DT=$r/esp
MOUNTED_ESP=ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee refused "another EFI partition is mounted"
MOUNTED_ESP=AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE rebuild
ok "Stage 2: written on the partition this boot came from" "$? $(result)" "0 loader + pinned tree + U-Boot"
booted_esp() { K114S_ROOT=$r K114S_ESP_DT=$1 K114S_ESP_PARTUUID=$2 sh "$L/k114s-booted-esp" >/dev/null 2>&1; echo $?; }
ok "booted ESP: another partition" "$(booted_esp "$r/esp" ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee)" 3
echo garbage > "$r/garbage"
ok "booted ESP: no name, or no partition ID, from the loader is not a mismatch" \
  "$(booted_esp /nonexistent ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee) $(booted_esp "$r/garbage" ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee)" "0 0"

# --- tools/k114s-guards-check: do the installed files match this checkout? ---
r=$BASE/installed; user_hook=$r/owner/.config/omarchy/hooks/pre-refresh-pacman.d/k114s-holds
mkdir -p "$r/etc" "$r/usr/local/lib/omarchy-j714s" "${user_hook%/*}"
printf '%s\n' "$template" > "$r/etc/pacman.conf"
echo 'exec /usr/local/lib/omarchy-k114s/update-boot-ctxr "$@"' > "$r/usr/local/lib/omarchy-j714s/update-boot-ctxr"
echo 'sudo /usr/local/lib/omarchy-k114s/apply-holds' > "$user_hook"
guards_check() { HOME=/owner K114S_ROOT=$r bash "$T/../../tools/k114s-guards-check"; }
follow() { # run the commands it prints, without sudo and with every installed path under the fake root
  guards_check | sed -nE "/^  (sudo|printf) /{ s# (/usr/|/etc/)# $r\1#g; s/sudo //g; p }" | K114S_ROOT=$r bash >/dev/null 2>&1
}
all_right="The installed update guards are the ones in this checkout, and the holds are in place.
0"
notch=$r/usr/share/libalpm/hooks/91-omarchy-mac-notch-initramfs.hook; mkdir -p "${notch%/*}"; echo '# rebuilds both images' > "$notch"
out=$(guards_check)
ok "guards check: nothing installed" "$? $(grep -c '^missing or different' <<< "$out") $(grep -c '^the holds' <<< "$out")" "1 16 1"
ok "guards check: omarchy-mac's own rebuild of the boot images is there" "$(grep -c '^omarchy-mac.s own rebuild' <<< "$out")" 1
follow
ok "guards check: its own commands put everything right" "$(guards_check; echo $?)" "$all_right"

list=$r/usr/local/lib/omarchy-k114s/holds.list; conf=$r/etc/pacman.conf; cp "$list" "$BASE/list"; cp "$conf" "$BASE/conf"
installed_holds() { K114S_ROOT=$r bash "$r/usr/local/lib/omarchy-k114s/apply-holds" >/dev/null 2>&1; }
rm "$list"; installed_holds; out=$(guards_check); rc=$?
ok "guards check: without holds.list the five packages apply-holds falls back to are not enough" \
  "$rc $(grep -c 'holds.list is missing or does not hold:.* speakerguardd-v2' <<< "$out")" "1 1"
printf 'own-hold' > "$list"; follow   # no line end behind the last name
ok "guards check: its command adds the names, and keeps the owner's" "$(guards_check; echo $?) $(grep -cx own-hold "$list")" "$all_right 1"
for package in alsa-card-profiles gst-plugin-pipewire libpipewire pipewire pipewire-alsa pipewire-audio pipewire-jack pipewire-pulse \
    speakerguardd-v2 aurora-speaker-upgrade aurora-sep aurora-scripts avd-fw; do
  grep -vx "$package" "$BASE/list" > "$list"; installed_holds
  ok "guards check: $package is not held" "$(guards_check | grep -c "does not hold: $package\$")" 1
done
cp "$BASE/list" "$list"
ok "guards check: it asks for the packages the update page gives a reason for" \
  "$(sed -n '/^## What is held, and why/,/^Versions waiting/s/^| \(`[^|]*\)|.*/\1/p' "$T/../../docs/edge-update-path.md" | grep -o '`[a-z][^`]*`' | tr -d '`' | sort)" \
  "$(sed -n '/^required="/,/"$/p' "$T/../../tools/k114s-guards-check" | sed 's/^required=//' | tr -d '"' | tr -s ' ' '\n' | grep . | sort)"
written=$(sed -n '/^# >>> K114s holds/,/^# <<< K114s holds$/{ /^#/!p }' "$BASE/conf")
ok "apply-holds writes four lines" "$(wc -l <<< "$written")" 4
while read -r line; do
  grep -Fvx "$line" "$BASE/conf" > "$conf"
  ok "guards check: pacman.conf has lost '${line:0:45}'" "$(guards_check | grep -Fc -e 'the holds in /etc/pacman.conf' -e "  not there: $line")" 2
done <<< "$written"
{ printf '%s\n' "$template"; sed -n '/^# >>> K114s holds/,/^# <<< K114s holds$/p' "$BASE/conf"; } > "$conf"
ok "guards check: the lines are there, but in the section of a repository" "$(guards_check | grep -c '^  not there: ')" 4
cp "$BASE/conf" "$conf"
ln -s /dev/null "$notch"; ok "guards check: anything at the unwanted hook's place is reported" "$(guards_check | grep -v '^  ' | cut -c1-23)" "omarchy-mac's own rebui"
rm "$notch"; ok "guards check: all of that put back" "$(guards_check; echo $?)" "$all_right"
echo '# edited' >> "$r/etc/pacman.d/hooks/00-k114s-hold-guard.hook"; mkdir "$r/etc/omarchy-k114s"; : > "$r/etc/omarchy-k114s/allow-low-esp"
ok "guards check: an edited hook and a forgotten switch" "$(guards_check | grep -v '^  ')" "missing or different: /etc/pacman.d/hooks/00-k114s-hold-guard.hook
a guard is switched off"

echo "live guards: $pass passed, $fail failed"
((fail == 0))
