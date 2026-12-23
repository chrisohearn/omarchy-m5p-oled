#!/bin/bash
# linux/display/k114s-greeter-colour --check: does the greetd login screen carry the K114s colour guard (Omarchy patch 0008)?
# The check reads fixed system paths, so a copy of the script with those paths moved into a throw-away root is what runs here,
# with stand-ins for systemctl and Hyprland (lua and a small copy of Hyprland's Lua API).
set -u
LUA=$(command -v lua || command -v lua5.4) || { echo "greeter colour tests: need lua"; exit 77; }
cd "$(dirname "$0")/../.." || exit 1; L=$PWD/linux
BASE=$(mktemp -d) || exit 1; trap 'rm -rf "$BASE"' EXIT
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
R=$BASE/greetd; G=$R/usr/share/omarchy/default/splash; mkdir -p "$G" "$R/etc/greetd" "$R/bin" "$R/tmp"
sed "s#/etc/greetd/#$R&#g; s#/usr/share/omarchy/#$R&#g" "$L/display/k114s-greeter-colour" > "$R/check"
cat > "$R/bin/systemctl" <<'SH'
#!/bin/bash
case "$*" in *" Id "*) echo "$DM.service" ;; *" ExecStart "*) echo "{ path=$EXEC ; argv[]=$EXEC ; ignore_errors=no }" ;; esac
SH
cat > "$R/hyprland_api.lua" <<'LUA'
local set = {}
local function put(prefix, t)
  for k, v in pairs(t) do if type(v) == "table" then put(prefix .. k .. ".", v) else set[prefix .. k] = v end end
end
hl = { config = function(t) put("", t) end, get_config = function(name) return set[name] end, on = function() end }
LUA
printf '#!/bin/bash\nexec "%s" -l hyprland_api "${@: -1}"\n' "$LUA" > "$R/bin/Hyprland"; chmod +x "$R/bin/"*
healthy() { # the files as Omarchy with patch 0008 leaves them
  DM=greetd EXEC=/usr/bin/greetd
  printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "%s/greeter someone"\nuser = "greeter"\n' "$G" > "$R/etc/greetd/config.toml"
  echo "exec systemd-cat --identifier=omarchy-greeter Hyprland --config $G/greeter.lua" > "$G/greeter"
  { echo 'hl.config({ misc = { disable_splash_rendering = true } })'
    sed -n 's/^+\([^+]\)/\1/p' patches/omarchy/0008-k114s-greetd-colour.patch; } > "$G/greeter.lua"
}
check() { DM=$DM EXEC=$EXEC TMPDIR=$R/tmp LUA_PATH="$R/?.lua" PATH=$R/bin:$PATH bash "$R/check" --check >/dev/null 2>&1; echo $?; }
healthy; ok "the packaged greeter with patch 0008 passes" "$(check)" 0
ok "the check leaves no file behind" "$(ls "$R/tmp")" ""
EXEC=greetd; ok "greetd started by name passes" "$(check)" 0
sed -i 's/cm_enabled = false/cm_enabled = true/' "$G/greeter.lua"; ok "a greeter without the guard fails" "$(check)" 1
healthy; echo 'hl.config({ render = { cm_enabled = true } })' >> "$G/greeter.lua"; ok "a guard that is undone later in the file fails" "$(check)" 1
healthy; echo 'syntax error(' >> "$G/greeter.lua"; ok "a greeter Hyprland cannot read fails" "$(check)" 1
healthy; sed -i 's#greeter someone#other-greeter#' "$R/etc/greetd/config.toml"; ok "another greeter program fails" "$(check)" 1
healthy; sed -i 's#greeter.lua#custom.lua#' "$G/greeter"; ok "a launcher with another Hyprland config fails" "$(check)" 1
healthy; EXEC="/usr/bin/greetd --config /tmp/x"; ok "greetd with another configuration path fails" "$(check)" 1
healthy; DM=sddm; ok "a login screen other than greetd fails" "$(check)" 1

# the SDDM half
sum() { sha256sum "$1" 2>/dev/null | cut -c1-64; }
S=$L/display/k114s-greeter-colour; export K114S_SDDM_ROOT=$BASE/sddm
mkdir -p "$K114S_SDDM_ROOT/usr/share/sddm" "$K114S_SDDM_ROOT/etc/sddm.conf.d"
ST=$K114S_SDDM_ROOT/usr/share/sddm/hyprland.lua; MY=$K114S_SDDM_ROOT/etc/sddm/hyprland-k114s.lua; C=$K114S_SDDM_ROOT/etc/sddm.conf.d/70-k114s-greeter-software.conf
printf -- '-- stock greeter\nhl.config({ general = {} })\n' > "$ST"; stock=$(sum "$ST")
cp "$L/gpu-desktop/70-k114s-greeter-software.conf" "$C"; conf0=$(sum "$C")
bash -n "$S"; ok "the script parses" $? 0
bash "$S" --check >/dev/null 2>&1; ok "check before install fails" $? 1
out=$(bash "$S" 2>&1); ok "install exits 0 and --check passes" "$? $(bash "$S" --check >/dev/null 2>&1; echo $?)" "0 0"
ok "the copy is the stock file plus the guard" "$(head -n 2 "$MY" | sha256sum | cut -c1-64) $(grep -c 'cm_enabled = false' "$MY") $(grep -c 'ASAHI_M5_BRINGUP' "$MY")" "$(head -n 2 "$ST" | sha256sum | cut -c1-64) 1 1"
ok "the conf points at the copy only, and keeps its software-rendering variables" "$(grep -c -F -- '--config /etc/sddm/hyprland-k114s.lua' "$C") $(grep -c -F -- '--config /usr/share/sddm/hyprland.lua' "$C") $(grep -c 'LIBGL_ALWAYS_SOFTWARE=1' "$C")" "1 0 1"
ok "the backup is the conf as it was; the stock file is untouched" "$(sum "$C.k114s-greeter-colour.bak") $(sum "$ST")" "$conf0 $stock"
s1=$(sum "$C")$(sum "$MY"); bash "$S" >/dev/null 2>&1; ok "a second install changes nothing" "$(sum "$C")$(sum "$MY")" "$s1"
# A failed read can emit enough bytes to match the last usable copy or produce a shorter, installable-looking copy.
printf -- '-- unread stock tail\n' >> "$ST"
cat() {
  if [ "$#" -gt 0 ] && [ "$1" = "${FAIL_STOCK:-}" ]; then
    head -n "$READ_LINES" "$1"
    return 1
  fi
  command cat "$@"
}
export -f cat
out=$(FAIL_STOCK=$ST READ_LINES=2 bash "$S" --check 2>&1)
ok "check refuses a partial stock read even when the bytes match the installed Lua" "$? $(sum "$C")$(sum "$MY")" "1 $s1"
out=$(FAIL_STOCK=$ST READ_LINES=1 bash "$S" --install 2>&1)
ok "install refuses a partial stock read and preserves both installed files" "$? $(sum "$C")$(sum "$MY")" "1 $s1"
unset -f cat
printf -- '-- stock greeter, new version\n' > "$ST"; bash "$S" --check >/dev/null 2>&1; ok "a changed stock file makes --check fail (the copy is stale)" $? 1
bash "$S" >/dev/null 2>&1; ok "install refreshes the copy from the new stock file" "$(bash "$S" --check >/dev/null 2>&1; echo $?) $(head -n 1 "$MY") $(grep -c ASAHI_M5_BRINGUP "$MY")" "0 -- stock greeter, new version 1"
printf -- '-- stock greeter\nhl.config({ general = {} })\n' > "$ST"; bash "$S" >/dev/null 2>&1
echo '-- hand edit' >> "$MY"; bash "$S" --check >/dev/null 2>&1; ok "an edited copy is not 'installed'" $? 1; bash "$S" >/dev/null 2>&1
sed -i 's#/etc/sddm/hyprland-k114s.lua#/usr/share/sddm/hyprland.lua#' "$C"; bash "$S" --check >/dev/null 2>&1; ok "a conf that no longer points at the copy is not 'installed'" $? 1
bash "$S" >/dev/null 2>&1; ok "install points it again" "$(bash "$S" --check >/dev/null 2>&1; echo $?)" 0
bash "$S" --undo >/dev/null 2>&1; ok "undo restores the conf bytes and removes the copy" "$(sum "$C") $(test -e "$MY"; echo $?)" "$conf0 1"
out=$(bash "$S" --undo 2>&1); ok "undo twice is a no-op" "$? $(sum "$C")" "0 $conf0"
rm "$C"; bash "$S" >/dev/null 2>&1; ok "no conf: refuses and creates nothing" "$? $(ls "$K114S_SDDM_ROOT/etc/sddm" 2>/dev/null | wc -l)" "1 0"
cp "$L/gpu-desktop/70-k114s-greeter-software.conf" "$C"; rm "$ST"; bash "$S" >/dev/null 2>&1; ok "no stock file: refuses, the conf is unchanged" "$? $(sum "$C")" "1 $conf0"
bash "$S" --bogus >/dev/null 2>&1; ok "an unknown option fails" $? 1
# the state the root left by hand on 2026-11-15: the copy (stock plus the exact guard) in place, the conf already pointed at it, no .bak
printf -- '-- stock greeter\nhl.config({ general = {} })\n' > "$ST"; rm -rf "$K114S_SDDM_ROOT/etc/sddm" "$C".*
mkdir -p "$K114S_SDDM_ROOT/etc/sddm"; { cat "$ST"; printf '\n-- K114s DCP boots: Hyprland colour management blanks the OLED (betizzel/omarchy-m5#21)\nif os.getenv("ASAHI_M5_BRINGUP") == "1" then hl.config({ render = { cm_enabled = false } }) end\n'; } > "$MY"
sed 's#--config /usr/share/sddm/hyprland.lua#--config /etc/sddm/hyprland-k114s.lua#' "$L/gpu-desktop/70-k114s-greeter-software.conf" > "$C"; hand=$(sum "$C")$(sum "$MY")
bash "$S" --check >/dev/null 2>&1; ok "hand-installed state: --check passes" $? 0
out=$(bash "$S" 2>&1); ok "hand-installed state: --install says already installed, changes no byte and makes no .bak" "$? $(echo "$out" | grep -c 'already installed') $(sum "$C")$(sum "$MY") $(ls "$C".* 2>/dev/null | wc -l)" "0 1 $hand 0"
bash "$S" --undo >/dev/null 2>&1; ok "hand-installed state: --undo points the conf back at the stock file and removes the copy" "$(grep -c -F -- '--config /usr/share/sddm/hyprland.lua' "$C") $(grep -c -F -- '--config /etc/sddm/hyprland-k114s.lua' "$C") $(test -e "$MY"; echo $?)" "1 0 1"
# put() (#141): a staging write that fails after partial output leaves the target and no staging file; the mode fallback still works
putfn=$(awk '/^put\(\) \{/ { p = 1 } /^case / { p = 0 } p' "$S")   # from put() to the case statement that follows it
T=$BASE/put; mkdir -p "$T"; printf 'original\n' > "$T/f"; chmod 600 "$T/f"; before=$(sum "$T/f")
( die() { exit 1; }; cat() { printf 'partial'; return 1; }; eval "$putfn"; echo new | put "$T/f" ) 2>/dev/null; rc=$?
ok "put: a failed staging write stops, keeps the target and leaves no staging file" "$rc $(sum "$T/f") $(ls "$T" | wc -l)" "1 $before 1"
( die() { exit 1; }; eval "$putfn"; echo new | put "$T/f" ); rc=$?
ok "put: a good write replaces the target and keeps its mode" "$rc $(command cat "$T/f") $(stat -c %a "$T/f")" "0 new 600"
( die() { exit 1; }; eval "$putfn"; echo fresh | put "$T/g" ); rc=$?
ok "put: a new file gets mode 644 (the fallback)" "$rc $(command cat "$T/g") $(stat -c %a "$T/g") $(ls "$T" | wc -l)" "0 fresh 644 2"
# the callers (#141 review): a failed write in --install or --undo stops the script before the conf is repointed or the copy removed
mk=$BASE/mkbin; mkdir -p "$mk"; real=$(command -v mktemp)
printf '#!/bin/sh\ncase "$1" in *"$FAIL_STAGE"*) exit 1 ;; esac\nexec %s "$@"\n' "$real" > "$mk/mktemp"; chmod +x "$mk/mktemp"
rm -rf "$K114S_SDDM_ROOT/etc/sddm" "$C".*; cp "$L/gpu-desktop/70-k114s-greeter-software.conf" "$C"; c0=$(sum "$C")
PATH=$mk:$PATH FAIL_STAGE=hyprland-k114s.lua bash "$S" >/dev/null 2>&1; rc=$?
ok "install: a failed copy write stops, the conf still points at stock and no empty copy is left" "$rc $(sum "$C") $(test -e "$MY"; echo $?)" "1 $c0 1"
bash "$S" >/dev/null 2>&1; i1=$(sum "$C")$(sum "$MY")
PATH=$mk:$PATH FAIL_STAGE=70-k114s-greeter-software.conf bash "$S" --undo >/dev/null 2>&1; rc=$?
ok "undo: a failed conf write stops and keeps both the conf and the copy" "$rc $(sum "$C")$(sum "$MY")" "1 $i1"
echo "greeter colour tests: $pass passed, $fail failed"; [ "$fail" = 0 ]
