#!/bin/bash
# Exercise setup's LLVM and Rust sections with local payloads and fake installers.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -r -- "$scratch" </dev/null' EXIT

export K114S_BUILD_ROOT="$scratch/build cache"
export K114S_LLVM="$K114S_BUILD_ROOT/tools/llvm-23.1.3" CARGO_HOME="$K114S_BUILD_ROOT/cargo"
export EVENTS="$scratch/events"
mkdir -p "$scratch/bin"
export PATH="$K114S_LLVM/bin:$scratch/bin:$PATH"

# Put clang first so a truncated tar stream can leave an executable behind.
llvm_fixture=$scratch/llvm-fixture
mkdir -p "$llvm_fixture"/{bin,lib/clang/23/include}
cat > "$llvm_fixture/bin/clang" <<'CLANG'
#!/bin/bash
case "$1" in
  --version) echo "clang version 23.1.3 fixture" ;;
  -print-resource-dir) echo "${0%/bin/clang}/lib/clang/23" ;;
  *) exit 1 ;;
esac
CLANG
printf '#!/bin/bash\necho "LLD 23.1.3 (compatible with GNU linkers)"\n' > "$llvm_fixture/bin/lld"
ln -s clang "$llvm_fixture/bin/clang++"
ln -s lld "$llvm_fixture/bin/ld.lld"
for tool in llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readobj llvm-strip; do
  printf '#!/bin/bash\nexit 0\n' > "$llvm_fixture/bin/$tool"
done
export FIXTURE_READELF
FIXTURE_READELF=$(command -v llvm-readelf)
cat > "$llvm_fixture/bin/llvm-readelf" <<'READELF'
#!/bin/bash
exec "$FIXTURE_READELF" "$@"
READELF
chmod +x "$llvm_fixture/bin/"*
echo fixture > "$llvm_fixture/lib/clang/23/include/stdarg.h"
printf 'int clang_createIndex(void) { return 0; }\n' |
  gcc -shared -fPIC -x c -o "$llvm_fixture/lib/libclang.so.23" -
ln -s libclang.so.23 "$llvm_fixture/lib/libclang.so"
# Keep the shared object last so the legacy extraction can fail after all other entries.
tar -cf "$scratch/llvm-payload" -C "$scratch" llvm-fixture/bin/clang \
  llvm-fixture/lib/clang/23/include/stdarg.h llvm-fixture/bin llvm-fixture/lib/clang \
  llvm-fixture/lib/libclang.so llvm-fixture/lib/libclang.so.23
tar -cf "$scratch/llvm-without-linker" --exclude=llvm-fixture/bin/ld.lld -C "$scratch" llvm-fixture
export INCOMPLETE_ARCHIVE="$scratch/llvm-without-linker"
export EXTRACTION=good
cat > "$scratch/rustup-payload" <<'RUSTUP_INIT'
#!/bin/bash
set -euo pipefail
[[ $* == '-y --no-modify-path --profile minimal --default-toolchain none' ]]
echo consume >> "$EVENTS"
RUSTUP_INIT
llvm_sum=$(sha256sum < "$scratch/llvm-payload")
rustup_sum=$(sha256sum < "$scratch/rustup-payload")

# Use the actual toolchain sections with fixture digests. Skip the unrelated setup steps.
awk -v llvm="${llvm_sum%% *}" -v rustup="${rustup_sum%% *}" '
  /^LLVM_SHA256=/ { print "LLVM_SHA256=" llvm; next }
  /^RUSTUP_INIT_SHA256=/ { print "RUSTUP_INIT_SHA256=" rustup; next }
  /^mkdir -p "\$B"\// { skip = 1 }
  /^# 1\. LLVM$/ { skip = 0; found_llvm = 1 }
  /^# 2\. Rust$/ { found_rust = 1 }
  /^# 3\. / { finished = 1; exit }
  !skip { print }
  END { if (!(found_llvm && found_rust && finished)) exit 1 }
' "$repo/build/native/setup.sh" > "$scratch/setup.sh"

cat > "$scratch/bin/curl" <<'CURL'
#!/bin/bash
set -euo pipefail
[[ $# == 6 && $1 == -fL && $2 == --retry && $3 == 3 && $4 == -o && $6 == "$URL" ]]
echo curl >> "$EVENTS"
[[ $5 != "$CACHE" && ${5%/*} == "${CACHE%/*}" ]]
case $TRANSFER in
  good) cp -- "$PAYLOAD" "$5" ;;
  interrupted) head -c 4 "$PAYLOAD" > "$5"; exit 18 ;;
  wrong) echo 'wrong download' > "$5" ;;
esac
CURL

cat > "$scratch/bin/zstd" <<'ZSTD'
#!/bin/bash
set -euo pipefail
[[ $# == 3 && $1 == -dc && $2 == --long=31 && $3 == "$CACHE" ]]
cmp -- "$PAYLOAD" "$3"
echo consume >> "$EVENTS"
case $EXTRACTION in
  good) cat -- "$3" ;;
  interrupted) head -c 1536 "$3" ;;
  decoder-error) cat -- "$3"; exit 1 ;;
  missing-linker) cat -- "$INCOMPLETE_ARCHIVE" ;;
esac
ZSTD

printf '#!/bin/bash\necho "clang version 23.1.3 fixture"\n' > "$scratch/bin/clang"
printf '#!/bin/bash\necho "host linker fixture"\n' > "$scratch/bin/ld.lld"
printf '#!/bin/bash\necho "rustc 1.98.1 fixture"\n' > "$scratch/bin/rustc"
cat > "$scratch/bin/rustup" <<'RUSTUP'
#!/bin/bash
if [[ $1 == toolchain ]]; then echo rust-started >> "$EVENTS"; fi
RUSTUP
chmod +x "$scratch/bin/"*

check() {
  local label=$1 expected_status=$2 expected_events=$3 status=0
  if [[ $expected_status == 0 ]]; then
    expected_events=${expected_events:+$expected_events$'\n'}rust-started
  fi
  : > "$EVENTS"
  bash "$scratch/setup.sh" > "$scratch/output" 2>&1 || status=$?
  if [[ $status != "$expected_status" || $(cat "$EVENTS") != "$expected_events" ]]; then
    cat "$scratch/output" >&2
    printf '%s %s: expected exit %s, got %s. Events:\n' "$asset" "$label" "$expected_status" "$status" >&2
    cat "$EVENTS" >&2
    exit 1
  fi
  printf '%s %s: exit %s\n' "$asset" "$label" "$status"
  # The cache directory contains at most the canonical entry after setup exits.
  local entry
  for entry in "${CACHE%/*}/"*; do
    [[ ! -e $entry || $entry == "$CACHE" ]]
  done
}

export CACHE URL PAYLOAD TRANSFER
asset=llvm
CACHE=$K114S_BUILD_ROOT/pkgcache/LLVM-23.1.3-Linux-ARM64.tar.zst
URL=https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.3/LLVM-23.1.3-Linux-ARM64.tar.zst
PAYLOAD=$scratch/llvm-payload
TRANSFER=good
mkdir -p "$K114S_BUILD_ROOT"/{tools,pkgcache} "$CARGO_HOME/bin"
cp -- "$scratch/bin/rustup" "$CARGO_HOME/bin/rustup"
cp -- "$PAYLOAD" "$CACHE"

EXTRACTION=interrupted
check interrupted-extraction 2 consume
grep -F 'Unexpected EOF' "$scratch/output"
[[ ! -e $K114S_LLVM && $(ld.lld --version) == 'host linker fixture' ]]
cmp -- "$PAYLOAD" "$CACHE"

EXTRACTION=decoder-error
check decoder-error-after-complete-tar 1 consume
[[ ! -e $K114S_LLVM ]]
cmp -- "$PAYLOAD" "$CACHE"

# A legacy partial tree can contain working clang and unrelated local files.
mkdir -p "$K114S_LLVM/bin"
cp -- "$llvm_fixture/bin/clang" "$K114S_LLVM/bin/"
echo preserved > "$K114S_LLVM/local-notes"
[[ ! -e $K114S_LLVM/bin/ld.lld && $(ld.lld --version) == 'host linker fixture' ]]
EXTRACTION=missing-linker
check successful-tar-without-linker 1 consume
[[ $(cat "$K114S_LLVM/local-notes") == preserved && ! -e $K114S_LLVM/bin/ld.lld ]]
[[ $(cat "$scratch/output") == *'ld.lld'* ]]
cmp -- "$PAYLOAD" "$CACHE"

EXTRACTION=good
check retry-extraction 0 consume
[[ $(ld.lld --version) == 'LLD 23.1.3 (compatible with GNU linkers)' ]]
cmp -- "$PAYLOAD" "$CACHE"
backups=("$K114S_LLVM".incomplete.*)
[[ ${#backups[@]} == 1 && $(cat "${backups[0]}/local-notes") == preserved ]]
[[ ! -e "${backups[0]}/bin/ld.lld" && ! -e $K114S_LLVM/local-notes ]]
shopt -s nullglob
stages=("$K114S_LLVM".stage.*)
[[ ${#stages[@]} == 0 ]]
shopt -u nullglob

# An existing supported tree works with no archive and no transfer.
rm -- "$CACHE" </dev/null
check installed-tree-without-cache 0 ''
[[ ! -e $CACHE ]]

# Reuse a complete pre-staging installation without a cached archive.
mv -- "$K114S_LLVM" "$K114S_LLVM.healthy"
cp -a -- "$llvm_fixture" "$K114S_LLVM"
check healthy-legacy-without-cache 0 ''
[[ ! -e $CACHE ]]
mv -- "$K114S_LLVM" "$K114S_LLVM.legacy"

# Reproduce an old setup that extracted directly to the install path and failed mid-library.
mkdir "$K114S_LLVM"
cp -- "$PAYLOAD" "$CACHE"
library_prefix=$(tar --block-number -tf "$CACHE" |
  awk '$3 == "llvm-fixture/lib/libclang.so.23" { print ($2 + 2) * 512 }')
tar_status=0
head -c "$library_prefix" "$CACHE" |
  tar -x -C "$K114S_LLVM" --strip-components 1 2> "$scratch/legacy-tar" || tar_status=$?
[[ $tar_status == 2 ]]
grep -F 'Unexpected EOF' "$scratch/legacy-tar"
[[ -x $K114S_LLVM/bin/ld.lld && -s $K114S_LLVM/lib/clang/23/include/stdarg.h ]]
printf 'Legacy tar left %s bytes in libclang.so\n' "$(stat -Lc %s "$K114S_LLVM/lib/libclang.so")"
[[ $(stat -Lc %s "$K114S_LLVM/lib/libclang.so") == 512 ]]
echo preserved > "$K114S_LLVM/legacy-notes"
check retry-truncated-legacy-library 0 consume
cmp -- "$llvm_fixture/lib/libclang.so.23" "$K114S_LLVM/lib/libclang.so"
cmp -- "$PAYLOAD" "$CACHE"
for backup in "$K114S_LLVM".incomplete.*; do
  if [[ -f $backup/legacy-notes ]]; then
    [[ $(cat "$backup/legacy-notes") == preserved && $(stat -Lc %s "$backup/lib/libclang.so") == 512 ]]
    break
  fi
done
[[ -f $backup/legacy-notes ]]

# A higher-version truncated sibling may be selected by bindgen even when a valid alias exists.
head -c 512 "$llvm_fixture/lib/libclang.so.23" > "$K114S_LLVM/lib/libclang.so.99"
check retry-truncated-versioned-sibling 0 consume
[[ ! -e $K114S_LLVM/lib/libclang.so.99 ]]

# Leave an unexpected symlink and its target alone, even with a verified archive.
mv -- "$K114S_LLVM" "$K114S_LLVM.other"
ln -s "${K114S_LLVM##*/}.other" "$K114S_LLVM"
cp -- "$PAYLOAD" "$CACHE"
check symlink-at-install-path 1 ''
[[ -L $K114S_LLVM && -x $K114S_LLVM.other/bin/ld.lld ]]
[[ $(cat "$scratch/output") == *'unused backup path'* ]]
echo 'LLVM extraction failure, linker checks, preserved legacy tree, retry and reuse checks passed.'
rm -r -- "$K114S_BUILD_ROOT" </dev/null

reset_llvm() {
  if [[ $asset == llvm && -d $K114S_LLVM ]]; then
    rm -r -- "$K114S_LLVM" </dev/null
  fi
}

for asset in llvm rustup; do
  mkdir -p "$K114S_BUILD_ROOT"/{pkgcache,tools} "$CARGO_HOME/bin"
  case $asset in
    llvm)
      CACHE=$K114S_BUILD_ROOT/pkgcache/LLVM-23.1.3-Linux-ARM64.tar.zst
      URL=https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.3/LLVM-23.1.3-Linux-ARM64.tar.zst
      cp -- "$scratch/bin/rustup" "$CARGO_HOME/bin/rustup"
      ;;
    rustup)
      CACHE=$K114S_BUILD_ROOT/pkgcache/rustup-init
      URL=https://static.rust-lang.org/rustup/dist/aarch64-unknown-linux-gnu/rustup-init
      cp -a -- "$llvm_fixture" "$K114S_LLVM"
      ;;
  esac
  PAYLOAD=$scratch/$asset-payload

  cp -- "$PAYLOAD" "$CACHE"
  TRANSFER=good
  check verified-cache 0 consume
  cmp -- "$PAYLOAD" "$CACHE"

  reset_llvm
  echo 'old partial download' > "$CACHE"
  TRANSFER=interrupted
  check interrupted-with-old-cache 18 curl
  [[ $(cat "$CACHE") == 'old partial download' ]]
  TRANSFER=good
  check retry-with-old-cache 0 $'curl\nconsume'
  cmp -- "$PAYLOAD" "$CACHE"

  reset_llvm
  rm -- "$CACHE" </dev/null
  TRANSFER=interrupted
  check interrupted-with-empty-cache 18 curl
  [[ ! -e $CACHE ]]
  TRANSFER=wrong
  check wrong-digest 1 curl
  [[ ! -e $CACHE ]]
  [[ $(cat "$scratch/output") == *'SHA-256 mismatch'* ]]
  TRANSFER=good
  check retry-with-empty-cache 0 $'curl\nconsume'
  cmp -- "$PAYLOAD" "$CACHE"

  printf '%s download cache checks passed.\n' "$asset"
  rm -r -- "$K114S_BUILD_ROOT" </dev/null
done
