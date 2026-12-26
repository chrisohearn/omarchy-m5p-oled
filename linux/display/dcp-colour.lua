-- k114s-dcp-colour begin (omarchy-m5p-oled, linux/display/k114s-dcp-colour; remove with --undo)
-- The built-in OLED in Display P3 at 10 bits per channel, with HDR off: full-screen HDR washes the picture out on this
-- Mac (docs/r3-hdr.md). ASAHI_M5_BRINGUP is 1 only on a start with the real display driver.
if os.getenv("ASAHI_M5_BRINGUP") == "1" then
  hl.config({ render = { cm_enabled = true } })
  hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 2, cm = "dp3", bitdepth = 10, supports_hdr = -1 })
end
-- k114s-dcp-colour end
