# Plan: a module for a ZFS root with rollback

**Status:** Completed 2026-12-05; merged to `main` as `7df90f6` and `a41942b`, with all 45 jobs unchanged in `theonecfg-compare-configurations`

**Type:** design

**Started:** 2026-12-05

**Owner:** djacu

**Branch:** `djacu/zfs-root-module`

## For the reader

### What will be built

A NixOS module, `theonecfg.storage.zfs-root`, that holds the ZFS root settings and the rollback of the root dataset at boot. Five hosts repeat those settings in their `default.nix` today: argentite, cassiterite, malachite, ilmenite and scheelite. Each of them turns the module on, names its pool, and loses its own copy. This is piece P1 of `docs/investigations/host-coupling-survey.md`.

### Assumptions

- The move changes no host's system. Not checked. It is expected because the module produces the same strings the hosts write today, and a search found no other definition of the moved options in the repository. The plan checks it with the comparison tool.

### Decisions that are the owner's

Made on 2026-12-05:

- The module has explicit options and reads no name from the host's configuration. This is approach C below.
- The module is in a new category, `nixosModules/storage/`. The existing `features` category holds audio, fonts and zoxide, and the owner found it the wrong place for a storage module.
- The rollback is off by default. Each of the five hosts turns it on.
- The options follow the naming of the ZFS manual, in which a dataset's name includes its pool. `rollback.dataset` is that full name. It is read-only and is put together from `rollback.pool` and `rollback.datasetPath`.
- The pool option is under `rollback`, because only the rollback reads it. If the hibernation piece later needs the pool name, the option is moved then.
- The module does not set `networking.hostId`. The owner holds that setting it is not the storage module's responsibility, and that a host that has not set it already fails at evaluation, where nixpkgs' ZFS module asserts it.
- The rollback block asserts that the root file system entry is the dataset the options name.
- `users.mutableUsers = false` stays in the hosts. Nothing in the rollback block reads it. That the rollback works without it is inferred; a host with the rollback on and mutable users was not evaluated or booted.

Still open, with a recommendation for each:

- cassiterite keeps its literal `networking.hostId = "abc0862c"`. Recommendation: yes. The owner asked to drop it when the module was going to supply a default. With the host ID out of the module, the literal is what gives cassiterite its ID, and leaving it means no host's system changes. The other choice is to replace it with the expression the other four hosts use, the first eight characters of the SHA-256 hash of the host name. cassiterite's ID would then change to `c21291ee`. ZFS refuses a pool that was not exported and carries another host ID unless the import is forced, so the next boot would depend on cassiterite's `forceImportRoot = true`, and the check that no job changes would no longer hold for cassiterite. The owner approved the design with the literal kept.
- `boot.zfs.forceImportRoot = true` stays in the four hosts that have it. The fifth, ilmenite, sets `false`, as listed under Limits. `true` is also the nixpkgs default for these hosts, but nixpkgs prints a warning at every evaluation when the value is `true` and no definition exists, and the explicit lines are what silences it. Whether the fleet should move to `false` is the open question of `docs/plans/active/scheelite-force-import-root-decision.md`. Recommendation: the lines stay in the hosts and the module says nothing about forced import.
- The three boot loader lines stay in the hosts. Recommendation: yes. They select systemd-boot on EFI and say nothing about ZFS.

### What could go wrong or is not covered

- The pool name is still written in other places than the new option. A search of the repository outside `docs/` found three: each host's `disko.nix`, scheelite's `partition-root.sh`, and on ilmenite the unit name `zfs-import-zroot` in `hibernation.nix`. Documents under `docs/` name the pools as well and were not gone through. This work removes none of those copies. Piece P6 of the survey covers the unit name.
- The module does not create the snapshot. Each `disko.nix` has a `postCreateHook` that does. scheelite's pools were made by `partition-root.sh`, as its `disko.nix` says, and that script creates the snapshot as well. A host that turns the rollback on without that snapshot would fail in the initrd unit at every boot and go on to boot with the root not rolled back. That is inferred from the unit, which `initrd.target` wants and does not require. It was not tested. The assertion does not cover it, because it compares the pool and the dataset path and not the snapshot name.
- A host that sets `rollback.enable` and leaves `enable` off gets nothing and no error. That is how a sub-option under an enable flag behaves in this repository, and the module does not guard against it.

## Why

The owner intends to move the modules of this repository to one that other people can use. Logic in a host directory cannot be moved that way.

## Limits

Not part of this work:

- The persistence settings in each `impermanence.nix`, which are pieces P2 and P3.
- The disk layouts, which are piece P10.
- ilmenite's hibernation settings, among them `boot.zfs.forceImportRoot = false`, which are piece P6.
- scheelite's second pool, `boot.zfs.extraPools = [ "scheelite-tank0" ]`, which stays in the host.
- The repeated settings that the module leaves in the hosts: the host ID, `users.mutableUsers`, forced import and the boot loader lines.

## Approaches

- A. One module with a rollback sub-flag. The snapshot is one option whose default is read from the host's root file system entry, so a host writes one line.
- B. Two modules, one for ZFS support and one for the rollback. The code is that of A, cut in two. The rollback module would later be the place for the persistence base, which fixes the shape of P2 before it is designed.
- C. One module with a rollback sub-flag, as in A, and explicit options: the pool with no default, and the dataset path and the snapshot name with fixed defaults. A host writes the pool name once more. In A the unit rolls back whatever dataset the root file system entry names, and disko generates that entry. In C the unit rolls back the dataset the options name, and the entry is only compared with it by the assertion.

## The module

The file is `nixosModules/storage/zfs-root/module.nix`. The category is new, so it also gets `nixosModules/storage/module.nix`, a copy of `nixosModules/features/module.nix`, which imports every `module.nix` one directory below it. `nixosModules/default.nix` imports `module.nix` from every directory beside it, as read in that file, so the new category needs no change there. The option style follows `nixosModules/networking/lan-domain/module.nix`, and the blocks follow `nixosModules/hardware/framework-13-pro/module.nix`: one `mkMerge` with one `mkIf` block for the sub-flag.

| Option                 | Type   | Default                           | Meaning                                     |
| ---------------------- | ------ | --------------------------------- | ------------------------------------------- |
| `enable`               | bool   | off                               | ZFS support for a host whose root is on ZFS |
| `rollback.enable`      | bool   | off                               | roll the root dataset back at every boot    |
| `rollback.pool`        | string | none                              | name of the root pool                       |
| `rollback.datasetPath` | string | `local/root`                      | path of the root dataset below the pool     |
| `rollback.dataset`     | string | `<pool>/<datasetPath>`, read-only | the root dataset                            |
| `rollback.snapshot`    | string | `empty`                           | the snapshot the dataset is rolled back to  |

A host with the rollback on and no `rollback.pool` fails evaluation, because the option has no default. A host cannot set `rollback.dataset`; other modules can read it.

With `enable` on, the module sets:

- `boot.supportedFilesystems = [ "zfs" ]`
- `services.zfs.autoScrub.enable = true`

With `rollback.enable` on as well, it sets:

- the assertion that `config.fileSystems."/".device` equals `rollback.dataset`
- the initrd unit `rollback-root`, as the hosts have it. The unit is ordered after `zfs-import-<pool>.service` and runs `zfs rollback -r <dataset>@<snapshot>`. Its description, "Rollback ZFS root to empty snapshot" today, takes the snapshot name from the option. The message it prints names the pool, as it does today.
- `security.sudo.extraConfig` with `Defaults lecture = never` and the comment the hosts have above it, which says the rollback is the cause of the lectures

## What changes in the hosts

Every one of the five `default.nix` files loses these:

- `boot.supportedFilesystems`
- `boot.zfs.devNodes = "/dev/disk/by-id"`, which is the nixpkgs default and is not replaced
- the `rollback-root` unit
- `security.sudo.extraConfig`
- `services.zfs.autoScrub.enable`

What each host writes in their place:

```nix
theonecfg.storage.zfs-root.enable = true;
theonecfg.storage.zfs-root.rollback.enable = true;
theonecfg.storage.zfs-root.rollback.pool = "zroot"; # "scheelite-root" on scheelite
```

`config` is removed from a host file's arguments where nothing else in the file uses it.

Two documents change with the move. Finding F5 of `docs/plans/active/scheelite-root-nix-legacy-migration.md` cites the unit in `scheelite/default.nix` and is changed to name the module. The "Related" list of `docs/runbooks/migrate-zfs-host-to-impermanence-rollback.md` says the `rollback-root` unit lives in each host's `default.nix` and names `scheelite/default.nix` as the reference implementation. Both lines are changed to name the module. The runbook's "Background" paragraph, which says scheelite defines the unit, tells how the rollback came to the hosts and is left as it is. Completed plans, reports and evidence files that cite the old place are records of their date and are left as they are.

## How it is checked

- Evaluate one host with `rollback.enable` off and confirm that the unit and the sudo setting are gone.
- Evaluate one host with `rollback.pool`, `rollback.datasetPath` and `rollback.snapshot` set to other values, with the root file system entry set to match. Read the unit and confirm that `script` carries all three new values, `after` the new pool, and `description` the new snapshot name.
- Evaluate one host with a wrong `rollback.pool` and confirm that the assertion stops the evaluation.
- Commit the module and the move, then run `nix run .#theonecfg-compare-configurations -- main HEAD`. It must report no changed job.

Nothing is run on a host as part of the checks.

## Commits

1. `nixosModules.theonecfg.storage.zfs-root: init`, with the new category's `module.nix`
1. `nixosConfigurations: use the ZFS root module`, with the changes to the two documents

## Left to the builder

- The wording of the option descriptions and comments.
- Where in each host file the three new lines sit.
