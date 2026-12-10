#!/bin/bash
# K114s OpenCL / compute check (issue #27). Enumeration only: it never launches a compute kernel,
# because a sustained GPU compute run on an unqualified driver can hang the GPU and needs the owner
# at the Mac (docs/opencl-rusticl.md). Every tool call is bounded by timeout -k 5.
#   k114s-opencl-check.sh   rusticl packaging state, clinfo enumeration, Vulkan compute queue families
# Needs clinfo and vulkan-tools for the live parts; a missing tool is SKIP, not a pass. Today
# mesa-aurora builds no rusticl, so "no ICD" is INFO and the script exits 0. Exit 0 = no FAIL.
# K114S_CL_ROOT prefixes the file paths read (tests/hardware/test-opencl-check.sh sets it).
set -u
root=${K114S_CL_ROOT:-}
[[ $# -eq 0 ]] || { sed -n '2,8p' "$0"; exit 2; }
fail=0
pass() { echo "PASS $1"; }
bad() { echo "FAIL $1"; fail=1; }
have() { command -v "$1" >/dev/null 2>&1; }

echo "== packaging (offline)"
icd_found=0
for f in "$root"/etc/OpenCL/vendors/*.icd; do
  [[ -f $f ]] || continue
  if grep -qi rusticl "$f" 2>/dev/null || [[ ${f##*/} == rusticl.icd ]]; then icd_found=1; echo "INFO Rusticl ICD file: ${f##*/}"
  else echo "INFO other OpenCL ICD file (not Rusticl): ${f##*/}"; fi
done
[[ $icd_found -eq 1 ]] || echo "INFO no Rusticl ICD in /etc/OpenCL/vendors (expected while mesa-aurora builds without -Dgallium-rusticl)"
lib=0
for f in "$root"/usr/lib/libRusticlOpenCL.so* "$root"/usr/lib64/libRusticlOpenCL.so*; do [[ -e $f ]] && lib=1; done
[[ $lib -eq 1 ]] && echo "INFO libRusticlOpenCL present" || echo "INFO libRusticlOpenCL absent"
if [[ $icd_found -eq 1 && $lib -eq 0 ]]; then bad "Rusticl ICD registered but libRusticlOpenCL is missing"; fi

echo "== OpenCL enumeration (clinfo)"
if have clinfo; then
  # Mesa gates non-default rusticl drivers behind RUSTICL_ENABLE; ASAHI_M5_BRINGUP=1 gates the M5 device.
  out=$(RUSTICL_ENABLE=asahi ASAHI_M5_BRINGUP=1 timeout -k 5 30 clinfo -l 2>/dev/null); rc=$?
  if [[ $rc -ne 0 ]]; then
    [[ $icd_found -eq 1 ]] && bad "clinfo -l failed (exit $rc) with a Rusticl ICD registered" || echo "INFO clinfo -l failed (exit $rc): no usable OpenCL platform"
  elif grep -Eiq '^Platform #[0-9]+:[[:blank:]]+rusticl[[:blank:]]*$' <<<"$out"; then
    pass "clinfo -l enumerates the Rusticl platform"
    printf '%s\n' "$out" | head -8 | sed 's/^/  /'
    if grep -Eiq 'Apple M5' <<<"$out"; then pass "a Rusticl device names the Apple M5 GPU"; else bad "Rusticl platform lists no Apple M5 device"; fi
    det=$(RUSTICL_ENABLE=asahi ASAHI_M5_BRINGUP=1 timeout -k 5 60 clinfo 2>/dev/null | grep -E '^[[:blank:]]*(Device Type|Device OpenCL C Version|Device Version|Driver Version)' | head -8)
    printf '%s\n' "$det" | sed 's/^[[:blank:]]*/  /'
  else
    [[ $icd_found -eq 1 ]] && bad "Rusticl ICD registered but clinfo -l lists no Rusticl platform" || echo "INFO clinfo -l lists no Rusticl platform (a CPU pocl platform would not count)"
    printf '%s\n' "$out" | head -5 | sed 's/^/  /'
  fi
else
  echo "SKIP clinfo missing (pacman -S clinfo)"
fi

echo "== Vulkan compute (queue families; no dispatch)"
if have vulkaninfo; then
  q=$(timeout -k 5 60 vulkaninfo 2>/dev/null | grep -E 'queueFlags')
  if [[ -z $q ]]; then bad "vulkaninfo printed no queue families"
  else
    grep -q 'QUEUE_COMPUTE_BIT' <<<"$q" && pass "a queue family with compute exists"  || bad "no compute queue family"
    grep 'QUEUE_COMPUTE_BIT' <<<"$q" | grep -vq 'QUEUE_GRAPHICS_BIT' && pass "a compute-only queue family exists" || echo "INFO no compute-only queue family"
  fi
else
  echo "SKIP vulkaninfo missing (pacman -S vulkan-tools)"
fi
echo "INFO Enumeration does not verify GPU compute. A kernel dispatch is an owner-attended step (docs/opencl-rusticl.md)"
echo "== done: $([[ $fail -eq 0 ]] && echo "no FAIL" || echo "at least one FAIL")"
exit $fail
