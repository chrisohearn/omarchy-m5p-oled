# Building a K114s kernel

The Mac builds its own kernels: upstream [aurora-silicon/linux](https://github.com/aurora-silicon/linux) plus one patch
that keeps the boot flash closed. This page goes from an empty folder to a tested package for the Backup slot. What is
installed now, and what earlier kernels taught, is in [kernel.md](kernel.md).

Everything happens in `~/k114s-build` on the Mac, called `$B` below (another place: set `K114S_BUILD_ROOT`). No step needs
root, and none changes the system. Never build r3t.spk, r3u.spk or r3v.spk again: the first two
reset the Mac in use, the third locked it.

## Once: the build area

    build/native/setup.sh

It downloads the tools into `$B`: clang and lld 23.1.3, Rust 1.98.1, bc, dtc, pahole, QEMU and the kernel's history since
October 2026. Then it builds bindgen 0.73.2 with the kernel project's own script. The compiler versions are fixed, because
the distribution's change with every update. Run it again at any time; it skips what is there.

## Every kernel

Work from a fresh checkout of this repository. `r3x.spk` and `36` stand for the next free name and number; the last ones
used are in the [history](kernel.md#history) (r3w.spk was 35).

    repo=$PWD name=r3x.spk number=36
    build/native/setup.sh --helpers            # an old copy of the helpers may miss a newer check
    source ~/k114s-build/env.sh
    src=$B/src/$name out=$B/build/$name

**1. Source.** A new kernel starts from upstream's newest `main`. To rebuild an installed one, take its `commit` from
[pins/sources.json](../pins/sources.json) instead.

    git -C $B/src/linux.git fetch origin '+refs/heads/main:refs/remotes/origin/main'
    base=$(git -C $B/src/linux.git rev-parse origin/main)
    git -C $B/src/linux.git worktree add --detach $src $base
    git -C $src am "$repo"/patches/linux/0001-K114s-keep-the-boot-NOR-write-gates.patch
    printf %s "-17.v272-$number-k114s-${name//./-}" > $src/localversion.10-pkgrel
    bash "$repo"/tests/test-live-dtb.sh $src   # the device tree still describes this Mac

If the patch no longer applies, stop and look at what upstream changed there. It must keep the flash out of the device tree,
the write list without this Mac's chip, and the driver read-only; `python3 $src/tools/asahi/qspi-nvram-tests.py` tests that.

**2. Configuration.** Start from the running kernel's, or from `config-*` in `/usr/share/linux-k114s*/`.

    mkdir -p $out && zcat /proc/config.gz > $out/.config
    cd $src && kmake O=$out olddefconfig
    diff <(zcat /proc/config.gz) $out/.config  # what upstream added or dropped
    python3 "$repo"/build/validate-config.py $out/.config

`olddefconfig` never complains, so read the `diff`. The last command must say `passed`; it checks the list in
[k114s.config](../patches/linux/config/k114s.config), which also gives the reasons.

**3. Build and try it in an emulator.** About ten minutes. The first command must print
`7.4.0-17.v272-36-k114s-r3x-spk-ARCH`, the name the Mac will show in `uname -r`.

    kmake -s O=$out kernelrelease
    K114S_LABEL=K114S-R3X kmake O=$out -j16 Image modules dtbs > $B/logs/$name.log 2>&1
    k114s-qemu-smoke shell $out

The last command must say `PASS`. It shows that the kernel starts and runs programs, nothing about the Mac's own hardware.

**4. Package.** Add the kernel to [PKGBUILD](../packaging/linux-k114s/PKGBUILD) and
[check-package.sh](../packaging/linux-k114s/check-package.sh) the way `r3v.spk` is there: name, number, Linux version
(`_base`), `$base`, and the source tree that `git -C $src rev-parse 'HEAD^{tree}'` prints. Then make one package for each of the two slots:

    cd "$repo"/packaging/linux-k114s
    for slot in $name $name-main; do
      K114S_CAND=$slot BUILDDIR=$B/out/$name/work PKGDEST=$B/out/$name makepkg -f --nodeps --skipinteg
    done

`linux-k114s` comes from `$name`, `linux-k114s-r3b` from `$name-main`. makepkg stops if the source, the configuration or the
device tree breaks a rule for this Mac: boot flash closed, speakers only behind the v2 protection, camera and microphone
indicators there, deep sleep off. Such a stop is a finding. Do not work around it.

**5. Check the package** against each installed kernel that will stay installed beside it:

    ./check-package.sh $B/out/$name/linux-k114s-7.4.0.$name-1-aarch64.pkg.tar.xz linux-aurora
    ./check-package.sh $B/out/$name/linux-k114s-7.4.0.$name-1-aarch64.pkg.tar.xz linux-k114s-r3b

Both must end with `all passed`.

**6. Try it on Backup only.** [nightly-rollout.md](nightly-rollout.md#steps) has the rollback kit, the one-time boot and the
checks. Install only the package for the slot that is Backup now. The kernel becomes Main only after real use there, and
only the owner decides that.

An old build goes away with `git -C $B/src/linux.git worktree remove --force $B/src/NAME` and `rm -r $B/build/NAME`.

## Traps

- **Do not build a single module** (`kmake ... hid-magicmouse.ko`). It cuts `modules.order` down to one line, and later
  builds fail. Repair: `rm $out/modules.order && kmake O=$out modules`. A single object file (`.o`) is fine.
- **Never mix modules of two builds.** The kernel does not check whether a module fits, only the release name. A module
  of another build loads and then reads the wrong memory. So install whole packages, and give every build its own number.
- **Do not publish what you build.** Rust writes the path of the build area, with the user name, into kernel and modules.
- Changing the release name or the configuration rebuilds a lot; changing only `K114S_LABEL` links again.

## The device tree and the loader

The Mac starts with the tree inside Stage 2, not with the one in the kernel package. The tree in use came from the package
of an earlier kernel (`device_tree` in [pins/sources.json](../pins/sources.json)). A new one is only needed when a kernel
needs something the old one lacks. To see what a new kernel's tree would change:

    build/build-dtb.sh $src t6050-k114s $B/out/dtb                       # the tree alone, without a kernel build
    python3 tests/dtb-node-diff.py OLD.dtb $B/out/dtb/t6050-k114s.dtb

`build/make-stage2.sh` joins loader, tree and U-Boot into a file to try once
([k114s-boot.md](k114s-boot.md#try-a-stage-2-once)). The loader comes from the signed `aura` package. Only to test an
upstream loader change, check out its source as `$B/aura/NAME` and run `k114s-build-stage2 NAME`. Stage 1 is never built.
