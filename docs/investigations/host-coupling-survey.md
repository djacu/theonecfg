# Host coupling survey

**Type:** report

**Date:** 2026-12-02

**Status:** survey complete. As of 2026-12-08: P1, P4, P5 and P6 are done and merged, with their designs in `docs/plans/completed/` (`zfs-root-module.md`, `framework-13-pro-module.md`, `power-and-hibernation-modules.md`). P2 and P3 are built and merged as `theonecfg.storage.persistence`, with the design in the same directory (`persistence-module.md`). All five hosts' configurations use the module. ilmenite, argentite and scheelite run it; malachite and cassiterite have not been rebuilt since and are rolled out as issue #89 describes. The scheelite persistence gap is closed (`docs/runbooks/persist-scheelite-service-state.md`). On 2026-12-09 the nixos-hardware flake input was replaced by copies of the files three hosts used, each behind a flag under `theonecfg.nixos-hardware`; the GPU settings that P4 left in `ilmenite/default.nix` and the three laptops' `hardware.nix` files went into `theonecfg.hardware.framework-13-pro`, `framework-13-11th-gen` and `thinkpad-t480`. On 2026-12-09 P9 was closed with no change: its four settings are values and stay in the host files. P8 was closed the same day with three changes: the paperless module no longer sets `PAPERLESS_TIME_ZONE`, which nixpkgs sets from `time.timeZone`; the homepage module takes its title from the host name; and the wallpapers of ilmenite's screens moved out of `theonecfg.desktops.niri` and the Noctalia home module into ilmenite's host and home configuration. The rest of P8 stays as it is by the owner's decision: audio and the desktop fonts in the server profile, the Brother printer default in the desktop profile, Caddy's Porkbun build, and the homepage's disk list. P10 was closed the same day with no change. A layout file must match the disk it describes, the single-disk files change only when a disk does, and their partition parts come in three shapes across this repository and the work one. scheelite's dataset lists stay hand-written: a list that followed the service options would add a mount for a dataset nobody has created yet, and the boot waits for every mount. P7 is open.

## For the reader

The question is which configuration under `nixosConfigurations/` is logic that belongs in a `theonecfg.*` NixOS module behind an enable flag, and which existing modules carry values that belong to one host. The reason for asking is a later port of the modules to a repository other people can use. This survey covers host coupling only. Coupling to this repository is listed at the end and not analysed.

The answer in short:

- Ten pieces are worth considering. They are numbered P1 to P10 below so that each can be chosen or deferred by number.
- The largest duplication is the ZFS root block (P1) and the persistence list (P2, P3). Five hosts repeat the first. The four desktops repeat the second with one line of difference, `/var/lib/noctalia-greeter` on ilmenite where the other three have `/var/lib/sddm`, and scheelite shares its first lines.
- ilmenite holds the most host-only logic: 207 lines in `power.nix` and `hibernation.nix` that split into a hardware part (P4), a power policy part (P5) and a suspend-then-hibernate part (P6).
- The persistence lists do not match what the hosts run. Four entries on scheelite and one on argentite and cassiterite persist a directory that nothing writes to. Six state directories on scheelite, and one or two on each desktop, appear not to be persisted. The scheelite gap can be confirmed and closed in the host file without any of the pieces, and that should be done first.
- At least six existing modules contain host values (P8).

How sure: every host file was read. Which services run on which host comes from evaluating the configurations. The statements about state that is not persisted are inferred from evaluation. On ilmenite one of them was seen on disk. On the other four hosts none was checked.

Not checked:

- The 33 service modules were searched for state directories and host-specific literals. They were not read in full, so the list in P8 is a lower bound.
- The search for state that is not persisted saw only systemd units that set `StateDirectory`. State kept through a data directory option, a tmpfiles rule or a home directory was not compared with the persistence lists.
- The home-manager modules and the overlays were not surveyed.
- No module was written, so none of the proposed splits has been evaluated or built.
- uraninite and test-vm have no persistence. How a module that declares persistence behaves on them was reasoned about and not tested.

## What was read and evaluated

Read in full: every `.nix` file under `nixosConfigurations/` except `scheelite/disko.nix`, of which the dataset list was read, and every module under `nixosModules/` outside `services/`. The three scheelite shell scripts were not read.

Evaluated with `nix eval`:

- On the five ZFS hosts: the enable state of each service that keeps state under `/var/lib`, the directories in `environment.persistence."/persist"`, and every systemd service that sets `StateDirectory`.
- On ilmenite and argentite: the file that defines each of those enables.

Read in the pinned nixos-hardware input: the Framework 13 module that ilmenite imports and the common file it includes.

Looked at on the running ilmenite: the names in `/var/lib` and the mode of `/var/lib/private`.

## Before any piece: state on scheelite

The P3 section lists six state directories on scheelite that a service writes to and the host does not appear to persist. If that is right, every reboot of scheelite discards Seerr's settings, Scrutiny's drive history and Alloy's read positions.

scheelite moves the data directories of several modules to `/tank0`, where they survive a reboot. None of the six paths is such a directory. The Paperless data directory is moved, and the Redis instance beside it keeps a directory of its own, which is the one listed.

This does not need a refactor. Running `findmnt` on each path on scheelite confirms or refutes it, and the fix is six lines in `scheelite/impermanence.nix`.

## How to check a piece

A piece that only moves configuration should leave every host's system unchanged. `nix run .#theonecfg-compare-configurations -- main HEAD` lists every Hydra job whose derivation differs between two revisions, and is the acceptance check for such a piece. P3 changes the persistence lists on purpose, so its difference has to be read.

## The pieces

| Piece | What it is                           | Where it is today                         | Hosts                           |
| ----- | ------------------------------------ | ----------------------------------------- | ------------------------------- |
| P1    | ZFS root with rollback               | each host's `default.nix`                 | all five ZFS hosts              |
| P2    | Persistence base                     | each host's `impermanence.nix`            | all five ZFS hosts              |
| P3    | Persistence owned by each module     | each host's `impermanence.nix`            | all five ZFS hosts              |
| P4    | Framework Laptop 13 Pro hardware     | `ilmenite/hibernation.nix`, `default.nix` | ilmenite                        |
| P5    | Laptop power policy                  | `ilmenite/power.nix`                      | ilmenite                        |
| P6    | Suspend-then-hibernate on a ZFS root | `ilmenite/hibernation.nix`                | ilmenite                        |
| P7    | Service logic left in scheelite      | `scheelite/default.nix`                   | scheelite                       |
| P8    | Host values inside existing modules  | six modules under `nixosModules/`         | ilmenite, scheelite             |
| P9    | Settings repeated with no module     | each host's `default.nix`                 | four or five hosts, per setting |
| P10   | Disk layouts                         | each host's `disko.nix`                   | all five ZFS hosts              |

The five ZFS hosts are argentite, cassiterite, malachite, ilmenite and scheelite. uraninite is a live ISO and test-vm is a QEMU guest. Neither has a ZFS root or persistence.

### P1: ZFS root with rollback

Each of the five hosts repeats the same settings in `default.nix`: systemd-boot on EFI, ZFS support with `/dev/disk/by-id` device nodes, an initrd unit that rolls the root dataset back to an empty snapshot, a host ID, a scrub timer, `users.mutableUsers = false`, and a sudo setting that the rollback makes necessary. The block is about 25 lines per host.

The values that differ between hosts would become options:

- The pool and the snapshot. Four hosts use `zroot/local/root@empty`. scheelite uses `scheelite-root/local/root@empty`. The import unit the rollback is ordered after is named from the pool.
- `boot.zfs.forceImportRoot`. It is `true` on four hosts and `false` on ilmenite, where hibernation requires it.
- `networking.hostId`. Four hosts derive it from the host name. cassiterite has the literal `abc0862c`.

The boot loader lines are not about ZFS and would be a separate flag or stay in the hosts.

The snapshot name is also written in each `disko.nix`, whose `postCreateHook` creates it. A module option for the snapshot does not remove that second copy.

### P2: Persistence base

Every `impermanence.nix` starts with the same content: `/persist` marked as needed for boot, `hideMounts`, and the paths every rolled-back host needs. Those paths are `/var/log`, `/var/lib/nixos`, `/var/spool`, `/var/tmp`, `/etc/machine-id` and the SSH host keys.

A base module would hold that content behind one flag, with the persistence root as an option. The hosts differ in three places, and a base module has to settle each one:

- The four desktops persist all of `/var/lib/systemd`. scheelite persists only `/var/lib/systemd/coredump`. The narrow form drops `/var/lib/systemd/pstore`. ilmenite has temporary diagnostics that write there. They are for issue 72 of this repository, in which some reboots leave a firmware error record, and they are to be removed once the cause is known.
- The four desktops persist all of `/var/lib/private`. scheelite persists one directory under it, `AdGuardHome`, and has an activation script that sets `/persist/var/lib/private` to mode 0700 before impermanence creates it. The script's comment says impermanence creates that parent with mode 0755 when it is not itself persisted. On ilmenite, which persists the whole directory, both `/var/lib/private` and `/persist/var/lib/private` are mode 0700 without the script.
- The four desktops persist `/var/lib/lastlog`. scheelite does not.

Persisting the whole of `/var/lib/systemd` and `/var/lib/private` in the base would settle the first two differences, remove the script, and cover four of the six scheelite directories listed under P3. `/var/lib/lastlog` is left to decide: the base persists it on all five hosts, or it stays a desktop path.

The base flag is also the gate for P3. The impermanence module is imported on every host through `nixosModules/default.nix`, so the `environment.persistence` option exists everywhere, including on uraninite, test-vm and the VM tests, which have no `/persist`. A module that adds a path has to do so only when the base flag is on.

### P3: Persistence owned by each module

Today no module declares what it needs persisted. `scheelite/impermanence.nix` records that as a decision: the host owns the persistence policy so that modules are not tied to one layout. The pinchflat and jellyseerr modules each carry a comment telling the reader to add a path to the host file. Moving the paths into the modules reverses that decision.

The tables give, for each persisted path, the service that writes to it and the place that turns that service on.

Desktop hosts (argentite, cassiterite, malachite, ilmenite):

| Path                                     | Written by            | Turned on by                                                |
| ---------------------------------------- | --------------------- | ----------------------------------------------------------- |
| `/var/lib/NetworkManager`                | NetworkManager        | `theonecfg.networking.basic-network`                        |
| `/etc/NetworkManager/system-connections` | NetworkManager        | `theonecfg.networking.basic-network`                        |
| `/var/lib/cups`                          | CUPS                  | `theonecfg.hardware.brother-hll3280cdw`                     |
| `/var/lib/sddm`                          | SDDM                  | `theonecfg.desktops.plasma`                                 |
| `/var/lib/noctalia-greeter`              | the Noctalia greeter  | `theonecfg.desktops.niri`                                   |
| `/var/lib/AccountsService`               | accounts-daemon       | nixpkgs' Plasma module, or nixpkgs' Noctalia greeter module |
| `/var/lib/udisks2`                       | udisks2               | nixpkgs' Plasma module, or `theonecfg.desktops.niri`        |
| `/var/lib/fwupd`                         | fwupd                 | nixpkgs' Plasma module, or `theonecfg.desktops.niri`        |
| `/var/lib/upower`                        | UPower                | nixpkgs' Plasma module, or `ilmenite/power.nix`             |
| `/var/lib/power-profiles-daemon`         | power-profiles-daemon | nixpkgs' Plasma module, or `ilmenite/power.nix`             |
| `/var/lib/fprint`                        | fprintd               | nixos-hardware's Framework 13 module                        |
| `/var/lib/bluetooth`                     | BlueZ                 | `hardware.bluetooth.enable` in each host's `default.nix`    |

The "or" rows were evaluated on argentite for Plasma and on ilmenite for niri.

What does not match on the desktops:

- argentite and cassiterite persist `/var/lib/fprint` and do not run fprintd.
- colord is enabled on all four desktops and `/var/lib/colord` is in no list. It was seen on disk on ilmenite. nixpkgs' CUPS module turns colord on.
- The three Plasma hosts have a `geoclue` unit with a state directory, and `/var/lib/geoclue` is in no list. nixpkgs' Plasma module turns it on.

scheelite:

| Path                           | Written by                | Turned on by                               | State                                                         |
| ------------------------------ | ------------------------- | ------------------------------------------ | ------------------------------------------------------------- |
| `/var/lib/private/AdGuardHome` | AdGuard Home              | `theonecfg.services.adguard`               | in use                                                        |
| `/var/lib/caddy`               | Caddy                     | `theonecfg.services.caddy`                 | in use                                                        |
| `/var/lib/kanidm`              | Kanidm                    | `theonecfg.services.kanidm`                | in use                                                        |
| `/var/lib/grafana`             | Grafana                   | `theonecfg.services.monitoring.grafana`    | in use                                                        |
| `/var/lib/prometheus2`         | Prometheus                | `theonecfg.services.monitoring.prometheus` | in use                                                        |
| `/var/lib/nixos-containers`    | the PostgreSQL containers | `theonecfg.services.postgres`              | in use                                                        |
| `/var/lib/recyclarr`           | Recyclarr                 | `theonecfg.services.recyclarr`             | in use                                                        |
| `/var/lib/sops-nix`            | nothing                   | `theonecfg.services.sops`                  | the module uses the SSH host key and sets no key file         |
| `/var/lib/loki`                | nothing                   | `theonecfg.services.monitoring.loki`       | the host sets Loki's data directory to `/tank0/services/loki` |
| `/var/lib/pinchflat`           | nothing                   | `theonecfg.services.pinchflat`             | the host has Pinchflat disabled                               |
| `/var/lib/seerr`               | nothing                   | `theonecfg.services.jellyseerr`            | the service's state directory is named `jellyseerr`           |

State directories on scheelite that a service sets and no entry in the host's list covers:

| Path                                  | Service                                                |
| ------------------------------------- | ------------------------------------------------------ |
| `/var/lib/private/jellyseerr`         | Seerr                                                  |
| `/var/lib/private/scrutiny`           | Scrutiny                                               |
| `/var/lib/influxdb2`                  | InfluxDB, which nixpkgs' Scrutiny module turns on      |
| `/var/lib/private/alloy`              | Alloy                                                  |
| `/var/lib/private/homepage-dashboard` | Homepage                                               |
| `/var/lib/redis-paperless`            | the Redis instance that nixpkgs' Paperless module adds |

Seerr has a bootstrap unit that writes its settings again at start, which would hide a loss.

Three things these tables show about any design for P3:

- A path declared in the module that enables a service cannot outlive the service. That would have prevented the Pinchflat entry, and the Loki entry given the data directory rule below. The sops and Seerr entries are mistakes a module author could make as well.
- Several gaps come from a service that another module turns on as a side effect: colord from CUPS, InfluxDB from Scrutiny, Redis from Paperless, geoclue from Plasma. A module author listing the module's own paths would miss these as the host files did.
- Five desktop rows have more than one place that turns the service on. In two of them one place is a host file.

Three designs are possible, and they can be combined:

- Each `theonecfg.*` module declares the paths of the service it enables. This is the design that the port needs, since a ported module has to bring its paths along.
- One persistence module declares each path under the upstream flag, such as `mkIf config.services.colord.enable`. It is correct whichever module turns the service on, and it covers the side-effect services.
- An evaluation-time check compares every unit's `StateDirectory` with the persisted list and fails on a difference. It is the evaluation this survey ran by hand. It works with either design above and with the host-owned lists as they are.

P3 also needs a rule for a module whose state directory is an option. Twelve service modules have a `dataDir` option that defaults to `/var/lib/<name>`, and scheelite points all twelve at `/tank0/services`. Three more have an option of the same kind under another name: `profileDir` in qbittorrent, `mediaLocation` in immich and `mediaDir` in pinchflat. scheelite sets all three to a path under `/tank0`, and has immich and pinchflat disabled. The rule has to cover these options as well. Persisting `cfg.dataDir` would mount a `/persist` directory over the tank dataset. Persisting the default path would recreate the dead Loki entry. The rule has to depend on where the directory is, for example by declaring a path only when it is under `/var/lib`.

### P4: Framework Laptop 13 Pro hardware

These settings exist because of this laptop model:

- From `ilmenite/hibernation.nix`: the two units that unload and reload `btintel_pcie` around sleep, the udev rule that disables the battery alarm on `BAT1`, and the udev rule that reads the AC adapter state again a second after each `ACAD` event.
- From `ilmenite/default.nix`: the `xe` driver and the VAAPI driver choice for the Intel GPU, and the import of nixos-hardware's `framework-intel-core-ultra-series3` module.

That is about 90 lines with their comments, which record how each workaround was diagnosed and when it can be removed.

The settings fall into two groups with different futures:

- The GPU drivers and the battery alarm rule are facts about the hardware and its firmware on any kernel. nixos-hardware's module for this laptop is where they would reach every owner. That module sets neither today, and the comment on the GPU lines says nixos-hardware's Lunar Lake module makes the same two overrides.
- The adapter rule and the `btintel_pcie` units depend on the kernel. The comment on the adapter rule says it does nothing once the kernel's own event carries the settled state. The units are needed only on a kernel older than 7.3.6, which ilmenite runs because of ZFS. The reload is safe only with the patch in `overlays/fixes/linux-btintel-pcie-null-hdev`. Without it the reload hung once and blocked sleep.

A module in this repository would follow `theonecfg.hardware.nvidia-1080ti`, which is also used by one host, with a flag for each workaround, since each has its own removal condition. The module cannot hold the nixos-hardware import: an import cannot depend on an option, and that module has no flag of its own.

Three things depend on each other: the `btintel_pcie` units, the patch `linux-btintel-pcie-null-hdev` in `overlays/fixes`, and the kernel pin `linux_6_18` that the patch is written against. The comment above the pin in `ilmenite/default.nix` ties a kernel bump to checking the workarounds again. The units can go into the module while the pin stays in the host and the patches in the overlay. The module is then correct only on a host that has that pin and that patch, which is a coupling to this repository until the patch moves into the module with the units.

The firmware error record capture and the `printk.always_kmsg_dump` parameter are the temporary diagnostics described under P2 and would stay in the host.

### P5: Laptop power policy

`ilmenite/power.nix` is 64 lines. It supplies what Plasma's power daemon did and niri does not:

- power-profiles-daemon and UPower turned on.
- A service that sets the performance profile on AC and the balanced profile on battery, with a udev rule and a resume command that start it.
- Hibernate as UPower's action at the critical battery level.
- The power key mapped to suspend-then-hibernate.

One value is specific to the machine: the adapter's kernel name, `ACAD`, in the service and in the udev rule. It would become an option.

The last two items work only on a host that can hibernate, so they belong to P6 or behind its flag. The first two are for a desktop without a power daemon of its own. The comment in the file says PowerDevil did this on ilmenite under Plasma. If it does the same on the three Plasma hosts, which was not tested, the module has to be off there.

The file also holds a udev rule that enables wake-up on every USB hub. It is about waking from sleep, and it works on this laptop only with the kernel patch in `overlays/fixes/linux-xhci-built-in-wake`. It fits P6 better than P5.

### P6: Suspend-then-hibernate on a ZFS root

The rest of `ilmenite/hibernation.nix`, about 55 lines, is what a laptop with a ZFS root and encrypted swap needs to hibernate. None of it is specific to the Framework:

- `boot.zfs.unsafeAllowHibernation` and `boot.zfs.forceImportRoot = false`.
- The pool import ordered after the resume unit and after the LUKS unlock.
- The sleep settings: hibernate 30 minutes after suspend, and not on AC.
- The lid switch actions.
- The cap on the ZFS ARC, so that the hibernation image fits.

Host values that would become options: the pool name and the LUKS mapping name, which appear in unit names (`zfs-import-zroot`, `systemd-cryptsetup@cryptzroot`), the delay, and the ARC cap, which is a quarter of this machine's RAM written as a byte count.

P6 depends on P1 for the pool name and overrides P1's `forceImportRoot`. It also depends on `ilmenite/disko.nix`, which defines the `cryptzroot` mapping and the encrypted swap that is the resume device.

### P7: Service logic left in scheelite

`scheelite/default.nix` is 446 lines. Nearly all of it is option values for `theonecfg.services.*`, which is what a host file should hold. Two settings are logic that belongs to a module:

- The `networking.hosts` override that replaces the loopback alias of the host name with the LAN address. The comment gives AdGuard as the reason, and `theonecfg.services.adguard` already has the LAN address as its `lanIp` option.
- `systemd.services.qbittorrent.serviceConfig.UMask = "0002"`. The comment gives the namer import pipeline as the reason, so it belongs to the namer or the qbittorrent module.

The file also sets the owner of six sops secrets. Two are the Empornium credentials of an indexer the host declares. Four are for `stash/api-key`, `stashdb/api-key` and the stasharr admin credentials, whose paths the host passes to module options. The stash and stasharr modules declare their other secrets themselves, so these four could move to them.

### P8: Host values inside existing modules

This is the same coupling in the other direction: a module that only one host or one household could use as written.

- `theonecfg.desktops.niri` sets the greeter's default wallpaper to the 2880x1920 file made for ilmenite's panel, and a login panel position whose comment says it was tuned for that panel.
- `theonecfg.services.homepage` sets the page title to `scheelite`, lists `/tank0` and `/persist` as the disks to show, and writes the user name `admin` for four services.
- `theonecfg.services.paperless` sets the time zone to `America/Los_Angeles`.
- `theonecfg.services.caddy` builds Caddy with the Porkbun DNS plugin and configures certificate issue through Porkbun.
- `theonecfg.profiles.desktop` turns on the Brother printer module by default.
- `theonecfg.profiles.server` turns on audio and the desktop fonts. scheelite evaluates with PipeWire enabled as a result.

### P9: Settings repeated with no module

- `hardware.bluetooth.enable = true` is in all four desktop hosts.
- `time.timeZone` is in all five ZFS hosts with the same value.
- The root password hash is the same in all five ZFS hosts. ilmenite sets it as `hashedPassword` and the other four as `initialHashedPassword`.
- The kernel pin `linux_6_18` is in all five ZFS hosts.

Bluetooth could be a default of the desktop profile. The time zone and the root password are values and not logic, and a shared default for them is a convenience only. The kernel pin should stay a host value, for the reason given under P4.

### P10: Disk layouts

The `disko.nix` files of argentite, cassiterite and malachite are 102 lines each. They differ in the disk ID, the size of the boot partition, and the swap partition, which argentite lacks and the other two size differently. ilmenite's differs more: it puts the pool and the swap inside LUKS and leaves out the native ZFS encryption the other three set. One function could produce the four, with each of those as a parameter.

`scheelite/disko.nix` is 524 lines and repeats two things by hand that follow from module options:

- Nine `safe/persist/postgres/<name>` datasets, one for each service that can declare a PostgreSQL instance. Seven instances exist on the host today.
- Sixteen `tank0/services/<name>` datasets that mirror the data directories set in `scheelite/default.nix`. Two of them, `grafana` and `prometheus`, are datasets that no option points at: both services keep their state under `/var/lib`.

A layout file is evaluated at every rebuild, because the mounts, the LUKS mappings and the resume device come from it. A change that produces the same configuration is therefore checkable with the compare tool. Creating a new dataset on a running host is a manual step in any design.

## What should stay in the host directories

- `hardware.nix`, which `nixos-generate-config` writes.
- The state version, the kernel pin, the user password hashes and the list of enabled `theonecfg.*` options.
- scheelite's static address, gateway and name servers.
- scheelite's sops secret owners for the Empornium credentials.
- `ilmenite/greeter.nix`. It is a list of monitors by serial number and how they stand on two desks.
- ilmenite's temporary diagnostics.

## Coupling to this repository

These would have to change for the port. They are listed so that the splits above do not add to them. The list comes from searches and is not complete.

- 19 module files take the `theonecfg` argument. Nine use it only for the directory import helper. The other ten use `knownUsers` or the `declarative` and `arrTypes` libraries.
- Three kernel patches in `overlays/fixes` were written for ilmenite's sleep and resume: `linux-btintel-pcie-null-hdev`, `linux-xhci-built-in-wake` and `linux-ucsi-resume`. The Bluetooth units in P4 cite the first and the hub wake-up rule in P6 cites the second. The overlay applies them to `linux_6_18` for every host.
- `theonecfg.desktops.niri` needs the patch in `overlays/fixes/noctalia-greeter`.
- Modules use packages that this repository's overlay defines: `pkgs.theonecfg-wallpapers`, `pkgs.theonecfg-cups-brother-hll3280cdw`, `pkgs.namer`, `pkgs.stasharr-portal`, `pkgs.drduh-yubikey-guide` and `pkgs.diceware-page`.
- `theonecfg.services.sops` reads `secrets/<host name>.yaml` from this repository.
- `nixosModules/default.nix` imports the disko, impermanence and sops-nix flake inputs.
- Every option is under `theonecfg.*`.

## Suggested order

After the scheelite check, P1 is the largest pure move and has no open design question. P4, P5 and P6 come out of the same two files, and the split between them has to be decided once. P2 and P3 remove the most repeated lines and need the most design. P7 and P8 are small and independent. P9 and P10 can wait.
