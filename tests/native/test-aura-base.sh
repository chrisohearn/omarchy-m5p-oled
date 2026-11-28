#!/bin/bash
# Exercise Aura setup and the native build wrapper with a local repo and patch series.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
builder=${1:-$repo/build/native/k114s-build-stage2}
scratch=$(mktemp -d)
trap 'rm -r -- "$scratch" </dev/null' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$scratch/gitconfig" GIT_ALLOW_PROTOCOL=file

upstream=$scratch/upstream
export K114S_BUILD_ROOT="$scratch/build root"
export B="$K114S_BUILD_ROOT"
export rec="$B/recipe/release3/installer/recipes"
export here="$scratch/native"
mkdir -p "$B/aura" "$B/bin" "$rec/m1n1-aurora-j714s" "$here"
installed=$B/bin/k114s-build-stage2
install -m755 "$builder" "$here/k114s-build-stage2"
install -m755 "$builder" "$installed"
builder=$here/k114s-build-stage2
git config --global user.name "Aura fixture"
git config --global user.email aura-fixture@localhost
git config --global url."file://$upstream".insteadOf https://github.com/aurora-silicon/aura.git
git init -q -b main "$upstream"
echo pinned > "$upstream/source"
printf '/build/\n' > "$upstream/.gitignore"
printf 'all:\n\tmkdir -p build\n\tcp source build/aura.bin\nclean:\n\trm -f build/aura.bin\n' > "$upstream/Makefile"
git -C "$upstream" add source .gitignore Makefile
git -C "$upstream" commit -qm pin
AURA_PIN=$(git -C "$upstream" rev-parse HEAD)
for step in first last; do
  echo "$step" >> "$upstream/source"
  git -C "$upstream" commit -qam "$step patch"
done
AURA_BASE_TREE=$(git -C "$upstream" rev-parse 'HEAD^{tree}')
export AURA_PIN
printf '%s\n' "$AURA_BASE_TREE" > "$here/aura-base-tree"
git -C "$upstream" format-patch --stdout "$AURA_PIN" > "$rec/m1n1-aurora-j714s/aura-j714s-27.2.patch"

block=$scratch/aura-setup.sh
{
  echo 'set -euo pipefail'
  echo 'say() { echo "setup: $*"; }'
  awk '/^# 9\. Aura/{copy = 1} /^cat <<MSG/{copy = 0} copy' "$repo/build/native/setup.sh"
} > "$block"

bash "$block"
bash "$block"
cmp "$here/aura-base-tree" "$B/bin/aura-base-tree"
checkout=$B/aura/base
[[ $(git -C "$checkout" rev-parse 'refs/heads/base^{tree}') == "$AURA_BASE_TREE" ]]

expect_refusal() {
  local output
  if output=$(bash "$block" 2>&1); then
    echo "Aura setup accepted $1" >&2
    exit 1
  fi
  [[ $output == *"$B/aura/base"* && $output == *"backup path"* && $output == *"rerun setup"* ]]
}

mkdir -p "$scratch/wrong-tree/aura" "$scratch/wrong-tree/bin" "$scratch/wrong-pin"
git -C "$upstream" rev-parse "$AURA_PIN^{tree}" > "$scratch/wrong-pin/aura-base-tree"
B="$scratch/wrong-tree" here="$scratch/wrong-pin" \
  expect_refusal "a fresh checkout with a mismatched tree"
[[ $(git -C "$scratch/wrong-tree/aura/base" rev-parse 'refs/heads/base^{tree}') == "$AURA_BASE_TREE" ]]

# Model an interrupted base branch while leaving HEAD at the completed tree.
git -C "$checkout" checkout -q --detach
partial=$(git -C "$checkout" rev-parse 'refs/heads/base~1')
git -C "$checkout" branch -f base "$partial"
echo preserved > "$checkout/local-notes"
expect_refusal "a partially patched base branch"
[[ $(git -C "$checkout" rev-parse refs/heads/base) == "$partial" ]]
[[ $(cat "$checkout/local-notes") == preserved ]]

mv -- "$checkout" "$checkout-backup"
bash "$block"
[[ $(git -C "$checkout" rev-parse 'refs/heads/base^{tree}') == "$AURA_BASE_TREE" ]]
[[ $(cat "$checkout-backup/local-notes") == preserved ]]

echo 'Aura base setup checks passed.'

cp "$repo/build/native/env.sh" "$B/env.sh"
export RUSTUP_LOG="$scratch/rustup.log"
cat > "$B/bin/rustup" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$RUSTUP_LOG"
STUB
chmod +x "$B/bin/rustup"
for size in 48 128 256; do
  printf 'logo %s\n' "$size" > "$rec/m1n1-aurora-j714s/bootlogo_$size.bin"
done

artifact=$checkout/build/aura.bin
log=$scratch/build.log
git -C "$checkout" show refs/heads/base:source > "$scratch/expected"
bash "$builder" > "$log"
cmp "$scratch/expected" "$artifact"
grep -q '^toolchain install ' "$RUSTUP_LOG"
printf 'old output\n' > "$artifact"
"$installed" base > "$log"
cmp "$scratch/expected" "$artifact"

expect_build_refusal() {
  local scenario=$1
  shift
  : > "$RUSTUP_LOG"
  if bash "$builder" "$@" > "$log" 2>&1; then
    printf 'Aura build accepted %s and produced: %s\n' "$scenario" "$(cat "$artifact")" >&2
    exit 1
  fi
  grep -Fq -- "${refusal_path:-$checkout}" "$log"
  grep -Fq 'rerun setup' "$log"
  cmp "$scratch/expected" "$artifact"
  [[ ! -s $RUSTUP_LOG ]]
}

base_commit=$(git -C "$checkout" rev-parse refs/heads/base)
printf 'committed source drift\n' > "$checkout/source"
git -C "$checkout" commit -qam 'local edit on base'
[[ $(git -C "$checkout" rev-parse HEAD) == "$(git -C "$checkout" rev-parse refs/heads/base)" ]]
[[ -z $(git -C "$checkout" status --porcelain) ]]
expect_refusal 'a local commit on base'
expect_build_refusal 'a clean local commit on base'
builder=$installed expect_build_refusal 'a clean local commit on explicit base' base
git -C "$checkout" reset -q --hard "$base_commit"

installed_pin=$B/bin/aura-base-tree
mv -- "$installed_pin" "$scratch/installed-pin"
builder=$installed refusal_path=$installed_pin expect_build_refusal 'a missing installed pin' base
printf 'invalid pin\n' > "$installed_pin"
builder=$installed refusal_path=$installed_pin expect_build_refusal 'an invalid installed pin' base
bash "$block"
cmp "$scratch/installed-pin" "$installed_pin"

printf 'uncommitted source\n' > "$checkout/source"
expect_build_refusal 'a tracked source edit on the default base'
git -C "$checkout" add source
expect_build_refusal 'a staged source edit on explicit base' base
ln -s base "$B/aura/base-alias"
expect_build_refusal 'a staged source edit through an alias to base' base-alias
git -C "$checkout" restore --staged --worktree source

touch "$checkout/local.mk"
expect_build_refusal 'an untracked file' base
rm -- "$checkout/local.mk"

git -C "$checkout" update-index --assume-unchanged source
printf 'hidden source edit\n' > "$checkout/source"
expect_build_refusal 'an assume-unchanged source edit' base
git -C "$checkout" update-index --no-assume-unchanged source
git -C "$checkout" restore source

git -C "$checkout" update-index --skip-worktree source
expect_build_refusal 'a skip-worktree source entry' base
git -C "$checkout" update-index --no-skip-worktree source
git -C "$checkout" sparse-checkout set --no-cone '/.gitignore' '/Makefile'
[[ ! -e $checkout/source ]]
expect_build_refusal 'a sparse checkout' base
git -C "$checkout" sparse-checkout disable

git -C "$checkout" checkout -q --detach "$AURA_PIN"
expect_build_refusal 'a clean checkout with mismatched HEAD' base
git -C "$checkout" checkout -q base

variant=$B/aura/custom
cp -a "$checkout" "$variant"
printf 'variant source\n' > "$variant/source"
bash "$builder" custom > "$log"
cmp "$variant/source" "$variant/build/aura.bin"
cmp "$scratch/expected" "$artifact"

echo 'Aura native build checks passed.'
