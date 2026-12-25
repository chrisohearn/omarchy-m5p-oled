#!/bin/bash
# k114s-camera-check.sh against a made-up device tree, /sys and /dev, with a stand-in ffmpeg.
set -u
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d) || exit 1
trap 'rm -rf -- "$t"' EXIT
isp=$t/dt/soc/isp@580000000 v=$t/sys/class/video4linux
mkdir -p "$isp" "$t/dt/aliases" "$v/video2/device" "$v/video9/device" "$t/dev" "$t/bin" "$t/tmp"
printf 'apple,k114s\0apple,t6050\0' >"$t/dt/compatible"
printf '/soc/isp@580000000\0' >"$t/dt/aliases/isp"
printf 'okay\0' >"$isp/status"
printf '\0\0\0\272' >"$isp/apple,platform-id"
printf '\0\0\0\1' >"$isp/apple,camera-indicator"
ln -s /bus/platform/drivers/avd "$v/video2/device/driver"
ln -s /bus/platform/drivers/apple-isp "$v/video9/device/driver"
ln -s /dev/null "$t/dev/video2"; ln -s /dev/null "$t/dev/video9"
cat >"$t/bin/ffmpeg" <<'MOCK'
#!/bin/bash
if [[ ${@: -1} == - ]]; then # reading the saved frame back as grey pixels
  case $FRAME in
    lit) printf '\20\120\240%.0s' {1..500} ;;
    black) printf '\0\1\2%.0s' {1..500} ;;
    flat) printf '\200%.0s' {1..1500} ;;
  esac
  exit 0
fi
printf '%s\n' "$@" >"$CALL"
echo frame >"${@: -1}"
exit "$FFMPEG_STATUS"
MOCK
chmod +x "$t/bin/ffmpeg"

fail=0
check() { # NAME WANT_STATUS WANT_TEXT WANT_CAPTURE(0|1) [FFMPEG_STATUS] [FRAME=lit|black|flat|unreadable]
  local out rc called=0
  rm -rf -- "$t/call" "$t/tmp"; mkdir "$t/tmp"
  out=$(PATH="$t/bin:$PATH" TMPDIR=$t/tmp CALL=$t/call FFMPEG_STATUS=${5:-0} FRAME=${6:-lit} K114S_DT=$t/dt K114S_SYS=$t/sys K114S_DEV=$t/dev \
    bash "$here/k114s-camera-check.sh" --capture 2>&1); rc=$?
  [[ -e $t/call ]] && called=1
  [[ $rc = "$2" && $out == *"$3"* && $called = "$4" ]] ||
    { echo "FAIL $1: exit $rc, ffmpeg called $called, want $2, $4 and '$3'"; echo "$out"; fail=1; }
}
check "today's tree: capture with the on-screen indicator" 0 'one frame saved' 1
grep -Fxq "$t/dev/video9" "$t/call" || { echo "FAIL captured from the wrong device"; fail=1; }
grep -Fxq 'select=gte(n\,15)' "$t/call" || { echo "FAIL the warm-up frames are not skipped"; fail=1; }
[[ -s $(echo "$t"/tmp/*/frame.png) ]] || { echo "FAIL a good picture is not kept"; fail=1; }
gone() { [[ -z $(ls -A "$t/tmp") ]] || { echo "FAIL $1 leaves a picture behind"; fail=1; }; }
check "a failed capture" 1 'no frame saved' 1 1; gone "a failed capture"
check "a failed capture names the sleeping screen" 1 'screen awake' 1 1
check "a black frame" 1 'BAD  the frame is black' 1 0 black; gone "a black frame"
check "a flat grey frame" 1 'BAD  the frame is flat' 1 0 flat; gone "a flat frame"
check "a frame that cannot be read" 1 'could not be read back' 1 0 unreadable; gone "an unreadable frame"
mv "$t/dev/video9" "$t/saved"
check "the video decoder is not a camera" 1 'found 0' 0
mv "$t/saved" "$t/dev/video9"
rm "$isp/apple,camera-indicator"
check "no indicator: refuse to capture" 1 'without any sign' 0
printf '\0\0\0\1' >"$isp/apple,camera-indicator"
printf 'apple,k114s-other\0' >"$t/dt/compatible"
check "another board" 1 'expected a K114s device tree' 0
[ "$fail" = 0 ] && echo "camera-check test: 9 cases passed"
exit $fail
