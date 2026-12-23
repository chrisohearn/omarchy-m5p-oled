# How hard the trackpad clicks

The trackpad does not move; a small motor makes the click. Clicking works, with the strength Apple's firmware chose. The kernel
lets you change it (since linux #1959, December 2026). Nobody has tried that on this Mac, so there is no recommended value yet.

The setting is one file with two numbers from 1 to 255, for pressing and letting go. `0,0` means the firmware's own strength.

    f=$(ls /sys/bus/hid/drivers/hid-apple-mtp-haptic/*/click_strength) && cat "$f"
    echo 160,100 | sudo tee "$f"      # takes effect at once; press the pad and compare
    echo 0,0 | sudo tee "$f"          # back to the firmware's strength

It survives sleep but not a restart. If the first command finds no file, the driver has not claimed the motor on this kernel.

Once a pair feels right, tell upstream: it belongs in this model's device tree, as `apple,click-strength` in an `actuator` node
under `mtp_hid`, and then every K114s gets it. Do not copy the numbers of another model. They belong to another motor.
