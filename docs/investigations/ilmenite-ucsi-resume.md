# ilmenite UCSI resume failure

**Status:** Worked around with a local kernel patch; reported to Framework; kernel patch not yet sent upstream
**Date:** 2026-11-27 to 2026-11-28
**Owner:** djacu
**Context:** Home desk setup in `docs/plans/completed/ilmenite-niri-desktop-implementation.md`. Fix:
`overlays/fixes/linux-ucsi-resume/`.

## Symptom

After some resumes from s2idle the kernel logs, 10 s after the resume:

```
ucsi_acpi USBC000:00: failed to re-enable notifications (-110)
```

From then on the UCSI driver logs nothing when a USB-C cable is plugged or unplugged, and its power supplies keep
their last state. With the charger unplugged, `ACAD` reads offline but `ucsi-source-psy-USBC000:004` still reads
online, so `systemd-ac-power` answers "yes". `nixosConfigurations/ilmenite/hibernation.nix` sets
`HandleLidSwitchExternalPower=ignore`, so closing the lid on battery no longer suspends the laptop. The idle
suspend in `homeModules/programs/noctalia/module.nix` waits while `systemd-ac-power` answers "yes", so it never
fires either. Display and USB data keep working.
Reloading the driver (`modprobe -r ucsi_acpi && modprobe ucsi_acpi`) recovers.

## Setup

- Framework Laptop 13 Pro (Intel Core Ultra Series 3), kernel 6.18.64.
- BIOS 03.04 (2026-10-16), EC `sakura-3.0.4-34ebc93`, PD controllers `1.0.0B`, retimers `0xCF`.
- A Level1Techs USB-C KVM on the two left ports (EC ports 2 and 3). One of the two cables charges the laptop at
  20 V 3 A.

On BIOS 03.02 (PD `1.0.0A`) there was a second failure: after boot the KVM did not enumerate at all until the driver
was reloaded and the cable replugged. The first plug after updating to 03.04 worked without a reload. The resume
failure described here persists on 03.04.

The `unknown error 256` and `GET_CABLE_PROPERTY` messages that UCSI logs on every plug, working or not, are unrelated.

## Findings

In 6.18.64, `ucsi_resume_work()` sends `SET_NOTIFICATION_ENABLE` once, waits up to `UCSI_TIMEOUT_MS` (10 s) for the
completion notification, and on failure logs the error and returns. Nothing retries or resets the PPM.
`ucsi_init()`, which runs when the driver loads, resets the PPM by polling first, which is why a reload recovers.

Kprobes on `ucsi_acpi_notify`, `ucsi_notify_common` and `ucsi_resume_work`, plus the `ucsi` trace events, over
two resumes on 2026-11-27:

| Resume   | After `ucsi_resume_work`                                                                                             |
| -------- | -------------------------------------------------------------------------------------------------------------------- |
| 23:02:15 | ACPI notify 29 ms later with CCI `0x80000000` (command complete); `GET_CONNECTOR_STATUS` answered in ~20 ms per port |
| 23:04:07 | no `ucsi_acpi_notify` call at all for more than 50 s, including through a cable unplug and replug                    |

During the failure the EC's other event path still worked, since `ACAD` followed the unplug. The EC therefore stops
raising UCSI notifications after the resume and does not raise them again until the PPM is reset. The OS cannot see
why the firmware does this.

Mainline commit a2463e239443 ("usb: typec: ucsi: allow retries of ucsi_resume_work", v7.4-rc1, not in 6.18.y)
retries the command up to four times, 500 ms apart, which covers about 42 s. It would not have recovered the failing
resume above, where the PPM stayed silent for more than 50 s, and it never resets the PPM.

## Fix

`overlays/fixes/linux-ucsi-resume/` patches `linux_6_18`, so argentite, cassiterite, ilmenite, malachite and
scheelite all carry it. When re-enabling
notifications fails on resume, the patch resets the PPM by polling, as `ucsi_init()` does, and tries once more. Three
versions were tested on the laptop:

1. Reset and retry. Recovered, but when cables had been plugged in during sleep, one port's partner and power supply
   stayed missing until a replug. A trace showed queued connector change work running `GET_CONNECTOR_STATUS` between
   the reset and the re-enable, where it timed out, and the re-check after resume skipping ports without a partner.
1. Hold `ppm_lock` across the reset and the re-enable, and after a reset check every connector.
1. Version 2, plus `ucsi_check_connection()` comparing with the registered partner instead of the cached status,
   because a trace showed the connector change handler storing a connected status after the reset without
   registering the partner.

Version 3 is the one carried. Pass criteria on a failing resume: `resetting PPM` logged and no
`GET_CONNECTOR_STATUS failed`; both KVM ports have a partner; the charging port's UCSI power supply is online; after
unplugging both cables all UCSI power supplies read 0, `ACAD` reads 0 and `systemd-ac-power` answers "no". The test
module passed at 09:12:49 on 2026-11-28, and the installed kernel recovered twice the same morning (10:11, 10:25)
with no errors afterwards.

The case where connector change work takes `ppm_lock` before the reset was not tested. It should time out once
after 10 s, and the re-check should then correct the state.

## Upstream

- Framework: FrameworkComputer/SoftwareFirmwareIssueTracker#286 describes the same failure on BIOS 03.02. A comment
  with the setup, traces, patch and results was posted on 2026-11-28. #295 reports the failure persisting on 03.04.
- Kernel: the patch has not been sent. Mainline has rewritten `ucsi_resume_work()` around the retries in
  a2463e239443, so it needs rebasing onto that first.

Raw traces and EC console captures are kept outside the repository.
