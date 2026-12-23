# Panel brightness

Works. The brightness keys, the slider in Omarchy's display panel and `brightnessctl` all drive one kernel
device, `apple-panel-bl`. The owner watched the panel follow every step on 2026-11-16.

The OLED has no backlight. The display coprocessor sets its light, and each picture the kernel sends carries
the level in nits. The scale is linear, from 0 to 1000; 1000 is the limit Apple's own device tree gives for
this panel.

## The floor

No request can take the panel below 10 nits: `brightnessctl set 0` reads back 10. That matters because Alt +
brightness down, held, asks for 0. The floor comes from the kernel's own tree for this Mac (`apple,min-brightness`
in the upstream `t6050-k114s.dts`), and `packaging/linux-k114s/check-package.sh` looks for the code that applies
it. The kernel says so at boot:

    brightness requests below 10 nits are raised to 10 nits

Turning the screen off is separate and still goes to 0.

## The level after a restart

The level you set is not kept over a restart. The kernel is not told which level the panel starts with, so it
reports 500 until the first change.

`systemd-backlight` would normally save the level at shutdown and write it back at boot. With no saved level it
writes the reported one, which may not be what the panel shows. One small file keeps that service off:

    d='/etc/systemd/system/systemd-backlight@backlight:apple-panel-bl.service.d'
    sudo install -d "$d"
    sudo install -m 644 linux/brightness/systemd/k114s-first-boot.conf "$d/"
    sudo systemctl daemon-reload

To have the level saved and restored after all:

    sudo install -d /var/lib/k114s-backlight
    sudo touch /var/lib/k114s-backlight/restore-enabled
    sudo systemctl start 'systemd-backlight@backlight:apple-panel-bl.service'

The last line matters. It stores nothing new, but it makes the service run, so the next shutdown saves your
level. Without it the next boot finds no saved level and writes 500. To stop again, remove `restore-enabled`.

## Check

    brightnessctl -d apple-panel-bl                                      # level and maximum
    journalctl -k -b | grep 'brightness requests below'                  # the floor is on
    systemctl status 'systemd-backlight@backlight:apple-panel-bl'        # "condition ... not met" is right

## If the screen is dark

1. Press a key or move the pointer: the screen may only be switched off.
2. Press Shift + brightness up (100 %).
3. Without seeing anything: Super + Return, type `brightnessctl -d apple-panel-bl set 50%`, press Enter.
4. Hold the power button until the Mac is off, then start it. A restart does not bring a bad level back.

If the kernel log says `DCP has crashed`, no level can be set until a restart.
