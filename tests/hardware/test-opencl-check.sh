#!/bin/bash
# Software test of k114s-opencl-check.sh with a fake root and stub tools (no GPU, no OpenCL runtime).
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 2
trap 'rm -rf "$t"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
mkdir "$t/bin" "$t/root"
for c in bash sh grep sed timeout head; do ln -s "$(command -v $c)" "$t/bin/$c"; done
run() { out=$(PATH=$t/bin K114S_CL_ROOT=$t/root bash "$here/k114s-opencl-check.sh" "$@" 2>&1); rc=$?; }
vk() { printf '#!/bin/sh\necho "queueFlags = %s"\n' "$1" >"$t/bin/vulkaninfo"; chmod +x "$t/bin/vulkaninfo"; }

# today's K114s: no ICD, no clinfo, no vulkaninfo
run
[[ $rc -eq 0 && $out == *"INFO no Rusticl ICD"* && $out == *"SKIP clinfo missing"* && $out == *"SKIP vulkaninfo missing"* ]] && ok "no rusticl and no tools is INFO/SKIP, exit 0" || bad "baseline rc=$rc $out"
run --bogus; [[ $rc -eq 2 ]] && ok "argument exits 2" || bad "bogus rc=$rc"

# clinfo with only a pocl CPU platform and no ICD: not Rusticl, not a failure
printf '#!/bin/sh\necho "Platform #0: Portable Computing Language"\n' >"$t/bin/clinfo"; chmod +x "$t/bin/clinfo"
run; [[ $rc -eq 0 && $out == *"INFO clinfo -l lists no Rusticl platform"* && $out != *"PASS clinfo"* ]] && ok "pocl-only is not Rusticl" || bad "pocl rc=$rc $out"

# ICD registered, library missing
mkdir -p "$t/root/etc/OpenCL/vendors"; echo libRusticlOpenCL.so.1 >"$t/root/etc/OpenCL/vendors/rusticl.icd"
run; [[ $rc -eq 1 && $out == *"FAIL Rusticl ICD registered but libRusticlOpenCL is missing"* ]] && ok "ICD without library fails" || bad "no lib rc=$rc $out"

# ICD + library, clinfo lists a rusticl platform with the M5 device
mkdir -p "$t/root/usr/lib"; : >"$t/root/usr/lib/libRusticlOpenCL.so.1"
printf '#!/bin/sh\nif [ "$1" = -l ]; then echo "Platform #0: rusticl"; echo " |-- Device #0: Apple M5 Pro (G17S B1)"; else echo "  Device Type  GPU"; echo "  Device OpenCL C Version OpenCL C 3.0"; fi\n' >"$t/bin/clinfo"
run; [[ $rc -eq 0 && $out == *"PASS clinfo -l enumerates the Rusticl platform"* && $out == *"PASS a Rusticl device names the Apple M5"* && $out == *"OpenCL C 3.0"* ]] && ok "rusticl platform with M5 device passes" || bad "pass rc=$rc $out"

# platform without the M5 device
printf '#!/bin/sh\n[ "$1" = -l ] && { echo "Platform #0: rusticl"; echo " |-- Device #0: llvmpipe"; }\n' >"$t/bin/clinfo"
run; [[ $rc -eq 1 && $out == *"FAIL Rusticl platform lists no Apple M5 device"* ]] && ok "rusticl without M5 device fails" || bad "no M5 rc=$rc $out"

# ICD registered but clinfo crashes
printf '#!/bin/sh\nexit 139\n' >"$t/bin/clinfo"
run; [[ $rc -eq 1 && $out == *"FAIL clinfo -l failed (exit 139)"* ]] && ok "clinfo crash with ICD fails" || bad "crash rc=$rc $out"

# Vulkan queue families
rm "$t/bin/clinfo"
vk "QUEUE_GRAPHICS_BIT | QUEUE_COMPUTE_BIT | QUEUE_TRANSFER_BIT"
run; [[ $out == *"PASS a queue family with compute exists"* && $out == *"INFO no compute-only queue family"* ]] && ok "graphics+compute only" || bad "vk1 $out"
vk "QUEUE_COMPUTE_BIT | QUEUE_TRANSFER_BIT"
run; [[ $out == *"PASS a compute-only queue family exists"* ]] && ok "compute-only family detected" || bad "vk2 $out"
vk "QUEUE_TRANSFER_BIT"
run; [[ $rc -eq 1 && $out == *"FAIL no compute queue family"* ]] && ok "no compute family fails" || bad "vk3 rc=$rc $out"
[[ $fail -eq 0 ]] && echo "all ok"; exit $fail
