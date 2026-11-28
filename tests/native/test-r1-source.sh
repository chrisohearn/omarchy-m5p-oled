#!/bin/bash
# Exercise setup's R1 section with a local, four-part patch and pinned base.
set -euo pipefail
source_repo=$(cd "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -r -- "$scratch" </dev/null' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$scratch/gitconfig" GIT_ALLOW_PROTOCOL=file
export B="$scratch/build" repo="$scratch/recipe"
base=$B/src/base
checkout=$B/src/r1
patch_file=$repo/patches/linux/pr1568.patch
manifest=$repo/releases/r1/SHA256SUMS

record_fixture_digest() {
  local digest
  digest=$(sha256sum < "$patch_file")
  printf '%s  ./src/pr1568.patch\n' "${digest%% *}" > "$manifest"
}

mkdir -p "$B/src" "$repo/patches/linux" "$repo/releases/r1"
git config --global user.name "R1 fixture"
git config --global user.email r1-fixture@localhost
git init -q -b upstream "$base"
printf 'first driver\n' > "$base/driver-a"
printf 'second driver\n' > "$base/driver-b"
seq 1 40 > "$base/driver-c"
printf 'unrelated kernel source\n' > "$base/untouched"
git -C "$base" add -A
git -C "$base" commit -qm upstream
upstream=$(git -C "$base" rev-parse HEAD)

git -C "$base" checkout -qb patch-source
printf 'first patch\n' | tee -a "$base/driver-a" >> "$base/driver-b"
git -C "$base" commit -qam 'patch 1'
for line in 5 15 30; do
  sed -i "s/^${line}$/${line} patched/" "$base/driver-c"
  git -C "$base" commit -qam "patch line $line"
done
git -C "$base" format-patch --stdout "$upstream" > "$patch_file"
record_fixture_digest

git -C "$base" checkout -qb base "$upstream"
# Change the outer context of the last hunk so it needs fuzz on the pinned base.
sed -i 's/^27$/27 pinned context/' "$base/driver-c"
git -C "$base" commit -qam 'pinned recipe tree'
export BASE_TREE
BASE_TREE=$(git -C "$base" rev-parse 'HEAD^{tree}')
printf '%s\n' '-17.v272-4' > "$base/localversion.10-pkgrel"
git -C "$base" add localversion.10-pkgrel
git -C "$base" commit -qm 'package localversion'
base_commit=$(git -C "$base" rev-parse HEAD)

block=$scratch/r1-setup.sh
{
  echo 'set -euo pipefail'
  echo 'say() { echo "setup: $*"; }'
  awk '/^# 8\. src\/r1/{copy = 1} /^# 9\. Aura/{copy = 0} copy' "$source_repo/build/native/setup.sh"
} > "$block"

bash "$block" > "$scratch/fresh.log"
grep 'with fuzz 1' "$scratch/fresh.log"
[[ $(git -C "$checkout" symbolic-ref HEAD) == refs/heads/r1 ]]
[[ $(git -C "$checkout" rev-parse HEAD^) == "$base_commit" ]]
[[ $(git -C "$checkout" status --porcelain) == '' ]]
cmp "$base/untouched" "$checkout/untouched"
cmp "$base/localversion.10-pkgrel" "$checkout/localversion.10-pkgrel"
printf 'first driver\nfirst patch\n' | cmp - "$checkout/driver-a"
printf 'second driver\nfirst patch\n' | cmp - "$checkout/driver-b"
seq 1 40 | sed -e 's/^\(5\|15\|30\)$/\1 patched/' -e 's/^27$/27 pinned context/' | cmp - "$checkout/driver-c"
r1_commit=$(git -C "$checkout" rev-parse HEAD)
bash "$block"
[[ $(git -C "$checkout" rev-parse HEAD) == "$r1_commit" ]]
echo 'Fresh R1 and clean rerun passed.'

expect_refusal() {
  local case_name=$1 recovery_path=$2 diagnosis=${3:-} output
  if output=$(bash "$block" 2>&1); then
    echo "R1 setup accepted $case_name" >&2
    return 1
  fi
  if [[ $output != *"$recovery_path"* || $output != *'rerun setup'* || $output != *"$diagnosis"* ]]; then
    printf 'R1 setup gave no recovery for %s:\n%s\n' "$case_name" "$output" >&2
    return 1
  fi
  echo "R1 setup refused $case_name."
}

regressions_failed=0
# A real sparse checkout can hide absent patched and unmodified files from git status.
git -C "$checkout" sparse-checkout set --no-cone /driver-b /driver-c /localversion.10-pkgrel
[[ -z $(git -C "$checkout" status --porcelain) ]]
[[ ! -e $checkout/driver-a && ! -e $checkout/untouched ]]
expect_refusal 'a clean sparse checkout missing patched and unchanged files' "$checkout" || regressions_failed=1
[[ ! -e $checkout/driver-a && ! -e $checkout/untouched ]]
[[ $(git -C "$checkout" rev-parse HEAD) == "$r1_commit" ]]
git -C "$checkout" sparse-checkout disable
bash "$block"
[[ $(git -C "$checkout" rev-parse HEAD) == "$r1_commit" ]]

# A clean r1 branch with one file missing from the four-part patch.
cp "$base/driver-b" "$checkout/driver-b"
git -C "$checkout" commit -qa --amend -m 'partial patch'
partial_commit=$(git -C "$checkout" rev-parse HEAD)
expect_refusal 'a partially patched r1 branch' "$checkout"
[[ $(git -C "$checkout" rev-parse refs/heads/r1) == "$partial_commit" ]]

git -C "$checkout" reset -q --hard "$r1_commit"
printf 'other change\n' >> "$checkout/untouched"
git -C "$checkout" commit -qa --amend -m 'unrelated change'
expect_refusal 'an r1 branch with an unrelated tracked change' "$checkout"

git -C "$checkout" reset -q --hard "$r1_commit"
git -C "$checkout" checkout -q --detach
expect_refusal 'a detached checkout with a good r1 branch' "$checkout"
git -C "$checkout" checkout -q r1
printf 'staged edit\n' >> "$checkout/driver-a"
git -C "$checkout" add driver-a
printf 'local notes\n' > "$checkout/notes"
expect_refusal 'a dirty R1 checkout' "$checkout"
[[ $(git -C "$checkout" diff --cached --name-only) == driver-a ]]
[[ $(cat "$checkout/notes") == 'local notes' ]]
mv -- "$checkout" "$checkout-backup"
bash "$block"
[[ $(git -C "$checkout" rev-parse 'HEAD^{tree}') == "$(git -C "$checkout-backup" rev-parse 'HEAD^{tree}')" ]]
[[ $(cat "$checkout-backup/notes") == 'local notes' ]]

mv -- "$checkout" "$checkout-good"
mkdir "$checkout"
echo preserved > "$checkout/notes"
expect_refusal 'an existing directory without Git metadata' "$checkout"
[[ $(cat "$checkout/notes") == preserved ]]
mv -- "$checkout" "$checkout-directory-backup"

printf '%s\n' '-wrong-release' > "$base/localversion.10-pkgrel"
git -C "$base" commit -qam 'wrong package localversion'
expect_refusal 'a base branch with the wrong localversion' "$base"
[[ $(cat "$base/localversion.10-pkgrel") == '-wrong-release' && ! -e $checkout ]]
git -C "$base" reset -q --hard "$base_commit"

cp "$patch_file" "$patch_file-good"
# Cut at the start of the fourth mail, keeping three complete and applicable patches.
awk '/^From [0-9a-f]+ Mon Sep 17 00:00:00 2001$/ && ++part == 4 { exit } { print }' \
  "$patch_file-good" > "$patch_file"
[[ $(grep -c '^Subject: \[PATCH ' "$patch_file") -eq 3 ]]
git apply --numstat "$patch_file" > /dev/null
expect_refusal 'a patch truncated at a valid mail boundary' "$patch_file" 'SHA-256' || regressions_failed=1
[[ $regressions_failed -eq 0 ]]
[[ ! -e $checkout && -z $(find "$B/src" -maxdepth 1 -name '.r1.*' -print -quit) ]]

cp "$patch_file-good" "$patch_file"
sed -i 's/^-30$/-missing preimage/' "$patch_file"
record_fixture_digest
expect_refusal 'a digest-matching patch whose last part fails' "$patch_file" 'could not apply'
[[ ! -e $checkout ]]
mv -- "$patch_file-good" "$patch_file"
record_fixture_digest
bash "$block"
[[ $(git -C "$checkout" rev-parse 'HEAD^{tree}') == "$(git -C "$checkout-good" rev-parse 'HEAD^{tree}')" ]]
[[ -z $(find "$B/src" -maxdepth 1 -name '.r1.*' -print -quit) ]]

echo 'R1 source setup checks passed.'
