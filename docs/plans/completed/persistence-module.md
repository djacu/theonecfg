# Plan: a persistence module, and modules that name their own state

**Status:** Built and merged to `main` on 2026-12-07, as `3e789e2` to `dc15268`. ilmenite, argentite and scheelite were rolled out that day and passed every check under "Rollout". On ilmenite that included the logrotate run, and on scheelite the Prowlarr mount inside the mounted `/var/lib/private` and that directory's mode 700. malachite's and cassiterite's commits were merged on 2026-12-08 (`6b4a9b9`, `c81e649`), but the two hosts have not been rebuilt since and are not rolled out. The first rebuild of each is its rollout, with `boot` and a reboot; issue #89 has the steps. The listing of each host's root one to two weeks later is tracked in issue #89. The text below is the design as `review-gate` stamped it on 2026-12-06, before the work; only this status line was changed afterwards. The work differs from it in two places: the comment changes in the jellyseerr and pinchflat modules each got a commit of their own, and the investigation and this design were committed right after ilmenite's commit.

**Type:** design

**Started:** 2026-12-06

**Owner:** djacu

**Branch:** `djacu/persistence-module`

## For the reader

### What will be built

The five `nixosConfigurations/<host>/impermanence.nix` files are deleted. In their place:

- A new module, `theonecfg.storage.persistence`, in `nixosModules/storage/persistence/module.nix`. It keeps a set of paths on every host that turns it on, and has an option, `paths`, in which anything else names more.
- Ten entries in that module for common services, each kept when nixpkgs' own flag for the service is set.
- One line in each of twenty-two modules of this repository, naming the state of the service the module turns on.
- One line in each host: `theonecfg.storage.persistence.enable = true;`.

These are pieces P2 and P3 of `docs/investigations/host-coupling-survey.md`. Which paths are kept and why is in `docs/investigations/persistence-defaults.md`, and is not argued again here.

This is not a pure move. Every host keeps a slightly different set of paths afterwards, and scheelite's changes most.

### Assumptions

- All five hosts evaluate with the module, with no failed assertion. Checked by evaluation, with the module as written below and the lines of the service modules gathered in one scratch file.
- The paths each host gains and loses are those in the table under "What changes on each host". Checked by the same evaluation.
- The twelve service modules with a directory option that are on on scheelite run as an ordinary user when that option is at its default, so their state is at the path the option names and not under `/var/lib/private`. Checked by evaluation, with each option forced back to its default.
- Immich, which is off on every host, runs as an ordinary user with its state in `/var/lib/immich` and a Redis instance in `/var/lib/redis-immich`. Checked by evaluation with the module forced on. Its line was evaluated the same way, in two cases. With `mediaLocation` on `/tank0`, as scheelite sets it, the option is filtered out. With `mediaLocation` at its default, `/var/lib/immich`, it repeats a path the line already names. In each case `/var/lib/immich` and `/var/lib/redis-immich` are each kept once.
- A directory named inside another kept one is left out by the module. Checked by evaluation, with Paperless put back to its defaults on scheelite: it names four directories and two are kept.
- A kept directory that does not exist yet in `/persist` is created empty by impermanence, owned by root. Read in impermanence's `create-directories.bash`. For `colord`, whose service runs as its own user, colord's tmpfiles rule sets the owner; seen on ilmenite. logrotate runs as root.
- With `/var/lib/private` kept whole, its mode stays 0700 without scheelite's activation script: systemd's tmpfiles rule `d /var/lib/private 0700 root root -` sets the mode on the kept directory itself. The rule was seen on ilmenite, where the directory is kept whole and has that mode with no script, and the virtual machine showed mode 700 on both sides of such a mount. Not yet seen on scheelite; the rollout looks at it.
- logrotate can write its state to `/var/lib/logrotate/status`. Checked in a throwaway virtual machine: the unit, run twice with that argument and with the directory a bind mount, wrote the file there and nowhere else. Not yet run on a host.
- scheelite has a mount of `/tank0/services/prowlarr` on `/var/lib/private/prowlarr`. nixpkgs' Prowlarr module adds it for the dynamic user it runs Prowlarr as. This repository's Prowlarr module runs it as an ordinary user and points it straight at `dataDir`, so Prowlarr does not read or write through that mount. Its unit still requires the mount, though, so Prowlarr would not start if the mount failed. Removing the mount is not part of this change. The mount is still made when `/var/lib/private` itself becomes a mount. Checked in the same virtual machine with two mounts set up the same way: the inner one was mounted after the outer one and showed its own data. Not yet seen on scheelite; the rollout looks at it.
- `nixos-rebuild boot` followed by a reboot brings each host to the new set with no conflict, because the root is empty when the mounts are made. This is how the earlier scheelite change was done. Not checked for this change.

### Decisions that are the owner's

All made on 2026-12-06. Nothing is open.

Before the review pass:

- Each module names the state of the service it turns on. This reverses the decision recorded in `scheelite/impermanence.nix`, that the host owns the list.
- The option is a set of named entries, each with a list of directories and a list of files. A module writes its list with `mkDefault`, so that a host can replace it under the same name.
- `defaultDirectories` and `defaultFiles` are options a host can replace. The SSH host keys in `defaultFiles` are taken from `services.openssh.hostKeys`.
- The paths kept on every host are those the investigation gives. Its closing decisions leave three out by default: `/var/lib/machines`, `/var/lib/portables` and `/root`.
- The common services that nixpkgs or more than one module can turn on are named in the base module, under nixpkgs' flag.
- A module with a directory option names that directory only when it is under `/var/lib/`.
- Commits are structured as for nixpkgs: one commit per module.
- Scrutiny's module names `/var/lib/influxdb2`. InfluxDB is there only because Scrutiny brings it.
- The directories that are no longer kept are deleted from `/persist` as the last step of each host's rollout, after a look at what each holds. The owner expects to skip this on cassiterite.

After the review pass, on its findings:

- The `/var/lib/` condition applies to every directory option of a module that holds the service's state, not only the first. PostgreSQL's `instancesDir`, Paperless' `mediaDir` and `consumptionDir`, qBittorrent's `downloadsDir`, namer's `scratchDir` and Immich's `mediaLocation` are covered by it. Two kinds of directory option are left out: Jellyfin's `cacheDir`, because caches are not kept, and the library folders (`rootFolders` of Sonarr, Sonarr-anime, Radarr and Whisparr, and `stashes` of Stash), which have no default, so that a host that sets one has chosen where its library lives. A host that puts a library under `/var/lib/` has to name that folder in `paths` itself, or it is emptied at boot.
- The base module leaves out a named directory that lies inside another kept one.
- `/var/lib/cups` is named in the base module under `services.printing.enable`, not in the Brother printer's module, so that a host with another printer keeps its printers too.
- Nextcloud's and Pinchflat's modules get no line now, for the reason given under "What each module names". When they are turned on again, Nextcloud with a current package and Pinchflat by way of the replacement nixpkgs recommends, the line is added then, with the evaluation done then.
- The host commits are not merged together. See "Commits".
- No check at evaluation time is added. The reviewer proposed a warning for any service whose `StateDirectory` is not kept. It sees about a third of nixpkgs' service modules and none of the services that ship their own unit file, so it would not replace looking at each service.
- In its place, each host's root is listed again one to two weeks after its rollout. See "One to two weeks later".

### What could go wrong or is not covered

- `nixos-rebuild switch` instead of `boot` on the first deploy. On a desktop the two new key files fail with "A file already exists", and nothing is lost. On scheelite the whole of `/var/lib/systemd` and `/var/lib/private` would be mounted over the live directories while services run. That was not worked out and must not be tried. The order of the merges keeps scheelite's change out of `main` until its rollout.
- A service module names the wrong directory, or none. The real state is then lost at each boot. That happened to Seerr, the service the `jellyseerr` module runs: scheelite's list named `/var/lib/seerr`, the service's state was in `/var/lib/private/jellyseerr`, and its settings were gone after every boot until 2026-12-03. The later listing of each host's root is the check for it.
- `/var/lib/nixos-containers` stays kept as it is today, named by the PostgreSQL module. Whether the containers need it was not looked at.
- No VM test is planned. The module is checked by evaluation and by the rollout on five real hosts.
- thethreecfg and the work infrastructure repository are not changed here. Their runbook is a separate document.

## The module

`nixosModules/storage/persistence/module.nix`, as evaluated:

```nix
{
  config,
  lib,
  ...
}:
let

  inherit (lib.attrsets)
    attrValues
    ;

  inherit (lib.lists)
    any
    concatMap
    filter
    unique
    ;

  inherit (lib.modules)
    mkDefault
    mkIf
    mkMerge
    ;

  inherit (lib.options)
    literalExpression
    mkEnableOption
    mkOption
    ;

  inherit (lib.strings)
    hasPrefix
    ;

  inherit (lib.types)
    attrsOf
    listOf
    str
    submodule
    ;

  cfg = config.theonecfg.storage.persistence;

  # The state of a service that nixpkgs or more than one module can turn on,
  # kept when nixpkgs' own flag for it is set.
  whenOn = flag: directories: { directories = mkIf flag (mkDefault directories); };

  named = unique (
    cfg.defaultDirectories ++ concatMap (entry: entry.directories) (attrValues cfg.paths)
  );

  # A directory inside another kept one is kept already. Mounting it too
  # would put a second mount of the same data on top of the first.
  kept = filter (dir: !(any (other: hasPrefix "${other}/" dir) named)) named;

in
{
  options.theonecfg.storage.persistence = {
    enable = mkEnableOption "keeping state on a host whose root file system is emptied at boot";

    root = mkOption {
      type = str;
      default = "/persist";
      description = "Mount point of the file system that holds the kept state.";
    };

    defaultDirectories = mkOption {
      type = listOf str;
      default = [
        "/var/log"
        "/var/lib/nixos"
        "/var/lib/systemd"
        "/var/lib/private"
        "/var/lib/lastlog"
        "/var/spool"
        "/var/tmp"
      ];
      description = ''
        Directories kept on every host that turns this on. The reason for
        each is in docs/investigations/persistence-defaults.md. A definition
        replaces the list; use `paths` to add to it.
      '';
    };

    defaultFiles = mkOption {
      type = listOf str;
      default = [
        "/etc/machine-id"
      ]
      ++ concatMap (key: [
        key.path
        "${key.path}.pub"
      ]) config.services.openssh.hostKeys;
      defaultText = literalExpression ''
        [ "/etc/machine-id" ]
        ++ concatMap (key: [ key.path "''${key.path}.pub" ]) config.services.openssh.hostKeys
      '';
      description = ''
        Files kept on every host that turns this on: the machine ID and the
        SSH host keys, so that the host's fingerprints do not change. A
        definition replaces the list; use `paths` to add to it.
      '';
    };

    paths = mkOption {
      type = attrsOf (submodule {
        options = {
          directories = mkOption {
            type = listOf str;
            default = [ ];
            description = ''
              Directories to keep. One that lies inside another kept
              directory is left out, since it is kept already.
            '';
          };
          files = mkOption {
            type = listOf str;
            default = [ ];
            description = ''
              Files to keep. A file that its program replaces by renaming a
              temporary file over it cannot be kept; keep its directory.
            '';
          };
        };
      });
      default = { };
      example = literalExpression ''
        {
          grafana.directories = [ "/var/lib/grafana" ];
          # This host keeps Loki's data on another file system.
          loki.directories = [ ];
        }
      '';
      description = ''
        More state to keep, under a name for what it belongs to. A module
        that turns a service on names the service's state here with
        `mkDefault`, so that a host can replace the list.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      fileSystems.${cfg.root}.neededForBoot = true;

      environment.persistence.${cfg.root} = {
        hideMounts = true;
        directories = kept;
        files = unique (cfg.defaultFiles ++ concatMap (entry: entry.files) (attrValues cfg.paths));
      };

      theonecfg.storage.persistence.paths = {
        accounts-daemon = whenOn config.services.accounts-daemon.enable [ "/var/lib/AccountsService" ];
        bluetooth = whenOn config.hardware.bluetooth.enable [ "/var/lib/bluetooth" ];
        colord = whenOn config.services.colord.enable [ "/var/lib/colord" ];
        cups = whenOn config.services.printing.enable [ "/var/lib/cups" ];
        fprintd = whenOn config.services.fprintd.enable [ "/var/lib/fprint" ];
        fwupd = whenOn config.services.fwupd.enable [ "/var/lib/fwupd" ];
        logrotate = whenOn config.services.logrotate.enable [ "/var/lib/logrotate" ];
        networkmanager = whenOn config.networking.networkmanager.enable [
          "/var/lib/NetworkManager"
          "/etc/NetworkManager/system-connections"
        ];
        power-profiles-daemon = whenOn config.services.power-profiles-daemon.enable [
          "/var/lib/power-profiles-daemon"
        ];
        upower = whenOn config.services.upower.enable [ "/var/lib/upower" ];
      };
    }

    # logrotate replaces its state file by renaming a temporary file over it,
    # which fails on a kept file. Inside a kept directory it works.
    (mkIf config.services.logrotate.enable {
      services.logrotate.extraArgs = [
        "--state"
        "/var/lib/logrotate/status"
      ];
    })
  ]);
}
```

`unique` is there because two names may list the same path, and impermanence fails evaluation on a directory that is listed twice.

A host that leaves `enable` off changes nothing: uraninite, test-vm and the VM tests have no `/persist`, and what the modules name is then ignored.

## What each module names

A module with a fixed state directory gets this line inside its existing `config`:

```nix
theonecfg.storage.persistence.paths.grafana.directories = mkDefault [ "/var/lib/grafana" ];
```

A module with directory options names each one that is under `/var/lib/`. On scheelite, where those options point at `/tank0` or `/persist`, such a module names nothing from them:

```nix
theonecfg.storage.persistence.paths.loki.directories = mkDefault (
  filter (hasPrefix "/var/lib/") [ cfg.dataDir ]
);
```

| Module                                                                                                                  | Names                                                               | How it is known                                           |
| ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------- | --------------------------------------------------------- |
| `desktops/plasma`                                                                                                       | `/var/lib/sddm`                                                     | kept today on the three Plasma hosts                      |
| `desktops/niri`                                                                                                         | `/var/lib/noctalia-greeter`                                         | kept today on ilmenite                                    |
| `services/caddy`, `kanidm`, `recyclarr`                                                                                 | `/var/lib/caddy`, `/var/lib/kanidm`, `/var/lib/recyclarr`           | each unit's `StateDirectory`, evaluated on scheelite      |
| `services/monitoring/grafana`, `prometheus`                                                                             | `/var/lib/grafana`, `/var/lib/prometheus2`                          | kept today and in use, by the survey                      |
| `services/monitoring/scrutiny`                                                                                          | `/var/lib/influxdb2`                                                | the unit's `StateDirectory`, evaluated on scheelite       |
| `services/postgres`                                                                                                     | `/var/lib/nixos-containers`; `instancesDir`                         | kept today; the option holds the databases, by the module |
| `services/paperless`                                                                                                    | `/var/lib/redis-paperless`; `dataDir`, `mediaDir`, `consumptionDir` | the unit's `StateDirectory`; ordinary user, evaluated     |
| `services/qbittorrent`                                                                                                  | `profileDir`, `downloadsDir`                                        | ordinary user at the default, evaluated on scheelite      |
| `services/jellyfin`, `prowlarr`, `radarr`, `sonarr`, `sonarr-anime`, `stash`, `stasharr`, `whisparr`, `monitoring/loki` | `dataDir`                                                           | ordinary user at the default, evaluated on scheelite      |
| `services/namer`                                                                                                        | `dataDir`, `scratchDir`                                             | ordinary user at the default, evaluated on scheelite      |
| `services/immich`                                                                                                       | `/var/lib/immich`, `/var/lib/redis-immich`; `mediaLocation`         | evaluated with the module forced on                       |

These modules get no line:

- `adguard`, `homepage`, `jellyseerr`, `monitoring/alloy` and `glances` run as a dynamic user. Their state is under `/var/lib/private`, which is kept whole. Scrutiny itself is the same; only its InfluxDB is named.
- `oauth2-proxy`, `sops`, `media-storage` and the three exporters: no unit of theirs declares a state directory on scheelite, by evaluation.
- `hardware/brother-hll3280cdw`: the base module names CUPS' directory.
- `nextcloud` and `pinchflat`: neither can be evaluated at the current pin. Nextcloud's module refers to `pkgs.nextcloud30`, which is gone, and nixpkgs refuses Pinchflat's package as insecure, with a note that points to the fork `pinchflat-ngx`. The comment in Pinchflat's module says it runs as a dynamic user; the pinned nixpkgs module sets `User` and has no `DynamicUser`. That is left unsettled until the module is revived.

The comment in the `jellyseerr` module that tells the reader to add a path to the host's file is replaced, since it is no longer true. The like comment in the PostgreSQL module's `instancesDir` description is corrected. Pinchflat's comment is replaced by one that says the module names no state yet.

## What changes on each host

Each host's `impermanence.nix` is deleted, its import is removed from `default.nix`, and this line is added:

```nix
theonecfg.storage.persistence.enable = true;
```

scheelite's file also held the activation script that sets the mode of `/persist/var/lib/private`. It goes with the file. The directory already has mode 0700 there, and what holds that mode afterwards is given under "Assumptions".

Against `main`, by evaluation:

| Host                   | Added                                                                                                    | Removed                                                                                                                           |
| ---------------------- | -------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| argentite, cassiterite | the `mldsa44` key pair, `/var/lib/colord`, `/var/lib/logrotate`                                          | `/var/lib/udisks2`, `/var/lib/fprint`                                                                                             |
| malachite, ilmenite    | the `mldsa44` key pair, `/var/lib/colord`, `/var/lib/logrotate`                                          | `/var/lib/udisks2`                                                                                                                |
| scheelite              | the `mldsa44` key pair, `/var/lib/logrotate`, `/var/lib/lastlog`, `/var/lib/systemd`, `/var/lib/private` | `/var/lib/systemd/coredump` and five `/var/lib/private/<name>`, now inside the whole directories; `loki`, `pinchflat`, `sops-nix` |

The key pair is the two files `/etc/ssh/ssh_host_mldsa44_ed25519_key` and `/etc/ssh/ssh_host_mldsa44_ed25519_key.pub`.

Why each removed path is no longer kept:

- `/var/lib/udisks2`: udisks writes one file there, a record of leftover mount directories, which cannot exist on a root that is emptied. The investigation has the source.
- `/var/lib/fprint` on argentite and cassiterite: fprintd is off on those two. If it is turned on, the entry comes back by itself.
- `/var/lib/loki` on scheelite: Loki's data is on `/tank0`.
- `/var/lib/pinchflat` on scheelite: Pinchflat is off, and its module names nothing until it is revived.
- `/var/lib/sops-nix` on scheelite: nothing reads or writes it. `sops.age.keyFile` evaluates to null there. The entry dates from the morning of 2026-05-03, when the sops module read its key from `/var/lib/sops-nix/key.txt`; commit `44340bd` dropped that file four and a half hours later and the entry stayed.

## Rollout

Each host is deployed by itself, with `boot` and a reboot. Nothing has to be copied for the directories:

- `colord`, `logrotate` and `lastlog` start empty, and what is in them today is lost at every boot anyway.
- On scheelite the five directories under `/var/lib/private` (`AdGuardHome`, `alloy`, `homepage-dashboard`, `jellyseerr` and `scrutiny`) are already in `/persist/var/lib/private`, and `coredump` is already in `/persist/var/lib/systemd`. Mounting the parents shows the same data.

The new key pair is the one thing copied, so that the key the host has at that moment is the one it keeps.

On each host:

1. Copy the key pair into `/persist`.

   ```sh
   sudo cp -p /etc/ssh/ssh_host_mldsa44_ed25519_key /etc/ssh/ssh_host_mldsa44_ed25519_key.pub /persist/etc/ssh/
   ```

1. Build for the next boot.

   ```sh
   nixos-rebuild boot --flake .#<host> --sudo
   ```

   scheelite is built on the workstation with `--target-host`, as before.

1. Reboot.

1. Check that no unit has failed.

   ```sh
   systemctl --failed
   ```

1. Check that each of these is a mount from the persist dataset. `findmnt` takes one path at a time.

   ```sh
   findmnt /etc/ssh/ssh_host_mldsa44_ed25519_key
   ```

   ```sh
   findmnt /var/lib/systemd
   ```

   ```sh
   findmnt /var/lib/private
   ```

   ```sh
   findmnt /var/lib/logrotate
   ```

On ilmenite, the first host, also run logrotate once and look for its state file. This is the run the investigation asks for before the change is merged:

```sh
sudo systemctl start logrotate.service
```

```sh
sudo ls -la /var/lib/logrotate
```

On scheelite, also check that the mount on `/var/lib/private/prowlarr` is still the one from `/tank0`, that `/var/lib/private` has mode 700, that Prowlarr runs, and that the six services with a dynamic user came up:

```sh
findmnt /var/lib/private/prowlarr
```

```sh
sudo stat -c '%a %n' /var/lib/private
```

```sh
systemctl is-active prowlarr adguardhome seerr scrutiny alloy homepage-dashboard glances
```

If a check fails, the previous generation is still in the boot menu, and booting it brings back the old set of mounts. Nothing has been deleted from `/persist` at that point.

Then, once the checks have passed, the directories in `/persist` that are no longer kept are looked at and deleted. Look first:

```sh
sudo ls -la /persist/var/lib/udisks2
```

and the same for `/persist/var/lib/fprint` on argentite and cassiterite, and for `/persist/var/lib/loki`, `/persist/var/lib/pinchflat` and `/persist/var/lib/sops-nix` on scheelite. A directory that holds something unexpected is left alone and reported.

The order is ilmenite, then one Plasma host, then the other two, then scheelite.

### One to two weeks later

A service writes its state when it is first used, so a listing taken right after the reboot shows little. After the host has been in normal use for a week or two, its root is listed again:

```sh
sudo find / -xdev -mindepth 1 -maxdepth 4 -not -path '/tmp/*' -not -path '/var/tmp/*' -not -path '/etc/static/*' -not -type l
```

The output lists what is on the root file system, to four levels, together with the mount points of what is kept or lives elsewhere. Whatever in it is not a mount point is erased at the next boot. It is compared with the kept paths and with the listing the owner made on 2026-12-06, which is in `docs/investigations/persistence-defaults/root-<host>-2026-12-06.txt` for ilmenite, scheelite and argentite. cassiterite and malachite have no earlier listing; theirs is read against argentite's. A directory under `/var/lib` that has gained files and is not kept is a service whose state nothing names, and gets a line.

A tracking issue in `djacu/theonecfg` holds this step, with one checkbox per host and the date of each host's rollout. It is drafted when the branch is ready to merge, shown to the owner, and opened when the first host has been rolled out.

## How it is checked

1. Before the work, record each host's persisted directories and files at `main`.
1. After each commit, evaluate all five hosts, and uraninite and test-vm, which must be unchanged.
1. After the host commits, the persisted set of each host must differ from `main` by exactly the table above.
1. For every service that is on on some host, compare each unit's `StateDirectory` with the persisted set, as the investigation did. No directory of a service may be outside it, except `/var/lib/geoclue`, which the investigation leaves unkept: it is only the home directory of the geoclue user, and geoclue stores nothing.
1. `nix run .#theonecfg-compare-configurations -- main HEAD`. Every host differs on purpose; the differing derivations are read and must all come from the persistence lists, the removed script and logrotate's command line.
1. Build each host's system before its rollout.

## Commits

1. `nixosModules.theonecfg.storage.persistence: init`. No host uses the module yet, so nothing changes.
1. One commit for each of the twenty-two modules, for example `nixosModules.theonecfg.services.monitoring.grafana: name the state directory to keep`. Each changes one module and evaluates by itself. No host changes, since no host has the module on yet.
1. One commit for each host, for example `nixosConfigurations.ilmenite: use the persistence module`: delete `impermanence.nix`, turn the module on.
1. The documents, each in a commit of its own subject: the investigation, this design, the survey's status, and the runbook that names `impermanence.nix` as the place of the list.

That is about thirty commits, each signed by the owner.

A host's commit changes what a `switch` on that host does, and a `switch` is how scheelite is deployed for unrelated work. The host commits therefore reach `main` one at a time:

- The module, the twenty-two module commits and ilmenite's commit are merged after ilmenite's rollout has passed from the branch, including the logrotate run.
- Each other host's commit is merged when that host is about to be rolled out, and the host is rolled out from `main` right after.
