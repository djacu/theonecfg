# ilmenite wake from USB: KVM keyboard and plug-in

**Status:** Fixed with a local kernel patch and a udev rule. Not tested with a dock; kernel patch not sent upstream
**Date:** 2026-11-28
**Owner:** djacu
**Context:** Home desk setup in `docs/plans/completed/ilmenite-niri-desktop-implementation.md`. Fix:
`overlays/fixes/linux-xhci-built-in-wake/` and the USB hub rule in `nixosConfigurations/ilmenite/power.nix`.

## Goal

With the laptop asleep in s2idle at the desk:

1. a key on the keyboard attached through the KVM wakes it;
1. plugging in the KVM or a dock wakes it, so closing the lid away from the desk and plugging in at the desk
   brings the monitors up without opening the lid.

## Keyboard wake

The keyboard had wakeup enabled, but the hubs between it and the controller did not:

| Device                           | `power/wakeup`            |
| -------------------------------- | ------------------------- |
| KVM keyboard, 3-5.1.2            | enabled                   |
| KVM virtual hub 09ea:0130, 3-5.1 | disabled                  |
| KVM outer hub 05e3:0610, 3-5     | disabled                  |
| usb3 root hub                    | disabled (kernel default) |
| xHCI controller, 00:14.0         | enabled                   |

Hubs start with wakeup off and do not pass on a keyboard's wake signal. Enabling wakeup on the two hubs was enough;
the root hub can stay off for this. This was tested by hand and then with a udev rule. Switching the KVM to the
other computer and back does not wake the laptop, because the KVM keeps its USB devices attached to the laptop and
only the DisplayPort signal changes.

## Plug-in wake

Waking on a new connection needs the root hub's wakeup enabled. When it is, `xhci_bus_suspend()` in
`drivers/usb/host/xhci-hub.c` sets wake on disconnect on every port with a device and wake on connect on every empty
port. There is no per-port setting.

With the usb3 root hub armed, every suspend ended within about a second (three in a row on 2026-11-28 at 09:28). An
xHCI port status trace showed that the webcam's port, 3-6, goes to not-connected in s2idle and that its wake on
disconnect fires at once. The webcam (Framework Laptop Webcam Module 2nd Gen, 32ac:001c) drops off USB on every
s2idle, which is also why each resume logs `usb 3-6: reset`. The camera privacy switch does not remove it from USB
on this model.

The ACPI tables do not show the OS powering the camera off. Its node, `\_SB.PC00.XHCI.RHUB.HS06.ECAM`, has only
`_ADR`, `_UPC` and `_PLD`, with no power resources. The xHCI `_PS3` hooks (`UPRU`, `PS3X`) are not defined. The
modern standby `_DSM` entry function (function 7), apart from debug output, only sets a flag, `CSST`, in the I/O
region at 0xE00 and sleeps 210 ms. The likely explanation is that the EC or a board power rail cuts the camera when
the SoC enters S0ix, but that was not proven.

To check whether anything else would wake the laptop, port 3-6 was powered off through `usb3-port6/disable` with
the root hub armed. The laptop stayed asleep for 53 s. The YubiKey and the fingerprint reader caused no wake, and
neither did a charger arriving. Plugging in the KVM woke it through an xHCI PME about 6.7 s after the cable went in.

### Upstream state

`xhci_bus_suspend()` is unchanged in mainline 7.4-rc4, usb-next and the xHCI maintainer's for-usb-next tree. The
kernel's model is that an armed root hub wakes on any connect, disconnect or over-current. Two proposals to change
root hub wake policy were not merged: "xhci: Disable connect, disconnect and over-current wakeup on system suspend"
(2023) and "USB: core: Enable root_hub's remote wakeup for wakeup sources" (2025).

## Fix

The alternative to a kernel patch was a systemd-sleep hook that powers port 3-6 off before suspend and on after
resume. That would be a workaround tied to one port, so the patch was chosen.

- `overlays/fixes/linux-xhci-built-in-wake/` patches `xhci_bus_suspend()` to leave wake on disconnect off on ports
  whose device the hub driver marks `DEVICE_FIXED`. On ilmenite the ACPI tables mark the webcam (3-6), the
  fingerprint reader (3-7) and port 3-8 as hardwired; ports 3-2 to 3-5 are hotplug. Wake on connect and wake on
  over-current are unchanged, and so is wake on disconnect for removable devices. The change also applies to root hub
  runtime suspend, so a built-in device that disconnects while the controller is runtime suspended is noticed only at
  the next resume. Like `linux-ucsi-resume`, it patches `linux_6_18`, so argentite, cassiterite, ilmenite, malachite
  and scheelite all carry it.
- The udev rule in `nixosConfigurations/ilmenite/power.nix` enables wakeup on every USB hub, root hubs included. It
  matches `ACTION=="add|bind"` with `TEST=="power/wakeup"`. `xhci_pci` loads in the initrd, so the root hubs and any
  hub attached at boot are bound before the rule is loaded, and the stage-2 coldplug replays only "add". A hub
  plugged in later has no `power/wakeup` until it is configured, which happens after "add", hence "bind".

## Tests

All tests ran on 2026-11-28. The first used the patched xHCI driver built as a test module; the rest used the
installed kernel.

- With the lid closed, the laptop stayed asleep for 44 s with the webcam attached. The webcam dropped off USB without
  waking it, and plugging in the KVM woke it.
- Pulling the YubiKey while asleep woke the laptop, so wake on disconnect still works for removable devices.
- With the lid closed, plugging in the KVM woke the laptop. Both monitors and the keyboard came up within seconds,
  and logind did not suspend it again over 3.5 minutes, since a closed lid is ignored while docked.
- With the KVM attached at boot, both KVM hubs enumerated in the initrd and had wakeup enabled, and a key on the KVM
  keyboard woke the laptop.

A dock has not been tested.

## Upstream

The kernel patch has not been sent.

Raw traces, wake snapshots and the decompiled ACPI tables are kept outside the repository.
