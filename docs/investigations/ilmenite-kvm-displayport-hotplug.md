# ilmenite DisplayPort hotplug lost after a KVM power cycle

**Status:** Open. Reported to Framework and drm/xe. Workaround: reboot after a KVM power cycle
**Date:** 2026-11-28
**Owner:** djacu
**Context:** Home desk setup in `docs/plans/completed/ilmenite-niri-desktop-implementation.md`

## Symptom

If the KVM is switched off and on while the laptop stays plugged into it, the laptop afterwards stops reporting
when the monitors on those ports are unplugged or plugged in. The reconnect after the KVM comes back is still
reported. The next unplug is not, and neither is any later unplug or replug. Suspend and resume do not clear this;
a reboot does.

This has two effects:

- After a replug the monitors stay dark until something forces a probe
  (`echo detect > /sys/class/drm/card0-DP-1/status`, or turning the output off and on in niri).
- Unplugged monitors still read as connected, so systemd-logind treats the laptop as docked
  (`HandleLidSwitchDocked=ignore` is the default) and a closed lid does not suspend.

## Setup

- Framework Laptop 13 Pro (Intel Core Ultra Series 3), BIOS 03.04, EC `sakura-3.0.4-34ebc93`, PD `1.0.0B`,
  kernel 6.18.64 with the `xe` driver, niri.
- Level1Techs Combo USB-C PD & DisplayPort 1.4 KVM (Triple Monitor) with its own 135 W supply. Desktop on input 1,
  laptop on input 2. Two USB-C cables to the laptop's left ports (EC ports 2 and 3, display ports TC1 and TC2), both
  in DisplayPort alt mode, driving two Dell U2718Q monitors. One cable also charges the laptop.
- The kernel takes no part in DP alt mode on this machine (no `intel_pmc_mux` or `typec_displayport`, no alt modes
  registered); the EC, the PD controllers and the SoC's Type-C subsystem handle it.

## Reproduction

1. Boot with both cables in and the KVM on input 2.
1. With the laptop still plugged in, switch the KVM off, wait 5 s, switch it on and select input 2. The disconnect is
   reported normally.
1. The KVM offers nothing on the laptop input for several minutes. Unplug both cables, wait 10 s, plug them back in.
   (Done in every run; whether it is needed was not tested.)
1. One to four minutes later the KVM's USB hub and both monitors come back. This connect is reported normally.
1. Unplug both cables. No disconnect is reported, and nothing after that is either.

This happened in all three runs on 2026-11-28 (11:01, 13:02, 13:35). It did not happen in:

- six cycles of plug in, s2idle suspend, wake with the KVM keyboard, unplug, after the reboot that cleared it;
- one KVM input switch to the desktop and back (17:41);
- turning one monitor off and on (17:47);
- plain unplugs, many times.

## Findings

No hotplug interrupt arrives for the unplug. With `drm.debug=0x106`, `xe` logs `pica hotplug event received` on both
ports when the KVM powers off and again when it comes back, and nothing for the unplug that follows.

The display engine's hotplug registers, read from the GPU's MMIO BAR at five points during the 13:35 run (offsets
from `drivers/gpu/drm/i915/display/intel_display_regs.h`):

| Register                           | Healthy    | KVM back   | 75 s after unplug | After forced probe | 20 min after unplug |
| ---------------------------------- | ---------- | ---------- | ----------------- | ------------------ | ------------------- |
| `PICAINTERRUPT_ISR`                | 0x00030000 | 0x00030000 | 0x00030000        | 0x00030000         | 0x00030000          |
| `PICAINTERRUPT_IMR`                | 0xfff0f0f0 | 0xfff0f0f0 | 0xfff0f0f0        | 0xfff0f0f0         | 0xfff0f0f0          |
| `PICAINTERRUPT_IIR`                | 0          | 0          | 0                 | 0                  | 0                   |
| `PICAINTERRUPT_IER`                | 0x000f0f0f | 0x000f0f0f | 0x000f0f0f        | 0x000f0f0f         | 0x000f0f0f          |
| `XELPDP_PORT_HOTPLUG_CTL` TC1 to 4 | 0x44       | 0x44       | 0x44              | 0x44               | 0x44                |

ISR bits 16 and 17, the DP alt mode hotplug status of TC1 and TC2, stay set after the cables are out, while the mask
and enables do not change. The driver's interrupt setup is intact; the live hotplug level never drops.

The PD side does see the unplug: `framework_tool --pdports` shows no contract and no alt mode on ports 2 and 3, and
the EC console logs `PORT_DISCONNECT` and `AC off`. The stale state therefore sits between the EC and PD controllers
and the display engine, in the SoC's Type-C path. The OS cannot tell whether the disconnect was not sent or was not
acted on.

While the ports are in this state the EC console logs `pl2 update fail` once a second. Both captures taken while it
was broken have it; three taken while hotplug worked, including the first after the clearing reboot, do not.

A forced probe reports the right state only because `intel_dp_detect` falls through to a DPCD read over AUX, which
times out after about 1.3 s per connector when nothing is attached.

### Kernel side

When the KVM powers off, TC2 loses hotplug first and TC1 about 3 s later. niri's probe of DP-1 meanwhile stalls on
AUX timeouts, so TC2's output is still enabled when the driver runs a Type-C link reset
(`intel_tc_port_link_reset_work`) on it. drm/xe #9595 reports the same link reset on Panther Lake laptops at
unplug. A KVM input switch at 17:41 also ran the link reset and hotplug kept working, so the link reset alone does
not cause this (one trial).

drm/i915 #14807 looked similar at first. Its Panther Lake case turned out to be KWin not disabling its last output,
fixed in KWin MR 9383, so it is not this failure.

## Attempted stopgap

`dp-reprobe.service` (commit 2538fe2) forced a probe of every DP connector 0, 3, 10 and 30 s after each Type-C
partner change. When the failure was reproduced with the service running, the laptop missed the KVM's return
instead. The EC reported both ports in DP alt mode with hotplug high, but the display engine's ISR read 0 and no
interrupt arrived. The probes may have disturbed alt mode entry; this was seen in one run and not proven. The service
was reverted in 3b6eb19. This result was not reported upstream, since it was only seen with the service running.

## Upstream

- FrameworkComputer/SoftwareFirmwareIssueTracker#319: the issue (2026-11-28) and three follow-up comments, with the
  debug log, register dumps and EC console captures attached.
- drm/xe #9595: two notes (2026-11-28) with the same debug logs, register dumps and EC console captures.

Raw captures are kept outside the repository; the copies attached upstream have the hostname stripped.
