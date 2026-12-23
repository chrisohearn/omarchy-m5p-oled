# Wi-Fi (Apple N1)

Wi-Fi works on every boot and comes back after sleep (checked on 2026-12-10). The driver is `apple_centauri_t6050`; its
firmware is covered in [r3-firmware.md](r3-firmware.md). Still open: nobody has joined a 6 GHz network with this Mac.

- **6 GHz is on.** The radio offers 59 channels from 5955 MHz, passive until they hear an access point. The package
  `omarchy-aurora-firmware` points iwd at its own configuration (`30-aurora-n1-6ghz.conf`). The omarchy-mac file that
  switches 6 GHz off is still on the disk, but iwd does not read it.
- **The omarchy-mac Wi-Fi resume fix does not apply.** It reloads the driver of older Broadcom chips. On this Mac
  `/usr/lib/omarchy-mac/wifi-supported` fails and `omarchy-wifi-resume-fix.service` stays disabled. Both are right.
- `Could not register frame watch type 00b0 / 00d0: -95` in iwd's log is harmless: joins work.

Checks, all read-only, with addresses and network names left out:

    bash tests/hardware/k114s-wifi-check.sh status
    bash tests/hardware/k114s-wifi-check.sh resume   # after a sleep: link up, 3 of 3 pings, no failure since
    bash tests/hardware/k114s-wifi-check.sh 6ghz     # after joining a 6 GHz network from the Wi-Fi menu

If a 6 GHz join succeeds but the pings fail, this chip has the fault that made omarchy-mac switch 6 GHz off for the BCM4388.
Then switch it off here too: copy `/usr/lib/omarchy-aurora/iwd-n1/main.conf` to `/etc/iwd/main.conf`, which iwd reads instead,
and put `BandModifier6GHz=0.0` in its `[Rank]` section (not tried here).
