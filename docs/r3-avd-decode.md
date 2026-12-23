# Video decoding in hardware

The Mac's video decoder works for H.264, HEVC and VP9 up to 1080p. Its pictures were bit for bit the same as software decoding
(agent-run, last on 2026-12-10), and the owner judged a film played in mpv smooth (2026-11-17).

| | State |
| --- | --- |
| mpv | uses it by default: `hwdec=vaapi-copy` in `/etc/mpv/mpv.conf`, from omarchy-mac |
| Chromium | off on purpose, as Omarchy sets it on every Apple Silicon Mac; videos in the browser use the processor |
| above 1080p, and 10-bit HEVC | not tried here; upstream is still working on it ([linux #1995](https://github.com/aurora-silicon/linux/pull/1995)) |
| AV1 | not switched on in mpv |

## Check it

    bash tests/hardware/k114s-avd-decode-test.sh                           # all three formats at 1080p
    AVD_SIZE=3840x2160 bash tests/hardware/k114s-avd-decode-test.sh hevc   # the open question: a larger picture

No root. It makes a two-second clip, decodes it both ways and compares. `PASS` means equal.

mpv falls back to software without a word. To see what it does, run `mpv --msg-level=vd=v FILE` and look for
`Using hardware decoding (vaapi-copy)`. If the line is missing:

- `ls /dev/video* /dev/media*` must list the decoder, and `lsmod | grep apple_avd` its driver.
- A program can look for a video driver named after the graphics chip and find none. Start it with
  `LIBVA_DRIVER_NAME=v4l2_request`.
