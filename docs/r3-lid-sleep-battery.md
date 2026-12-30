# Closing the lid, and sleep

| | Lid closed on battery | Lid closed on power | With an external display |
| --- | --- | --- | --- |
| Ordinary start | sleeps, unless a program blocks sleep | locks and stays awake | stays awake |
| Trial start (a kernel or a Stage 2 [tried once](k114s-boot.md)) | locks | locks | stays awake |

- **Sleep is light.** The programs stop and the processor idles, but memory, Wi-Fi and storage keep their power
  (suspend-to-idle, `freeze`). The installed kernels have no deeper sleep, and hibernation stays off.
- **It will not last a weekend.** In December 2026 the lid stayed closed for about two days with a full battery at the start, and the
  Mac never logged a wake. The battery was almost empty at the next start. Most likely it ran flat asleep, which means about
  2 % an hour or more. That is not proven: a hang while asleep would look the same. When you are away for more than a night,
  shut down or leave it on the charger.
- **Working agents keep it awake, and that drains the battery.** While any program blocks sleep, as T3 Code does when agents work,
  closing the lid on battery does not put the Mac to sleep. The Suspend menu entry and `systemctl suspend` are refused too.
  `systemd-inhibit --list` shows who blocks: `sleep` with mode `block`.
  - This comes from `LidSwitchIgnoreInhibited=no` in `/etc/systemd/logind.conf.d/50-k114s-lid-honour-inhibit.conf`, on the Mac since
    2026-12-29 and loaded without a restart. `k114s-lid-sleep check` and P9 pass with it (agent-run).
  - **Not tested yet:** closing the lid on battery with agents working, and again with them idle.
  - `k114s-lid-sleep undo` leaves this file alone. To take it out:
    `sudo rm /etc/systemd/logind.conf.d/50-k114s-lid-honour-inhibit.conf && sudo systemctl kill -s HUP systemd-logind`
- The Suspend menu entry sleeps on power too. The rules above are only for the lid. The moon key does nothing.

## How trial starts are kept awake

A new kernel or Stage 2 might not wake up, so a trial start must never sleep. That is why sleep is closed by default and
opened again at every ordinary start. If something goes wrong on the way, it stays closed.

| Lock | Ordinary start | Trial start |
| --- | --- | --- |
| hibernate, hybrid-sleep and suspend-then-hibernate targets masked in `/etc` | closed | closed |
| `/etc/systemd/sleep.conf.d/30-k114s-r3a-trial.conf`: `AllowSuspend=no` | opened by a `40-k114s-lid-sleep.conf` in `/run` | closed |
| `/etc/systemd/logind.conf.d/30-k114s-r3a-trial.conf`: the lid locks | opened by a `40-k114s-lid-sleep.conf` in `/run` | closed |
| `suspend.target` | open | masked in `/run` |

`k114s-lid-sleep-gate.service` decides early in every start, before logind. `/run` is empty then, so if it does not run, the
locks in `/etc` hold. A start is a trial when `/proc/device-tree/chosen/aurora,trial` exists, or when it is the first one
after `k114s-boot-once arm` and Limine started the entry that was asked for, or did not say which. The start after that is
ordinary again, even if that entry is now the default. `k114s-boot-once clear` drops the record of a request only after it has
seen that both copies of the request are gone.

On power, a trial start is locked by Omarchy's own lid script, not by logind: Omarchy's `30-lid-external-power.conf` sorts
after our file and tells logind to leave the lid alone.

## Look, install, undo

The source is in `linux/r3a-trial/` (an old name; the tools are current).

    sudo /usr/local/lib/omarchy-k114s/k114s-lid-sleep status   # ordinary or trial, and which locks are open
    sudo /usr/local/lib/omarchy-k114s/k114s-lid-sleep check    # exit 0 only if no trial start could sleep; P9 runs it
    sudo sh linux/r3a-trial/k114s-lid-sleep install            # from this repo; also updates k114s-boot-once
    sudo /usr/local/lib/omarchy-k114s/k114s-lid-sleep undo     # all sleep off again

`install` and `undo` work at once, without a restart. Run `install` on an ordinary start with no one-shot pending. `close` shuts
sleep off until the next start. `open` refuses on a trial start unless you add `--force`.

## Test it after a new kernel or Stage 2

Save your work and connect power. Do the steps in order and stop at the first FAIL: a sleep that never ends leaves no log.

1. `tests/hardware/k114s-sleep-check.sh status`: the panel is `eDP-1` and nothing blocks `handle-lid-switch`.
2. `sudo tests/hardware/k114s-sleep-check.sh pm-test freezer`, then `devices`, then `platform`. Each comes back after about five
   seconds and prints `RESULT: PASS`.
3. `sudo tests/hardware/k114s-sleep-check.sh cycle`: wait 20 seconds, then press a key.
4. On battery, with no program blocking sleep, close the lid for 30 seconds and open it. The lock screen appears, Wi-Fi and Bluetooth reconnect, and
   `/sys/power/suspend_stats/success` is one higher.

| What you see | What to do |
| --- | --- |
| It does not wake | Hold the power button for about ten seconds, then start it again |
| It wakes without Wi-Fi, and the log says `adopted link lost during suspend-to-idle` | Restart; Linux cannot bring that link back |
| It wakes by itself with the lid closed, a fraction of a second after going to sleep | A false "lid open" report. The kernel option `macsmc_input.lid_wake_settle_ms=2000` makes the driver wait, as another model needs |

## What has been seen on this Mac

- 2026-11-24, owner, kernel r3d: all three `pm-test` levels and two real sleeps, woken by a key and by the lid.
- 2026-12-10, agent-run, kernel r3l.spk: the same levels and one sleep ended by a timer. The panel at 120 Hz, Wi-Fi,
  Bluetooth and the speaker guard came back.
- 2026-12-29, kernel r3s.spk, an ordinary start: the owner closed the lid on battery from about 6:47 to 6:56 p.m. B.C. time. The log
  shows `PM: suspend entry (s2idle)`, then `PM: suspend exit` about nine minutes later, when the lid opened. The desktop came back, and
  the network was up again seven seconds after waking (agent-run, from the log).
- **Still open:** nobody has measured the drain; nine minutes are too short for that (note the battery, sleep for a few hours, note it
  again). A deeper sleep is worth looking at only if it is clearly above 2 % an hour.
