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
healthy; ok "an unknown option is refused" "$(PATH=$R/bin:$PATH DM=greetd bash "$R/check" --install >/dev/null 2>&1; echo $?)" 1

echo "greeter colour tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
