# Plan: a VM test for the fprintd lid patch

**Status:** Completed 2026-11-29; the test passes with the patch and fails at the lid-closed step without it.
**Started:** 2026-11-29
**Owner:** djacu
**Branch:** `djacu/fprintd-lid-vm-test`

## Summary

`overlays/fixes/fprintd` carries a patch that makes `pam_fprintd` skip
fingerprint authentication when logind reports the lid closed. A VM test,
`pkgs.theonecfgNixosTests.fprintd-lid`, exercises it: with the lid open sudo
takes a finger, with the lid closed sudo goes straight to the password.

## Why

The patch is from an open upstream merge request and was verified by hand on
ilmenite. Nothing checks it after that. The overlay refuses a new fprintd
version, but the patch can also stop working with the version unchanged: it
depends on logind's `LidClosed` property, on the order of the PAM rules
NixOS writes, and on libfprint. Each of those moves with a nixpkgs update.
nixpkgs has no fprintd VM test.

## Goals

1. The test fails when the patch is missing or has stopped working.
1. It runs in CI with the other VM tests, through `hydra-jobs/vm-tests.nix`.
1. It uses the same `pkgs.fprintd` the hosts use.

## Non-goals

- The polkit path (`pkexec`). The patch is in the PAM module, which every
  service goes through the same way.
- The `ignore-lid` option the patch adds. No configuration here uses it.
- A standing test of unpatched fprintd. It would rebuild fprintd and add 30
  seconds to every run. The result of one such run is recorded below.

## Anti-goals

- The lid state must come from logind as on a real machine. A test that
  stubs the D-Bus property would not notice logind changing.

## Approaches

1. Reader: libfprint's virtual device, which nixpkgs builds in "for fprintd
   tests". Lid: a uinput device with a lid switch. Chosen; both are what the
   real stack sees, a reader and an input device.
1. Lid through a fake `org.freedesktop.login1` on the bus. Rejected: it
   replaces the component the patch reads from.
1. Drive tty1 with the test driver's `send_chars` and
   `wait_until_tty_matches`, as the manual tests on ilmenite did. Rejected:
   `sudo -S` with a timeout gives the same evidence without scraping a
   screen.

## Design

One file, `overlays/nixosTests/fprintd-lid/package.nix`, built with
`runTheonecfgNixOSTest`.

Node:

- `services.fprintd.enable`, with polkit enabled. fprintd asks polkit before
  every call and refuses everything when polkit is not running.
- `FP_VIRTUAL_DEVICE` in the environment of `fprintd.service`, naming a
  socket in a runtime directory added to the unit. libfprint then offers its
  virtual reader. The reader listens on the socket only while fprintd has
  the device open, and takes one command per connection.
- A service that holds a uinput device with `SW_LID`, written in Python with
  `evdev`. It reads the wanted state from a FIFO. `uinput` is loaded as a
  kernel module.
- `HandleLidSwitch = "ignore"`, so closing the lid does not suspend the VM.
- A user `tester` in `wheel` with a password.

Test script:

1. logind's `LidClosed` follows the switch to true and back to false.
1. Enroll one finger for `tester`: `fprintd-enroll` with one enroll stage and
   one `SCAN`.
1. Lid open: `sudo` with empty stdin succeeds after a `SCAN`, and its output
   has the fingerprint prompt.
1. Lid closed: `sudo` with the password on stdin succeeds within 5 seconds,
   and its output has no fingerprint prompt.
1. Lid open again: step 3 again.

A comment in `overlays/fixes/fprintd/overlay.nix` names the test.

## What a throwaway trial showed

- A uinput lid switch makes logind report `LidClosed` true within about 10
  ms. This was the one thing not known beforehand.
- With the patch the test passes in 17 seconds. The lid-closed `sudo`
  returns in 0.03 seconds.
- With the patch filtered out of `services.fprintd.package`, the lid-closed
  `sudo` prints the fingerprint prompt and "Verification timed out" after 30
  seconds, exits 124 and the test fails at step 4.

## Verification

1. `nix build .#theonecfgNixosTests.fprintd-lid` passes.
1. The same build fails at step 4 when the patch is removed from the
   package the node uses.
1. `nix run .#theonecfg-verify-hydra-jobset -- ./hydra-jobs/vm-tests.nix`
   passes and builds both tests.
1. Every host, home, the yubikey-live test and every lock pin is identical
   to main.
1. `nix flake check` and `nix fmt -- --ci` pass.

## Left to the builder

- The wording of the comments in the test file.
