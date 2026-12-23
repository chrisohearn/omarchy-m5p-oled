#!/bin/bash
# GPU soak sampler. Read-only; root is needed for agx_stats and the kernel log.
#   sudo bash tests/hardware/k114s-gpu-qualify.sh [SECONDS_BETWEEN_SAMPLES [SAMPLES]]      default: 5 12
#
# To soak a new kernel: start this in a terminal, use the desktop hard meanwhile, and keep the output:
#   sudo bash tests/hardware/k114s-gpu-qualify.sh 5 720 | tee ~/gpu-soak.log               one hour
# The soak passes only if the last line is RESULT: PASS and this prints nothing afterwards:
#   journalctl -b -g 'uncleanly shut down'
# No RESULT line means the Mac reset or froze: that is a failure. An idle Mac passes too, so real use is the test.
#
# Each sample: GPU use, GPU busy time, GPU mailbox interrupts per second, hottest sensor, fans, total power, and the
# aurora fault, timeout, hang or error lines in the kernel log since the start. The driver reports no GPU frequency,
# power or temperature yet; the first lines list what it calls unsupported.
# Test hooks: K114S_SYSFS, K114S_PROC, K114S_GPU_DEV, K114S_KLOG=FILE instead of the kernel log.
set -u
sys=${K114S_SYSFS:-/sys}
proc=${K114S_PROC:-/proc}
dev=${K114S_GPU_DEV:-}
if [[ -z $dev ]]; then  # card numbering varies (an apple-drm card may come first), so find the GPU by agx_stats
  for c in "$sys"/class/drm/card*/device; do [[ -e $c/agx_stats ]] && { dev=$c; break; }; done
  dev=${dev:-$sys/class/drm/card1/device}
fi
interval=${1:-5}; samples=${2:-12}
rd() { cat "$1" 2>/dev/null || echo "?"; }
stat() { awk -v k="$1" '$1 == k { print $2 }' "$dev/agx_stats" 2>/dev/null; }

[[ -r $dev/agx_stats ]] || { echo "no readable $dev/agx_stats (run as root, on the aurora GPU tree)" >&2; exit 2; }
hw=""
for h in "$sys"/class/hwmon/hwmon*; do [[ $(rd "$h/name") == macsmc_hwmon ]] && hw=$h; done

irq() { awk '/2302600000\.mailbox-recv/ { s = 0; for (i = 2; i <= NF && $i ~ /^[0-9]+$/; i++) s += $i; print s }' "$proc/interrupts"; }
faults() (
  set -o pipefail
  "${klog[@]}" 2>/dev/null | awk '
    /^-- .* --$/ { next }
    NF { entries=1 }
    tolower($0) ~ /aurora.*(fault|timeout|hang|error)/ { n++ }
    END { if (!entries) exit 1; print n+0 }
  '
)
log_failed() { echo "RESULT: FAIL (kernel log unreadable $1)"; exit 1; }
hottest() { [[ -n $hw ]] || { echo "?"; return; }
  for f in "$hw"/temp*_input; do rd "$f"; done | awk '$1 ~ /^-?[0-9]+$/ && $1 > -100000 && $1 != 0 && $1 > m { m = $1 } END { if (m) printf "%.1f", m / 1000; else print "?" }'; }
fan() { [[ -n $hw ]] || { echo "?"; return; }; local o="" f; for f in "$hw"/fan*_input; do [[ -e $f ]] && o+="$(rd "$f") "; done; echo "${o:-?}"; }
power() { [[ -n $hw ]] || return 0
  for f in "$hw"/power*_label; do [[ $(rd "$f") == "Total System Power" ]] && awk -v v="$(rd "${f%_label}_input")" 'BEGIN { printf "%.1f", v / 1e6 }'; done; }

echo "# $(uname -r)"
echo "# unsupported GPU telemetry: $(awk '$2 == "unsupported" || $2 == "unavailable" { printf "%s ", $1 }' "$dev/agx_stats"); runtime_status=$(rd "$dev/power/runtime_status"); idle_off_delay_ms=$(rd "$dev/idle_off_delay_ms")"
echo "# time util_dev% util_rend% busy_ms_delta mbox_irq/s hottest_C fans_rpm | total_W aurora_faults"
i0=$(irq); [[ -n $i0 ]] || { echo "no 2302600000.mailbox-recv in $proc/interrupts: GPU mailbox not interrupt-driven here" >&2; exit 1; }
# Keep the same source throughout so the before/after counts are comparable.
klog=(journalctl -k -b --no-pager --quiet -o cat)
if [[ -n ${K114S_KLOG:-} ]]; then
  klog=(cat -- "$K114S_KLOG")
fi
if ! f0=$(faults); then
  [[ -z ${K114S_KLOG:-} ]] || log_failed "before sampling"
  klog=(dmesg)
  f0=$(faults) || log_failed "before sampling"
fi
b0=$(stat busy_ns); t0=$(date +%s.%N)
n=0; bad=0; irqmoved=0; ip=$i0; bp=$b0; tp=$t0
while [[ $n -lt $samples ]]; do
  sleep "$interval"
  ic=$(irq); bc=$(stat busy_ns); tc=$(date +%s.%N)
  ud=$(stat util_device_percent); ur=$(stat util_renderer_percent)
  [[ -n $ud && -n $bc ]] || bad=1
  rate=$(awk -v a="$ip" -v b="$ic" -v t0="$tp" -v t1="$tc" 'BEGIN { printf "%.0f", (b - a) / (t1 - t0) }')
  bms=$(awk -v a="${bp:-0}" -v b="${bc:-0}" 'BEGIN { printf "%.0f", (b - a) / 1e6 }')
  [[ $ic -gt $ip ]] && irqmoved=1
  fc=$(faults) || log_failed "during sampling"
  fc=$((fc - f0)); [[ $fc -lt 0 ]] && fc=0  # journal rotated or dmesg ring wrapped
  echo "$(date +%T) ${ud:-?} ${ur:-?} $bms $rate $(hottest) $(fan)| $(power)W $fc"
  ip=$ic; bp=$bc; tp=$tc; n=$((n + 1))
done
fc=$(faults) || log_failed "after sampling"
fc=$((fc - f0)); [[ $fc -lt 0 ]] && fc=0
if [[ $fc -eq 0 && $irqmoved -eq 1 && $bad -eq 0 ]]; then echo "RESULT: PASS (no aurora fault line, mailbox interrupt arrived, agx_stats readable)"
else echo "RESULT: FAIL (fault lines $fc, mailbox interrupt moved $irqmoved, unreadable stats $bad)"; exit 1; fi
