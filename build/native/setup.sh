#!/bin/bash
# Prepare the kernel build area on the Mac itself (aarch64). Needs no root and installs nothing system-wide.
# usage: build/native/setup.sh [--helpers]      area: ${K114S_BUILD_ROOT:-$HOME/k114s-build}
# --helpers only copies kmake and the other helper scripts from this checkout; do that before every build.
# A step whose result is already there is skipped. docs/kernel-build.md is the recipe that uses the area.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
export B="${K114S_BUILD_ROOT:-$HOME/k114s-build}"
mkdir -p "$B"/{bin,tools,logs,src,build,aura/logo}

install -m644 "$here/env.sh" "$B/env.sh"
for f in kmake fetch-alarm-pkg qemu-system-aarch64 k114s-qemu-smoke k114s-build-stage2; do
  install -m755 "$here/$f" "$B/bin/$f"
done
echo "setup: helpers copied to $B/bin"
[[ ${1:-} != --helpers ]] || exit 0

source "$B/env.sh"
work=$(mktemp -d "$B/tools/.setup.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
get() { # URL SHA256 FILE: FILE appears only once it is complete and correct
  curl -fL --retry 3 -o "$work/download" "$1"
  echo "$2  $work/download" | sha256sum -c --quiet -
  mv -f "$work/download" "$3"
}

# clang, lld and llvm: the official release, not the distribution's newer one
if [[ ! -x $K114S_LLVM/bin/clang ]]; then
  get https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.3/LLVM-23.1.3-Linux-ARM64.tar.zst \
    1154f37ec15b5654fcb8cc3a8a2352a4cc4eef44bdff7ddd47fb10ea85c82f01 "$work/llvm.tar.zst"
  mkdir "$work/llvm"
  zstd -dc --long=31 "$work/llvm.tar.zst" | tar -x -C "$work/llvm" --strip-components 1
  mv -T "$work/llvm" "$K114S_LLVM"
fi

# Rust. The address names the version: the one without a version changes its contents.
if [[ ! -x $CARGO_HOME/bin/rustup ]]; then
  get https://static.rust-lang.org/rustup/archive/1.29.4/aarch64-unknown-linux-gnu/rustup-init \
    62688ed6e38d7331725d3d7d6029811188350be85d74f07f6edf22929a8a9125 "$work/rustup-init"
  chmod +x "$work/rustup-init"
  "$work/rustup-init" -y --no-modify-path --profile minimal --default-toolchain none
fi
rustup toolchain install 1.98.1 --profile minimal --component rust-src,rustfmt

[[ -x $K114S_ALARM/bin/bc && -x $K114S_ALARM/bin/dtc && -x $K114S_ALARM/bin/pahole ]] ||
  fetch-alarm-pkg "$B/tools/alarm" bc dtc pahole
[[ -x $B/tools/qemu/usr/bin/qemu-system-aarch64 ]] ||
  fetch-alarm-pkg "$B/tools/qemu" qemu-system-aarch64 qemu-common capstone rdma-core libslirp vde2 libxdp ndctl libaio

# Kernel source. History from October 2026 is enough for the PKGBUILD's checks and saves gigabytes.
if [[ ! -d $B/src/linux.git ]]; then
  git init -q --bare "$work/linux.git"
  git -C "$work/linux.git" remote add origin https://github.com/aurora-silicon/linux.git
  git -C "$work/linux.git" config user.name k114s-build   # for `git am`
  git -C "$work/linux.git" config user.email build@localhost
  git -C "$work/linux.git" fetch --shallow-since=2026-10-01 origin '+refs/heads/main:refs/remotes/origin/main'
  mv -T "$work/linux.git" "$B/src/linux.git"
fi

# bindgen 0.73.2 with the kernel project's two fixes, built by its own script as of the commit r3s.spk is based on
if [[ ! -x $K114S_BINDGEN ]]; then
  git -C "$B/src/linux.git" archive 44e5d71a3b36945aa0cfe2252f82f8f80db5a9ab tools/aurora-bindgen | tar -x -C "$work"
  rm -rf -- "$B/tools/private-bindgen"
  python3 "$work/tools/aurora-bindgen/build.py" --output-dir "$B/tools/private-bindgen" 2>&1 | tee "$B/logs/private-bindgen.log"
fi

# The Omarchy boot logo, for loader builds (k114s-build-stage2)
while read -r size sha; do
  [[ -s $B/aura/logo/omarchy_$size.bin ]] ||
    get "https://raw.githubusercontent.com/betizzel/omarchy-m5/cfbe533c8b5fadf9600bd0145b56883130f11ce6/installer/recipes/m1n1-aurora-j714s/bootlogo_$size.bin" \
      "$sha" "$B/aura/logo/omarchy_$size.bin"
done <<'LOGOS'
48 6668050653645711ad7523fe2abeb4cbe85a92c875f3eec754b6db23cea2191c
128 b19cb017645c7a9068ea0be9b6bb394131d7ca11b28093cf6caa1ffca74b0a4e
256 9c659b392aacfa31c62c638003d2257abfdbe17919b5c90cde4c4e62f87addab
LOGOS
echo "setup: done: $(clang --version | head -1), $(rustc --version), $("$K114S_BINDGEN" --version), $(dtc --version)"
