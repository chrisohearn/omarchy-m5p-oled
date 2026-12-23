# Protected films (Widevine)

Streaming services send films encrypted, and Widevine is the part of the browser that opens them. It is installed (package
`widevine`), Chromium loads it, and it accepted a test request for H.264 video (agent-run, 2026-11-15). Still open: nobody has
watched a real protected film on this Mac.

**Try it.** Play something from a streaming service in Chromium, or an example marked "Widevine" on
`https://shaka-player-demo.appspot.com`. Is there a picture, or sound with a black frame?

- **"Not supported" in a new browser profile** goes away after one restart of Chromium. It registers Widevine during the first
  start and uses it from the second.
- `Widevine enabled but no library found` in the log at the start is harmless.
- Services may limit the resolution, because this Widevine works in software. The video is decoded by the processor, as in every
  Chromium window [here](chromium-gpu.md).

To see what Chromium does with it: `chromium --enable-logging=stderr --v=1 2>&1 | grep -iE 'cdm|widevine'`.
