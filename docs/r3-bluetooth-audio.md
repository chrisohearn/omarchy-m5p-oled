# Bluetooth

Bluetooth works: pairing, music, and the headset microphone. The owner listened to AirPods Pro for a minute without a
break and heard his own recording back through them (2026-11-30).

## Linux has its own Bluetooth address

macOS and Linux share one Bluetooth chip. A headset keeps one key per address, and iCloud shares the macOS key between
Apple devices. With one address for both systems, macOS would overwrite the key Linux made, and the AirPods would stop
connecting in Linux. So Linux changes one bit of the factory address at every boot. The address is worked out from the
device tree and stored nowhere.

    sudo bash linux/bluetooth/k114s-bluetooth-install          # works from the next restart
    sudo bash linux/bluetooth/k114s-bluetooth-install --undo   # the factory address again from the next restart

After the first change, pair your devices again.

`20-k114s-noplugin.conf` pulls in `k114s-bt-address@hci0.service` before `bluetoothd` starts. Even if D-Bus starts
Bluetooth early, the service uses `udevadm wait` to give `hci0` up to 5 seconds to appear. The udev rule starts the
service only for the host controller (`ENV{DEVTYPE}=="host"`), so connecting a device won't start another copy.

The service sets the address and reads it back. If that fails, the factory address stays, and the file
`/var/lib/omarchy-k114s/bt-address-failed-<kernel release>` stops further tries on that kernel. Delete the file to try again.

The helper switches the controller on and off once before it sets the address. That is needed: for two seconds
after start the kernel keeps the controller up while it reports it as off. An address sent in that time is lost, and the
controller stays hidden until a restart.

The same drop-in disables two Bluetooth plugins. One (`hfp`) takes the channel WirePlumber needs for the headset
microphone. The other (`bap`, LE Audio) needs a feature this kernel does not have.

## Which microphone to use with AirPods

- Best: the 64 kHz microphone of the Pods app, `pods_input.a3063`.
- Otherwise leave the AirPods on music quality and use the Mac's own microphone.

The normal Bluetooth headset mode also works, but it turns the music down to call quality while a microphone is open.
Automatic switching to it is off on this Mac:

    wpctl settings --save bluetooth.autoswitch-to-headset-profile false

## Check

    bash tests/hardware/k114s-bt-audio-check.sh            # driver, address, profiles; changes nothing
    bash tests/hardware/k114s-bt-audio-check.sh --listen   # also asks what you hear

If the bar shows Bluetooth as off while `bluetoothctl show` says `Powered: yes`, run `omarchy restart shell`.

## Not tested

- Music while a big download runs over Wi-Fi. Both use the same chip; the `--listen` check asks for it.
- A long call, and Bluetooth after sleep.
- Older headsets that only have the 8 kHz call mode (CVSD).
