#!/bin/bash
# linux/99-k114s-no-appledrm.conf against a stand-in for mkinitcpio's add_module: the display driver stays out of the
# image and everything else still goes in.
set -u
drop=$(cd "$(dirname "$0")/../../linux" && pwd)/99-k114s-no-appledrm.conf
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }

# What the autodetect and kms hooks offer on a Mac whose screen runs on the display driver.
offered="drm_dma_helper appledrm dcp_fabric_core snd_pcm typec"
build() { # build [DROP-IN]: the modules a build adds. Like the real add_module, it skips a module already marked 1.
  (
    declare -A _addedmodules; added=()
    add_module() { local m=${1//-/_}; [ "${_addedmodules[$m]:-}" != 1 ] || return; _addedmodules["$m"]=1; added+=("$m"); }
    [ $# = 0 ] || . "$1"
    for m in $offered apple-pmp; do add_module "$m"; done   # apple-pmp: a MODULES entry of omarchy-mac
    echo "${added[*]}"
  )
}
ok "without the drop-in the display driver goes in" "$(build)" "drm_dma_helper appledrm dcp_fabric_core snd_pcm typec apple_pmp"
ok "with the drop-in only the display driver stays out" "$(build "$drop")" "drm_dma_helper snd_pcm typec apple_pmp"
ok "a second read of the configuration changes nothing" \
  "$(declare -A _addedmodules; . "$drop"; . "$drop"; echo "${#_addedmodules[@]} ${_addedmodules[appledrm]} ${_addedmodules[dcp_fabric_core]}")" "2 1 1"
ok "a hook that reads the configuration without mkinitcpio's module list gets no error and no list" \
  "$(bash -c 'set -eu; . "$1"; declare -p _addedmodules' _ "$drop" 2>&1 | grep -c 'not found')" 1
echo "test-initramfs-no-appledrm: $pass passed, $fail failed"; [ "$fail" = 0 ]
