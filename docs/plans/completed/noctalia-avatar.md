# Plan: declare the user's avatar for the shell and the greeter

**Status:** Completed 2026-12-01 and checked on ilmenite. The patch is not proposed upstream yet. What was built differently from the design is listed under "As built".
**Started:** 2026-12-01
**Owner:** djacu
**Branch:** `djacu/noctalia-avatar`

## Summary

Show djacu's picture in the Noctalia shell and at the login screen, declared
in this repo. The shell takes the picture from its own setting. The greeter
takes it from AccountsService, and Noctalia hands a configured picture to
AccountsService only when it is picked in the settings window. Patch
Noctalia to also hand it over at startup.

## Why

The niri tuning list has the avatar as an open item. The login screen shows
the generic person icon, and so do the Control Center and the launcher.

## Goals

1. The Control Center and the launcher show the picture.
1. The login screen shows the picture.
1. Nothing is clicked and nothing is put in the home directory: the picture
   and the setting come from the repo.

## Non-goals

- Other users and other hosts. The package holds one picture.
- A setting for the greeter's crop or size. The picture is cropped to fit
  what the greeter does.

## What was found

Checked in the sources of Noctalia 5.6.0, the greeter 1.7.1 and
accountsservice 26.27.3.

- The shell shows `[shell].avatar_path` when it is set, and the
  AccountsService picture otherwise. It crops to the centre square.
- The greeter reads only the `IconFile` property of the user's
  AccountsService entry. It draws a circle 64 logical pixels across: 64
  pixels on the Samsung, 96 on the Dells, 109 on the laptop panel. It shrinks
  the long edge to that size and crops to the centre, so a picture that is
  not square is drawn soft, and a face that is not in the centre is lost.
- `IconFile` is `/home/djacu/.face` today, the default. The file does not
  exist. The greeter runs as the user `greeter` and the home directory has
  mode 0700, so a `~/.face` could not be read by it either.
- `IconFile` is changed with the `SetIconFile` request. AccountsService
  refuses a file over 1 MiB and copies the file to
  `/var/lib/AccountsService/icons/<user>`. That directory is persisted on
  ilmenite.
- Noctalia sends `SetIconFile` from one function, `applyAvatarPath`, which
  runs only when a picture is chosen in the Control Center or the settings
  window. It first shrinks the picture to at most 512 pixels and writes it
  to `~/.cache/noctalia/avatar.png`. With `avatar_path` set in the
  configuration file, nothing is sent.
- Noctalia's documentation of `avatar_path` says: "When AccountsService is
  reachable, Noctalia also updates your user's `IconFile` there so other
  consumers such as Noctalia Greeter can reuse the same avatar."
- Upstream's main branch (08c4d5094, 2026-12-01) has the same
  `avatar_path.cpp` as 5.6.0. A search of upstream's issues for "avatar",
  "IconFile" and "AccountsService" found no report of this.

## Approaches

For getting the picture to AccountsService:

1. Patch Noctalia to send a configured `avatar_path` to AccountsService at
   startup and when the setting changes. Chosen by the owner: upstream's
   documentation reads as if this already worked, so the patch may be
   accepted. Cost: a third patch on the shell until then.
1. A system service on ilmenite that sends `SetIconFile` at boot. Not
   chosen.
1. Pick the picture once in Noctalia's settings. Not chosen: it is not in
   the repo.
1. Write `/var/lib/AccountsService/users/djacu` with tmpfiles. Not chosen:
   the file belongs to the daemon, which rewrites it with its other fields.

For the picture in git:

1. Commit a 512x512 crop only. Chosen by the owner. It is 371 KB, under
   AccountsService's limit, and square, so neither program resamples it
   badly.
1. Commit the 1122x1402 original (2.6 MB) and crop at build time. Not
   chosen.

## Design

### Picture package

`pkgs.theonecfg-avatars` in `overlays/topLevel/theonecfg-avatars/`, built
like `theonecfg-wallpapers`. It installs `djacu.png` to
`$out/share/pixmaps/faces/theonecfg/djacu.png`. The picture is the crop the
owner chose ("tight": the 420 pixel square at 420,130 of the original,
scaled to 512x512, metadata stripped).

### Shell setting

A new module `homeModules/users/djacu/programs/noctalia/module.nix` sets
`programs.noctalia.settings.shell.avatar_path` to the file in the package
when `theonecfg.programs.noctalia.enable` and the djacu user modules are
on. The picture is the user's, so it is not set in the shared Noctalia
module.

### Noctalia patch

In the clone at `~/dev/noctalia-dev/noctalia`, on a branch from the tag
`v5.6.0`:

- A new function next to `applyAvatarPath` in `src/shell/profile/` sends
  the configured picture to AccountsService. It reuses the existing
  preparation step (shrink to 512, write the cache file) and
  `AccountsService::setIconFile`.
- It is called once after the AccountsService client is set up at startup,
  and from a configuration reload callback when the `shell` section
  changed.
- It does nothing when `avatar_path` is empty, when AccountsService is not
  there, or when this picture was already sent. My call for "already sent":
  a record in Noctalia's state store of the source file (path, size,
  modification time) and of the `IconFile` value AccountsService returned.
  A different source, or an `IconFile` that no longer matches, sends again.
  The alternative, comparing the prepared file with the current icon byte
  by byte, decodes and encodes the picture at every startup.
- `applyAvatarPath` writes the same record, so a picture picked in the
  window is not sent a second time at the next start.
- The decision "send or not" is a pure function with a unit test, written
  first.
- The sentence in the documentation stays true; one clause says it also
  applies to a path set in the configuration file.

The patch is exported with `git format-patch` to
`overlays/fixes/noctalia/apply-avatar-path-at-startup.patch` and added to
the overlay with a comment, after the two patches already there.

### Upstream

After the patch is verified on ilmenite: move it onto upstream's main
branch and propose it as a pull request from the fork `djacu/noctalia`. The
text is shown to the owner first. Moving it needs a fetch over SSH, which
asks for the PIN. A `djacu/theonecfg` issue tracks the carried patch.

## Commits

1. `docs/plans: design the Noctalia avatar` (this document)
1. `theonecfg-avatars: init`
1. `overlays/fixes: patch noctalia to apply avatar_path at startup`
1. `homeModules.theonecfg.users.djacu.programs.noctalia: set the avatar`
1. `docs/plans: complete the Noctalia avatar`

## Verification

1. The shell's test suite passes with the patch; the new test fails without
   the change.
1. `nix fmt -- --ci`, `nix flake check`, and
   `theonecfg-compare-configurations` against `origin/main`: only ilmenite's
   home and whatever else contains Noctalia may differ.
1. On ilmenite, after `home-manager switch` and a shell restart:
   `IconFile` is `/var/lib/AccountsService/icons/djacu`, the file there is
   the picture, and the Control Center and launcher show it.
1. A second shell restart sends nothing (log).
1. After a reboot the greeter shows the picture.

## Not known yet

- Whether polkit lets the session change its own picture without a prompt
  on ilmenite. The default policy allows it for an active session. Step 3
  of the verification shows it.
- Whether the system closure contains Noctalia. If it does, the owner also
  runs `nixos-rebuild`; the comparison in step 2 shows it.
- How the crop looks in the greeter's circle on the real screens.

## As built

- The patch's branch, `backport/avatar-path-at-startup-5.6.0`, stands on
  the wallpaper selector backport and not on the tag: both patches change
  `meson.build`, and the overlay applies them in that order.
- The startup call is a startup phase of its own in
  `src/app/application.cpp`, after the UI is built, and not next to the
  set-up of the AccountsService client. A changed `IconFile` makes the
  client refresh the panels, which exist only after the UI is built.
- The decision and the file's identity are in a header of their own,
  `src/shell/profile/avatar_accounts_sync.h`, so the test does not need
  the shell's services.
- The home module has no enable option of its own. It applies when the
  djacu user modules and `theonecfg.programs.noctalia` are both on.
- The answers to "Not known yet": polkit on ilmenite allows the action
  `org.freedesktop.accounts.change-own-user-data` without a prompt; the
  system closure does contain Noctalia, through `programs.noctalia` in the
  niri module, so both rebuilds were needed; the crop is right in the
  greeter's circle.
- The nixpkgs package runs the shell's tests, so the new test also runs in
  the Nix build.
- Known behaviour: on the first start with the patch, a configured
  `avatar_path` replaces whatever picture AccountsService holds.

## Results

Run on 2026-12-01 on ilmenite.

- Verification 1: the new test did not build before the change and passes
  after it. The shell's suite passes in the clone, 207 tests, and in the
  Nix build of the patched package, 191 tests. The changed source files
  pass `clang-format` 23.1.3, the version upstream asks for.
- Verification 2: `nix fmt -- --ci`, `nix flake check` and the packages
  jobset verification pass. Comparison with `origin/main`: 40 jobs the
  same, `packages.theonecfg-avatars` new, and the ilmenite system and the
  ilmenite home the only changed jobs.
- Verification 3: after `home-manager switch` and a shell restart,
  `IconFile` is `/var/lib/AccountsService/icons/djacu`. The file there is
  the 512x512 picture Noctalia prepared (622 KB as Noctalia encodes it,
  from the 371 KB source), readable by all. The Control Center and the
  launcher show the picture.
- Verification 4: the first start logged "sent configured avatar"; the
  second start, three seconds later, logged nothing for the avatar.
- Verification 5: after `nixos-rebuild boot` and a reboot the greeter shows
  the picture in its circle, and the owner finds the crop right.
