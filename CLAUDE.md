# theonecfg conventions

## Nix module style

- Prefer upstream modules over custom logic. Before writing a custom option, check whether `home-manager` or `nixpkgs` already exposes one.
- Use `lib.mkDefault`, `lib.mkIf`, and `lib.mkMerge` consistently with surrounding modules.
- Match the existing namespacing:
  - `theonecfg.programs.*` — shared programs (claude, fd, fish, tmux, zellij, nixvimcfg, ...).
  - `theonecfg.packages.*` — shared package bundles (admin, developer, networking, nix, ...).
  - `theonecfg.users.djacu.*` — user-specific overrides and extensions. Modules under `homeModules/users/djacu/programs/<name>/` override or extend the shared `theonecfg.programs.<name>` module.
- Standard module skeleton: declare `options.theonecfg.<path>.enable = mkEnableOption "..."`, then `config = mkIf cfg.enable { ... }`. Inherit `mkEnableOption` from `lib.options` and `mkIf` / `mkMerge` from `lib.modules` in a `let` block at the top.
- Auto-import: every file named `module.nix` under `nixosModules/` is imported, at any depth. The same holds under `homeModules/`, where a user gets the files under `users/<name>/` and under every directory beside `users/`. A new module needs only its `module.nix`; there is no parent file to edit, and a file with that name is never left out.

## Naming

- A directory that produces a flake output or an overlay attribute is spelled exactly like that attribute: `nixosConfigurations/`, `overlays/topLevel/`. Directories that produce no attribute stay kebab-case: `hydra-jobs/`.
- Repo-owned packages are flat top-level attributes prefixed `theonecfg-` (`pkgs.theonecfg-nom-check`); third-party software keeps its upstream name (`pkgs.namer`). Never create a scope in `pkgs`; do not pass `newScope` to `packagesFromDirectoryRecursive`.
- VM tests live under `overlays/nixosTests/<name>/package.nix` and are exposed as `pkgs.theonecfgNixosTests.<name>`, like nixpkgs' `nixosTests`. A test takes `runTheonecfgNixOSTest` as an argument and passes it `name`, `nodes` and `testScript`. Its nodes get the flake's NixOS modules and the `theonecfg` registry from the wrapper, so a test enables options and never imports a repo module by path.

## Package set

- Every host and home uses `self.legacyPackages.x86_64-linux`. `legacyPackages/config.nix` is its nixpkgs config.
- Modules never set `nixpkgs.config`, `nixpkgs.overlays`, or `nixpkgs.hostPlatform`. On a host an ordinary definition fails evaluation; in a home `nixpkgs.config` and `nixpkgs.overlays` are ignored.
- A newly used unfree package is added by name to `allowUnfreePackages` in `legacyPackages/config.nix`, under a comment naming the module that uses it.
- The nixvimcfg package is the exception: it is built from nixvimcfg's own nixpkgs pin.
- A NixOS container is evaluated as a system of its own. A module that defines `containers.<name>.config` sets `nixpkgs.pkgs = pkgs;` in it with the host's `pkgs`, as `nixosModules/services/postgres` does. nixpkgs' container module does not accept the read-only module, so a `nixpkgs.overlays` definition inside a container is not refused.

## Running nix commands inside the repo

Prefer the local flake's `legacyPackages` over going directly to `nixpkgs` for one-off `nix shell` / `nix run` / `nix build` invocations:

- ✅ `nix shell .#ripgrep -c rg ...`
- ✅ `nix run .#theonecfg-bootstrap-homelab-secrets -- scheelite`
- ❌ `nix shell --inputs-from . nixpkgs#ripgrep -c rg ...`

The `legacyPackages` output applies overlays (patches, overrides, custom packages) that the flake configures; going straight to `nixpkgs#` bypasses those. Only fall back to `--inputs-from . nixpkgs#<attr>` if a package isn't surfaced via `legacyPackages` (rare).

`legacyPackages` sets `allowAliases = false`. If `nix shell .#<name>` fails because `<name>` is an alias, use the canonical attribute name. Do not fall back to `--inputs-from . nixpkgs#` for this; that bypasses the overlays.

To check that a refactor changes nothing it should not, commit it and run `nix run .#theonecfg-compare-configurations -- main HEAD`. It lists every Hydra job whose derivation differs between the two revisions and the store paths that caused it.
