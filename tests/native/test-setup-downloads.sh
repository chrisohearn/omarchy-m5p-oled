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
export PATH="$scratch/bin:$PATH"

printf 'LLVM fixture payload\n' > "$scratch/llvm-payload"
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
cat -- "$3"
ZSTD
cat > "$scratch/bin/tar" <<'TAR'
#!/bin/bash
set -euo pipefail
[[ $* == "-x -C $K114S_LLVM --strip-components 1" && -d $K114S_LLVM ]]
cmp -- "$PAYLOAD" -
echo consume >> "$EVENTS"
TAR

printf '#!/bin/bash\necho "clang version 23.1.3 fixture"\n' > "$scratch/bin/clang"
printf '#!/bin/bash\necho "rustc 1.98.1 fixture"\n' > "$scratch/bin/rustc"
printf '#!/bin/bash\nexit 0\n' > "$scratch/bin/rustup"
chmod +x "$scratch/bin/"*

check() {
  local label=$1 expected_status=$2 expected_events=$3 status=0
  : > "$EVENTS"
  bash "$scratch/setup.sh" > "$scratch/output" 2>&1 || status=$?
  if [[ $status != "$expected_status" || $(cat "$EVENTS") != "$expected_events" ]]; then
    cat "$scratch/output" >&2
    printf '%s %s: expected exit %s, got %s. Events:\n' "$asset" "$label" "$expected_status" "$status" >&2
    cat "$EVENTS" >&2
    exit 1
  fi
  # The cache directory contains at most the canonical entry after setup exits.
  local entry
  for entry in "${CACHE%/*}/"*; do
    [[ ! -e $entry || $entry == "$CACHE" ]]
  done
}

export CACHE URL PAYLOAD TRANSFER
for asset in llvm rustup; do
  mkdir -p "$K114S_BUILD_ROOT/pkgcache" "$K114S_LLVM/bin" "$CARGO_HOME/bin"
  case $asset in
    llvm)
      CACHE=$K114S_BUILD_ROOT/pkgcache/LLVM-23.1.3-Linux-ARM64.tar.zst
      URL=https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.3/LLVM-23.1.3-Linux-ARM64.tar.zst
      cp -- "$scratch/bin/rustup" "$CARGO_HOME/bin/rustup"
      ;;
    rustup)
      CACHE=$K114S_BUILD_ROOT/pkgcache/rustup-init
      URL=https://static.rust-lang.org/rustup/dist/aarch64-unknown-linux-gnu/rustup-init
      cp -- "$scratch/bin/clang" "$K114S_LLVM/bin/clang"
      ;;
  esac
  PAYLOAD=$scratch/$asset-payload

  cp -- "$PAYLOAD" "$CACHE"
  TRANSFER=good
  check verified-cache 0 consume
  cmp -- "$PAYLOAD" "$CACHE"

  echo 'old partial download' > "$CACHE"
  TRANSFER=interrupted
  check interrupted-with-old-cache 18 curl
  [[ $(cat "$CACHE") == 'old partial download' ]]
  TRANSFER=good
  check retry-with-old-cache 0 $'curl\nconsume'
  cmp -- "$PAYLOAD" "$CACHE"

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
