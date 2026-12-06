# ilmenite hibernation verification

**Status:** Complete
**Date:** 2026-10-04
**Owner:** djacu
**Context:** Tasks 6 and 7 of `docs/plans/completed/ilmenite-hibernation-implementation.md`; design in `docs/plans/completed/ilmenite-hibernation.md`

## Install log

- Staged fingerprint: SHA256:kkTuWyYgjKxk+dXIuRF+DUjwTuSz2FgLzWlXY8cEYkk (ED25519); machine-id: 74131ab09e7c46aca49811afc213d2cd. Passphrase file checked: last byte `\n`.
- Host-id pre-seed: both `od` lines `4d a7 66 11`.
- Install: 2026-10-04, nixos-anywhere from argentite; prompts at first boot: 1 (`Please enter passphrase for disk disk-disk1-swap (cryptswap)`), prompt
  named cryptswap; anything odd in the disko or nixos-install
  output: none reported.
- Post-install checks: all passed (read-only over SSH at 10.0.10.85): `resume=/dev/mapper/cryptswap`, no `nohibernate`; swap `/dev/dm-0` 68G = `/dev/mapper/cryptswap`, `Options=defaults,discard=once`, active; `encryption off`; hostid `1166a74d`; machine-id and fingerprint as staged; no failed units; `zpool status` ONLINE on `dm-uuid-CRYPT-LUKS2-...-cryptzroot`; sleep.conf and powerdevilrc as evaluated. logind `CanSuspendThenHibernate` answered `challenge` over SSH, which is polkit for a non-local caller; Plasma treats `challenge` like `yes`.
- `BAT1/alarm` at first boot: `480000`, greater than zero, so systemd takes the firmware alarm path; test 3 decides whether Task 7a is needed.

## Tests

The owner runs the (ilmenite) commands in fish on the laptop; the executor
runs the (argentite) commands in bash over SSH, read-only. systemd-sleep's
path decisions are debug-level messages, so each session that includes
tests 3, 4, or 5 starts with the session setup below and ends with its
removal. The drop-ins live in `/run`: a resume keeps them, a cold boot
drops them, so repeat the setup after any reboot.

Session setup (ilmenite):

```fish
sudo mkdir -p /run/systemd/system/systemd-suspend-then-hibernate.service.d
printf '[Service]\nEnvironment=SYSTEMD_LOG_LEVEL=debug\n' | sudo tee /run/systemd/system/systemd-suspend-then-hibernate.service.d/debug.conf
sudo systemctl daemon-reload
```

Session teardown (ilmenite):

```fish
sudo rm -rf /run/systemd/system/systemd-suspend-then-hibernate.service.d /run/systemd/sleep.conf.d
sudo systemctl daemon-reload
```

### 1. Cold boot ordering

(ilmenite) Reboot, count prompts. Then:

```fish
journalctl -b -o short-monotonic -u systemd-cryptsetup@cryptswap.service -u systemd-cryptsetup@cryptzroot.service -u systemd-hibernate-resume.service -u zfs-import-zroot.service -u rollback-root.service --no-pager
journalctl -b -p warning --no-pager | grep -i 'ordering cycle'
```

Pass: one prompt; in the first listing `systemd-cryptsetup@cryptswap.service`
finishes before `systemd-hibernate-resume.service` starts (the resume unit
binds to the swap mapper, not the pool one, so `cryptzroot` may finish
later); the resume unit and `systemd-cryptsetup@cryptzroot.service` both
finish before `zfs-import-zroot.service` starts; the import finishes before
`rollback-root.service` starts. The second command prints nothing. (PID 1 logs
units by description, so the unit filters are what make the first command
show them.)

### 2. Hibernate and resume, cold ARC and warm ARC

(ilmenite) `/tmp` lives on the root dataset, which is rolled back on every
cold boot, so a marker there survives a resume and nothing else:

```fish
date -u > /tmp/hibtest-marker; cat /tmp/hibtest-marker; cat /proc/uptime
systemctl hibernate
```

Power on. One prompt. Then:

```fish
cat /tmp/hibtest-marker; cat /proc/uptime
sudo dmesg | grep -i -E 'ACPI (BIOS )?Error|_WAK|BERT|Hardware Error' | head
sudo dmesg | grep -i -E 'sleep state S4|failed to restore|dpm_run_callback|spd5118' | tail -n 8
```

Pass: marker from before the hibernate, uptime continued, no ACPI errors,
S4 entry and wake lines present. Note whether `spd5118` still returns `-6`.

Warm ARC: the ARC cap at this pin is RAM minus 1 GiB, about 63 GiB. Write a
random file of 50 GB, read it twice, confirm the ARC holds most of it, then
hibernate again the same way. This pushes saveable memory well past the
kernel's half-of-RAM image limit, so the ARC shrinker must give memory back.

```fish
dd if=/dev/urandom of=/home/djacu/arcfill bs=1M count=50000 status=progress
cat /home/djacu/arcfill > /dev/null; cat /home/djacu/arcfill > /dev/null
grep -E '^(size|c_max) ' /proc/spl/kstat/zfs/arcstats
date -u > /tmp/hibtest-marker; systemctl hibernate
```

After the resume: marker present; `sudo dmesg | grep -i -E 'hibernation|Image' | tail -n 12` shows the image page count and no "Image allocation" or "Not
enough" error. Then `rm /home/djacu/arcfill`.

### 3. suspend-then-hibernate with a short delay

(ilmenite) Session setup first. Then a runtime-only sleep override, no
rebuild:

```fish
sudo mkdir -p /run/systemd/sleep.conf.d
printf '[Sleep]\nHibernateDelaySec=2min\nSuspendEstimationSec=2min\nHibernateOnACPower=yes\n' | sudo tee /run/systemd/sleep.conf.d/test.conf
date -u > /tmp/hibtest-marker; systemctl suspend-then-hibernate
```

Expected: suspend; after about two minutes the machine wakes by itself and
powers off (hibernated). Power on, one prompt, session back. Then:

```fish
cat /tmp/hibtest-marker
journalctl -b -u systemd-suspend-then-hibernate.service --no-pager | grep -i -E 'alarm|APM Timer|wakeup|Timer fired|timeout|estimat|hibernat|suspend' | head -n 40
sudo rm /run/systemd/sleep.conf.d/test.conf
```

Pass: marker present; the debug log shows which path systemd took
(firmware alarm or timer) and, on the alarm path, "Woken by APM Timer"
rather than a silent exit after the wake. If the alarm path misjudged the
wake, which shows as the machine coming back awake after two minutes with
no hibernate and Plasma re-suspending it about ten seconds later, record
it and run Task 7a before test 4.

### 4. Lid on battery

(ilmenite, session setup active) Unplug.
`cat /sys/class/power_supply/BAT1/charge_now`, close the lid for ten
minutes, open it. Pass: `journalctl -b -u systemd-suspend-then-hibernate.service --no-pager` shows one suspend entry
and no hibernate; `charge_now` dropped by about 0.1 %.

Overnight: `cat /sys/class/power_supply/BAT1/charge_now; date`, close the
lid unplugged, leave it. In the morning the machine is off. Power on, one
prompt, session back; `charge_now` again. Pass: the debug log shows the
hibernate about 3 h after the lid close, and the total drop is about 1.5 %
plus the hibernate.

### 5. Lid on AC, then unplug

(ilmenite, session setup active) Plugged in through the hub, no external
monitor. Close the lid for more than three hours, open it:

```fish
journalctl -b -u systemd-suspend-then-hibernate.service --since -5h --no-pager | grep -i -E 'suspend|wake|Timer fired|AC power|hibernat' | head -n 40
```

Pass: a wake about every three hours, each logged as the timer firing on
AC and followed by a new suspend, no hibernate. Then close the lid again,
unplug the hub after ten minutes, and leave it. Pass: within three hours
the machine is off; power on, one prompt, session back. Run the session
teardown afterwards.

### 6. logind and Plasma agree

(ilmenite)

```fish
busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanSuspendThenHibernate
cat /sys/class/power_supply/BAT1/alarm
```

Pass: `s "yes"` from the Plasma session (`challenge` when asked over SSH, which Plasma also accepts). System Settings, Power Management, "When sleeping, enter"
shows "Standby, then hibernate" for both the AC and the battery tabs, and
the low-battery tab's lid action shows Hibernate. Record the alarm value.

### 7. KVM, lid closed

(ilmenite on the hub with the KVM's monitor) Close the lid: nothing happens
(clamshell). Switch the KVM away and wait a minute. Record whether the
laptop suspended (the monitor disappeared) or kept running (EDID emulation).
If it suspended, press a key on the hub keyboard: record whether that woke
it. Then, with the lid still closed, `systemctl hibernate` from the laptop
over SSH, power on, and record where the passphrase prompt appeared,
internal panel or external monitor.

### 8. Discard on cold boot

(ilmenite) After any cold boot:

```fish
systemctl show -p Options -p ActiveState dev-mapper-cryptswap.swap
set dm (basename (readlink -f /dev/mapper/cryptswap)); cat /sys/block/$dm/queue/discard_granularity
```

Pass: `Options=defaults,discard=once` and `ActiveState=active` (Review Focus 7);
the granularity is greater than `0`, so the discard reaches the drive
through dm-crypt.

## Results

| Test | Date       | Result               | Notes                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ---- | ---------- | -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 2026-10-04 | pass                 | First boot after the reinstall: one prompt. Journal (monotonic): cryptswap finished 17.16 s, resume unit ran 17.16 to 17.17 s, cryptzroot finished 19.04 s from the cached passphrase, import 19.04 to 19.26 s, rollback 19.26 to 19.32 s. No ordering cycle.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 2a   | 2026-10-05 | FAIL                 | Cold ARC, `systemctl hibernate` from Plasma: the image was written (3.7 GB in 6.15 s, 1.2 GB compressed), then `btintel_pcie 0000:00:14.7` timed out entering D3 ("Timeout (3000 ms) on alive interrupt for D3 entry", `pci_pm_poweroff` returned `-16`) and the kernel logged "Wakeup event detected during hibernation, rolling back"; the machine never powered off and the session continued, which is why the marker and uptime looked intact. The stick test passed because no Bluetooth daemon had the controller up. Known upstream: the driver intermittently returns `-EBUSY` from its freeze, suspend, and poweroff callbacks on Lunar Lake and Panther Lake controllers; patch "fix stale cache in set_dxstate fallback check" was merged to bluetooth-next on 2026-09-29, not in 6.18.49; the documented workaround is unloading the module around sleep. |
| 2b   | 2026-10-05 | pass                 | Same hibernate with `modprobe -r btintel_pcie` run first (the upstream workaround): power light out, one prompt, session and marker back, no rollback in the log; `modprobe btintel_pcie` afterwards brought the controller back. Fix committed: `systemd.services.btintel-pcie-sleep` unloads the module before `sleep.target` and reloads it when the target is torn down after resume. Re-run of test 2 (cold and warm ARC) follows the owner's switch.                                                                                                                                                                                                                                                                                                                                                                                                             |
| 2c   | 2026-10-05 | pass                 | Cold ARC after the switch to f98d559, no manual steps: `btintel-pcie-sleep` started before the sleep (20:34:39) and stopped after the resume (20:35:32), image written, power off, one prompt, session and marker back, no rollback, Bluetooth controller present. `spd5118` restore `-6` remains, cosmetic.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| 2d   | 2026-10-05 | FAIL                 | Warm ARC: 50 GB random file read twice, `size` 55.2 GB of `c_max` 65.8 GB. `systemctl hibernate` aborted at preallocation in two seconds: "Image allocation is 5925659 pages short" (about 23 GB), screen flashed, back to the lock screen, nothing written. The ARC shrinker is unlimited at the pin but the kernel's one reclaim pass cannot shed tens of gigabytes. Fix committed: `zfs_arc_max` = 16 GiB via `boot.extraModprobeConfig`, copied into the initrd. Re-run follows the owner's switch with the cap applied live.                                                                                                                                                                                                                                                                                                                                      |
| 2e   | 2026-10-05 | pass                 | Warm ARC after the switch to 6aac993 with the cap applied live: same 50 GB file read twice, `size` 17.17 GB at `c_max` 17.18 GB. Preallocation succeeded, image written, power off, one prompt, session and marker back; the restore phase and the Bluetooth unit's stop both logged after the resume, no rollback. Test 2 complete.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 3a   | 2026-10-05 | FAIL                 | Two-minute override, debug logging on, AC. Alarm path (`BAT1/alarm` 480000): "Set timerfd wake alarm for 2min", suspend at 20:52:13, wake at 20:54:12 (the timer, to the second), then "System returned from sleep operation" and the service finished without hibernating. Recorded then: the SMBIOS wake-up type did not read as the timer, so systemd treated the wake as manual. The Series 1 report (SoftwareFirmwareIssueTracker#29) reproduced on Series 3. Task 7a applied: udev rule sets `BAT1/alarm` to 0 so systemd takes the timer path. Corrected 2026-12-06: the missed timer of test 5a; the suspend lasted 119.289 s of the 120 s timer (journal). The alarm path hibernates on that timer too (`src/sleep/sleep.c`, the same in 261.2 and 262), so the alarm did not cause the miss, nor did Task 7a fix it. 3b's suspend lasted 120.104 s.          |
| 3b   | 2026-10-05 | pass                 | After the switch to 7a68361, `BAT1/alarm` 0. Timer path: suspend 21:00:27, timer wake 21:02:27, "Attempting to hibernate", `HibernateLocation` EFI variable written, hibernate performed, power off; resume 21:04:30 after the power button and one prompt, marker intact. Debug-level noise only: no stored discharge rate yet (falls back to the estimation interval), the EFI variable existence probe, and an ignored timestamp update on efivarfs.                                                                                                                                                                                                                                                                                                                                                                                                                |
| 1b   | 2026-10-04 | pass                 | Cold boot with the final config (7a68361): one prompt, answered at the pool container this time; cryptzroot finished 50.33 s, cryptswap 52.20 s from the cache, resume unit 52.21 to 52.22 s, import 52.22 to 52.46 s, rollback 52.46 to 52.53 s, no ordering cycle. `BAT1/alarm` 0 and `c_max` 16 GiB from boot.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 8    | 2026-10-04 | pass                 | After the cold boot: `dev-mapper-cryptswap.swap` active with `Options=defaults,discard=once`; the mapper's `discard_granularity` is 512, so the discard reaches the drive through dm-crypt.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 6    | 2026-10-04 | pass                 | From a terminal in the Plasma session: `CanSuspendThenHibernate` answers `s "yes"` (over SSH it answers `challenge`, since polkit grants sleep actions without a password only to the local active session; Plasma's own processes fall back to that session). The Power Management page shows "Standby, then hibernate" on the AC and battery tabs and Hibernate as the low-battery lid action. `BAT1/alarm` is 0 by the udev rule.                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 4a   | 2026-10-04 | pass                 | Ten minutes on battery, lid closed: suspend 21:19:09, resume 21:30:00 on lid open, no hibernate. `charge_now` 4727000 to 4719000 (about 0.17 %, s2idle). systemd's whole-percent estimator reported "not discharged" and stored no rate; the 3 h estimation interval equals the deadline, so nothing changes.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 4b   | 2026-10-05 | pass                 | Overnight on battery: lid closed 21:33:29 PDT at `charge_now` 4711000, unplugged, timer armed for 3 h ("Set timerfd wake alarm for 2h 59min 59s"). 00:33:29: "HibernateDelaySec timeout reached, proceeding to hibernate", `HibernateLocation` written, hibernate performed. Powered on 07:46 with one prompt, session back; `charge_now` 4661000: a 1.06 % drop for 3 h of s2idle plus the hibernate, nothing for the 7 h off.                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 5a   | 2026-10-05 | pass, with a finding | Docked on AC through the hub, no monitor, lid closed 07:49:24, timer 3 h. At 10:49:24 the timer woke the machine but systemd's zero-timeout poll of its timer descriptor saw no expiry, so it treated the wake as manual and ended the sleep operation (systemd issue #38193, open; the reporter's fix is a 500 ms poll timeout). Plasma's lid re-check re-ran the lid action at 10:49:56: "On AC power with HibernateOnACPower=no, resetting hibernate timer", new 3 h timer, suspend again. Lid opened 11:42:02. Net behaviour on AC as designed, with about 30 s awake per cycle instead of a moment. On battery a lost race delays the hibernate by 3 h per miss; the overnight run won the race without the hub attached. Decision 2026-10-05: accept and observe; revisit if misses show up on battery or when a fixed systemd reaches the pin.                  |
| 5b   | 2026-10-05 | pass                 | Lid closed on AC through the hub 11:54:47 (AC reset, 3 h timer). Unplugging the hub at 12:09:54 woke the machine (USB hot-unplug is a wake source); Plasma re-ran the lid action at 12:10:04 on battery with a fresh 3 h timer. 15:10:05: timer wake registered, "Attempting to hibernate", hibernated. Powered on 19:07:13, one prompt, session back. A sleeping laptop that gets unplugged hibernates 3 h after the unplug.                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 7    | 2026-10-05 | pass                 | Level1Techs KVM, DisplayPort passthrough without EDID emulation, two USB-C cables for displays and USB, power delivery from the KVM. Lid closed with the KVM on ilmenite: keeps running (clamshell). Switching the KVM away: the display vanishes and Plasma runs the lid action, so ilmenite sleeps. Switching back does not wake it; a key on the KVM keyboard does, once a separate USB-C power cable is removed (with it present neither ilmenite nor malachite woke on the keyboard; the KVM's own power delivery suffices). Resume from hibernation always needs the lid open, since the power button is on the keyboard deck, so the prompt appears on the internal panel.                                                                                                                                                                                      |
| 2f   | 2026-11-16 | FAIL                 | Normal use on 6.18.49. On the reload after an s2idle resume (21:10:11) the probe oopsed: a GP1 mailbox interrupt arrived before the driver had its hci device ("Bluetooth: null: Received gp1 mailbox interrupt") and the IRQ thread dereferenced NULL in `btintel_pcie_dump_debug_registers`. Probe failed with `-62` and its cleanup waited in `__synchronize_irq` for the dead IRQ thread, leaving `modprobe` unkillable in D state. As the unit's ExecStop it kept `btintel-pcie-sleep` in "stopping": the lid closed at 21:10:24 and the sleep job waited until 21:23:42. That suspend and the next at 08:00 failed in the freezer after 20 s. Rebooted 08:22. The only hang in 175 reloads, 2026-10-04 to 2026-11-28. Fix committed: the reload runs in its own unit, `btintel-pcie-reload`, queued from ExecStop without waiting; a hang still needs a reboot.  |
|      |            |                      |                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |

## Decision

Pass. All eight tests pass against the spec's exit criteria, three of them
only after changes the hardware forced: the btintel_pcie driver is unloaded
around every sleep (`btintel-pcie-sleep`), the ZFS ARC is capped at 16 GiB,
and the firmware battery alarm is disabled by a udev rule so systemd uses its
own timer. One accepted limitation remains: systemd can miss its own timer
wake (issue #38193), which Plasma repairs within half a minute; on battery
that can delay a hibernate by one delay period. Measured: an overnight on
battery cost 1.06 % for three hours of s2idle plus the hibernate; a docked
laptop unplugged while asleep hibernated three hours after the unplug.

Corrected 2026-12-06. The battery alarm rule was not a change the hardware
forced, so two changes were forced, not three: test 3a failed on the timer
miss named above and not on the alarm (see its entry). The rule is still in
the Framework 13 Pro module, and its comment there says what it does.

The timer miss was looked at again the same day. Of the 32 timed wakes
between 2026-10-04 and 2026-12-05, 9 did not hibernate, at most two in one
stretch of suspend. Upstream has no fix: systemd pull request 44650 is open
and waits on the question whether the kernel should change, and the kernel
lists treat a wake up to a second early as expected. The limitation stays
accepted. A miss costs one more delay period in suspend, about 0.4 W for 30
minutes at the current delay.
