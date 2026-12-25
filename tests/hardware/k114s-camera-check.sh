#!/bin/bash
# Is the camera up, and does it show that it is on? Read-only.
#   bash tests/hardware/k114s-camera-check.sh             report the device
#   bash tests/hardware/k114s-camera-check.sh --capture   also save one frame to a private folder; look for the green
#                                                         square under the notch while it runs, then at the picture.
#                                                         The Mac's screen must be awake
# The kernel drives no camera light on this Mac: the square on the screen is the only sign. A tree without it is BAD
# and nothing is captured. See docs/r3-camera.md.
# Test hooks: K114S_DT, K114S_SYS and K114S_DEV replace /proc/device-tree, /sys and /dev.
set -uo pipefail
dt=${K114S_DT:-/proc/device-tree} sys=${K114S_SYS:-/sys} dev=${K114S_DEV:-/dev}

capture=0
case $#:${1:-} in
  0:) ;;
  1:--capture) capture=1 ;;
  *) echo "usage: k114s-camera-check.sh [--capture]" >&2; exit 2 ;;
esac

failed=0
ok() { printf 'ok   %s\n' "$*"; }
bad() { printf 'BAD  %s\n' "$*"; failed=1; }
info() { printf 'info %s\n' "$*"; }
prop() { tr -d '\0' 2>/dev/null <"$1"; }

if tr '\0' '\n' 2>/dev/null <"$dt/compatible" | grep -Fxq apple,k114s; then ok "K114s device tree"
else bad "expected a K114s device tree"; fi

isp=$(prop "$dt/aliases/isp")
if [[ -n $isp && -d $dt$isp ]]; then
  isp=$dt$isp
  status=$(prop "$isp/status")
  [[ $status == okay ]] && ok "camera node enabled by the loader" || bad "camera node status: ${status:-absent}"
  id=$(od -An -tx1 -v "$isp/apple,platform-id" 2>/dev/null | tr -d ' \n')
  [[ $id == 000000ba ]] && ok "K114s sensor type 0xba" || bad "sensor type ${id:-absent}, expected 0xba"
  if [[ -s $isp/apple,camera-indicator ]]; then ok "on-screen indicator linked"
  else bad "no on-screen indicator in this tree: the camera could run without any sign"; fi
else
  bad "camera node absent"
fi

# The video decoder also creates video nodes. Only the camera driver's node counts here.
devices=()
for node in "$sys"/class/video4linux/video[0-9]*; do
  driver=$(readlink -- "$node/device/driver") || continue
  [[ ${driver##*/} == apple-isp && -c $dev/${node##*/} ]] && devices+=("$dev/${node##*/}")
done
[[ ${#devices[@]} == 1 ]] && ok "camera device: ${devices[0]}" || bad "expected one camera device, found ${#devices[@]}"

dmesg 2>/dev/null | grep -Ei 'apple[-_]isp|isp0|imx958' | tail -25 | sed 's/^/info /'
(( failed == 0 )) || exit 1
(( capture == 1 )) || exit 0

command -v ffmpeg >/dev/null && command -v python3 >/dev/null || { bad "ffmpeg and python3 are needed for a capture"; exit 1; }
umask 077
frames=$(mktemp -d) || { bad "could not create a private folder"; exit 1; }
trap 'rm -rf -- "$frames"' EXIT
trap 'exit 1' HUP INT TERM
# The first three frames are always black while the exposure warms up, so 15 are skipped.
if ! timeout 20s ffmpeg -nostdin -hide_banner -loglevel error -f v4l2 \
  -i "${devices[0]}" -vf 'select=gte(n\,15)' -frames:v 1 -update 1 "$frames/frame.png" || [[ ! -s $frames/frame.png ]]; then
  bad "no frame saved from ${devices[0]}"
  info "is the Mac's screen awake? While it sleeps the driver refuses the camera (-19): it cannot show the green square"
  exit 1
fi
# Brightness of the saved picture, 0 to 255. From levels measured on this Mac, converted to the PNG's full range: a
# warm-up frame has mean 1 and variance 11 at most, a lit room mean 85 and variance 1190.
if ! light=$(ffmpeg -nostdin -v error -i "$frames/frame.png" -f rawvideo -pix_fmt gray - | python3 -I -c '
import sys
data = sys.stdin.buffer.read()
if not data: sys.exit("no pixels")
count = [data.count(v) for v in range(256)]
mean = sum(v * c for v, c in enumerate(count)) / len(data)
var = sum((v - mean) ** 2 * c for v, c in enumerate(count)) / len(data)
print("black" if mean < 10 and var < 135 else "flat" if var < 20 else "lit", f"(mean {mean:.1f}, variance {var:.1f})")'); then
  bad "the saved frame could not be read back; deleted"
  exit 1
fi
if [[ $light != lit* ]]; then
  bad "the frame is $light: no picture, deleted. A pitch-dark room or a covered lens does this too"
  exit 1
fi
trap - EXIT
ok "the picture is ${light}"
ok "one frame saved to $frames/frame.png: look at it, then delete it"
