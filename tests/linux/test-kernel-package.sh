#!/bin/bash
# Packs a small fake kernel build with the real PKGBUILD and checks the result with check-package.sh:
# good builds pass in both slots, and every broken build or package below is refused.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
recipe=$repo/packaging/linux-k114s
w=$(mktemp -d) || exit 1
trap 'rm -rf -- "$w"' EXIT
failures=0
bad() { printf 'FAIL %s\n' "$*"; [[ ! -s $w/log ]] || sed 's/^/  | /' "$w/log"; failures=$((failures + 1)); }

# The two installed kernels and the Linux 7.4.0 one after them: name, Linux version, build number, upstream commit, source
# tree with this repository's patch.
declare -A linux=([r3r.spk]=7.3.0 [r3s.spk]=7.3.0 [r3v.spk]=7.4.0)
declare -A number=([r3r.spk]=30 [r3s.spk]=31 [r3v.spk]=34)
declare -A base=([r3r.spk]=83a914b881b8eeebb464d0ae30cf2f1c600230af [r3s.spk]=44e5d71a3b36945aa0cfe2252f82f8f80db5a9ab
  [r3v.spk]=7fae326c912dea1899f8b1e8750589d71531f748)
declare -A tree=([r3r.spk]=676f4ad31391c70bfc1184e7046a926f196dea98 [r3s.spk]=356aa48574941e9dc88a0448a72b3a41cf744943
  [r3v.spk]=f76f3b1842d026a5c25e6dea4fec14191f228b9b)
release_of() { printf '%s-17.v272-%s-k114s-%s-ARCH' "${linux[$1]}" "${number[$1]}" "${1//./-}"; }

mkdir -p "$w"/{bin,good/src,good/out,mods}
# No other kernel is installed as far as the checks can see.
printf '#!/bin/sh\nexit 1\n' > "$w/bin/pacman"
# git answers for a tree whose history holds the pinned commit, the headset and speaker work, and nothing else.
cat > "$w/bin/git" <<'SH'
#!/bin/bash
shift 2                               # -C TREE
[[ -z ${GIT_DIRTY:-} || $* != "$GIT_DIRTY"* ]] || exit 1
case $1 in
  rev-parse) echo "$GIT_TREE" ;;
  merge-base) [[ " $GIT_BASE 625fd0f156875e90ad8561c5dc5ae1b4e17cd5e7 0042866636a609694ab0f99b433711b0a12baedc \
    f9d2ffb403465a9a3c15851cec8b1ada1f697bce \
    aba54ff3b95bf9ba5db0fe87b130eb065024fce8 " == *" $3 "* ]] ;;
  diff) [[ $3 == HEAD || $3 == "$GIT_BASE" ]] ;;
  *) exit 2 ;;
esac
SH
cat > "$w/bin/kmake" <<'SH'
#!/bin/bash
for a; do case $a in O=*) out=${a#O=} ;; INSTALL_MOD_PATH=*) to=${a#*=} ;; esac; done
cp -r "$out/modules/." "$to/lib/modules/$(<"$out/include/config/kernel.release")"
SH
chmod +x "$w/bin/"*

# The fake kernel source: only the lines the recipe looks for.
cd "$w/good/src"
put() { mkdir -p "$(dirname "$1")"; cat > "$1"; }
put drivers/spi/spi-apple-qspi.c <<< 'static bool read_only = true;'
put drivers/spi/spi-apple-qspi-policy.h <<< '#define APPLE_QSPI_JEDEC_GD25UF16E	{ 0xc8, 0x83, 0x15 }'
put arch/arm64/boot/dts/apple/t6050-k114s.dts <<'DTS'
#include "t6050-isp.dtsi"
#include "t6050-g17s-gpu-opp.dtsi"
	/delete-property/ nvram;
	/delete-node/ flash@0;
	apple,min-brightness = <10>;
DTS
put arch/arm64/boot/dts/apple/t6050-isp.dtsi <<< '	apple,camera-indicator = <&dcp>;'
put sound/soc/apple/macaudio.c <<'C'
static struct macaudio_platform_cfg macaudio_other_cfg = {
	.spk_v2_only = true,
};
static struct macaudio_platform_cfg macaudio_j716_cfg = {
	.enable_speakers = true,
	.spk_v2_only = true,
};
	{ .compatible = "apple,k114-macaudio", .data = &macaudio_j716_cfg },
C
put sound/soc/apple/aop_audio.rs <<< 'apple_aop_hpai_indicator_set'
put sound/soc/apple/aop_mic.rs <<< 'Apple{}Mic'
put drivers/media/platform/apple/isp/isp-drv.c <<< 'apple,camera-indicator'
put drivers/media/platform/apple/isp/isp-cam.c <<< 'ISP_IMX958_2226_01'
put drivers/gpu/drm/apple/dcp-indicator.c <<< 'apple,camera-indicator-surface'
put drivers/gpu/drm/apple/dcp.c <<'C'
no firmware stop for a deep sleep: refusing it
dcp_v27_sleep_selected
panel peak luminance %u nits (ADT)
C

# The fake build output, without what differs per kernel.
cd "$w/good/out"
apple=arch/arm64/boot/dts/apple
mkdir -p "$apple" include/config modules/kernel
while read -r dtb; do echo fixture > "$apple/$dtb"; done < "$recipe/dtbs.list"
board() { # build the K114s device tree with extra properties in its dcp, isp and soc nodes
  dtc -q -I dts -O dtb -o "$apple/t6050-k114s.dtb" - <<DTS
/dts-v1/;
/ {
	compatible = "apple,k114s";
	aliases { isp = &isp; dcp = &dcp; };
	${4-opp-table-gpu { \};}
	soc { dcp: dcp@1 { $1 }; isp: isp@2 { apple,camera-indicator = <${2:-&dcp}>; }; $3 };
};
DTS
}
board '' '' ''
sed '/^CONFIG_/!{/^# CONFIG_.* is not set$/!d}' "$repo"/patches/linux/config/*.config > .config
echo kernel/exporter.ko: > modules/modules.dep
echo kernel/builtin.ko > modules/modules.builtin
touch modules/modules.{order,builtin.modinfo}
printf '0x00000000\texported\tvmlinux\tEXPORT_SYMBOL\t\n' > Module.symvers
module() { # NAME VERMAGIC C-LINE [ALIAS]
  { printf '#define INFO(n, t) static const char n[] __attribute__((section(".modinfo"), used)) = t;\n'
    printf 'INFO(a, "license=GPL")\n%s\n' "$3"
    [[ -z $2 ]] || printf 'INFO(b, "vermagic=%s SMP")\n' "$2"
    [[ -z ${4:-} ]] || printf 'INFO(c, "alias=%s")\n' "$4"
  } | cc -c -x c - -o "$1.ko"
}
r3s=$(release_of r3s.spk)
cd modules/kernel
module appledrm "$r3s" 'const char s[] = "brightness requests below %u nits are raised to %u nits\0EDID primaries default to Display P3\0EDRPotentialHeadroom\0panel peak luminance %u nits";'
module apple-sep "$r3s" 'const char s[] = "apple,t6050";'
module spi-apple-qspi "$r3s" 'const char s[] = "NVRAM denied: reason=%s";'
module snd-soc-macaudio "$r3s" 'void exported(void); void f(void) { exported(); }' 'of:N*T*Capple,k114-macaudio'
cd "$w/mods"
module unresolved "$r3s" 'void nobody_exports_this(void); void f(void) { nobody_exports_this(); }'
module no-vermagic '' 'int x;'
module other-kernel 2.0-ARCH 'int x;'
module nvram-row "$r3s" 'const char s[] = "NVRAM denied: reason=%s\0\napple,k114s\n";'
module plain "$r3s" 'int x;'
echo garbage > garbage.ko

image() { # write the kernel image of RELEASE with its configuration inside
  { printf 'Linux version %s (fixture)\n\0IKCFG_ST' "$1"; gzip -c "$w/out/.config"; printf 'IKCFG_ED'; } > "$w/out/arch/arm64/boot/Image"
}
start() { # a fresh good build of KERNEL in $w/src and $w/out
  local release; release=$(release_of "$1")
  rm -rf "$w/src" "$w/out"; cp -r "$w/good/src" "$w/good/out" "$w"
  [[ $1 == r3s.spk ]] || LC_ALL=C sed -i "s/$r3s/$release/" "$w/out/modules/kernel/"*.ko
  printf -- "${release#"${linux[$1]}"}" | sed 's/-ARCH$//' > "$w/src/localversion.10-pkgrel"
  echo "$release" > "$w/out/include/config/kernel.release"
  # The 7.4.0 recipe requires the built-in Asahi driver, as the real build has it.
  [[ $1 != r3v.spk ]] || sed -i 's/^CONFIG_DRM_ASAHI=m/CONFIG_DRM_ASAHI=y/' "$w/out/.config"
  image "$release"
  export GIT_TREE=${tree[$1]} GIT_BASE=${base[$1]} GIT_DIRTY=
}
pack() { # run the PKGBUILD as makepkg does; the package tree is $w/pkg
  rm -rf "$w/pkg"; mkdir "$w/pkg"
  K114S_CAND=$1 K114S_SRC=$w/src K114S_OUT=$w/out K114S_BUILD_ROOT=$w PATH="$w/bin:$PATH" startdir=$recipe pkgdir=$w/pkg \
    bash -ec 'source "$startdir/PKGBUILD"; package
      printf "pkgname = %s\npkgbase = %s\npkgver = %s-%s\n" "$pkgname" "$pkgname" "$pkgver" "$pkgrel" > "$pkgdir/.PKGINFO"' > "$w/log" 2>&1
}
check() { # check-package.sh on $w/pkg
  bsdtar -cf "$w/test.pkg.tar" -C "$w/pkg" .PKGINFO usr
  K114S_BUILD_ROOT=$w PATH="$w/bin:$PATH" "$recipe/check-package.sh" "$w/test.pkg.tar" "$@" > "$w/log" 2>&1
}

for kernel in r3r.spk r3s.spk r3v.spk; do
  start "$kernel"
  for slot in '' -main; do
    want=linux-k114s; [[ -z $slot ]] || want=linux-k114s-r3b
    pack "$kernel$slot" || { bad "the PKGBUILD refuses a good $kernel$slot build"; continue; }
    [[ $(ls "$w/pkg/usr/lib/modules") == "$(release_of "$kernel")" && $(cat "$w"/pkg/usr/lib/modules/*/pkgbase) == "$want" ]] ||
      bad "$kernel$slot was packed under the wrong name"
    K114S_OUT=$w/out check || bad "check-package.sh refuses a good $kernel$slot package"
  done
done

refuse_build() { # WHAT COMMAND...: break a good build with COMMAND, then expect the PKGBUILD to stop
  local what=$1; shift
  start r3s.spk; cd "$w/src"
  "$@" > /dev/null
  ! pack r3s.spk || bad "the PKGBUILD packs a build with $what"
}
gone() { sed -i "\\|$1|d" "$2"; }
out=$w/out board_dir=$w/out/$apple dts=arch/arm64/boot/dts/apple drm=drivers/gpu/drm/apple
in_out() { cd "$out"; "$@"; }
refuse_build 'speakers not limited to v2 protection' sed -i '/j716_cfg = {/,/^};/s/spk_v2_only = true/spk_v2_only = false/' sound/soc/apple/macaudio.c
refuse_build 'another speaker map' sed -i 's/data = &macaudio_j716_cfg/data = \&macaudio_other_cfg/' sound/soc/apple/macaudio.c
refuse_build 'a changed speaker driver' export "GIT_DIRTY=diff --quiet ${base[r3s.spk]}"
refuse_build 'writable boot flash' sed -i 's/read_only = true/read_only = false/' drivers/spi/spi-apple-qspi.c
refuse_build 'a boot flash driver that names this Mac' tee -a drivers/spi/spi-apple-qspi.c <<< '"apple,k114s"'
refuse_build "this Mac's flash chip on the write list" tee -a drivers/spi/spi-apple-qspi-policy.h <<< '{ 0xc8, 0x83, 0x17 }'
refuse_build 'the write list in a renamed file' bash -c 'cd drivers/spi; { cat spi-apple-qspi-policy.h; echo "{ 0xc8, 0x83, 0x17 }"; } > policy.h; rm spi-apple-qspi-policy.h'
refuse_build 'the NVRAM alias kept' gone 'delete-property/ nvram' $dts/t6050-k114s.dts
refuse_build 'the boot flash node kept' gone 'delete-node/ flash@0' $dts/t6050-k114s.dts
refuse_build 'no brightness floor' gone min-brightness $dts/t6050-k114s.dts
refuse_build 'no camera include' gone t6050-isp.dtsi $dts/t6050-k114s.dts
refuse_build 'no camera indicator link' gone camera-indicator $dts/t6050-isp.dtsi
refuse_build 'no GPU clock table include' gone gpu-opp $dts/t6050-k114s.dts
refuse_build 'no GPU clock table in the built tree' in_out board '' '' '' ''
refuse_build 'the camera light tied to something else' in_out board '' '&isp' ''
refuse_build 'an unreadable device tree' tee "$board_dir/t6050-k114s.dtb" <<< garbage
refuse_build 'no microphone indicator' gone indicator_set sound/soc/apple/aop_audio.rs
refuse_build 'no microphone' gone Mic sound/soc/apple/aop_mic.rs
refuse_build 'no camera light' gone camera-indicator drivers/media/platform/apple/isp/isp-drv.c
refuse_build 'no camera sensor firmware' gone 2226 drivers/media/platform/apple/isp/isp-cam.c
refuse_build 'no camera indicator on screen' gone indicator $drm/dcp-indicator.c
refuse_build 'no deep sleep refusal' gone 'refusing it' $drm/dcp.c
refuse_build 'no display sleep selection' gone sleep_selected $drm/dcp.c
refuse_build 'no panel peak luminance' gone luminance $drm/dcp.c
refuse_build 'the old brightness cap' tee -a $drm/dcp.c <<< fw27_panel_edr_max_nits
refuse_build 'Apple SoC sleep on' sed -i 's/^# CONFIG_APPLE_SOC_SLEEP is not set/CONFIG_APPLE_SOC_SLEEP=y/' "$out/.config"
refuse_build 'no word on Apple SoC sleep' gone APPLE_SOC_SLEEP "$out/.config"
refuse_build 'a missing kernel option' gone CONFIG_NVME_APPLE "$out/.config"
refuse_build 'another source tree' export GIT_TREE=${tree[r3r.spk]}
refuse_build 'another upstream commit' export GIT_BASE=${base[r3r.spk]}
refuse_build 'uncommitted source changes' export 'GIT_DIRTY=diff --quiet HEAD'
refuse_build 'another build number in the source' sed -i s/v272-31/v272-32/ localversion.10-pkgrel
refuse_build 'the release name of another kernel' tee "$out/include/config/kernel.release" <<< "$(release_of r3r.spk)"
cd "$w"
start r3v.spk
sed -i 's/^CONFIG_DRM_ASAHI=y/CONFIG_DRM_ASAHI=m/' "$out/.config"
! pack r3v.spk || bad 'the PKGBUILD packs r3v.spk without the built-in Asahi driver'
# Without K114S_OUT the check finds the 7.4.0 build's symbol list by the package version.
start r3v.spk; pack r3v.spk || bad 'the PKGBUILD refuses a good r3v.spk build'
mkdir -p "$w/build/r3v.spk"; cp "$w/out/Module.symvers" "$w/build/r3v.spk/"
check || bad 'check-package.sh does not find the Linux 7.4.0 build directory'

broken() { # LINE COMMAND...: change the good package tree, then expect LINE (a pattern) and a failed check
  local line=$1; shift
  rm -rf "$w/pkg"; cp -r "$w/good-pkg" "$w/pkg"; cd "$w/pkg/usr/lib/modules/$r3s"
  "$@" > /dev/null
  if check linux-aurora "$w/out/Module.symvers" || ! grep -Eq "^FAIL .*$line" "$w/log"; then bad "check-package.sh misses: $line"; fi
  cd "$w"
}
all() { local c; for c; do eval "$c"; done; }
start r3s.spk; pack r3s.spk || bad 'the PKGBUILD refuses a good r3s.spk build'
mv "$w/pkg" "$w/good-pkg"
echo '# extra' >> "$w/out/.config"
config=../../../share/linux-k114s/config-$r3s
broken 'of 6 modules, not all have vermagic' cp "$w/mods/no-vermagic.ko" "$w/mods/plain.ko" kernel
broken 'not all have vermagic' cp "$w/mods/other-kernel.ko" kernel
broken 'not all have vermagic' cp "$w/mods/garbage.ko" kernel
broken 'depmod' cp "$w/mods/unresolved.ko" kernel
broken 'of 0 modules' rm -r kernel
broken 'package name' sed -i 's/linux-k114s/linux-aurora/' ../../../../.PKGINFO
broken 'pkgbase file' tee pkgbase <<< linux-aurora
broken 'config not' mkdir ../../../share/extra
broken 'config not' mv "$config" "$config.old"
broken 'embeds?|config' cp "$w/out/.config" "$config"
broken 'config' all 'sed -i "s/^# CONFIG_APPLE_SOC_SLEEP is not set/CONFIG_APPLE_SOC_SLEEP=y/" "$config"' 'cp "$config" "$w/out/.config"; image "$r3s"' 'cp "$w/out/arch/arm64/boot/Image" vmlinuz'
broken 'vmlinuz' rm vmlinuz
broken 'banner' sed -i 's/Linux version/Linux/' vmlinuz
broken 'modules.dep' truncate -s0 modules.dep
broken 'symbolic links' ln -s /nowhere build
broken 'dtbs.list' rm dtbs/t6000-j314s.dtb
broken 'dtbs.list' touch dtbs/extra.dtb
broken 'did not decompile' tee dtbs/t6050-k114s.dtb <<< garbage
broken 'forbidden' all 'apple=dtbs; board "" "" "flash@0 { compatible = \"jedec,spi-nor\"; };"'
broken 'forbidden' all 'apple=dtbs; board "" "" "partition { label = \"nvram\"; };"'
broken 'brightness floor' sed -i 's/brightness requests/requests/' kernel/appledrm.ko
broken 'Display P3' sed -i 's/Display P3/Display XX/' kernel/appledrm.ko
broken 'luminance' sed -i 's/EDRPotentialHeadroom/EDRPotentialHeadrooX/' kernel/appledrm.ko
broken 'apple-sep' rm kernel/apple-sep.ko
broken 'spi-apple-qspi' sed -i 's/NVRAM denied/NVRAM closed/' kernel/spi-apple-qspi.ko
broken 'spi-apple-qspi' cp "$w/mods/nvram-row.ko" kernel/spi-apple-qspi.ko
broken 'macaudio' sed -i 's/k114-macaudio/k000-macaudio/' kernel/snd-soc-macaudio.ko
broken 'module directories' cp -r . ../7.3.0-second-ARCH

# Without the build's symbol list a missing symbol cannot be seen, so that must not pass.
rm -rf "$w/pkg"; cp -r "$w/good-pkg" "$w/pkg"
! check linux-aurora "$w/absent" || bad 'check-package.sh passes without Module.symvers'
# By default the list is the one of the build the PKGBUILD packs.
mkdir -p "$w/build/r3s.spk"; cp "$w/out/Module.symvers" "$w/build/r3s.spk/"
check || bad 'check-package.sh does not find Module.symvers in the default build directory'
cp "$w/mods/unresolved.ko" "$w/pkg/usr/lib/modules/$r3s/kernel/"
! check || bad 'check-package.sh passes a module that needs a missing symbol'

(( failures == 0 )) && echo "kernel package: all cases passed" || { echo "kernel package: $failures failed"; exit 1; }
