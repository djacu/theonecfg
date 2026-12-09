# Plan: a hardware module for the Framework Laptop 13 Pro

**Status:** Completed 2026-12-02; merged to `main` as `45638a9` and `e85a48f`. The text is not stamped. The module's `acPowerProfile` and `usbHubWake` flags came later, with `docs/plans/completed/power-and-hibernation-modules.md`. The two GPU settings moved into the module on 2026-12-09, when the nixos-hardware files were copied into this repository and their options became declared on every host.

**Type:** design

**Started:** 2026-12-02

**Owner:** djacu

**Branch:** `djacu/framework-13-pro-module`, merged and deleted

## For the reader

### What will be built

A NixOS module, `theonecfg.hardware.framework-13-pro`, that holds three workarounds ilmenite needs because it is a Framework Laptop 13 Pro with an Intel Core Ultra Series 3 processor. They are in `nixosConfigurations/ilmenite/hibernation.nix` today. They move into the module unchanged, and ilmenite turns the module on. This is part of piece P4 of `docs/investigations/host-coupling-survey.md`.

### Assumptions

- The move changes one thing in what ilmenite builds: the text of the generated udev rules, where blank lines are added and the moved rules may sit at another place. Not checked. The plan checks it by comparing that text at `main` and on the branch.
- A different order of the udev rules does not change what they do. Inferred. The battery rule matches a device no other rule matches. The moved adapter rule and the rule in `ilmenite/power.nix` each add a program to the same event, and the programs run in rule order. The moved rule's comment gives its reason: this firmware notifies the kernel before the adapter state has changed, and the kernel reads the state once, so an event can carry the old state. Its program waits one second and reads the state again. Nothing in the repository says how long the old state can last, and one second is what ilmenite runs today. Today the rule in `power.nix` comes first, so `power-profile-ac.service` is started before the other program's one-second wait. If the order swapped, the service would start a second later. It reads the adapter when it starts and again two seconds later, so in both orders its last read comes after the adapter has settled and the profile it sets is the same.
- The Bluetooth workaround needs the patch in `overlays/fixes/linux-btintel-pcie-null-hdev`, which is applied to `linux_6_18` only. ilmenite pins that kernel. Read in the workaround's comment and in the overlay.

### Decisions that are the owner's

These were made on 2026-12-02 and are recorded here.

- The module is named `theonecfg.hardware.framework-13-pro`.
- It has one main flag and three sub-flags, each on by default: `bluetoothSleepUnload`, `batteryAlarmOff` and `acAdapterReread`.
- The kernel patches stay in `overlays/fixes`.
- The two GPU settings stay in `ilmenite/default.nix`, with a comment that says the way to move them is to replace nixos-hardware.
- Nothing is sent to nixos-hardware as part of this work.
- A difference in the udev rules that is only line order is accepted without a test on the laptop.
- The empty lines that the split adds to the udev rules are accepted without a test on the laptop as well.

### What could go wrong or is not covered

- If the comparison shows a difference other than blank lines and line order in the udev rules, the move is wrong and is corrected before anything is switched.
- The Bluetooth block depends on a kernel pin and a patch that live outside the module. On a host without them the reload of the driver can fail to return, and no sleep works after that until a reboot. The block's comment says so. Nothing enforces it. An assertion on the kernel version could, and is not part of this work.

## Why

The owner intends to move the modules of this repository to one that other people can use. Logic that lives in a host directory cannot be moved that way. The survey lists the pieces, and the owner chose to start with this one.

## Limits

Not part of this work:

- Suspend-then-hibernate policy and laptop power policy, which are pieces P6 and P5 of the survey.
- Making the module usable outside this repository.

## Approaches

Two were considered for the kernel patches.

- Leave the patches in `overlays/fixes`. There are three for this laptop. `linux-btintel-pcie-null-hdev` is the one the Bluetooth block needs. `linux-xhci-built-in-wake` belongs to a USB wake-up rule in `ilmenite/power.nix`, which does not move. `linux-ucsi-resume` has no configuration beside it. The battery and adapter blocks cite none of them. All three stay applied to ilmenite's kernel whichever way this goes, so the move does not change what any block runs on. The change is then a move of configuration that can be compared against `main`, and the module needs the overlay to be safe.
- Move the Bluetooth patch into the module as `boot.kernelPatches`. The module would then carry what it needs. It changes how ilmenite's kernel is put together and was not tested with the read-only package set.

The owner chose the first. The second can follow as its own change.

Two were considered for the GPU settings, `hardware.intelgpu.driver` and `hardware.intelgpu.vaapiDriver`.

- Put them in the module under the main flag. This does not work as it stands. nixos-hardware declares those options, and only ilmenite, malachite and cassiterite, which import one of its modules, have them. The new module is imported on every host, and a definition of an option that is not declared stops the evaluation even when it is behind a false `mkIf`. A test on argentite confirmed it. A guard on the option being declared would avoid that, but a host that turned the module on without the nixos-hardware import would get no GPU settings and no error.
- Leave them in `ilmenite/default.nix`, beside the nixos-hardware import that declares the options.

The owner chose the second. The settings can move into the module once it no longer relies on nixos-hardware to declare the options, which is what replacing nixos-hardware means in the decision above.

## The module

The file is `nixosModules/hardware/framework-13-pro/module.nix`. The hardware directory imports every `module.nix` under it, so nothing else has to be wired. Its skeleton follows `nixosModules/hardware/nvidia-1080ti/module.nix`. The sub-flags follow two home modules: `homeModules/users/djacu/programs/gpg/module.nix` for one `mkIf` block per sub-flag inside a `mkMerge`, and `homeModules/programs/noctalia/module.nix` for a sub-flag that is on by default, written `mkEnableOption "..." // { default = true; }`.

| Option                        | Default | What its block holds                                                      | Comes from                                     |
| ----------------------------- | ------- | ------------------------------------------------------------------------- | ---------------------------------------------- |
| `enable`                      | off     | nothing of its own; the three blocks below apply only when it is on       |                                                |
| `bluetoothSleepUnload.enable` | on      | the `btintel-pcie-sleep` and `btintel-pcie-reload` units                  | `ilmenite/hibernation.nix:48-96`               |
| `batteryAlarmOff.enable`      | on      | the udev rule that sets the alarm of `BAT1` to 0                          | `ilmenite/hibernation.nix:107-113`, `:136`     |
| `acAdapterReread.enable`      | on      | the udev rule and script that read `ACAD` again a second after each event | `ilmenite/hibernation.nix:115-134`, `:137-141` |

Each block takes its comment with it. The comments change in three ways:

- The two udev rules are one definition with two comments today. Each block gets its own definition of `services.udev.extraRules` and its own comment. Two definitions of that option are joined with an empty line between them.
- The Bluetooth comment gains a sentence: the block needs the kernel pin and the patch named above.
- The comments cite "verification test 2a", "2f" and "3". Those tests are described in `docs/investigations/ilmenite-hibernation-verification.md`. The module gets a pointer to that file at its top.

## What changes in ilmenite

- `default.nix` sets `theonecfg.hardware.framework-13-pro.enable = true`.
- The comment on the two GPU lines in `default.nix` gains a sentence: they are here because nixos-hardware declares the options and is imported host by host and not for every host, and replacing nixos-hardware is the way to move them into the module.
- The comment above the kernel pin in `default.nix` says to look again at two workarounds on a kernel bump, the Bluetooth units and the adapter rule, and names `hibernation.nix` as their place. It is changed to name the module.
- `hibernation.nix` loses the Bluetooth units and the two udev rules. A comment there that says the battery alarm is disabled "further down" is changed to name the module.

## How it is checked

- Evaluate ilmenite and confirm that both units and both rules are present.
- Evaluate ilmenite three more times, each with one sub-flag off, and confirm that everything belonging to that flag is gone and the rest is present.
- Evaluate the text of the two Bluetooth units at `main` and on the branch and compare. They must be equal.
- Evaluate ilmenite's `services.udev.extraRules` at `main` and on the branch, remove empty lines from both, sort both, and compare. The two must be equal.
- Commit, then run `nix run .#theonecfg-compare-configurations -- main HEAD`. For a commit that changes only documents it reports 45 jobs the same and none changed. Here it must report a change for ilmenite's NixOS configuration job and for no other.

## Left to the builder

- The wording of the option descriptions and of the comments that change.
- Whether the adapter comment keeps its mention of `power.nix` or names the unit only.
