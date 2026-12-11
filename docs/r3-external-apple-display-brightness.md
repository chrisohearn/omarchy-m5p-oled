# External Apple display brightness (issue #74)

Status (reconciled `2026-12-11` on promoted Stage B `r3m.spk-1` Main, Stage 2 `26e16231`, Stage-B DTB
`d7602874`): **no local kernel patch, device-tree overlay, or Omarchy script patch is needed.** The
kernel config, external `apple-dcp` nodes, USB-C `dwc3-apple` controllers, `asdcontrol`, sudoers
rules, `displays.conf`, and Omarchy display brightness helpers are installed and active on this Mac.
Physical testing with an attached Apple Studio Display or Pro Display XDR remains **owner-pending**.

Evidence labels: **agent-run** (read-only checks on `omarchy-mac`, `2026-12-11`), **source-read**
(installed Omarchy scripts, `asdcontrol` source/packaging, and QML shell sources), **replica**
(hardware-free stub test), **owner-pending** (requires the owner at the Mac with an Apple external
display).

## Verified state (`agent-run` / `source-read`, `2026-12-11`)

| Layer | What is installed / active on `omarchy-mac` | Label |
| --- | --- | --- |
| Kernel config (`patches/linux/config/k114s-r3.config`) | Running `7.3.0-17.v272-25-k114s-r3m-spk-ARCH` builds `CONFIG_USB_HIDDEV=y`, `CONFIG_USB_HID=y`, `CONFIG_HID_GENERIC=y`, `CONFIG_DRM_APPLE=m`, `CONFIG_USB_DWC3_APPLE=m`, `CONFIG_TYPEC_DP_ALTMODE=m`, and `CONFIG_USB4=m` | agent-run |
| External DCPs & DRM (`card2`) | All 5 DCP nodes are `status = "okay"` and bound to `apple-dcp` (`48ae00000.dcp` internal `eDP-1`; `2b2e00000.dcp` `HDMI-A`; `392e00000.dcp`, `302e00000.dcp`, `306e00000.dcp` `USB-C`). `apple-drm` exposes `card2-eDP-1` (`connected`, no `ddc`), `card2-HDMI-A-1` (`disconnected`, `ddc -> i2c-3`, `apple-dcp DDC 2b2e00000.dcp`), and `card2-DP-1..12` (`disconnected`, `ddc -> i2c-4..15`, `apple-dcp DDC typec{0,1,2}b`). PA Semi SMBus `i2c-0..2` are not linked to any DRM connector. `omarchy-mac-external-displays.service` (`omarchy-mac-boot 20261206-1`) completed cleanly (`exit 0`) | agent-run |
| USB-C host & HIDDEV | All 3 controllers (`2a2280000.usb` ATC0, `2aa280000.usb` ATC1, `382280000.usb` ATC2) bind `dwc3-apple`; Type-C `port1..3` report `host [device]` / `source [sink]` alongside MagSafe `port0`; `thunderbolt_apple`, `phy_apple_atc`, and `typec` are loaded. `/sys/bus/usb/devices/` and `/dev/usb/hiddev*` / `/dev/hiddev*` are empty while unplugged | agent-run |
| `asdcontrol` & sudoers | `asdcontrol 1:0.6.0-3` installs `/usr/bin/asdcontrol` and `/etc/sudoers.d/50-asdcontrol` (`%wheel` `NOPASSWD` regexes for `--detect`, read, and `-- [+-]?[0-9]{1,3}%`). `asdcontrol --list-all` lists `0x5ac:0x1114` (Studio Display 2022 27"), `0x5ac:0x1116` (Studio Display XDR 2026), `0x5ac:0x1118` (Studio Display 2026 27"), and `0x5ac:0x9243` (Pro XDR Display 2019 32"). Owner is in `wheel`; `sudo -n -l` permits all exact forms called by `omarchy-brightness-display-apple` | agent-run |
| `displays.conf` & Omarchy helpers | `omarchy-mac 0.2.13-4` installs `/usr/share/omarchy-platform/displays.conf` (`backlight-skip display-pipe`, `backlight-skip 228600000.dsi.0`, `backlight-prefer apple-panel-bl`, `ddc-require-connector-ddc`). `omarchy-dev 4.6.0.r8996.gdfd2437-1` ships `omarchy-brightness-display`, `omarchy-brightness-display-apple`, `omarchy-brightness-display-ddc`, `omarchy-hyprland-monitor-focused-apple`, `omarchy-monitor-state`, `BrightnessKeys.qml`, and `media.lua`. With no Apple display attached, `omarchy-brightness-display-apple` exits `1` cleanly (`No Apple Display HID device found`) without hanging or touching `apple-panel-bl` | agent-run |

## Dispatch and DDC-skip behaviour (`source-read`)

1. **Keypresses and shell dispatch:** `BrightnessKeys.qml` handles only `^(eDP|LVDS|DSI)-` monitors
   in-process via `brightnessctl` and returns `false` for external monitors, so `shell.qml` falls
   back to `omarchy-brightness-display +5%` / `5%-`. The Monitor panel (`panels/monitor/Panel.qml`)
   and `omarchy-monitor-state` call `omarchy-brightness-display --monitor <name>`.
2. **Apple external display path precedes DDC:** `omarchy-brightness-display` evaluates
   `use_apple_display` (`! monitor_is_internal && omarchy-hyprland-monitor-focused-apple "$monitor"`)
   **before** `use_ddc_display` and `use_backlight_display`:
   - `omarchy-hyprland-monitor-focused-apple` matches `hyprctl monitors -j` entries where
     `.make == "Apple Computer Inc"` and `.model` matches `StudioDisplay|ProDisplayXDR|Studio XDR`.
   - `omarchy-brightness-display-apple` scans `/dev/usb/hiddev*` and `/dev/hiddev*`, caches the
     detected character device under `$XDG_RUNTIME_DIR/omarchy-brightness-display-apple.device`, and
     invokes `sudo asdcontrol` (`0.6.0`, scaling raw `0..60000` reads to percentage and passing
     `+N%`, `-N%`, or `N%` to HID feature report `1` / usage `0x820001`).
   - **Single-display `--detect` caveat:** `omarchy-brightness-display-apple` selects the first
     matching hiddev device (`awk ... { print $1; exit }`), so if multiple Apple USB displays are
     attached simultaneously, every Apple monitor would address the first detected hiddev node.
3. **`displays.conf` DDC skip and Stage-B nuance for non-Apple monitors:**
   `omarchy-brightness-display` reads `ddc-require-connector-ddc` from
   `/usr/share/omarchy-platform/displays.conf` and probes DDC only when
   `/sys/class/drm/card*-$monitor/ddc` exists, preventing slow SMBus walks on `i2c-0..2`. For Apple
   Studio Display / Pro Display XDR monitors, `use_apple_display` matches first and DDC is never
   called. For **non-Apple** external monitors on Stage-B `r3m.spk-1`, `apple-drm` now exposes
   `apple-dcp DDC` symlinks (`card2-DP-1..12/ddc -> i2c-4..15`, `card2-HDMI-A-1/ddc -> i2c-3`), so
   `ddc-require-connector-ddc` permits probing those connectors; note that `/dev/i2c-3..15` stay
   `root:i2c` `0660` with no `uaccess` ACL because `60-ddcutil-i2c.rules` matches PCI display devices
   (`ATTRS{class}=="0x03*"`) rather than `/devices/platform/display-subsystem`, and the owner user
   is not in `i2c` (outside `#74`, relevant only to non-Apple DDC monitors).

## Check script

`tests/hardware/k114s-apple-display-brightness-check.sh` (replica-tested in
`tests/hardware/test-apple-display-brightness-check.sh`) is read-only, writes no brightness levels
or files, never invokes `ddcutil`, and never prints monitor or USB serial numbers:

- Verifies kernel `CONFIG_USB_HIDDEV` and `CONFIG_USB_HID` (`K114S_CONFIG` or `/proc/config.gz`).
- Verifies `/usr/share/omarchy-platform/displays.conf` carries `ddc-require-connector-ddc`.
- Verifies `asdcontrol` (`--list-all` `0x5ac` support) and the three Omarchy brightness helpers.
- Verifies `sudo -n -l` allows the exact `asdcontrol` read/step forms without a password prompt.
- Summarizes `/sys/class/drm/card*-*` connectors and `ddc` nodes.
- When `/dev/usb/hiddev*` or `/dev/hiddev*` exists, runs `sudo -n asdcontrol --detect` and reads the
  current `BRIGHTNESS=` percentage read-only.
- When Hyprland is running, checks external monitors against `omarchy-hyprland-monitor-focused-apple`
  and flags any mismatch between Hyprland's Apple display identification and `hiddev` detection.

## Owner steps at the Mac (`owner-pending`)

Once USB-C host enumeration (`#60`, `#72`) and external DisplayPort output (`#23`) are verified and
an Apple Studio Display or Pro Display XDR is available:

1. **Unplugged baseline:**
   ```bash
   bash tests/hardware/k114s-apple-display-brightness-check.sh
   ```
   Expect exit `0`, `PASS` on kernel/platform/helpers/sudoers, and `INFO` that no `hiddev` node is
   present.
2. **Plug in over USB-C and focus the external display in Hyprland, then rerun:**
   ```bash
   bash tests/hardware/k114s-apple-display-brightness-check.sh
   ```
   Expect `PASS` on `asdcontrol --detect`, `BRIGHTNESS=` percentage readback, and
   `omarchy-hyprland-monitor-focused-apple`.
3. **Test brightness controls:** press `XF86MonBrightnessUp` / `XF86MonBrightnessDown`,
   `Shift + BrightnessUp/Down` (`100%` / `1%`), and `Alt + BrightnessUp/Down` (`+1%` / `1%-`) while
   the Apple display is focused, confirm the OSD tracks the change while `eDP-1` stays untouched, and
   test the Monitor panel brightness slider (`omarchy-monitor-state`).
4. **If `omarchy-hyprland-monitor-focused-apple` fails to match:** capture `make` and `model` (omit
   `serial`) from `hyprctl monitors -j` and paste the check output into `#74`.
