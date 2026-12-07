# What a host with a rolled-back root should keep

**Type:** report

**Date:** 2026-12-06

**Status:** unreviewed draft, second version. The first judged each path by what was on disk; this one judges it by what the path is for.

**Branch:** `djacu/persistence-module`

## For the reader

### The question

The persistence module being designed keeps a set of paths on every host that turns it on. Which paths belong in that set? For each path the question is what writes it, what it holds, and what a host loses at each boot without it. Whether a path happens to be empty on one of our machines today is not the question.

### The answer

- Kept on every host: `/etc/machine-id`, the SSH host keys, `/var/log`, `/var/lib/nixos`, `/var/lib/systemd`, `/var/lib/private`, `/var/lib/lastlog`, `/var/spool` and `/var/tmp`.
- Kept where its service is on: the state directory of that service. `/var/lib/colord` joins this group; no host keeps it today.
- Not kept, because keeping it gains nothing: `/var/lib/udisks2`, `/var/lib/geoclue`, `/var/cache`, `/etc/zfs/zpool.cache`, and what activation writes again.
- Kept by moving it: logrotate's state file, which cannot be kept where it is. The module points logrotate at a file inside a kept directory.

Compared with today's lists: the third SSH host key and `/var/lib/colord` are added, `/var/lib/udisks2` is removed, logrotate's state becomes keepable, and scheelite gets the whole of `/var/lib/systemd` and `/var/lib/private` and gets `/var/lib/lastlog`.

### How sure

The purpose of each path was read in the source or documentation of the program that writes it, in the versions named under each entry. Where I state a purpose from memory, the entry says so. Which paths exist was taken from a `find` run as root over the root file system of ilmenite, scheelite and argentite, and from an evaluation of all five hosts.

### Not checked

- The purposes of the entries of `/var/lib/systemd` other than `timers`, of `/etc/machine-id`, and of `/var/lib/sddm` are from memory of the documentation.
- The upstream files were read at the current head of each project, not at the versions the hosts run.
- The change for logrotate was evaluated on ilmenite, where the command line gains `--state /var/lib/logrotate/status`. It was not run.
- cassiterite and malachite were not listed; argentite stands for the Plasma hosts.
- Nothing here was built or deployed.

## The rule

A path is kept on every host when the base system writes it whatever services are on, or when it is a shared place that many unrelated programs write to, so that no single module could name it. A path that one service writes is kept when that service is on. A path is not kept when its contents are made again from the configuration, or are a cache, or are of no use after a reboot.

Two standards give the meaning of the shared places. The Filesystem Hierarchy Standard 3.0 says `/var/spool` "contains data which is awaiting some kind of later processing" and that files in `/var/tmp` "must not be deleted when the system is booted". The UAPI file hierarchy specification, which systemd's `file-hierarchy(7)` now refers to, says of `/var/cache` that "flushing this directory should have no effect on operation of programs, except for increased runtimes necessary to rebuild these caches".

## Kept on every host

- **`/etc/machine-id`.** Written once, at the first boot. It is the identity of the installation. journald stores its files in a directory named after it, which was confirmed on ilmenite, so a new ID at each boot starts a new journal each time. From memory: network clients derive their DHCP identity from it.
- **SSH host keys.** sshd makes a key that is missing at boot (`sshd.nix:373-386` and `1008-1014`). Without the files the host presents new keys after every boot and each client refuses it until the old key is removed. The list is taken from `services.openssh.hostKeys`, which today has three types; the third, `mldsa44-ed25519`, is in no list and was made new on ilmenite at its last boot.
- **`/var/log`.** The journal and the logs of services. Without it nothing can be read about an earlier boot, which is when it is most needed.
- **`/var/lib/nixos`.** NixOS records here which number it gave each user and group that has no fixed number. Without it the numbers can change at the next boot, and the files of that user in kept directories then belong to someone else. impermanence warns about this itself (`nixos.nix:598-626`).
- **`/var/lib/systemd`, whole.** systemd's own state. `timers` holds when each timer last ran; a timer with `Persistent = true` needs it to run a job that was missed while the host was off, and with the file gone systemd makes a new one and runs nothing (`src/core/timer.c:680-699`). From memory of the documentation: `random-seed` carries entropy to the next boot, `timesync` the last known time, `linger` which users keep services running while logged out, `backlight` and `rfkill` the brightness and the radio switches, `coredump` and `pstore` crash data, `sleep` the battery discharge rate that suspend-then-hibernate estimates from, and `credential.secret` the key for encrypted credentials. It is kept whole because the set changes with systemd versions.
- **`/var/lib/private`, whole.** The state of every service that runs as a dynamic user is here, and `/var/lib/<name>` is only a link to it. Kept whole for two reasons. A list of services goes wrong silently: Seerr's entry named the link and its state was lost at every boot until 2026-12-03. And systemd refuses the directory unless its mode is 0700 (commit `26e78ca`); when only children are kept, impermanence resets the mode at every activation (`create-directories.bash:56-60`), and when the whole is kept, systemd's own tmpfiles rule sets it once and it stays.
- **`/var/lib/lastlog`.** The PAM module `pam_lastlog2` records each account's last login here, for the services that turn it on (`pam.nix:1592-1597`). The `lastlog2` command reads it. The message at login is off by default on NixOS (`pam.nix:608-621`). Without the directory the record covers only the current boot. The gain is modest: it answers "when was this account last used", which `/var/log/wtmp` can also answer. It is here because every host with a login writes it and it is one small file.
- **`/var/spool`.** Work waiting to be done. More than fifteen NixOS modules put data here: the print queue (`cupsd.nix`), PDF output of the virtual printer (`cups-pdf.nix`), mail queues and local mailboxes (`postfix.nix`, `exim.nix`, `opensmtpd.nix`, `nullmailer.nix`), jobs given to `at` and `fcron`, and others. None of it can be made again. For printing: a job that is queued while the printer is off or out of paper is a file in `/var/spool/cups`. Without the directory a reboot loses that job and the job history. With it, CUPS finds the jobs again, and rebuilds its job list from them if the list is missing (`scheduler/job.c:1584-1646`).
- **`/var/tmp`.** Programs choose it over `/tmp` when a temporary file has to survive a reboot, and the standard forbids emptying it at boot. systemd removes what has not been used for 30 days (`q /var/tmp 1777 root root 30d` in its tmpfiles configuration). Without it `/var/tmp` behaves like `/tmp`, and a program that counts on the difference loses its file.

## Kept where its service is on

Each is named under `paths` by the module that turns the service on, or by the base module under nixpkgs' own flag where no module of this repository does.

- **`/var/lib/colord`**, new. colord keeps `mapping.db`, which profile is assigned to which device, and `storage.db`, the devices and profiles saved to disk (`src/cd-main.c:2412-2437`). From memory: `icc` holds profiles installed for all users. nixpkgs turns colord on with printing and with Plasma. Without the directory, a colour profile assigned to a display, printer or scanner is forgotten at each boot. Nobody here has assigned one, which is why the directory is empty, but whoever does would lose it.
- **`/var/lib/bluetooth`.** BlueZ stores the adapter's settings and, for each device, its keys and trust (`doc/settings-storage.txt`). Without it every device has to be paired again after each boot.
- **`/var/lib/fprint`.** fprintd stores the enrolled fingerprints here (`src/file_storage.c:42`). Without it they have to be enrolled again after each boot.
- **`/etc/NetworkManager/system-connections` and `/var/lib/NetworkManager`.** The first holds the saved networks and their passwords. The second holds `secret_key`, "the identity of your machine", from which stable addresses and DHCP identifiers are derived (`nm-setting-connection.c:2595-2600`), and the settings changed at run time (`NetworkManager.conf(5)`). Without them no network is remembered and the host looks like a new machine to the network at each boot.
- **`/var/lib/cups`.** The printers added by hand, their driver files and the server's certificates. The 2026-05-10 runbook records why the whole directory is kept.
- **`/var/lib/upower`.** The charge and rate history of each battery, at most seven days (`src/up-history.c:39`). Without it the history graphs start empty at each boot.
- **`/var/lib/power-profiles-daemon`.** `state.ini` holds the profile last chosen, which the daemon restores when it starts (`src/power-profiles-daemon.c:457-523`). Without it the profile is the default after each boot.
- **`/var/lib/fwupd`.** `pending.db` holds the history of firmware updates and the lists of approved and blocked firmware (`src/fu-history.c:24-26`). From memory: after an update that is applied during a reboot, fwupd reads it to report the result.
- **`/var/lib/AccountsService`.** For each user the picture, the session last chosen, the language and similar (`src/user.c:1001-1030`). Greeters read it. Without it the greeter shows no picture and forgets the session.
- **`/var/lib/sddm`, `/var/lib/noctalia-greeter`.** The greeter's own state. For Noctalia, `docs/plans/completed/ilmenite-niri-desktop.md` records that the wallpaper and settings are copied there. For SDDM, from memory: the last user and session.
- **The state of each service on scheelite**, as its module names it.

## Not kept

- **`/var/lib/udisks2`.** Kept today on the four desktops. udisks writes one file there, `mounted-fs-persistent`: the mount points it created in a place that survives a reboot, so that it can remove the leftover directories later (`src/udisksstate.c:88-93`). That place is `/media`, used only with `services.udisks2.mountOnMedia`. On a host whose root is emptied, `/media` is emptied too, so there is nothing left over and nothing to remember. Everything else udisks records is in `/run`. Keeping the directory gains nothing in either setting.
- **`/var/lib/geoclue`.** The three Plasma hosts have it as the home directory of the `geoclue` user, which is all nixpkgs uses it for (`geoclue2.nix:266` and `291`). geoclue's own unit makes the file system read-only for it and keeps its settings in memory (`data/geoclue.service.in`), so it stores nothing. Its configuration is generated in `/etc`.
- **`/var/cache`.** A cache by definition. Seen on the three hosts: fwupd's downloaded metadata, the manual page index, CUPS' job list, and the caches of Paperless and Homepage. Each is made again by its program. Keeping one saves time and nothing else; a host with a cache that is slow to rebuild can name it.
- **`/etc/zfs/zpool.cache`.** ZFS writes it at each import. It serves systems that import "whatever is in the cache" at boot. NixOS imports the pools the configuration names, by scanning the device directory (`zfs.nix:115`), and does not read it.
- **`/etc/passwd`, `group`, `shadow`, `subuid`, `subgid`, `sudoers`, `resolv.conf` and the like.** Written at each activation or boot from the configuration. The numbers behind the account files are in `/var/lib/nixos`.
- **`/var/lib/machines`, `/var/lib/portables`.** From memory: where `machinectl` and `portablectl` store images. They are empty unless someone uses those commands, and no flag in nixpkgs says so. See the decisions below.
- **`/root`.** The home directory of root. It holds root's shell history, and, where root connects to other machines, its SSH keys and known hosts. From memory: on a host that uses channels it also holds the list of channels. See the decisions below.
- **`/etc/.updated`, `/var/.updated`, `/etc/credstore`, `/etc/nixos`, `/var/db`, `/srv`, `/usr`, `/bin`.** Marks that systemd writes at boot, directories that are empty unless the administrator fills them, and generated links.

## logrotate's state

logrotate records in `/var/lib/logrotate.status` when it last rotated each file. For a file it has no record of, it takes the current time as the last rotation (`logrotate.c:540-560` and `573-592`), and it rotates a monthly file only when the month has changed since then (`logrotate.c:1652-1657`). So without the file a rotation happens only if the host stays up across the end of the period. A host restarted within every period never rotates. `/var/log` is kept, so such a log grows across boots without limit.

On NixOS as configured here logrotate handles only `/var/log/btmp` and `/var/log/wtmp`, monthly and above 1 MB, so the cost today is small. Any host that adds a rule of its own is affected in full.

The file cannot be kept as a file: logrotate replaces it by renaming a temporary file over it (`logrotate.c:3106`), which fails on a kept file, as commit `4b4114d` records. It can be kept inside a directory. `services.logrotate.extraArgs` is passed to the command (`logrotate.nix:315`), and `--state` names the file (`logrotate.c:3484`), so the module can point logrotate at `/var/lib/logrotate/status` and keep `/var/lib/logrotate`. The unit's `ProtectSystem = "full"` leaves `/var` writable.

## Decisions, made by the owner on 2026-12-06

- logrotate's state is kept. The module moves it into a kept directory as described, where `services.logrotate.enable` is on. The work infrastructure repository runs nginx, whose NixOS module adds a weekly rule (`nginx/default.nix:1840`), so the gain is real there. One run of the unit on ilmenite, showing the file written in the new place, comes before the change is merged.
- `/var/lib/lastlog` is kept on every host.
- `/var/lib/machines` and `/var/lib/portables` are not kept by default. A host that uses them names them.
- `/root` is not kept by default. A host with channels, or with root's own SSH keys, names what it needs.
- `/etc/machine-id` is a plain default with no condition. Two hosts in the owner's other repository write it from the configuration today; they stop doing so when they adopt the module.
