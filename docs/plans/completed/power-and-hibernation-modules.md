# Plan: modules for ilmenite's power and hibernation settings

**Status:** Completed 2026-12-05; merged to `main` as `d53be0a`, `99af98d`, `8485aee`, `f956462` and `e619b51`. The text had one review pass and is not stamped. ilmenite was switched to it on 2026-12-06: the running system was the one `main` builds, the two adapter udev rules were in the designed order, the units were loaded, the profile was `balanced` on battery and the ARC cap was set. The same day the owner unplugged and plugged the adapter, and the profile followed both times (`power-profile-ac` ran at 10:59:06 and 10:59:19). A hibernate at 11:06:07 resumed at 11:09:36 through the boot entry with the new initrd, into the same boot, with no failed unit. An attempt five minutes earlier was rolled back by the kernel after a touch on the touchpad while the image was being written.

**Type:** design

**Started:** 2026-12-05

**Owner:** djacu

**Branch:** `djacu/power-hibernation-modules`

## For the reader

### What will be built

`nixosConfigurations/ilmenite/power.nix` and `nixosConfigurations/ilmenite/hibernation.nix` are taken apart and deleted. Their settings go to four places:

- Two new sub-flags of `theonecfg.hardware.framework-13-pro`: `acPowerProfile` and `usbHubWake`.
- A new sub-flag of `theonecfg.storage.zfs-root`: `allowHibernation`.
- A new module, `theonecfg.power.suspend-then-hibernate`, in a new category `nixosModules/power/`.
- One line that stays in the host and moves to `ilmenite/default.nix`.

These are pieces P5 and P6 of `docs/investigations/host-coupling-survey.md`. The survey cut the two files into "power policy" and "hibernation". The cut used here follows what the settings depend on, which is different.

### Assumptions

- ilmenite's system changes only in the order of its udev rules. Checked by evaluation before the work: with both host files switched off and the four pieces written as scratch modules, one derivation differed, `extra-udev-rules`, and it held the same rules. After the work a second derivation differs, `unit-zfs-import-zroot.service`: the unit lists its two orderings, after the resume unit and after the LUKS unlock, the other way round, because one now comes from the module and one from the host. The scratch check had both in the old order. The owner accepted the difference; systemd does not read an order into the list. The unit is in the initrd, so the initrd is rebuilt.
- The copy of nixpkgs' rule for root pools gives `[ "zroot" ]` on ilmenite. Checked by evaluation.
- PowerDevil sets the power profile under Plasma. Not checked. A comment in `power.nix` says PowerDevil used to do this on ilmenite. It is the reason `acPowerProfile` is off by default.
- A desktop session can take the lid and the power key over from logind. For the lid under Plasma, `docs/plans/completed/ilmenite-hibernation.md` records it. For the power key it is not checked.
- udev runs the programs of one event in the order of its list. Not checked on the laptop. The manual says the programs of an event are kept in a list.

### Decisions that are the owner's

Made on 2026-12-05:

- The power profile service goes into the Framework module and not into a module for any laptop. It reads the adapter by the name `ACAD`, sets the `performance` profile, and carries a second read for this firmware's stale adapter event. Whether every machine offers the `performance` profile was not checked; the daemon is remembered to offer it only where a driver supports it. The owner wants shared modules to be general but not to mislead.
- `acPowerProfile` is off by default. The three existing sub-flags work around faults of the firmware and of a kernel driver, and are on by default; this one is a policy.
- The USB hub wake rule goes into the Framework module as a sub-flag. The module does not assert that the kernel carries the patch the rule needs.
- The `acPowerProfile` block is placed where it serves the host best. The builder's reading is before the `acAdapterReread` block, as described under what could go wrong.
- The hibernation settings become a sub-flag of the ZFS root module, named `allowHibernation`, with a description that says what it does not cover and an assertion that a resume device is set.
- The block finds the root pools itself and does not read `rollback.pool`. It asserts that it found at least one pool and that each has an import unit.
- The block sets `boot.zfs.forceImportRoot = false`.
- The ordering of the pool import after the LUKS unlock stays in the host, in `ilmenite/default.nix`. It does not go into `disko.nix`, which holds disko configuration only.
- The sleep policy becomes a module that does not depend on the desktop. It sets everything it needs, also what a desktop module may already set, and states its requirements as assertions.
- `services.upower.enable = true` stays set, although nixpkgs' Noctalia module already turns UPower on for ilmenite.
- The sleep module is `theonecfg.power.suspend-then-hibernate` in a new category `power`, with one option, `delay`. It asserts a resume device as `allowHibernation` does, although suspend-then-hibernate can work without one through the EFI variable. The owner chose the stricter check.
- The hub wake sub-flag is named `usbHubWake` and is off by default. The rule is a preference, and it is known to be safe only with the kernel patch for this hardware.

Nothing is open.

### What could go wrong or is not covered

- `allowHibernation` does not make hibernation safe. It covers the race between the pool import and the resume, the forced import, and the size of the ARC. It does not cover two rules the owner follows by hand: the pool is never imported from another system, and the machine is never booted with `noresume`, while a hibernation image may exist. `docs/plans/completed/ilmenite-hibernation.md` describes them.
- The rule for root pools is a copy of four lines of nixpkgs' ZFS module, which keeps its own list in a local variable. If nixpkgs changes its rule, the copy can name a pool that has no import unit. The two assertions turn that into a failed evaluation.
- The sleep module cannot see a session that takes over the lid and the power key. Its logind settings for the lid and the power key then have no effect. The timings and the critical battery action still apply.
- The Noctalia home module calls `systemctl suspend-then-hibernate` wherever it is used, also on a host that cannot hibernate. The niri home module turns off niri's own handling of the power key wherever it is used. This work changes neither.
- `usbHubWake` works on this laptop only with the kernel patch in `overlays/fixes/linux-xhci-built-in-wake`. Without the patch every suspend would end at once, because the built-in webcam drops off USB when the machine suspends. The overlay patches `linux_6_18` only. The module does not check for the patch; the owner ruled a check out. The flag's description and the kernel comment in `ilmenite/default.nix` say what it needs.
- On an adapter event two programs run: the start of the power profile service, and the re-read of the adapter state from `acAdapterReread`, which begins with a wait of one second. The new block is placed before the `acAdapterReread` block, so the service is started first and acts at once. That is the order on `main` today and the order before the Framework module existed; between the two, the re-read ran first and the service started a second late on every plug and unplug. With the service first, an unplug whose first read is stale switches the profile two seconds late, through the service's second read. That the order of the blocks gives this order of the rules is one of the checks below. How the two orders behave on the laptop is reasoned and not tested.
- Nothing is run on the laptop as part of this work. A hibernate cycle and a plug and unplug of the adapter after the switch are the owner's to do.

## Why

The owner intends to move the modules of this repository to one that other people can use. Logic in a host directory cannot be moved that way.

## Limits

Not part of this work:

- The Noctalia home module, which calls `suspend-then-hibernate` from its suspend button and its idle sleep, and the niri home module.
- The disk layout, which is piece P10. The swap that is the resume device is defined in `ilmenite/disko.nix`.
- Options for the two profile names, and a way to find the adapter without its name. Both were considered for a general module and are not needed in the Framework module.
- The settings that stay in `ilmenite/default.nix`, among them the kernel package and the firmware error record capture.

## Approaches

For the power profile service:

- A. A module for any laptop with an `adapter` option. It would fail on hardware without the `performance` profile and would carry a workaround for one firmware.
- B. The same, finding the adapter with `systemd-ac-power` and a udev match on the supply type. No host value, but the service and the rule change and need a test on the laptop.
- C. A sub-flag of the Framework module. Chosen.

For the hibernation settings:

- A. Leave them in the host.
- B. A sub-flag named `hibernation`. The name promises that hibernation works.
- C. A sub-flag named `allowHibernation`, with a description of what is left to the host and an assertion on the resume device. Chosen.

For the pool whose import is ordered after the resume:

- A. Move `rollback.pool` up to an option both sub-flags read. There is one right value, so the option can only repeat it or be wrong.
- B. Find the root pools by nixpkgs' rule. This also covers a host with a second pool that is needed for boot. Chosen.

For the sleep policy:

- A. Leave it in the host.
- B. A module of its own. Chosen.
- C. Part of the niri desktop module, which would turn it on for every niri host.

For the LUKS ordering:

- A. Leave it in the host. Chosen.
- B. An option in the hibernation block. The line is about the disk layout and is useful without hibernation.
- C. Order the import after every LUKS device of the initrd, which also waits for devices that do not hold the pool.

## The pieces

### Framework module: `acPowerProfile`

| Option                  | Type | Default | Meaning                                    |
| ----------------------- | ---- | ------- | ------------------------------------------ |
| `acPowerProfile.enable` | bool | off     | `performance` on AC, `balanced` on battery |

The block is a fourth entry in the module's `mkMerge` list, placed before the `acAdapterReread` block. It holds, moved from `power.nix` as they are:

- `services.power-profiles-daemon.enable = true`
- the service `power-profile-ac`
- the udev rule that starts the service on a change event of `ACAD`
- the resume command that starts the service

The comment in the `acAdapterReread` block that names "ilmenite's power-profile-ac.service" is changed to name this block.

### Framework module: `usbHubWake`

| Option              | Type | Default | Meaning                          |
| ------------------- | ---- | ------- | -------------------------------- |
| `usbHubWake.enable` | bool | off     | wake from sleep through USB hubs |

The block holds the one udev rule that turns on wake-up for every USB hub, with its comment, moved from `power.nix`.

### ZFS root module: `allowHibernation`

| Option                    | Type             | Default | Meaning                              |
| ------------------------- | ---------------- | ------- | ------------------------------------ |
| `allowHibernation.enable` | bool             | off     | allow hibernation with a root on ZFS |
| `allowHibernation.arcMax` | positive integer | none    | upper limit of the ZFS ARC, in bytes |

The option is declared with no default, so a host that turns the flag on and gives no `arcMax` fails evaluation.

The block is a third entry in the module's `mkMerge` list. It sets:

- `boot.zfs.unsafeAllowHibernation = true`
- `boot.zfs.forceImportRoot = false`
- for every root pool, the initrd unit `zfs-import-<pool>` ordered after `systemd-hibernate-resume.service`
- `options zfs zfs_arc_max=<arcMax>` in `boot.extraModprobeConfig`

The root pools are the pools of the ZFS file systems that are needed for boot, found as nixpkgs finds them: from `config.system.build.fileSystems`, with `utils.fsNeededForBoot`, taking the part of each device before the first slash.

It asserts:

- The kernel command line has a `resume=` parameter, so the resume device is set at evaluation. Without one, the initrd finds a hibernation image only through the `HibernateLocation` EFI variable that systemd writes when it hibernates, as `docs/plans/completed/ilmenite-hibernation.md` records.
- At least one root pool was found.
- The initrd unit `zfs-import-<pool>` of each root pool has a script. nixpkgs' import unit has one. A unit that exists only because this block added an ordering to it has none.

The description of `enable` says that nixpkgs calls ZFS hibernation unsafe, what the flag sets, that a pool last used under another host ID is refused at boot until `zfs_force=1` is given, what is left to the host, and that it is in use on one machine with swap and the pool in separate LUKS containers.

### New module: `theonecfg.power.suspend-then-hibernate`

The file is `nixosModules/power/suspend-then-hibernate/module.nix`. The category is new and needs no other file, since every `module.nix` under `nixosModules/` is imported.

| Option   | Type   | Default | Meaning                                                   |
| -------- | ------ | ------- | --------------------------------------------------------- |
| `enable` | bool   | off     | suspend on battery, hibernate after the delay             |
| `delay`  | string | `30min` | how long the machine stays suspended before it hibernates |

It sets:

- `systemd.sleep.settings.Sleep`: `HibernateDelaySec` and `SuspendEstimationSec` from `delay`, and `HibernateOnACPower = false`
- `services.logind.settings.Login`: `HandleLidSwitch` and `HandlePowerKey` as `suspend-then-hibernate`, and `HandleLidSwitchExternalPower = "ignore"`
- `services.upower.enable = true` and `services.upower.criticalPowerAction = "Hibernate"`

It asserts:

- The kernel command line has a `resume=` parameter.
- The kernel command line does not have `nohibernate`. nixpkgs adds that parameter for a ZFS root without `boot.zfs.unsafeAllowHibernation`, and for `security.protectKernelImage`. The message names both.

The module does not read any ZFS option. A host that sets the lid or the power key action to another value gets the module system's error for conflicting definitions.

## What changes in ilmenite

`default.nix` loses the imports of `./hibernation.nix` and `./power.nix`, and gains:

```nix
theonecfg.hardware.framework-13-pro.acPowerProfile.enable = true;
theonecfg.hardware.framework-13-pro.usbHubWake.enable = true;

theonecfg.power.suspend-then-hibernate.enable = true;

theonecfg.storage.zfs-root.allowHibernation.enable = true;
theonecfg.storage.zfs-root.allowHibernation.arcMax = 17179869184; # a quarter of RAM
```

It also gains the LUKS ordering, with its comment, which then points at the `cryptzroot` mapping in `disko.nix`:

```nix
boot.initrd.systemd.services.zfs-import-zroot.after = [ "systemd-cryptsetup@cryptzroot.service" ];
```

The comment above the kernel package in `default.nix`, which lists what to revisit on a kernel bump, gains `usbHubWake` and the patch it needs.

Both host files are deleted. Each comment moves with the setting it explains. A comment that names niri, Plasma or this host is reworded for a module. The two file headers point to `docs/plans/completed/ilmenite-niri-desktop.md` and `docs/plans/completed/ilmenite-hibernation.md`; those pointers move into the comments of the blocks they belong to.

Other documents cite the two host files: `docs/plans/completed/framework-13-pro-module.md`, the survey, two investigations under `docs/investigations/`, and several completed plans and evidence files. They are records of their date and are left as they are.

## How it is checked

- Evaluate ilmenite with each new flag off and confirm that what the flag sets is gone.
- Evaluate ilmenite with `allowHibernation` on and no `arcMax`, and confirm that the evaluation fails.
- Evaluate ilmenite with the sleep module on and `HandleLidSwitch` set to another value, and confirm the error for conflicting definitions.
- Evaluate ilmenite with the resume device removed and confirm that both resume assertions stop the evaluation.
- Evaluate argentite, which force-imports its root pool and has no swap, with `allowHibernation` on and with the sleep module on, and read the errors.
- Commit, then run `nix run .#theonecfg-compare-configurations -- main HEAD`. The module commits must report no changed job. The host commit must report ilmenite as the one changed job, with `extra-udev-rules` as the one cause. As run: the module commits gave 45 jobs the same, and the host commit gave ilmenite as the one changed job with two causes, `extra-udev-rules` and `unit-zfs-import-zroot.service`.
- Compare ilmenite's udev rules before and after with empty lines removed and sorted. They must be equal.
- Read ilmenite's udev rules unsorted and confirm that the rule that starts `power-profile-ac.service` comes before the `acad-reread` rule.

## Commits

1. `nixosModules.theonecfg.hardware.framework-13-pro: add acPowerProfile`
1. `nixosModules.theonecfg.hardware.framework-13-pro: add usbHubWake`
1. `nixosModules.theonecfg.storage.zfs-root: add allowHibernation`
1. `nixosModules.theonecfg.power.suspend-then-hibernate: init`
1. `nixosConfigurations.ilmenite: use the power and hibernation modules`

## Left to the builder

- The wording of the option descriptions and comments.
- Where in `default.nix` the new lines sit.
