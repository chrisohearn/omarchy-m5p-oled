#!/bin/bash
# Test of patches/omarchy/0005-factory-reset-off-on-k114s-until-qualified.patch and
# patches/omarchy/0010-factory-reset-menu-off-on-k114s-until-qualified.patch against the
# installed omarchy-system-factory-reset (or $1, falling back to 0005's base) and the
# default omarchy-menu.jsonc (or $2, defaulting to 0010's base). No root, no mount, no reset:
# the patched command gets a line appended so its own "differs from the installed command"
# check always stops it, and every case runs with stdin closed.
#   usage: test-factory-reset-gate.sh [OMARCHY_SYSTEM_FACTORY_RESET] [OMARCHY_MENU_JSONC]
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
patch_file=$(ls "$repo"/patches/omarchy/0005-*.patch)
base_cmd=$repo/patches/omarchy/0005-factory-reset-off-on-k114s-until-qualified.base/bin/omarchy-system-factory-reset
if [ -n "${1:-}" ]; then
  src=$1
elif [ -f /usr/bin/omarchy-system-factory-reset ]; then
  src=/usr/bin/omarchy-system-factory-reset
else
  src=$base_cmd
fi

menu_patch=$(ls "$repo"/patches/omarchy/0010-*.patch)
menu_base=$repo/patches/omarchy/0010-factory-reset-menu-off-on-k114s-until-qualified.base/share/omarchy/default/omarchy/omarchy-menu.jsonc
menu_src=${2:-$menu_base}

pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got '$2' want '$3'"; fi; }
[ -f "$src" ] || { echo "FAIL missing $src"; exit 1; }
[ -f "$menu_src" ] || { echo "FAIL missing $menu_src"; exit 1; }

t=$(mktemp -d "${TMPDIR:-/tmp}/k114s-reset-gate.XXXXXX"); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/usr/bin"; cp "$src" "$t/usr/bin/omarchy-system-factory-reset"
# A machine that already has the patch: take it out first, so the forward patch is what is tested.
grep -q 'K114s local change: a factory reset' "$t/usr/bin/omarchy-system-factory-reset" &&
  patch -p1 -d "$t/usr" -F0 -s -R < "$patch_file"
patch -p1 -d "$t/usr" -F0 -s --dry-run < "$patch_file" >/dev/null 2>&1; ok "patch fits the installed script without fuzz" "$?" 0
patch -p1 -d "$t/usr" -F0 -s < "$patch_file"; ok "patch applies" "$?" 0
f=$t/usr/bin/omarchy-system-factory-reset
bash -n "$f"; ok "patched script parses" "$?" 0
echo '# test sentinel: never equal to the installed command' >>"$f"

ok "gate sits before sudo, the mount and the questions" \
  "$(awk '/K114s local change: a factory reset/{g=NR} /exec sudo|mount -o subvolid|confirm_reset\(\)/&&!s{s=NR} END{print (g&&s&&g<s)?"first":"late"}' "$f")" first

printf 'apple,k114s\0apple,t6050\0apple,arm-platform\0' >"$t/k114s"
printf 'apple,j714s\0apple,t6050\0' >"$t/other"
printf 'apple,k114s-other\0' >"$t/lookalike"
: >"$t/marker"
run() { # dt marker -> output and status
  env -i PATH=/usr/bin:/bin K114S_DT_COMPATIBLE=$1 K114S_RESET_QUALIFIED=$2 bash "$f" </dev/null 2>&1; }

out=$(run "$t/k114s" "$t/none"); rc=$?
ok "K114s, not qualified: exit 1" "$rc" 1
ok "K114s, not qualified: says it is switched off and changed nothing" "$(grep -c -e 'switched off on this Mac' -e 'Nothing was changed' <<<"$out")" 2
ok "K114s, not qualified: stops at the gate" "$(grep -c 'differs from the installed command' <<<"$out")" 0
out=$(run "$t/k114s" "$t/marker"); rc=$?
ok "K114s, qualified: gate is open (next check runs)" "$rc:$(grep -c 'differs from the installed command' <<<"$out")" "1:1"
out=$(run "$t/other" "$t/none"); rc=$?
ok "another Mac: gate is open" "$rc:$(grep -c 'switched off' <<<"$out"):$(grep -c 'differs from the installed command' <<<"$out")" "1:0:1"
err=$(env -i PATH=/usr/bin:/bin K114S_DT_COMPATIBLE="$t/missing" K114S_RESET_QUALIFIED="$t/none" bash "$f" </dev/null 2>&1 >/dev/null | grep -c -e "No such file")
ok "no device tree: no 'No such file' on stderr" "$err" 0
out=$(run "$t/missing" "$t/none"); rc=$?
ok "no device tree (not an Apple Mac): gate is open" "$rc:$(grep -c 'switched off' <<<"$out")" "1:0"

# Patch 0010: menu suppression in default/omarchy/omarchy-menu.jsonc.
menu_rel=share/omarchy/default/omarchy/omarchy-menu.jsonc
mkdir -p "$t/usr/${menu_rel%/*}"
cp "$menu_src" "$t/usr/$menu_rel"
m=$t/usr/$menu_rel
grep -q 'K114S_RESET_QUALIFIED' "$m" &&
  patch -p1 -d "$t/usr" -F0 -s -R < "$menu_patch"
cp "$m" "$t/menu-stock"
patch -p1 -d "$t/usr" -F0 -s --dry-run < "$menu_patch" >/dev/null 2>&1; ok "0010 fits menu JSONC without fuzz" "$?" 0
patch -p1 -d "$t/usr" -F0 -s < "$menu_patch"; ok "0010 applies to menu JSONC" "$?" 0

mkdir -p "$t/rev-usr/${menu_rel%/*}"
cp "$m" "$t/rev-usr/$menu_rel"
patch -p1 -d "$t/rev-usr" -F0 -s -R < "$menu_patch"
ok "0010 reverses cleanly to stock" "$?:$(cmp -s "$t/rev-usr/$menu_rel" "$t/menu-stock" && echo stock)" "0:stock"

when_expr=$(python3 - "$m" <<'PY'
import json, re, sys
raw = open(sys.argv[1], encoding="utf-8").read()
stripped = re.sub(r'(?m)^\s*//[^\n]*(\n|$)', '', raw)
stripped = re.sub(r',(\s*[}\]])', r'\1', stripped)
data = json.loads(stripped)
row = data["remove.factory-reset"]
assert row["icon"] == "󰑓"
assert row["label"] == "Factory Reset"
assert row["action"] == "omarchy-launch-floating-terminal-with-presentation omarchy-system-factory-reset"
print(row["when"])
PY
)
ok "0010 patched menu JSONC parses and keeps row metadata" "$?" 0

mkdir -p "$t/bin"
printf '#!/bin/bash\nprintf "%%s\\n" "$FAKE_FSTYPE"\n' >"$t/bin/findmnt"
chmod 755 "$t/bin/findmnt"
run_when() { # fstype dt marker
  env -i PATH="$t/bin:/usr/bin:/bin" FAKE_FSTYPE="$1" K114S_DT_COMPATIBLE="$2" K114S_RESET_QUALIFIED="$3" \
    bash -c "set -euo pipefail; $when_expr" </dev/null >/dev/null 2>&1
  echo $?
}

ok "0010 when: btrfs + K114s + not qualified -> hidden" "$([ "$(run_when btrfs "$t/k114s" "$t/none")" != 0 ] && echo hidden)" hidden
ok "0010 when: btrfs + K114s + qualified -> shown" "$(run_when btrfs "$t/k114s" "$t/marker")" 0
ok "0010 when: btrfs + another Mac -> shown" "$(run_when btrfs "$t/other" "$t/none")" 0
ok "0010 when: btrfs + lookalike compatible -> shown" "$(run_when btrfs "$t/lookalike" "$t/none")" 0
err=$(env -i PATH="$t/bin:/usr/bin:/bin" FAKE_FSTYPE=btrfs K114S_DT_COMPATIBLE="$t/missing" K114S_RESET_QUALIFIED="$t/none" \
  bash -c "set -euo pipefail; $when_expr" </dev/null 2>&1 >/dev/null)
rc=$?
ok "0010 when: btrfs + missing device tree -> shown, no stderr" "$rc:${#err}" "0:0"
ok "0010 when: ext4 + K114s + qualified -> hidden" "$([ "$(run_when ext4 "$t/k114s" "$t/marker")" != 0 ] && echo hidden)" hidden
ok "0010 when: ext4 + missing device tree -> hidden" "$([ "$(run_when ext4 "$t/missing" "$t/none")" != 0 ] && echo hidden)" hidden

if command -v node >/dev/null 2>&1 && [ -f /usr/share/omarchy/shell/plugins/menu/MenuModel.js ]; then
  node_out=$(node - "$m" "$t" <<'JS' 2>&1
const fs = require("fs");
const cp = require("child_process");
const path = require("path");
const MenuModel = require("/usr/share/omarchy/shell/plugins/menu/MenuModel.js");
const raw = fs.readFileSync(process.argv[2], "utf8");
const dir = process.argv[3];
const itemsList = MenuModel.keepMenuRows([], raw, true);
if (!itemsList || itemsList.length === 0) throw new Error("keepMenuRows failed");
const merged = MenuModel.mergeMenuSources(itemsList, [], "Go");
const entry = merged.items["remove.factory-reset"];
if (!entry) throw new Error("missing remove.factory-reset");
const script = MenuModel.guardScript({ "remove.factory-reset": entry });
const cases = [
  ["btrfs", "k114s", "none", false],
  ["btrfs", "k114s", "marker", true],
  ["btrfs", "other", "none", true],
  ["ext4", "k114s", "marker", false],
];
for (const [fsType, dt, mk, want] of cases) {
  const out = cp.execFileSync("bash", ["-c", script], {
    env: {
      PATH: path.join(dir, "bin") + ":/usr/bin:/bin",
      FAKE_FSTYPE: fsType,
      K114S_DT_COMPATIBLE: path.join(dir, dt),
      K114S_RESET_QUALIFIED: path.join(dir, mk),
    },
    encoding: "utf8",
  });
  const m = /^remove\.factory-reset:w:([01])$/m.exec(out);
  if (!m) throw new Error("missing guard result: " + out);
  const vis = MenuModel.isVisible(merged.items, merged.itemOrder, { "remove.factory-reset": m[1] === "1" }, entry);
  if (vis !== want) throw new Error(`${fsType}/${dt}/${mk}: got ${vis} want ${want}`);
}
console.log("ok");
JS
)
  ok "0010 MenuModel.js visibility evaluation across K114s/other/non-btrfs" "$?:$node_out" "0:ok"
fi

# End-to-end fake-root installer + applier replica with both 0005 (omarchy-dev) and 0010 (omarchy-settings-dev).
fr=$t/fake-root
fr_src=$t/fake-src
mkdir -p "$fr/usr/bin" "$fr/usr/${menu_rel%/*}" "$fr_src"
cp "$base_cmd" "$fr/usr/bin/omarchy-system-factory-reset"
cp "$menu_base" "$fr/usr/$menu_rel"
cp -r "$patch_file" "${patch_file%.patch}.base" "$menu_patch" "${menu_patch%.patch}.base" "$fr_src/"
write_mtree() {
  local pkg_dir=$fr/var/lib/pacman/local/$1 rel=$2
  mkdir -p "$pkg_dir"
  echo "./usr/$rel time=1.0 size=$(stat -c %s "$fr/usr/$rel") sha256digest=$(sha256sum "$fr/usr/$rel" | cut -c1-64)" | gzip >"$pkg_dir/mtree"
}
write_mtree omarchy-dev-1-1 bin/omarchy-system-factory-reset
write_mtree omarchy-settings-dev-1-1 "$menu_rel"

inst_out=$(K114S_ROOT="$fr" K114S_OMARCHY_PATCHES_SRC="$fr_src" bash "$repo/linux/omarchy-patches-install" 2>&1)
ok "fake-root install of 0005 and 0010 succeeds" \
  "$?:$(grep -c ': applied' <<<"$inst_out"):$(grep -c 'K114s local change: a factory reset' "$fr/usr/bin/omarchy-system-factory-reset"):$(grep -c 'apple,k114s' "$fr/usr/$menu_rel")" \
  "0:2:1:1"
markers=$(ls "$fr/usr/local/lib/omarchy-k114s/omarchy-patches/"*.applied 2>/dev/null | wc -l | tr -d ' ')
ok "fake-root install records applied markers for both patches" "$markers" 2

# Simulate an omarchy-settings-dev upgrade that edits a context line near remove.factory-reset.
cp "$menu_base" "$fr/usr/$menu_rel"
python3 - "$fr/usr/$menu_rel" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = '"remove.security.sudoless-docker": {"icon":"󰡨","label":"Sudoless Docker"'
new = '"remove.security.sudoless-docker": {"icon":"󰡨","label":"Sudoless Docker (updated)"'
assert s.count(old) == 1
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY
cp "$fr/usr/$menu_rel" "$t/menu-updated"
write_mtree omarchy-settings-dev-1-1 "$menu_rel"
apply_out=$(K114S_ROOT="$fr" bash "$fr/usr/local/lib/omarchy-k114s/omarchy-patches-apply" 2>&1)
ok "fake-root apply three-way merges 0010 across nearby menu edits" \
  "$?:$(grep -c '0010-.*: applied by a three-way merge' <<<"$apply_out"):$(grep -c 'Sudoless Docker (updated)' "$fr/usr/$menu_rel"):$(grep -c 'apple,k114s' "$fr/usr/$menu_rel")" \
  "0:1:1:1"

undo_out=$(K114S_ROOT="$fr" K114S_OMARCHY_PATCHES_SRC="$fr_src" bash "$repo/linux/omarchy-patches-install" --undo 2>&1)
ok "fake-root undo restores both 0005 and 0010 targets cleanly" \
  "$?:$(cmp -s "$fr/usr/bin/omarchy-system-factory-reset" "$base_cmd" && echo cmd):$(cmp -s "$fr/usr/$menu_rel" "$t/menu-updated" && echo menu)" \
  "0:cmd:menu"

echo "factory reset gate tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
