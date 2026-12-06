# Runbook: keep the service state that is on scheelite's root dataset

**Type:** plan

**Date:** 2026-12-02

**Status:** completed. Run by the owner on 2026-12-03: after the reboot all six directories were mounted from `/persist`, no unit had failed and the services were active. On 2026-12-06 the owner saw in a browser that Scrutiny's drive history and Seerr's requests go back before the run, and destroyed the snapshot `scheelite-root/safe/persist@state-copied`.

**Branch:** `djacu/scheelite-persist-service-state`, merged to `main` as `1db07ac` and `ad0d5ae`, deleted

## For the reader

### What will be done

Six services on scheelite keep their state on the root dataset, which is rolled back to empty at every boot. The branch adds their state directories to `nixosConfigurations/scheelite/impermanence.nix`. Seerr already had an entry there, `/var/lib/seerr`, which persisted nothing, because its state is in `/var/lib/private/jellyseerr`. The branch replaces that entry. On its own the branch would keep nothing of what the services have written since the last boot: the new configuration mounts a directory from `/persist` over each state directory, and that directory starts empty.

This runbook stops the services, copies their state into `/persist`, installs the new configuration for the next boot with `nixos-rebuild boot`, and reboots. The mounts then first appear at boot, before any service starts, with the copied data in them.

The six directories:

| Directory                             | Service              |
| ------------------------------------- | -------------------- |
| `/var/lib/private/jellyseerr`         | `seerr`              |
| `/var/lib/private/scrutiny`           | `scrutiny`           |
| `/var/lib/influxdb2`                  | `influxdb2`          |
| `/var/lib/private/alloy`              | `alloy`              |
| `/var/lib/private/homepage-dashboard` | `homepage-dashboard` |
| `/var/lib/redis-paperless`            | `redis-paperless`    |

### Assumptions

- All six directories are on the rolled-back root today. Checked on scheelite on 2026-12-02 with `findmnt`.
- A persisted directory is a bind mount from `/persist` that is wanted by `local-fs.target`, so after a reboot it is in place before services start. Read in the source of the pinned impermanence input. Not observed on scheelite for these six paths until step 8.
- When a service starts, systemd corrects the owner of its state directory if it is wrong. Read in `systemd.exec(5)`. This matters for the four services with a dynamic user, whose user ID can differ after the reboot.
- `nixos-rebuild boot` changes the boot entry and nothing in the running system. This is what the command is for, and `docs/plans/completed/scheelite-zfs-hardening-postmortem.md` recommends it for a deploy of this kind. Not tested in this work.
- scheelite is running what `main` builds. Not checked. Step 1 checks it.
- `rsync` is installed on scheelite. Evaluated: `rsync-3.5.0` is in the system packages.
- `/persist/var/lib/private` exists with mode 700, since AdGuard Home's state is already persisted under it and an activation script sets that mode. Read in `nixosConfigurations/scheelite/impermanence.nix`. Step 2 looks.
- `/persist` is the mount point of the dataset `scheelite-root/safe/persist`, and the six copies are on that dataset and not on a child of it. Read in `nixosConfigurations/scheelite/disko.nix`, whose only children of that dataset are the PostgreSQL ones, and seen on scheelite, where `findmnt` shows the already persisted `/var/lib/caddy` with the source `scheelite-root/safe/persist[/var/lib/caddy]`. That a snapshot of it can be read under `/persist/.zfs/snapshot/` was not checked. Step 5 looks before the reboot.
- scheelite is deployed from the workstation with `--target-host`, and the login shell there is fish. Read in `docs/plans/active/whisparr-namer-import-rescue-implementation.md`. For that reason every command below is a single line.

### Decisions that are the owner's

- Whether to take this route, which reboots scheelite. Recommended: yes. The other route is `nixos-rebuild switch` with no reboot. It mounts over the live directories while services are being started. The four services with a dynamic user may not be ordered after their mounts, since systemd takes that order from `/var/lib/<name>` and the mount is on `/var/lib/private/<name>`, so each would have to be masked for the switch. That reasoning was not tested. A reboot is also the only test that shows the state survives one.
- When to run it. The six services and Paperless are down from step 3 until the reboot in step 7 has finished, and every other service on scheelite is down for the reboot. Neither the size of the six directories nor the time the copy takes was measured. Step 2 prints the sizes before anything is stopped. Recommended: a time when scheelite as a whole can be away for a reboot, which includes its DNS.

### What could go wrong or is not covered

- If step 6 fails, the running system is unchanged and no mount exists yet. Start the services again with the commands under "If the run is abandoned". The copies under `/persist` are then out of date and do no harm. Steps 3 to 5 are run again before the next attempt. The `ls` check of step 2 is left out then, since the six destinations exist from the first attempt and `rsync --delete` brings them up to date.
- If a copy in step 4 fails, run the same line again. `rsync` continues where it stopped.
- The deploy brings every difference between the running system and the branch, not only this change. Step 1 is there to find that out before anything is stopped.
- After step 7 the copies under `/persist` are the only state there is. The originals were on the root dataset, which the reboot emptied, and booting an older generation does not bring them back. The services write to them from the moment they start, and the snapshot from step 5 keeps them as they were before. "If a check in step 8 fails" gives the way to put a directory back from the snapshot. Finding the cause of a failure is not covered.
- Between step 6 and step 7 a crash or a power cut boots the new configuration with the copies as they are. In a run that goes straight through, the services are stopped for that time and the copies are complete. If the run was abandoned after step 6 and the services were started again, a crash loses what they wrote after the copy. A crash today loses all of it, so this is accepted and no command to restore the old boot entry is given.
- The entry `/var/lib/pinchflat` in the same file is probably wrong in the way the Seerr entry was, since Pinchflat also runs as a dynamic user. Pinchflat is disabled on scheelite and the branch does not change that entry.

## Steps

Each step says where it runs: on the workstation, in a checkout of this repository, or on scheelite.

### 1. Check what the deploy will change

The branch is `main` plus two commits that change configuration and one that adds this runbook. If scheelite is running something other than `main`, the deploy changes more than the six mounts, and that should be known before the services are stopped.

On scheelite:

```sh
readlink /run/current-system
```

On the workstation, in a checkout of `main`:

```sh
nix eval --raw .#nixosConfigurations.scheelite.config.system.build.toplevel.outPath
```

For `main` at `e5f28ce` that path evaluated to `/nix/store/7vv6g1x9ka779mdq7iap80xd6fb35rv9-nixos-system-scheelite-26.11.20261121.2786a2a` on 2026-12-02. If the two paths are equal, the deploy changes only what the branch changes. If they differ, find out what else scheelite would get before going on.

### 2. Build the branch and look at /persist

Building first means step 6 has nothing left to build. The second command confirms that none of the six destinations exists, so that step 4 does not write into an older copy. The third shows how much has to be copied and the fourth how much room there is.

On the workstation, in a checkout of the branch:

```sh
nix build .#nixosConfigurations.scheelite.config.system.build.toplevel
```

On scheelite:

```sh
sudo ls -d /persist/var/lib/private/jellyseerr /persist/var/lib/private/scrutiny /persist/var/lib/influxdb2 /persist/var/lib/private/alloy /persist/var/lib/private/homepage-dashboard /persist/var/lib/redis-paperless
```

```sh
sudo du -sh /var/lib/private/jellyseerr /var/lib/private/scrutiny /var/lib/influxdb2 /var/lib/private/alloy /var/lib/private/homepage-dashboard /var/lib/redis-paperless
```

```sh
df -h /persist
```

```sh
sudo stat -c '%a %U:%G %n' /persist/var/lib/private
```

`ls` must print `No such file or directory` six times. If one of them exists, look at what it holds and decide whether to remove it before going on. `stat` must print `700 root:root /persist/var/lib/private`. If that directory is missing or has another mode, put it right before going on, with `sudo mkdir -p /persist/var/lib/private` and then `sudo chmod 0700 /persist/var/lib/private`. Those are the two commands of the activation script in `impermanence.nix`. `rsync` does not create the directory, and systemd refuses a `private` directory that others can read.

### 3. Stop the services

The copy has to be of files that are not changing. `scrutiny-collector.timer` is stopped because its service would start Scrutiny again. The Paperless units are stopped by name because they do not stop with their Redis instance and would run without it. Stopping `seerr` also stops `jellyseerr-bootstrap`, which requires it, and with that `jellyseerr-api-key`, which requires the bootstrap unit.

On scheelite:

```sh
sudo systemctl stop scrutiny-collector.timer
```

```sh
sudo systemctl stop paperless-web paperless-consumer paperless-task-queue paperless-scheduler
```

```sh
sudo systemctl stop seerr scrutiny influxdb2 alloy homepage-dashboard redis-paperless
```

```sh
systemctl is-active seerr scrutiny influxdb2 alloy homepage-dashboard redis-paperless
```

The last command must print `inactive` six times.

### 4. Copy the state into /persist

`rsync -aHAX` keeps owners, modes, timestamps, hard links, ACLs and extended attributes, as the copy in `docs/runbooks/migrate-zfs-host-to-impermanence-rollback.md` does. `--delete` makes the destination equal to the source when a line is run a second time. The slash at the end of each path is needed.

On scheelite:

```sh
sudo rsync -aHAX --delete /var/lib/private/jellyseerr/ /persist/var/lib/private/jellyseerr/
```

```sh
sudo rsync -aHAX --delete /var/lib/private/scrutiny/ /persist/var/lib/private/scrutiny/
```

```sh
sudo rsync -aHAX --delete /var/lib/influxdb2/ /persist/var/lib/influxdb2/
```

```sh
sudo rsync -aHAX --delete /var/lib/private/alloy/ /persist/var/lib/private/alloy/
```

```sh
sudo rsync -aHAX --delete /var/lib/private/homepage-dashboard/ /persist/var/lib/private/homepage-dashboard/
```

```sh
sudo rsync -aHAX --delete /var/lib/redis-paperless/ /persist/var/lib/redis-paperless/
```

Each line must end without an error message.

### 5. Compare the copies and take a snapshot

This shows that each copy is complete before the reboot empties the originals. Each `diff` line must print nothing. The snapshot at the end keeps the copies as they are now, since after the reboot the services write to them.

On scheelite:

```sh
sudo diff -rq /var/lib/private/jellyseerr /persist/var/lib/private/jellyseerr
```

```sh
sudo diff -rq /var/lib/private/scrutiny /persist/var/lib/private/scrutiny
```

```sh
sudo diff -rq /var/lib/influxdb2 /persist/var/lib/influxdb2
```

```sh
sudo diff -rq /var/lib/private/alloy /persist/var/lib/private/alloy
```

```sh
sudo diff -rq /var/lib/private/homepage-dashboard /persist/var/lib/private/homepage-dashboard
```

```sh
sudo diff -rq /var/lib/redis-paperless /persist/var/lib/redis-paperless
```

```sh
zfs list -t snapshot scheelite-root/safe/persist
```

```sh
sudo zfs snapshot scheelite-root/safe/persist@state-copied
```

```sh
sudo ls /persist/.zfs/snapshot/state-copied/var/lib/private
```

The `zfs list` command must not list a snapshot named `state-copied`. If it does, an earlier attempt left it. Destroy it with the `zfs destroy` command of step 9 before taking the new one, so that the snapshot holds this attempt's copies. The `ls` command must list `jellyseerr`, `scrutiny`, `alloy` and `homepage-dashboard`. If it cannot find the directory, the snapshot cannot be read the way "If a check in step 8 fails" needs. Find out where it can be read before going on to step 7.

### 6. Install the new configuration for the next boot

`boot` makes the new configuration the default boot entry and leaves the running system as it is. No mount appears yet.

On the workstation, in a checkout of the branch:

```sh
nixos-rebuild boot --flake .#scheelite --target-host djacu@scheelite --sudo --ask-sudo-password
```

### 7. Reboot

The reboot rolls the root back and starts the new configuration. The six directories are then mounted from `/persist` before the services start.

On scheelite:

```sh
sudo systemctl reboot
```

### 8. Check the result

Each of the six `findmnt` lines must print the path itself and a source that starts with `scheelite-root/safe/persist`.

On scheelite:

```sh
sudo findmnt -n -o TARGET,SOURCE -T /var/lib/private/jellyseerr
```

```sh
sudo findmnt -n -o TARGET,SOURCE -T /var/lib/private/scrutiny
```

```sh
sudo findmnt -n -o TARGET,SOURCE -T /var/lib/influxdb2
```

```sh
sudo findmnt -n -o TARGET,SOURCE -T /var/lib/private/alloy
```

```sh
sudo findmnt -n -o TARGET,SOURCE -T /var/lib/private/homepage-dashboard
```

```sh
sudo findmnt -n -o TARGET,SOURCE -T /var/lib/redis-paperless
```

```sh
systemctl --failed
```

```sh
systemctl is-active seerr jellyseerr-bootstrap jellyseerr-api-key scrutiny influxdb2 alloy homepage-dashboard redis-paperless paperless-web
```

`systemctl --failed` must list no unit, and `is-active` must print `active` nine times. Then open Scrutiny and Seerr in a browser. Scrutiny must show drive history from before step 3, and Seerr must show the requests it had.

### 9. Remove the directory of the old Seerr entry and the snapshot

The branch replaces the entry `/var/lib/seerr`, which no longer has a mount. Its directory under `/persist` is probably empty. `rmdir` removes it only if it is, and fails without doing anything otherwise. If it fails, look at what the directory holds. Nothing uses it any more, so it can be removed by hand or left.

On scheelite:

```sh
sudo rmdir /persist/var/lib/seerr
```

When Scrutiny and Seerr have run for a few days with their old data, the snapshot is no longer needed. The second command must then list no snapshot named `state-copied`.

```sh
sudo zfs destroy scheelite-root/safe/persist@state-copied
```

```sh
zfs list -t snapshot scheelite-root/safe/persist
```

## If the run is abandoned

Before step 7 the run can be given up at any point. Nothing has been mounted and the services still have their original directories. Start them again on scheelite:

```sh
sudo systemctl start redis-paperless influxdb2 scrutiny seerr alloy homepage-dashboard
```

```sh
sudo systemctl start jellyseerr-bootstrap jellyseerr-api-key paperless-scheduler paperless-task-queue paperless-consumer paperless-web scrutiny-collector.timer
```

If step 6 had already run, the new configuration is the default boot entry, and the next boot starts it with whatever is under `/persist` at that time. Run steps 3 to 5 again before a planned reboot.

## If a check in step 8 fails

Where a mount is right, the service that started at boot is writing to its copy under `/persist`. The snapshot from step 5 holds each copy as it was before the reboot, under `/persist/.zfs/snapshot/state-copied/var/lib/`. Keep the snapshot until every check of step 8 passes.

Both actions below stop and start the units of a directory. Stop them in the order given and start them again in the reverse order.

| Directory                    | Units                                                                                                   |
| ---------------------------- | ------------------------------------------------------------------------------------------------------- |
| `private/jellyseerr`         | `seerr`                                                                                                 |
| `private/scrutiny`           | `scrutiny-collector.timer`, `scrutiny`                                                                  |
| `influxdb2`                  | `scrutiny-collector.timer`, `scrutiny`, `influxdb2`                                                     |
| `private/alloy`              | `alloy`                                                                                                 |
| `private/homepage-dashboard` | `homepage-dashboard`                                                                                    |
| `redis-paperless`            | `paperless-web`, `paperless-consumer`, `paperless-task-queue`, `paperless-scheduler`, `redis-paperless` |

The timer is in both Scrutiny rows because its service starts Scrutiny. Starting `seerr` again does not start `jellyseerr-bootstrap` and `jellyseerr-api-key`. Start those two after it.

### A mount did not start

A `findmnt` line shows `/` and `scheelite-root/local/root`. The service is then writing to an empty directory on the root. Stop the units of that directory, start its mount unit, and start the units again. The six mount units are `var-lib-private-jellyseerr.mount`, `var-lib-private-scrutiny.mount`, `var-lib-influxdb2.mount`, `var-lib-private-alloy.mount`, `'var-lib-private-homepage\x2ddashboard.mount'` and `'var-lib-redis\x2dpaperless.mount'`. The names come from evaluating the branch. The last two need the single quotes.

### See what a restore would discard

These commands only read. Each compares a directory as it is now with the snapshot. A line that begins with `Only in /persist/var/lib` names a file the service created since the snapshot, which a restore deletes. A line that begins with `Files` names a file that changed since, which a restore puts back to its old content. A line that begins with `Only in /persist/.zfs/snapshot` names a file the directory no longer has, which a restore brings back.

The compare understates what a restore changes in two ways. A directory created since the snapshot shows as one line, without the files in it. A restore also puts owners and modes back to what they were before the reboot, and the compare does not list those. For the four services with a dynamic user, systemd corrects the owner again when the service starts, as the third assumption says. That was read in the manual and not tested.

```sh
sudo diff -rq /persist/.zfs/snapshot/state-copied/var/lib/private/jellyseerr /persist/var/lib/private/jellyseerr
```

```sh
sudo diff -rq /persist/.zfs/snapshot/state-copied/var/lib/private/scrutiny /persist/var/lib/private/scrutiny
```

```sh
sudo diff -rq /persist/.zfs/snapshot/state-copied/var/lib/influxdb2 /persist/var/lib/influxdb2
```

```sh
sudo diff -rq /persist/.zfs/snapshot/state-copied/var/lib/private/alloy /persist/var/lib/private/alloy
```

```sh
sudo diff -rq /persist/.zfs/snapshot/state-copied/var/lib/private/homepage-dashboard /persist/var/lib/private/homepage-dashboard
```

```sh
sudo diff -rq /persist/.zfs/snapshot/state-copied/var/lib/redis-paperless /persist/var/lib/redis-paperless
```

### Restore a directory from the snapshot

A restore is the way back when the mounts are right and one of two results of step 8 remains: Scrutiny or Seerr shows no old data, or a unit is failed and its log says it cannot use its state. Whether a restore is the right answer in a given case is for the reader to judge. This runbook only gives the way to make one.

A restore makes the directory equal to the snapshot and discards everything the service has written since. Right after the reboot that is a few minutes of data. Later it is more, and the compare above shows what.

Stop the units of the directory, run its one `rsync` line, and start the units again. Scrutiny's state is in two directories, `private/scrutiny` and `influxdb2`, and which of them holds the drive history was not looked at. To restore Scrutiny, stop the three units of the `influxdb2` row, run both `rsync` lines, and start the three again.

```sh
sudo rsync -aHAX --delete /persist/.zfs/snapshot/state-copied/var/lib/private/jellyseerr/ /persist/var/lib/private/jellyseerr/
```

```sh
sudo rsync -aHAX --delete /persist/.zfs/snapshot/state-copied/var/lib/private/scrutiny/ /persist/var/lib/private/scrutiny/
```

```sh
sudo rsync -aHAX --delete /persist/.zfs/snapshot/state-copied/var/lib/influxdb2/ /persist/var/lib/influxdb2/
```

```sh
sudo rsync -aHAX --delete /persist/.zfs/snapshot/state-copied/var/lib/private/alloy/ /persist/var/lib/private/alloy/
```

```sh
sudo rsync -aHAX --delete /persist/.zfs/snapshot/state-copied/var/lib/private/homepage-dashboard/ /persist/var/lib/private/homepage-dashboard/
```

```sh
sudo rsync -aHAX --delete /persist/.zfs/snapshot/state-copied/var/lib/redis-paperless/ /persist/var/lib/redis-paperless/
```

Do not run step 4 again after the reboot. Its source and its destination are then the same directory.
