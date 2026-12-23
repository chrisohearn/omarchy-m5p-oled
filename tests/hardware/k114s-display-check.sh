#!/bin/bash
# Does the display processor (DCP) run the built-in panel as it should, and is the GPU alive? Read-only.
#
#   sudo bash tests/hardware/k114s-display-check.sh [--hypr] [--loader-log FILE] [--wait SECONDS]
#     --hypr              also read Hyprland's monitors (works under sudo, while the desktop is running)
#     --loader-log FILE   also read the loader's log of this boot: sudo cat /dev/mtd1ro | tr -d '\0' > FILE
#     --wait SECONDS      time between the two counts of GPU interrupts (default 10)
#
# Without root it cannot read the kernel log and says so. Exit 1 if any line is BAD.
# The kernel command line holds the disk-unlock settings: every log line shown here goes through nocmd first.
# Test hooks: K114S_DT K114S_SYS K114S_DEV K114S_INTERRUPTS K114S_BACKLIGHT_STATE.
set -u
DT=${K114S_DT:-/proc/device-tree} SYS=${K114S_SYS:-/sys} DEV=${K114S_DEV:-/dev}
IRQ=${K114S_INTERRUPTS:-/proc/interrupts} BLSTATE=${K114S_BACKLIGHT_STATE:-/var/lib/systemd/backlight}
log="" wait_s=10 hypr=0
while [ $# -gt 0 ]; do
  case $1 in
    --loader-log) log=${2:?--loader-log needs a file}; shift ;;
    --wait) wait_s=${2:?--wait needs seconds}; shift ;;
    --hypr) hypr=1 ;;
    *) echo "usage: k114s-display-check.sh [--hypr] [--loader-log FILE] [--wait SECONDS]" >&2; exit 2 ;;
  esac
  shift
done
[[ $wait_s =~ ^[1-9][0-9]*$ ]] || { echo "--wait needs a whole number of seconds, 1 or more" >&2; exit 2; }

nbad=0
ok() { echo "ok    $*"; }
bad() { echo "BAD   $*"; nbad=$((nbad + 1)); }
info() { echo "info  $*"; }
prop() { [ -e "$DT/$1" ] && tr -d '\0' <"$DT/$1"; }
cells() { od -An -tu4 --endian=big "$DT/$1" 2>/dev/null | xargs; }
nocmd() { grep -v -i -E 'command line|cmdline|bootargs|luks|root='; }
expect() { [ "$2" = "$3" ] && ok "$1: $2" || bad "$1 is '$2', expected '$3'"; } # NAME FOUND WANTED

info "kernel $(uname -r); Stage 2: $(prop chosen/aurora,trial || echo 'the configured m1n1/boot-ctxr.bin'), loader $(
  prop chosen/aurora,aura-stage2-version || prop chosen/asahi,m1n1-stage2-version)"

# The loader hands the running display processor to Linux and says so in the device tree (older loaders: asahi,...).
expect "display hand-off by the loader" \
  "$(prop chosen/aurora,t6050-dcp-handoff || prop chosen/asahi,t6050-dcp-handoff)" published
if [ -n "$log" ]; then
  if [ -r "$log" ]; then
    grep -qF 'internal display handed off: firmware 27.2' "$log" && ok "loader log: internal display handed off" ||
      bad "loader log: no line 'internal display handed off: firmware 27.2'"
    refused=$(grep -F 'handoff refused' "$log" | nocmd | head -1)
    [ -z "$refused" ] || bad "loader log: $refused"
    grep -E 'dcpext[0-9]|external display engines|GPU:|WDT' "$log" | nocmd | sort -u | head -20 | sed 's/^/info  loader log: /'
  else bad "cannot read the loader log $log"; fi
fi

dcp=soc/dcp@48ae00000
expect "device tree: display processor" "$(prop $dcp/status)" okay
expect "device tree: display-subsystem" "$(prop display-subsystem/status)" okay
expect "device tree: display firmware" "$(prop $dcp/apple,firmware-uuid)" 3D6C8857-E6F1-3D2E-9DFF-587028AE0C6E
expect "device tree: display firmware version" "$(cells $dcp/apple,firmware-compat)" "27 2 0"
expect "device tree: lowest brightness in nits" "$(cells $dcp/panel/apple,min-brightness)" 10

info "connectors: $(cd "$SYS/class/drm" 2>/dev/null && printf '%s ' card*-*)"
[ -e "$DEV/dri/by-path/platform-display-subsystem-card" ] && ok "the display processor has a DRM card" ||
  bad "no DRM card for the display processor"
edp=$(ls -d "$SYS"/class/drm/card*-eDP-* 2>/dev/null | head -1)
if [ -n "$edp" ]; then
  modes=$(sort -u "$edp/modes" 2>/dev/null | xargs)
  # 1986 lines, or 1964 when the strip beside the notch is left out
  [[ " $modes " =~ ^(\ 3024x(1986|1964))+\ $ ]] && ok "${edp##*/}: $modes" || bad "${edp##*/}: modes '$modes'"
  # vrr_capable is not in sysfs. Output of a modetest that failed does not count.
  vrr=$(set -o pipefail
    modetest -M apple -c 2>/dev/null | awk '$2 == "vrr_capable:" {f = 1} f && $1 == "value:" && !n++ {print $2}') || vrr=unreadable
  expect "panel can follow the picture (vrr_capable)" "$vrr" 1
else bad "no eDP connector"; fi

bl=$SYS/class/backlight/apple-panel-bl
expect "backlight: highest brightness" "$(cat "$bl/max_brightness" 2>/dev/null)" 1000
info "backlight: $(cat "$bl/brightness" 2>/dev/null) set, $(cat "$bl/actual_brightness" 2>/dev/null) actual"
# systemd must not write an old level at boot; linux/brightness/systemd/k114s-first-boot.conf makes it skip this panel
expect "systemd's own brightness restore ran" \
  "$(systemctl show -p ConditionResult --value 'systemd-backlight@backlight:apple-panel-bl.service' 2>/dev/null)" no
ls "$BLSTATE" 2>/dev/null | grep -q apple-panel-bl && info "systemd has a saved level for the panel; it is not used"

klog=$(dmesg 2>/dev/null) # a read that fails half-way still shows a crash
if [ -z "$klog" ]; then info "cannot read the kernel log: run this with sudo"
else
  has() { grep -q -E "$1" <<<"$klog"; }
  crash=$(grep -E 'DCP has crashed|co-processor has crashed|DCP_FIRMWARE_UNKNOWN|present dropped|SError|Oops|BUG:|Unable to handle|brightness floor .* ignored|unqualified IOMFB callback 590' \
    <<<"$klog" | nocmd | head -5)
  [ -z "$crash" ] && ok "kernel log: no crash" || bad "kernel log: $crash"
  has 'Initialized apple .* for display-subsystem' && ok "kernel log: display driver started" ||
    bad "kernel log: no line 'Initialized apple ... for display-subsystem'"
  has 'brightness requests below 10 nits are raised to 10 nits' && ok "kernel log: brightness floor of 10 nits" ||
    bad "kernel log: no line 'brightness requests below 10 nits are raised to 10 nits'"
  grep -E 'DCP booted|appledrm|no loader brightness reported|panel ADT|aurora .*Initialized|GPU firmware' <<<"$klog" |
    nocmd | cut -c1-160 | head -20 | sed 's/^/info  kernel log: /'
fi

ls "$SYS"/bus/platform/drivers/aurora/*/drm/renderD* >/dev/null 2>&1 && ok "GPU render node" || bad "no GPU render node"
gpu_irqs() { # sum of the per-CPU columns only: the line also holds the interrupt's own number
  awk 'NR == 1 {cpus = NF} $NF == "2302600000.mailbox-recv" {for (i = 2; i <= cpus + 1; i++) s += $i; print s; exit}' "$IRQ"; }
a=$(gpu_irqs); sleep "$wait_s"; b=$(gpu_irqs)
[ "${b:-0}" -gt "${a:-0}" ] && ok "GPU answers: $a -> $b interrupts in $wait_s s" || bad "GPU does not answer: ${a:-no} -> ${b:-no} interrupts"

if [ "$hypr" = 1 ]; then
  # sudo drops the session's variables: then ask the first running Hyprland of the user who called sudo
  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then monitors=$(hyprctl -j monitors 2>/dev/null)
  else monitors=$(XDG_RUNTIME_DIR=/run/user/${SUDO_UID:-$(id -u)} hyprctl -i 0 -j monitors 2>/dev/null); fi
  while IFS= read -r line; do case $line in BAD*) bad "${line#BAD   }" ;; *) echo "$line" ;; esac; done < <(
    python3 -I -c '
import json, sys
try:
    monitors = json.loads(sys.argv[1])
except ValueError:
    sys.exit(print("BAD   hyprctl gave no list of monitors (is the desktop running?)"))
for m in monitors:
    good = not m["name"].startswith("eDP-") or (
        m["width"] == 3024 and m["height"] in (1986, 1964) and 119 <= m["refreshRate"] <= 121)
    print("%s Hyprland: %s %dx%d at %.2f Hz, scale %s, vrr %s" % (
        "ok   " if good else "BAD  ", m["name"], m["width"], m["height"], m["refreshRate"], m.get("scale"), m.get("vrr")))
if not any(m["name"].startswith("eDP-") for m in monitors):
    print("BAD   Hyprland does not use the built-in panel")' "$monitors")
fi
echo "display-check: $nbad BAD"
[ "$nbad" = 0 ]
