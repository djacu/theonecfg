# Plan: one nixpkgs pin, one package set

**Status:** Completed 2026-11-29; implementation plan in `docs/plans/completed/one-package-set-implementation.md`. Every host, home, the VM test and every lock pin matched main except the two accepted differences (`options.json` on hosts, `registry.json` in homes). Active on ilmenite. After the review, scheelite's postgres containers were given the host's package set, which changes one sysctl file in each container; scheelite has not been rebuilt.
**Started:** 2026-11-29
**Owner:** djacu
**Branch:** `djacu/one-package-set`

## Summary

The flake carries a single nixpkgs pin and will not carry several again. The
per-host and per-home `release` selection is a leftover from when it did.
Remove it, rename the inputs to match, and make every NixOS host and every
home configuration use one instance of the package set,
`self.legacyPackages.x86_64-linux`, which no module can reconfigure.

This is the first of three pieces of work. The second adds a repo wrapper
around `testers.runNixOSTest` so VM tests import the repo's NixOS modules
automatically; it needs `nixosModules.default` to stop setting
`nixpkgs.overlays`, which this piece does. The third is a VM test for the
fprintd lid patch. Each gets its own design.

## Why

- One place defines the package set: its overlays, its config and which unfree
  packages it allows. Today hosts build their own instance from
  `nixpkgs.overlays` and `nixpkgs.config` set in modules, homes build another,
  and `legacyPackages` is a third with different config.
- A module can no longer change the package set for a whole host by setting
  `nixpkgs.*` as a side effect of being enabled.
- Unfree packages are allowed one by one, by name, instead of all at once.

## Goals

1. Flake inputs `nixpkgs-unstable` and `home-manager-unstable` are renamed
   `nixpkgs` and `home-manager`. Every locked revision stays the same.
1. Files under `nixosConfigurations/<host>/` and
   `homeConfigurations/<host>/<user>/` are plain modules. Nothing takes
   `inputs` to choose a release.
1. Every host's `pkgs` is `self.legacyPackages.x86_64-linux`, through nixpkgs'
   `readOnlyPkgs` module, so no module can change it, and a module that sets
   `nixpkgs.config` or `nixpkgs.overlays` in the ordinary way fails
   evaluation.
1. Every home's `pkgs` is the same instance.
1. `legacyPackages` allows exactly the unfree packages in use, by name.
1. The Hydra package set allows the same unfree packages as `legacyPackages`,
   from one shared definition.
1. Hosts and homes change only in two known, accepted ways (owner's
   decisions). Every host's system changes in one sentence of the NixOS
   manual (see "The scratch test"). The five homes change in one file, the
   user flake registry, whose `nixpkgs` entry loses its `rev`, `narHash` and
   `lastModified` fields (see "The djacu nix module").

## Non-goals

- `hydra-jobs/common.nix` keeps its own instance of the package set, because
  nixpkgs' release-lib imports nixpkgs itself. Its config changes (see
  "Hydra"), its instance does not go away.
- A `system` per host in `knownHosts`. The owner expects aarch64-linux hosts
  one day and has deferred this until there is one.
- nixvimcfg keeps its own nixpkgs pin (owner's decision). The overlay in
  `overlays/inputOverlays/nixvimcfg/` takes
  `inputs.nixvimcfg.packages.<system>.default`, which nixvimcfg builds from the
  nixpkgs its nixvim input carries, and all five homes install it. It is the
  one package evaluated from another nixpkgs. Making it follow the main pin
  would change every home, so it would be a separate change.
- `legacyPackages` keeps both systems (`x86_64-linux`, `aarch64-linux`).
- The VM test wrapper, the yubikey-live test's by-path imports and the fprintd
  test are the next two pieces of work.
- CI caching.
- Documents under `docs/plans/completed/` and `docs/reports/` keep the old
  input names; they describe the past.

## Anti-goals

- A change to a host or a home beyond the two named in goal 7. If a
  derivation differs in any other way, stop and bring the difference to the
  owner; do not accept it as "close enough".
- A moved pin. Renaming an input must not re-resolve it to a newer revision.
- A second import of nixpkgs by NixOS or home-manager in the evaluation of a
  host or a home. The nixvimcfg package above is the one exception, and the
  `README.md` and `CLAUDE.md` wording must not claim there is none.
- A new option, helper or abstraction for selecting package sets or systems.

## Current state

Checked at main `89fdda5`.

- `flake.nix`: inputs `nixpkgs-unstable` and `home-manager-unstable`; disko,
  home-manager-unstable, sops-nix and treefmt-nix follow `nixpkgs-unstable`.
- `nixosConfigurations/default.nix` imports `./<host>` with `inputs`, gets
  `{ release, modules }` and calls `hostInfo.release.nixpkgs.lib.nixosSystem`
  with a hostname module, `self.nixosModules.default` and `hostInfo.modules`.
  Host files use `inputs` only for `release`. Hosts: argentite, cassiterite,
  ilmenite, malachite, scheelite, test-vm, uraninite.
- `homeConfigurations/default.nix` imports `./<host>/<user>` with `inputs`,
  gets `{ system, release, modules }` and calls
  `release.home-manager.lib.homeManagerConfiguration` with
  `pkgs = import release.nixpkgs { system; overlays = [ self.overlays.default ]; }`
  and `extraSpecialArgs.theonecfg = self.theonecfg // { inherit release; }`.
  Homes: argentite, cassiterite, ilmenite, malachite, scheelite, each `-djacu`.
- `theonecfg.release` has one consumer,
  `homeModules/users/djacu/programs/nix/module.nix`, for
  `nix.registry.nixpkgs.flake` and `nix.settings.nix-path`.
- `legacyPackages/default.nix` imports `inputs.nixpkgs-unstable` per system
  with `overlays = [ self.overlays.default ]` and
  `config = { allowAliases = false; allowUnfree = true; }`.
- `nixosModules/default.nix` sets
  `nixpkgs.overlays = [ inputs.self.overlays.default ]`.
- `nixpkgs.hostPlatform = "x86_64-linux"` is set in every host `default.nix`,
  and with `lib.mkDefault` in `hardware.nix` of argentite, cassiterite,
  ilmenite, malachite and scheelite.
- `nixpkgs.config.allowUnfree = true` is set in
  `nixosModules/hardware/nvidia-1080ti/module.nix`,
  `homeModules/programs/claude/module.nix` and
  `homeModules/packages/messaging/module.nix`.
- Other references to the input names: `hydra-jobs/common.nix`
  (`self.inputs.nixpkgs-unstable.outPath`),
  `docs/runbooks/configure-nixd-for-option-completion.md`
  (`inputs.nixpkgs-unstable` in the nixd expression) and
  `docs/runbooks/install-laptop-with-nixos-anywhere.md`
  (`nix run --inputs-from . home-manager-unstable`).
- `hydra-jobs/nixos-configurations.nix` reads
  `config.nixpkgs.buildPlatform.system`; `hydra-jobs/home-configurations.nix`
  reads `config.nixpkgs.system`. Both keep working (see below).

### Facts about the upstream modules

- nixpkgs `nixosModules.readOnlyPkgs` is
  `nixos/modules/misc/nixpkgs/read-only.nix`. It disables the normal nixpkgs
  module, takes `nixpkgs.pkgs`, and defines `nixpkgs.config` and
  `nixpkgs.overlays` as unique options and `nixpkgs.hostPlatform` and
  `nixpkgs.buildPlatform` as read-only ones, all set from `pkgs`. Any other
  definition of the two platform options fails, including a `lib.mkDefault`
  one. A plain definition of `config` or `overlays` fails too. A
  `lib.mkDefault` definition of those two is dropped without an error, and a
  `lib.mkForce` one replaces the option's value without an error; neither
  changes `pkgs`. It defines no `nixpkgs.system`, `localSystem` or
  `crossSystem`. The `nixpkgs.flake.*` options live in a separate module and
  are unaffected.
- Standalone home-manager does not use the `pkgs` it is given as the package
  set. `lib/eval-config.nix` copies `pkgs.config` (as a default) and
  `pkgs.overlays` into `nixpkgs.*`, and `modules/misc/nixpkgs.nix` sets the
  `pkgs` module argument to a fresh `import pkgsPath config.nixpkgs` at the
  default override priority. `homeManagerConfiguration` has no switch for this.
  A definition with `lib.mkForce` wins over it, and the fresh import is then
  never evaluated.
- nixpkgs' `config.allowUnfreePackages` is a list of package names that adds to
  whatever `allowUnfreePredicate` allows.

### Unfree packages in use

Found by evaluating every host and home with `allowUnfree` forced off and a
tracing `allowUnfreePredicate`:

| Name                                                     | Used by                       | Owning module                                    |
| -------------------------------------------------------- | ----------------------------- | ------------------------------------------------ |
| `nvidia-kernel-modules`, `nvidia-settings`, `nvidia-x11` | argentite                     | `nixosModules/hardware/nvidia-1080ti/module.nix` |
| `claude-code`                                            | all five homes                | `homeModules/programs/claude/module.nix`         |
| `discord`, `discord-unwrapped`, `slack`                  | every home except scheelite's | `homeModules/packages/messaging/module.nix`      |

## Approaches

Hosts:

1. **`readOnlyPkgs` plus `nixpkgs.pkgs` (chosen by the owner).** One instance,
   and a module that tries to change it fails evaluation.
1. `nixpkgs.pkgs` alone. One instance when nothing else is set, but a module
   that sets `nixpkgs.overlays` makes NixOS build a second set from the first,
   and nothing reports it.
1. Keep `nixpkgs.overlays` and `nixpkgs.config` in modules. This is today's
   arrangement and the thing being removed.

Homes:

1. **Force the `pkgs` module argument (chosen by the owner).** One instance. A
   home module that sets `nixpkgs.config` or `nixpkgs.overlays` has no effect,
   where on a host it would be an error.
1. Pass `pkgs = legacyPackages` only. Home-manager imports nixpkgs again with
   the same config and overlays, so each home has a second instance, and a
   module that sets `nixpkgs.config` replaces the whole config.
1. Run home-manager as a NixOS module with `useGlobalPkgs`. That changes how
   homes are deployed and is far outside this work.

## Design

### Inputs

Rename `nixpkgs-unstable` to `nixpkgs` and `home-manager-unstable` to
`home-manager` in `flake.nix`, including the four `follows` lines, and update
`legacyPackages/default.nix`, `hydra-jobs/common.nix` and the two runbooks.

`flake.lock` must end with the same locked `rev` and `narHash` for every
input. A renamed input is a new input to Nix, so a plain re-lock would fetch
the current head of each branch. Carry the lock over by hand: in `flake.lock`,
rename the two keys in the root node's `inputs` and the first element of every
`follows` path that names them, and leave everything else alone. In the
scratch test `nix flake lock --offline` then accepted the file without
changing it. The node labels inside the lock keep their old names until Nix
next rewrites the file, which is harmless.

### The djacu nix module

`homeModules/users/djacu/programs/nix/module.nix` stops taking nixpkgs from
`theonecfg.release` and takes its source path from `pkgs` (owner's decision:
no flake input is handed to home modules). `theonecfg` gets no new entry.

Today the module sets, on every home:

- `nix.settings.nix-path = [ "nixpkgs=/nix/store/qbr8…-source" ]`;
- `nix.registry.nixpkgs.flake = <the input>`, which home-manager turns into
  `{ type = "path"; path = "/nix/store/qbr8…-source"; rev; narHash; lastModified; }`.

`pkgs` carries the path and nothing else, so the registry entry becomes
`nix.registry.nixpkgs.to = { type = "path"; path = <the path>; }`. That is
the form NixOS writes to the system registry on these hosts already. `nix-path`
keeps its value.

How the path is taken from `pkgs` matters. Evaluated on main:

| Expression                                             | Result                                         | String context |
| ------------------------------------------------------ | ---------------------------------------------- | -------------- |
| `inputs.nixpkgs-unstable.outPath` (today)              | `/nix/store/qbr8…-source`                      | yes            |
| `"${pkgs.path}"`                                       | `/nix/store/q6qn…-qbr8…-source`, a second copy | yes            |
| `toString pkgs.path`                                   | `/nix/store/qbr8…-source`                      | no             |
| `builtins.path { path = pkgs.path; name = "source"; }` | `/nix/store/qbr8…-source`                      | yes            |

Use the last one, with a comment saying why. Interpolating the path copies
nixpkgs into the store a second time under another name. `toString` gives the
right string without context, so the home's closure would no longer keep the
nixpkgs source alive. `builtins.path` took no measurable extra time.

Two alternatives were rejected. Adding the nixpkgs input to the `theonecfg`
argument keeps the homes identical but hands a flake input to home modules.
Deleting both settings and relying on the host's system registry and
`NIX_PATH` makes the homes depend on the host for this.

### The nixpkgs config, `legacyPackages` and Hydra

The nixpkgs config moves into one file that both `legacyPackages/default.nix`
and `hydra-jobs/common.nix` import. It holds `allowAliases = false` and
`allowUnfreePackages` with the seven names above, each group with a comment
naming the owning module. `allowUnfree = true` goes from both places.
`hydra-jobs/common.nix` adds `inHydra = true` on top, as today; nixpkgs reads
that only to leave the "how to allow this package" paragraph out of its error
messages. Where the shared file lives is the builder's choice.

Consequences:

- `nix shell .#<package>` and `nix run .#<package>` stop working for any other
  unfree package until its name is added.
- The `packages.nix` and `vm-tests.nix` jobsets, which use Hydra's package set,
  run under the allowlist too. Checked on main with `allowUnfree` off and a
  tracing predicate: all 18 packages under `overlays/topLevel/` and the one VM
  test evaluate without touching an unfree package.

### Hosts

Each `nixosConfigurations/<host>/default.nix` becomes the module that is the
value of `modules` today: the `inputs:` wrapper, `release` and the `modules =`
key go. `nixpkgs.hostPlatform` is removed from each `default.nix` and each
`hardware.nix`.

The five physical hosts set `boot.kernelPackages = pkgs.linuxPackages_6_18`.
That name is a nixpkgs alias and does not exist in `legacyPackages`, which has
`allowAliases = false`. It becomes `pkgs.linuxKernel.packages.linux_6_18`,
which is the same package set.

`nixosConfigurations/default.nix` calls `inputs.nixpkgs.lib.nixosSystem` with:

- the hostname module (unchanged);
- `inputs.nixpkgs.nixosModules.readOnlyPkgs`;
- `{ nixpkgs.pkgs = inputs.self.legacyPackages.x86_64-linux; }`;
- `inputs.self.nixosModules.default`;
- `./${host}`;

and `specialArgs = { inherit (inputs.self) theonecfg; }` as today.

`x86_64-linux` is written out there, and in `homeConfigurations/default.nix`
(owner's decision, for now). Every host is x86_64, and a host file that is a
plain module cannot say which system it wants before the module system runs.

`nixosModules/default.nix` drops its `nixpkgs.overlays` line.
`nixosModules/hardware/nvidia-1080ti/module.nix` drops
`nixpkgs.config.allowUnfree`.

`hydra-jobs/nixos-configurations.nix` keeps working: `readOnlyPkgs` defines
`nixpkgs.buildPlatform`.

### Homes

Each `homeConfigurations/<host>/<user>/default.nix` becomes one plain
home-manager module: the single module that is in its `modules` list today.
`system` and `release` go.

`homeConfigurations/default.nix` calls
`inputs.home-manager.lib.homeManagerConfiguration` with:

- `pkgs = inputs.self.legacyPackages.x86_64-linux`;
- `modules = [ inputs.self.homeModules.${user} ./${host}/${user} ]` plus one
  module setting
  `_module.args.pkgs = lib.mkForce inputs.self.legacyPackages.x86_64-linux`,
  with a comment saying why: home-manager would otherwise import nixpkgs again;
- `extraSpecialArgs = { inherit (inputs.self) theonecfg; }`.

`homeModules/programs/claude/module.nix` and
`homeModules/packages/messaging/module.nix` drop `nixpkgs.config.allowUnfree`.

`hydra-jobs/home-configurations.nix` keeps working: home-manager's nixpkgs
module is still loaded and still sets `nixpkgs.system` from the `pkgs` it was
given.

Tested on main for the ilmenite, scheelite and argentite homes: with the `pkgs`
argument forced to today's `legacyPackages`, the activation derivation is the
same as without. That also shows the homes use no nixpkgs aliases.

### Documentation

- `CLAUDE.md`: add the rule that modules never set `nixpkgs.config`,
  `nixpkgs.overlays` or `nixpkgs.hostPlatform`, and that a newly used unfree
  package is added by name to `legacyPackages` with a comment naming its
  module.
- `README.md`: the `legacyPackages` section says it is the package set of
  every host and home; the sentence listing where the overlays are used is
  corrected.
- The two runbooks get the new input names.

## Verification

Before the first change, on main, record:

- `config.system.build.toplevel.drvPath` of all seven hosts;
- `config.system.build.isoImage.drvPath` of uraninite and
  `config.system.build.vm.drvPath` of test-vm, which are what
  `hydra-jobs/nixos-configurations.nix` builds for them;
- `activationPackage.drvPath` of all five homes;
- `drvPath` of `theonecfgNixosTests.yubikey-live`;
- the locked `rev` and `narHash` of every input, keyed by its path from the
  root (`nixpkgs`, `disko/nixpkgs`, `nixvimcfg/nixvim/nixpkgs`, ...).

After every commit, all of these evaluate and are the same as recorded, with
two planned exceptions.

- The commit that changes the djacu nix module changes all five home
  activation derivations. Show that `registry.json` is the only root cause,
  that the `nixpkgs` entry lost exactly `rev`, `narHash` and `lastModified`,
  and that `nix-path` is unchanged. Then record the new home derivations.
- The commit that puts the hosts on the read-only module changes all seven
  system derivations, uraninite's ISO and test-vm's VM. Show for each that the
  manual's `options.json` is the only root cause and that the only difference
  in it is the type text of `virtualisation.host.pkgs`. Then record the new
  derivations.

A root cause is a derivation that is only in the new closure and whose direct
inputs are all shared with the old one.

### The scratch test

Before the plan was written, the whole change was applied roughly to a scratch
copy of the repository at `fb3f770` and every item above was compared with the
branch. A control run on an unmodified copy matched the branch for the two
hosts checked, test-vm and uraninite.

- All five homes differed, with `registry.json` as the only root cause.
- The yubikey-live test and every pin were identical.
- Five hosts failed to evaluate on `pkgs.linuxPackages_6_18` (see "Hosts").
- With that fixed, every host differed, with one root cause each: the manual's
  `options.json`. In it, one field of one option differs. The type of
  `virtualisation.host.pkgs` is copied from `nixpkgs.pkgs`; the normal nixpkgs
  module describes it as "An evaluation of Nixpkgs; the top level attribute set
  of packages" and the read-only module as "Nixpkgs package set". Between 15
  and 29 derivations per item follow from it (the manual, the system path and
  what depends on them). Kernel, packages and services are the same.

The owner accepted this difference in order to keep the read-only module.

The lock has to be compared by input path, not by node name. `flake.lock`
already has nodes named `nixpkgs` and `home-manager`, which belong to
impermanence, so the rename shuffles node names without moving any pin.

The yubikey-live test imports `nixosModules/` by path. If a commit that
touches that directory changes the test's derivation while the hosts stay the
same, that is not a deployed change: run the test, and if it passes, record
the new derivation as the baseline.

At the end also:

- `nix flake check` and `nix fmt -- --ci` pass.
- A host module that sets `nixpkgs.overlays = [ ]` fails evaluation with
  "nixpkgs.overlays is set to read-only". This is a one-off check, not a
  committed test.
- With one unfree name removed from the allowlist, the configuration that
  uses it fails with nixpkgs' unfree error naming that package.
- The four hydra jobset files evaluate.

Nothing has to be deployed for this. Each host rebuilds its manual and gets a
new generation at its next rebuild. The homes get the new registry entry at
their next `home-manager switch`; after it, `nix registry list` still resolves
`nixpkgs` to the same store path. ilmenite is rebuilt from this branch as a
smoke test, by the owner.

### Where another difference could come from

None is expected beyond the two above. These are the places to look first if
one appears:

- `allowAliases = false` now applies to host evaluation. The scratch test
  found one alias, the kernel package set. Another one would fail evaluation,
  so it cannot pass as a silent difference.
- `config.nixpkgs.config` on a host is now the config of `legacyPackages`. A
  module that reads it can decide differently. The one reader found is
  nixos-hardware's `common/gpu/intel`, which reads
  `nixpkgs.config.allowUnfree`. It is loaded on cassiterite, ilmenite and
  malachite, where that value is false before and after. On argentite the
  value goes from true to false, and argentite does not load that module.

## Constraints

- One topic per commit, and every commit evaluates all hosts and homes with
  unchanged derivations, apart from the two planned changes. The kernel name,
  the rename, the plain-module conversion, the nix module change, the shared
  config with its allowlist, the host switch and the home switch are separate
  topics. The
  order is the plan's to set; note that host and home files look inputs up as
  `inputs."nixpkgs-${number}"`, so the rename cannot go before they stop doing
  that unless it touches them too.
- Commit messages and anything posted are shown to the owner first.
- No commit on main; the work goes in through a pull request.
- Use `.#attr` for nix commands, never `nixpkgs#`.

## Left to the builder

- Where the shared nixpkgs config file lives and what it is called.
- The commit order and the exact split, within the constraint above.
- The wording of comments and of the `CLAUDE.md` and `README.md` changes.
- Whether the forced `pkgs` module in `homeConfigurations/default.nix` is
  inline or a `let` binding.
