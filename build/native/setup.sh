#!/bin/bash
# Set up the native (aarch64, on the K114s itself) kernel build area, user-local, no root.
# usage: build/native/setup.sh            root: ${K114S_BUILD_ROOT:-$HOME/k114s-build}
# Idempotent: a step whose result is already there is verified and skipped. Needs: bash, git,
# curl, bsdtar, zstd, flock, python3, make, gcc (host tools), flex, bison, perl, openssl and libelf
# headers, cpio; all present on the Omarchy image. About 25 GB with one full build.
#
# What it pins (see pins/sources.json for the sources, docs/r3-buildenv.md for why):
#   clang/lld/llvm 23.1.3   official LLVM release (the Arch Linux ARM mirror has 23.1.5 by now)
#   Rust 1.98.1             rustup, minimal profile + rust-src + rustfmt (kernel); 1.89.0 for Aura
#   bindgen 0.73.2          built by the kernel tree's own tools/aurora-bindgen/build.py
#   bc, dtc, pahole         Arch Linux ARM packages, extracted (fetch-alarm-pkg)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../.." && pwd)
export B="${K114S_BUILD_ROOT:-$HOME/k114s-build}"
LLVM_VER=23.1.3
LLVM_SHA256=1154f37ec15b5654fcb8cc3a8a2352a4cc4eef44bdff7ddd47fb10ea85c82f01   # the release asset's digest on GitHub
RUSTUP_INIT_SHA256=9f608c142e0e38a78957d0661ba1dfaf0b6fb37184cfaa4b9a0aa57af6184282  # rustup-init aarch64, as fetched 2026-11-14
KERNEL_PIN=a34d26c255c29bdd5548ace985d0d9c8e083aab1
KERNEL_SINCE=2026-10-01
KERNEL_PRS="1173 1568 1605 1607 1615 1645 1646 1647 1648 1650 1688 1696 1714 1719 1725 1737 1787 1789 1791 1830 1841 1844 1856 1859 1868 1873 1885 1921"
RECIPE_COMMIT=cfbe533c8b5fadf9600bd0145b56883130f11ce6      # betizzel/omarchy-m5, release omarchy-j714s-3
SERIES_SHA256=a3140b092b5d68543bc89d261682f577ef52341499bbe58416a80ae999329230   # linux-j714s-27.2.patch
BASE_TREE=8ab0355a1d01edb824747f38e7c6de44239ad55f           # git tree of pin + series
AURA_PIN=22b71758dfd048f6a874073db55fbe6bd1d17f44
AURA_SERIES_SHA256=37d1231652b96fce4d00fc84452ac74743b69d132bbf80eee9b3699e1fc07c78
say() { echo "setup: $*"; }

sha256_matches() {
  local actual
  actual=$(sha256sum < "$2") && [[ ${actual%% *} == "$1" ]]
}

fetch_toolchain_asset() (
  local destination=$1 url=$2 digest=$3 guidance=$4 staged
  if [[ -f $destination ]] && sha256_matches "$digest" "$destination" 2>/dev/null; then
    return 0
  fi

  # Publish only verified bytes at the cache path, even if a transfer is interrupted.
  staged=$(mktemp "$destination.XXXXXX") || exit $?
  trap 'rm -f -- "$staged" </dev/null' EXIT
  curl -fL --retry 3 -o "$staged" "$url" || exit $?
  if ! sha256_matches "$digest" "$staged"; then
    printf 'setup: SHA-256 mismatch for %s. %s\n' "$destination" "$guidance" >&2
    exit 1
  fi
  mv -fT -- "$staged" "$destination"
)

mkdir -p "$B"/{bin,tools,pkgcache,logs,recipe,src,build,out,aura}

# 0. scripts
install -m644 "$here/env.sh" "$B/env.sh"
install -m644 "$here/../qemu-test-init" "$B/qemu-test-init"
install -m755 "$here/../build-dtb.sh" "$B/bin/build-dtb.sh"
for f in kmake fetch-alarm-pkg qemu-system-aarch64 k114s-qemu-smoke k114s-dtb k114s-build-stage2 k114s-cmp-modules; do install -m755 "$here/$f" "$B/bin/$f"; done
install -m644 "$here/README-build.md" "$B/README-build.md"
source "$B/env.sh"

# 1. LLVM
libclang_is_complete() {
  python3 - "$1" "$2" <<'PY'
import json
import os
import subprocess
import sys

reader, library = sys.argv[1:]
try:
    size = os.path.getsize(library)
    report = subprocess.run(
        [reader, "--elf-output-style=JSON", "--headers", "--dyn-syms", library],
        capture_output=True,
    )
    # LLVM can diagnose malformed ELF even when it exits zero.
    if report.returncode or report.stderr:
        sys.exit(1)
    obj, = json.loads(report.stdout)
    segments = [entry["ProgramHeader"] for entry in obj["ProgramHeaders"]]
    sections = [entry["Section"] for entry in obj["Sections"]]
    symbols = [entry["Symbol"] for entry in obj["DynamicSymbols"]]
    if obj["ElfHeader"]["Type"] != "SharedObject (0x3)" or not sections:
        sys.exit(1)
    if not {"PT_LOAD", "PT_DYNAMIC"} <= {segment["Type"]["Name"] for segment in segments}:
        sys.exit(1)
    # Header tables may precede the bytes they describe. Check those extents too.
    if any(segment["Offset"] + segment["FileSize"] > size for segment in segments):
        sys.exit(1)
    if any(section["Offset"] + section["Size"] > size for section in sections
           if section["Type"]["Name"] not in ("SHT_NULL", "SHT_NOBITS")):
        sys.exit(1)
    if not any(symbol["Name"]["Name"].partition("@")[0] == "clang_createIndex"
               and symbol["Section"]["Value"] != 0 for symbol in symbols):
        sys.exit(1)
except (OSError, ValueError, KeyError, TypeError):
    sys.exit(1)
PY
}

llvm_version() {
  local root tool path clang lld resource library found=0
  root=$(realpath -e -- "$1") || return 1
  # Kbuild's LLVM=1 tools, plus llvm-readobj for module comparison.
  for tool in clang ld.lld clang++ llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readelf llvm-readobj llvm-strip; do
    if ! path=$(realpath -e -- "$root/bin/$tool") ||
      [[ $path != "$root/"* || ! -f $path || ! -x $path ]]; then
      printf 'setup: missing or unusable LLVM tool %s/bin/%s\n' "$1" "$tool" >&2
      return 1
    fi
  done
  if ! clang=$("$root/bin/clang" --version) ||
    ! lld=$("$root/bin/ld.lld" --version) ||
    [[ ${clang%%$'\n'*} != "clang version $LLVM_VER" && $clang != "clang version $LLVM_VER "* ]] ||
    [[ $lld != "LLD $LLVM_VER" && $lld != "LLD $LLVM_VER "* ]]; then
    printf 'setup: expected clang and ld.lld %s in %s\n' "$LLVM_VER" "$1" >&2
    return 1
  fi

  if ! resource=$("$root/bin/clang" -print-resource-dir) ||
    [[ $resource != "$root/"* || ! -f $resource/include/stdarg.h || ! -s $resource/include/stdarg.h ]]; then
    printf 'setup: missing Clang resource headers in %s\n' "$1" >&2
    return 1
  fi
  # Bindgen may prefer a versioned candidate over the unversioned alias.
  for library in "$root"/lib/libclang.so* "$root"/lib/libclang-[0-9]*.so*; do
    [[ -e $library || -L $library ]] || continue
    if ! path=$(realpath -e -- "$library") ||
      [[ $path != "$root/"* || ! -f $path || ! -r $path ]] ||
      ! libclang_is_complete "$root/bin/llvm-readelf" "$path"; then
      printf 'setup: incomplete or unusable libclang at %s\n' "$library" >&2
      return 1
    fi
    found=1
  done
  if (( ! found )); then
    printf 'setup: missing libclang in %s\n' "$1" >&2
    return 1
  fi
  printf '%s\n' "${clang%%$'\n'*}"
}

prepare_llvm() (
  local archive staged backup version
  # Serialize setup runs that share this tools directory through validation and publication.
  flock -x 9
  if [[ -L $K114S_LLVM || ( -e $K114S_LLVM && ! -d $K114S_LLVM ) ]]; then
    printf 'setup: move %s to an unused backup path, then rerun setup.\n' "$K114S_LLVM" >&2
    exit 1
  fi
  if [[ -d $K114S_LLVM ]] && version=$(llvm_version "$K114S_LLVM" 2>/dev/null); then
    say "clang: $version"
    exit 0
  fi

  archive=$B/pkgcache/LLVM-$LLVM_VER-Linux-ARM64.tar.zst
  fetch_toolchain_asset "$archive" "https://github.com/llvm/llvm-project/releases/download/llvmorg-$LLVM_VER/LLVM-$LLVM_VER-Linux-ARM64.tar.zst" \
    "$LLVM_SHA256" 'Check the LLVM release asset against the pinned digest.'
  staged=$(mktemp -d "$K114S_LLVM.stage.XXXXXXXX")
  trap 'rm -r -- "$staged" </dev/null' EXIT
  mkdir "$staged/llvm"
  # bsdtar refuses the long-window zstd frame. Both sides of the pipeline must succeed.
  zstd -dc --long=31 "$archive" | tar -x -C "$staged/llvm" --strip-components 1
  version=$(llvm_version "$staged/llvm")

  # Keep any pre-existing files intact. A failed extraction has not touched this path.
  if [[ -d $K114S_LLVM ]]; then
    backup=$(mktemp -d "$K114S_LLVM.incomplete.XXXXXXXX")
    if ! mv -T -- "$K114S_LLVM" "$backup"; then
      rmdir -- "$backup"
      exit 1
    fi
    say "preserved incomplete LLVM at $backup"
  fi
  mv -nT -- "$staged/llvm" "$K114S_LLVM"
  if [[ -e $staged/llvm ]]; then
    printf 'setup: could not publish LLVM because %s appeared during setup. Rerun setup.\n' "$K114S_LLVM" >&2
    exit 1
  fi
  say "clang: $version"
) 9<"${K114S_LLVM%/*}"
prepare_llvm

# 2. Rust
if [[ ! -x $CARGO_HOME/bin/rustup ]]; then
  r=$B/pkgcache/rustup-init
  fetch_toolchain_asset "$r" https://static.rust-lang.org/rustup/dist/aarch64-unknown-linux-gnu/rustup-init \
    "$RUSTUP_INIT_SHA256" 'Check https://static.rust-lang.org/rustup/dist/aarch64-unknown-linux-gnu/rustup-init.sha256 before updating the pin.'
  chmod +x "$r"; "$r" -y --no-modify-path --profile minimal --default-toolchain none
fi
rustup toolchain install 1.98.1 --profile minimal --component rust-src,rustfmt >/dev/null
rustup default 1.98.1 >/dev/null
say "rustc: $(rustc --version)"

# 3. bc, dtc, pahole
[[ -x $K114S_ALARM/bin/bc && -x $K114S_ALARM/bin/dtc && -x $K114S_ALARM/bin/pahole ]] || fetch-alarm-pkg "$B/tools/alarm" bc dtc pahole
say "dtc: $(dtc --version)  pahole: $(pahole --version)"

# 4. kernel source mirror: integration/aurora since $KERNEL_SINCE and the pull request heads the plan names
if [[ ! -d $B/src/linux.git ]]; then
  git init -q --bare "$B/src/linux.git"
  git -C "$B/src/linux.git" remote add origin https://github.com/aurora-silicon/linux.git
fi
if ! git -C "$B/src/linux.git" cat-file -e "$KERNEL_PIN^{commit}" 2>/dev/null; then
  git -C "$B/src/linux.git" fetch --shallow-since="$KERNEL_SINCE" origin '+refs/heads/integration/aurora:refs/remotes/origin/integration/aurora'
  for n in $KERNEL_PRS; do
    git -C "$B/src/linux.git" fetch -q --shallow-since="$KERNEL_SINCE" origin "+refs/pull/$n/head:refs/remotes/origin/pr/$n" || say "pull request $n not fetched"
  done
fi

# 5. recipe: betizzel/omarchy-m5 at release 3
[[ -d $B/recipe/omarchy-m5/.git ]] || git clone -q https://github.com/betizzel/omarchy-m5.git "$B/recipe/omarchy-m5"
rec=$B/recipe/release3/installer/recipes
if [[ ! -s $rec/linux-aurora-j714s/linux-j714s-27.2.patch ]]; then
  mkdir -p "$B/recipe/release3"
  git -C "$B/recipe/omarchy-m5" archive "$RECIPE_COMMIT" installer/recipes/linux-aurora-j714s installer/recipes/m1n1-aurora-j714s installer/recipes/uboot-aurora patches/j714s-27.2 | tar -x -C "$B/recipe/release3"
fi
echo "$SERIES_SHA256  $rec/linux-aurora-j714s/linux-j714s-27.2.patch" | sha256sum -c --quiet -
echo "$AURA_SERIES_SHA256  $rec/m1n1-aurora-j714s/aura-j714s-27.2.patch" | sha256sum -c --quiet -

# 6. src/base = pin + series (git am keeps each patch's author) + the package's localversion file
if [[ ! -d $B/src/base/.git ]]; then
  git init -q "$B/src/base"; cd "$B/src/base"
  git remote add origin https://github.com/aurora-silicon/linux.git
  git config user.name k114s-build; git config user.email k114s-build@localhost; git config advice.detachedHead false
  git fetch -q --update-shallow "$B/src/linux.git" '+refs/remotes/origin/*:refs/remotes/origin/*'
  git checkout -q -b base "$KERNEL_PIN"
  git am -q "$rec/linux-aurora-j714s/linux-j714s-27.2.patch"
  [[ $(git rev-parse 'HEAD^{tree}') == "$BASE_TREE" ]] || { echo "src/base is not pin + series" >&2; exit 1; }
  echo "-17.v272-4" > localversion.10-pkgrel
  git add localversion.10-pkgrel
  git commit -q -m "k114s-build: localversion.10-pkgrel (-17.v272-4), as betizzel's PKGBUILD prepare() writes it"
fi
[[ $(git -C "$B/src/base" rev-parse 'base~1^{tree}') == "$BASE_TREE" ]] || { echo "src/base: branch base is not pin + series + localversion" >&2; exit 1; }
say "src/base: $(git -C "$B/src/base" log --oneline -1 base)"

# 7. bindgen 0.73.2, the kernel tree's own recipe (pinned source, two patches, compile tests)
if [[ ! -x $K114S_BINDGEN ]]; then
  ( cd "$B/src/base" && python3 tools/aurora-bindgen/build.py --output-dir "$B/tools/private-bindgen" ) > "$B/logs/private-bindgen.log" 2>&1
fi
say "bindgen: $("$K114S_BINDGEN" --version)"

# 8. src/r1 = base + pull request 1568 as the running kernel has it (patch, not git am: one hunk needs fuzz)
r1_recovery() {
  printf 'setup: %s is not the expected clean, complete checkout.\n' "$1" >&2
  echo 'setup: move it to an unused backup path, then rerun setup.' >&2
  exit 1
}

r1_patch_recovery() {
  printf 'setup: could not apply %s to the pinned base. Check the patch, then rerun setup.\n' "$1" >&2
  exit 1
}

prepare_r1() (
  local base=$B/src/base checkout=$B/src/r1
  local patch_source=$repo/patches/linux/pr1568.patch manifest=$repo/releases/r1/SHA256SUMS
  local scratch patch_file patch_digest base_objects base_tree expected_tree
  local -a expected_git patch_paths

  scratch=$(mktemp -d "$B/src/.r1.XXXXXXXX")
  trap 'rm -r -- "$scratch" </dev/null' EXIT
  # Replay the same bytes that pass the published release checksum.
  patch_file=$scratch/pr1568.patch
  if ! patch_digest=$(awk '$2 == "./src/pr1568.patch" { print $1 }' "$manifest") ||
    [[ ! $patch_digest =~ ^[0-9a-f]{64}$ ]] ||
    ! cp -- "$patch_source" "$patch_file" ||
    [[ $(sha256sum < "$patch_file") != "$patch_digest  -" ]]; then
    printf 'setup: %s failed the SHA-256 check from %s. Restore the release sources, then rerun setup.\n' \
      "$patch_source" "$manifest" >&2
    exit 1
  fi

  mkdir "$scratch/files"
  git init -q --bare --object-format=sha1 "$scratch/expected.git"
  base_objects=$(git -C "$base" rev-parse --path-format=absolute --git-path objects)
  printf '%s\n' "$base_objects" > "$scratch/expected.git/objects/info/alternates"
  expected_git=(git -C "$scratch/files" --git-dir="$scratch/expected.git" --work-tree=.)

  # Keep the full pin in the scratch index and materialize only the patch inputs.
  "${expected_git[@]}" read-tree "$BASE_TREE"
  printf '%s\n' '-17.v272-4' > "$scratch/files/localversion.10-pkgrel"
  "${expected_git[@]}" add -- localversion.10-pkgrel
  base_tree=$("${expected_git[@]}" write-tree)
  [[ $(git -C "$base" rev-parse --verify 'refs/heads/base^{tree}') == "$base_tree" ]] ||
    r1_recovery "$base"

  # numstat lists paths without applying hunks. A file can occur in several parts.
  "${expected_git[@]}" apply --numstat -z "$patch_file" | cut -z -f3- | sort -zu > "$scratch/paths" ||
    r1_patch_recovery "$patch_source"
  mapfile -d '' -t patch_paths < "$scratch/paths"
  "${expected_git[@]}" checkout-index -- "${patch_paths[@]}" || r1_patch_recovery "$patch_source"
  if ! patch -d "$scratch/files" --batch -Np1 --no-backup-if-mismatch < "$patch_file" > "$scratch/patch.log"; then
    cat "$scratch/patch.log" >&2
    r1_patch_recovery "$patch_source"
  fi
  "${expected_git[@]}" add -- "${patch_paths[@]}"
  expected_tree=$("${expected_git[@]}" write-tree)

  r1_is_materialized() {
    local path=$1 entry tracked_path
    while IFS= read -r -d '' entry; do
      # Skip-worktree and assume-unchanged entries can hide changes from status.
      [[ $entry == 'H '* ]] || return 1
      tracked_path=$path/${entry:2}
      [[ -e $tracked_path || -L $tracked_path ]] || return 1
    done < "$scratch/index-paths"
  }

  r1_matches() {
    local path=$1 status
    local -a git_at=(git --no-optional-locks -C "$path" -c core.fsmonitor=false)
    [[ ! -L $path && -d $path/.git ]] &&
      [[ $("${git_at[@]}" rev-parse --show-toplevel) == "$(cd "$path" && pwd -P)" ]] &&
      [[ $("${git_at[@]}" symbolic-ref -q HEAD) == refs/heads/r1 ]] &&
      [[ $("${git_at[@]}" rev-parse --verify 'refs/heads/r1^1^{tree}') == "$base_tree" ]] &&
      [[ $("${git_at[@]}" rev-parse --verify 'refs/heads/r1^{tree}') == "$expected_tree" ]] &&
      "${git_at[@]}" ls-files -v -z > "$scratch/index-paths" &&
      r1_is_materialized "$path" &&
      status=$("${git_at[@]}" status --porcelain --untracked-files=all --ignored=matching) &&
      [[ -z $status ]]
  }

  if [[ -e $checkout || -L $checkout ]]; then
    r1_matches "$checkout" || r1_recovery "$checkout"
  else
    # Copy the Git history and refs, then check out from the verified base commit.
    mkdir "$scratch/checkout"
    cp -a --reflink=auto "$base/.git" "$scratch/checkout/.git"
    (
      cd "$scratch/checkout"
      export GIT_WORK_TREE=$PWD
      git checkout -fq -b r1 refs/heads/base
      patch --batch -Np1 --no-backup-if-mismatch < "$patch_file"
      git add -- "${patch_paths[@]}"
      git commit -q --author='Joshua Warren <816217+joshuaswarren@users.noreply.github.com>' \
        -m 'HID: K114c/K114s trackpad: aurora-silicon/linux pull request 1568 (4 patches, one commit)' \
        -m 'Applied with patch -Np1 from patches/linux/pr1568.patch, as the running K114S-R1 kernel was built. Source: https://github.com/aurora-silicon/linux/pull/1568 head 1e065585d3da, GPL-2.0.'
    )
    if ! r1_matches "$scratch/checkout"; then
      echo 'setup: the new src/r1 did not match the expected tree. Check src/base and the patch, then rerun setup.' >&2
      exit 1
    fi
    mv -nT -- "$scratch/checkout" "$checkout"
    [[ ! -e $scratch/checkout ]] || r1_recovery "$checkout"
  fi
  say "src/r1: $(git -C "$checkout" log --oneline -1 refs/heads/r1)"
)
prepare_r1

# 9. Aura (Stage 2 source) = pin + betizzel's 7 patches
aura_tree_pin=$here/aura-base-tree
if ! AURA_BASE_TREE=$(cat -- "$aura_tree_pin" 2>/dev/null) || [[ ! $AURA_BASE_TREE =~ ^[0-9a-f]{40}$ ]]; then
  printf 'setup: restore the Aura base tree pin at %s from the source checkout, then rerun setup.\n' "$aura_tree_pin" >&2
  exit 1
fi
aura_base_recovery() {
  printf 'setup: could not prepare the pinned Aura base tree at %s/aura/base.\n' "$B" >&2
  echo 'setup: if that path exists, move it to an unused backup path, then rerun setup.' >&2
  exit 1
}
if [[ ! -d $B/aura/base/.git ]]; then
  git clone -q https://github.com/aurora-silicon/aura.git "$B/aura/base" || aura_base_recovery
  cd "$B/aura/base"
  git config user.name k114s-build; git config user.email k114s-build@localhost
  git checkout -q -b base "$AURA_PIN" || aura_base_recovery
  git am -q "$rec/m1n1-aurora-j714s/aura-j714s-27.2.patch" || aura_base_recovery
fi
[[ $(git -C "$B/aura/base" rev-parse --verify 'refs/heads/base^{tree}' 2>/dev/null) == "$AURA_BASE_TREE" ]] || aura_base_recovery
install -m644 "$aura_tree_pin" "$B/bin/aura-base-tree"
say "aura/base: $(git -C "$B/aura/base" log --oneline -1 refs/heads/base)"
cat <<MSG
setup: done. Not done by this script (commands as run on 2026-11-14, see docs/r3-buildenv.md):
  QEMU:      fetch-alarm-pkg \$B/tools/qemu qemu-system-aarch64 qemu-common capstone rdma-core libslirp vde2 libxdp ndctl libaio
  baseline:  cd \$B/src/r1 && mkdir -p \$B/build/r1 && zcat /proc/config.gz > \$B/recipe/running-K114S-R1.config \\
             && cp \$B/recipe/running-K114S-R1.config \$B/build/r1/.config && export K114S_LABEL=K114S-R1-NATIVE \\
             && kmake O=\$B/build/r1 olddefconfig && kmake O=\$B/build/r1 Image modules dtbs
  prebuilt:  cp -a --reflink=auto \$B/src/r1 \$B/src/r1-built && cd \$B/src/r1-built && echo /out/ >> .git/info/exclude \\
             && mkdir out && cp \$B/recipe/running-K114S-R1.config out/.config && kmake O=out olddefconfig \\
             && kmake O=out Image modules dtbs
Then read $B/README-build.md.
MSG
