# Battery, charging, fans and processor speed

Battery state, charging, the charge limit, the fans and frequency scaling work. Sleep and the drain with the lid
closed are in [r3-lid-sleep-battery.md](r3-lid-sleep-battery.md), charging over USB-C in [r3-usb.md](r3-usb.md).

## Battery percentage

Everything shows the number of the SMC, Apple's power controller. It is the number macOS shows and the one the
charge limit uses.

UPower, which feeds the bar, would not use it. On every machine whose product name starts with "MacBook" it
ignores the kernel's percentage and works out its own, a workaround for Intel MacBooks. Here that was up to five
points off. `linux/power/k114s-upower-percentage` gives UPower, and nothing else, another product name:

    sudo bash linux/power/k114s-upower-percentage            # install, or repair after an update
    bash linux/power/k114s-upower-percentage --check         # compares UPower with the SMC
    sudo bash linux/power/k114s-upower-percentage --undo

## Charge limit

    omarchy battery charge limit          # show it
    omarchy battery charge limit 80       # stop at 80 %, start again at 75 %
    omarchy battery charge limit 100      # normal

The limit is saved in `/etc/udev/macsmc-battery.conf` and set again at every boot. The owner tried 80 over a
restart and then went back to 100 (2026-11-16).

The numbers to trust are the kernel's, `charge_control_end_threshold` and `charge_control_start_threshold` in
`/sys/class/power_supply/macsmc-battery/`. `upower -i` can go on printing `charge-end-threshold: 80%` with the
limit at 100.

## Charger

MagSafe charges and its light works. `/sys/class/power_supply/macsmc-ac/input_power_limit` is what the SMC
accepts from the charger, in millionths of a watt. It falls to 0 when the charger is pulled out.

## Power profiles and processor speed

Omarchy picks `performance` on the charger and `balanced` on battery, unless you chose a profile yourself: a
choice is remembered separately for charger and battery, in `~/.local/state/omarchy/powerprofiles/`. The owner's
Mac has `performance` saved for both, so it does not slow down on battery. Pick Balanced while on battery to
change that.

The profile sets the frequency governor. With `performance` the cores stay near their top speed (4.4 to 4.6 GHz)
even when idle. The kernel's own default is `schedutil`, which follows the load. Look at it with:

    powerprofilesctl get
    grep . /sys/devices/system/cpu/cpufreq/policy*/scaling_{governor,cur_freq}

Three things limit battery life whatever the profile. The kernel command line keeps unused clocks and power
domains on (`clk_ignore_unused`, `pd_ignore_unused`, `m5_pmgr_ro`), because the power manager may only be written
for the few devices in `m5_pmgr_allow`. It also has `idle=nop`. And Apple's deep sleep for the chip stays off.
Do not drop any of these by hand: they wait for upstream support.

## Fans and temperatures

The SMC runs the fans itself. Linux only reads them:

    grep . /sys/class/hwmon/hwmon*/fan*_input

They turn at about 2200 to 3900 rpm in daily use; the maximum is 8400 and 9072. Some of the 275 temperature
readings are for sensors this Mac does not have. They read 0 or -127 °C (`TAOC`, `TAOI`, `TAOJ`, `TAOP`, `TfCB`
and most `Tz1…`). Ignore them.

## Not measured

- How long the battery lasts, and what `balanced` saves on battery.
- Fan behaviour under a long full load.
