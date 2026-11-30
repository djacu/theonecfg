# Plan: a repo wrapper for NixOS VM tests

**Status:** Completed 2026-11-29; the yubikey-live test passes through the wrapper, and its node differs from before only by the group `media`.
**Started:** 2026-11-29
**Owner:** djacu
**Branch:** `djacu/nixos-test-wrapper`

## Summary

VM tests under `overlays/nixosTests/` are built with a repo wrapper,
`runTheonecfgNixOSTest`, that gives every test node the flake's NixOS modules
and the `theonecfg` registry. A test then only enables options. The one
existing test, yubikey-live, moves onto the wrapper and stops importing
modules by path.

## Why

yubikey-live imports two profile modules by path through
`pkgs.theonecfgModulesPath`. That works only while those modules need nothing
else from the module set, and every further test would have to work out its
own list of paths. It was done that way because `nixosModules.default` set
`nixpkgs.overlays`, which the test framework makes read-only. The one package
set work (`docs/plans/completed/one-package-set.md`) removed that definition,
so the whole module set can now be imported into a test node.

The next test planned, for the fprintd lid patch, needs modules beyond one
profile and will be the second user.

## Goals

1. A test file takes `runTheonecfgNixOSTest` as an argument and passes it a
   test module with `name`, `nodes` and `testScript`.
1. Every node gets `self.nixosModules.default` and the `theonecfg` special
   argument without the test asking for them.
1. yubikey-live uses the wrapper and has no `imports` of its own.
1. `pkgs.theonecfgModulesPath` is removed. yubikey-live was its only user.

## Non-goals

- New tests. The fprintd lid test has its own design.
- Exposing the wrapper as a package attribute. It is a local binding of the
  overlay, as in the owner's other repositories.

## Anti-goals

- `pkgs.theonecfgNixosTests` must not become a scope. `CLAUDE.md` forbids
  passing `newScope` to `packagesFromDirectoryRecursive`.
- No second nixpkgs instance for test nodes. The nodes keep the package set
  the test was called from.

## Current state

- `overlays/default.nix`: the `nixosTests` overlay builds
  `theonecfgNixosTests` with `packagesFromDirectoryRecursive` and
  `final.callPackage`. The `misc` overlay defines `theonecfgModulesPath` as
  `../nixosModules`.
- `overlays/nixosTests/yubikey-live/package.nix`: calls
  `testers.runNixOSTest` and imports
  `${theonecfgModulesPath}/profiles/{common,yubikey-live}/module.nix`. A
  comment there explains the by-path imports with the `nixpkgs.overlays`
  definition that no longer exists.
- `hydra-jobs/vm-tests.nix` builds every attribute of
  `pkgs.theonecfgNixosTests`. CI runs it.

## Approaches

1. A wrapper in the overlay that adds the module set to `defaults.imports`,
   injected into the test files' arguments. Chosen: the owner asked for it,
   and it is what the owner's other repositories do.
1. Each test imports `self.nixosModules.default` into its nodes itself. The
   same lines in every test, and the flake's module set would have to be
   passed into the package set some other way.
1. Keep the by-path imports. Breaks as soon as a test needs a module that
   depends on another.

## Design

In the `nixosTests` overlay in `overlays/default.nix`:

```nix
nixosTests =
  final: _prev:
  let
    runTheonecfgNixOSTest =
      testModule:
      final.testers.runNixOSTest {
        imports = [ testModule ];
        defaults.imports = [ inputs.self.nixosModules.default ];
        node.specialArgs = {
          inherit (inputs.self) theonecfg;
        };
      };
  in
  {
    theonecfgNixosTests = recurseIntoAttrs (packagesFromDirectoryRecursive {
      callPackage = final.newScope { inherit runTheonecfgNixOSTest; };
      directory = ./nixosTests;
    });
  };
```

`final.newScope` is used only to make the `callPackage` that carries the
extra argument. `packagesFromDirectoryRecursive` gets no `newScope`, so the
result stays a plain attribute set.

`overlays/nixosTests/yubikey-live/package.nix` takes `runTheonecfgNixOSTest`
in place of `testers` and `theonecfgModulesPath`, calls it, and loses its
`imports` block with the comment above it.

The `misc` overlay and its entry in the default overlay's list are removed.

`CLAUDE.md`, in the VM test bullet under "Naming": a test takes
`runTheonecfgNixOSTest` and never imports repo modules by path.

## What a throwaway trial showed

The change was applied to a working tree, measured and discarded.

- The test evaluates and passes.
- The test's derivation differs from main in one derivation,
  `users-groups.json`: the node gains the group `media`.
  `nixosModules/services/media-storage/module.nix` defines that group
  without an enable flag, so every host has it too.
- Evaluating the test takes 2.0 s and about 646 MiB with or without the
  wrapper.
- `builtins.attrNames pkgs.theonecfgNixosTests` is
  `[ "recurseForDerivations" "yubikey-live" ]`.
- `nix-eval-jobs` on `hydra-jobs/vm-tests.nix` reports no failing attribute.

## Verification

1. The yubikey-live derivation differs from main only in `users-groups.json`,
   and that file differs only by the group `media`.
1. `nix build .#theonecfgNixosTests.yubikey-live` passes.
1. `nix run .#theonecfg-verify-hydra-jobset -- ./hydra-jobs/vm-tests.nix`
   passes.
1. No file outside `docs/plans/completed/` names `theonecfgModulesPath`.
1. Every host, home and lock pin is identical to main.
1. `nix flake check` and `nix fmt -- --ci` pass.

## Left to the builder

- The wording of the comments on the wrapper and of the `CLAUDE.md` sentence.
