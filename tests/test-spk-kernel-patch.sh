#!/bin/bash
# Static lint of the K114s speaker kernel patches (no kernel tree, no hardware).
#   Stage A  (patches/linux/r3k):     apple,k114-macaudio -> macaudio_k114_cfg, enable_speakers = false.
#   Stage B  (patches/linux/r3k-spk): apple,k114-macaudio -> macaudio_j716_cfg (v2-only protection), and
#                                     never back to macaudio_j714_cfg, whose legacy "Speaker Volume
#                                     Unlock" needs no CAP_SYS_ADMIN (docs/r3-audio-protection.md).
# Whether macaudio_j716_cfg offers only the CAP_SYS_ADMIN interface is upstream's macaudio.c; this lint
# only keeps the K114 entry from drifting off it.   usage: test-spk-kernel-patch.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got '$2' want '$3'"; fi; }
entry() { grep -E '^\+[[:space:]]*\{ \.compatible = "apple,k114-macaudio"' "$1" | sed -E 's/.*\.data = &([a-z0-9_]+).*/\1/'; }
count() { grep -c -E -- "$2" "$1"; true; }

for s in r3k r3k-spk r3l-spk r3m-spk r3n-spk r3o-spk r3p-spk r3q-spk; do
  while read -r p; do
    case $p in ''|'#'*) continue ;; esac
    ok "$s.series names an existing patch: $p" "$(test -f "$root/patches/linux/$s/$p"; echo $?)" 0
  done < "$root/patches/linux/$s.series"
done

A=$(ls "$root"/patches/linux/r3k/*speakers-off*.patch)
ok "Stage A maps apple,k114-macaudio to macaudio_k114_cfg" "$(entry "$A")" macaudio_k114_cfg
ok "Stage A config keeps enable_speakers = false" "$(count "$A" '^\+[[:space:]]*\.enable_speakers = false,')" 1

for s in r3k-spk r3l-spk r3m-spk r3n-spk r3o-spk r3p-spk; do
  B=$(ls "$root"/patches/linux/"$s"/*v2-only-speakers*.patch)
  ok "$s: Stage B maps apple,k114-macaudio to macaudio_j716_cfg" "$(entry "$B")" macaudio_j716_cfg
  ok "$s: Stage B removes the J714-config K114 entry" "$(count "$B" '^-[[:space:]]*\{ \.compatible = "apple,k114-macaudio", \.data = &macaudio_j714_cfg')" 1
  ok "$s: Stage B never maps K114 to the J714 (legacy-unlock) config" "$(grep -E '^\+.*apple,k114-macaudio' "$B" | grep -c macaudio_j714_cfg)" 0
  ok "$s: Stage B does not edit the shared J714/J716 configs" "$(grep -E '^[+-][[:space:]]*(static struct macaudio_platform_cfg|\.enable_speakers|\.unlock|\.speaker)' "$B" | wc -l | tr -d ' ')" 0
  ok "$s: Stage B adds no k114.conf or legacy-daemon file" "$(grep -c -E '^\+\+\+ .*(k114\.conf|speakersafetyd)' "$B")" 0
done

# r3q-spk drops carried 0002 because aurora-silicon/linux#5595 merged upstream.
q_list=$(grep -vE '^[[:space:]]*(#|$)' "$root/patches/linux/r3q-spk.series" | tr '\n' ' ')
ok "r3q-spk carries only the NOR gate patch (no macaudio patch)" "${q_list% }" "0001-K114s-keep-the-boot-NOR-write-gates.patch"
ok "r3q-spk patch folder has no v2-only speaker patch" "$(ls "$root/patches/linux/r3q-spk" | wc -l | tr -d ' ')" 1
ok "r3q-spk 0001 patch does not touch macaudio.c" "$(grep -c 'macaudio\.c' "$root/patches/linux/r3q-spk/0001-K114s-keep-the-boot-NOR-write-gates.patch")" 0

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
