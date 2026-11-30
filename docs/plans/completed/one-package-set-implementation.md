# One Package Set Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every NixOS host and home configuration in theonecfg uses `self.legacyPackages.x86_64-linux` as its only package set, the per-host release selection is gone, and the inputs are named `nixpkgs` and `home-manager`.

**Architecture:** Nine small commits, each on one topic. Seven of them must leave every derivation unchanged. One changes the homes' `registry.json` and one changes a sentence in every host's NixOS manual; both changes are accepted by the owner and checked exactly. The order is fixed by dependencies: the kernel alias and the nix module go first, then the host and home files stop selecting a release, then the inputs are renamed, then the package set is shared.

**Tech Stack:** Nix flakes, NixOS modules, home-manager (standalone), nixpkgs `readOnlyPkgs`, `nix-eval-jobs`.

**Spec:** `docs/plans/completed/one-package-set.md`

**Status:** implemented 2026-11-29. Two commands in it were wrong as written: the leftover search in Task 5 assumes grep prints a `./` prefix, and the `nix-eval-jobs` command in Task 9 needs a larger memory budget for scheelite on main.

## Global Constraints

- Work in `/home/djacu/dev/djacu/theonecfg/.claude/worktrees/djacu+one-package-set` on branch `djacu/one-package-set`. Never commit on `main`.
- One topic per commit. Use the commit message given in each task verbatim. Write it to `.superpowers/sdd/one-package-set/msg.txt` and commit with `git commit -F`. Commits are GPG-signed; run each commit as its own command. Never add `Co-Authored-By` or any other trailer.
- Use `.#attr` for nix commands, never `nixpkgs#`. `legacyPackages` has `allowAliases = false`.
- The flake sees only git-tracked files. `git add` a new file before evaluating.
- After every edit run `nix fmt`, and `nix fmt -- --ci` must report 0 changed files before a commit.
- If a comparison reports anything other than what the task says to expect, stop and report it. Do not adjust the allowances or the tools to make it pass.
- Do not touch `overlays/nixosTests/`, `docs/plans/completed/`, `docs/reports/`, or the nixvimcfg overlay.
- Match the module style in `CLAUDE.md`: inherit library functions in a `let` block, comments only for the why.

## Tools

Three scripts in `.superpowers/sdd/one-package-set/` (git-ignored, already written and tested):

- `baseline.sh <output-file>` evaluates 15 derivations (seven host systems, uraninite's ISO, test-vm's VM, five home activation packages, the yubikey-live VM test) and every lock pin by input path, and writes one line each. It takes about three minutes. A line containing `EVAL-FAILED` means that item did not evaluate.
- `compare.py <old> <new> [--allow manual] [--allow registry]` compares two such files and exits non-zero unless every line is identical or allowed. `--allow manual` accepts a host, ISO or VM whose only root cause is the manual's `options.json` differing in the type text of `virtualisation.host.pkgs`. `--allow registry` accepts a home whose only root cause is `registry.json`.
- `lock-pins.py` is called by `baseline.sh`.

In every task, "record baseline N" means:

```sh
bash .superpowers/sdd/one-package-set/baseline.sh .superpowers/sdd/one-package-set/b<N>.txt
```

and "compare A with B" means:

```sh
python3 -I .superpowers/sdd/one-package-set/compare.py .superpowers/sdd/one-package-set/b<A>.txt .superpowers/sdd/one-package-set/b<B>.txt
```

## Review Focus

1. A host module sets `nixpkgs.overlays` with `lib.mkForce`. The read-only module does not report it; the package set must still be unchanged. Pinned in Task 7, step 6.
1. A home module sets `nixpkgs.config.allowUnfree = true`. It must have no effect on the package set. Pinned in Task 8, step 5.
1. The nixpkgs source is garbage-collected while the user registry still points at it. The home's closure must keep referring to it. Pinned in Task 2, step 4.
1. Someone runs `nix shell .#<unfree package>` for a package not on the list. It must be refused with nixpkgs' unfree error, and a listed one must still evaluate. Pinned in Task 6, step 5.
1. A future aarch64-linux host silently gets the x86_64 package set. No test can cover a host that does not exist; Tasks 3 and 4 put a comment at each hardcoded `x86_64-linux` saying it has to change when such a host is added.

______________________________________________________________________

### Task 1: Kernel package set name

**Files:**

- Modify: `nixosConfigurations/{argentite,cassiterite,ilmenite,malachite,scheelite}/default.nix` (one line each)

**Interfaces:**

- Produces: baseline `b0` (the state before any change) and `b1`.

- [ ] **Step 1: Record baseline 0** on the unmodified branch. Expected: 46 lines, none containing `EVAL-FAILED`.

- [ ] **Step 2: Replace the alias.** In each of the five files change `boot.kernelPackages = pkgs.linuxPackages_6_18;` to `boot.kernelPackages = pkgs.linuxKernel.packages.linux_6_18;`. Run `grep -rn 'linuxPackages_6_18' --include='*.nix' .` and expect no output.

- [ ] **Step 3: Record baseline 1, compare 0 with 1.** Expected: `RESULT: OK (46 items compared)` and no other line.

- [ ] **Step 4: Commit.**

```
nixosConfigurations: use the canonical name of the 6.18 kernel package set

pkgs.linuxPackages_6_18 is a nixpkgs alias for
pkgs.linuxKernel.packages.linux_6_18. The hosts are about to take their
package set from legacyPackages, which disallows aliases. No derivation
changes.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 2: The djacu nix module reads the nixpkgs path from pkgs

**Files:**

- Modify: `homeModules/users/djacu/programs/nix/module.nix`

**Interfaces:**

- Produces: the module no longer reads `theonecfg.release`. Task 4 relies on that to drop `release`.

- [ ] **Step 1: Change the module.** Bind the path once in the `let` block, with a comment that says why this form is used (interpolating `pkgs.path` copies nixpkgs into the store again; `toString` drops the string context that keeps the source in the home's closure):

```nix
nixpkgsPath = builtins.path {
  path = pkgs.path;
  name = "source";
};
```

Replace `registry.nixpkgs.flake = theonecfg.release.nixpkgs;` with `registry.nixpkgs.to = { type = "path"; path = nixpkgsPath; };` and the `nix-path` entry with `"nixpkgs=${nixpkgsPath}"`. Remove `theonecfg` from the module's arguments if nothing else uses it.

- [ ] **Step 2: Check the two values.**

Run: `nix eval --json .#homeConfigurations.ilmenite-djacu.config.nix.registry.nixpkgs.to`
Expected: `{"path":"/nix/store/qbr8hmkwvspln5nbs1qch660cfba6a1z-source","type":"path"}`

Run: `nix eval --json .#homeConfigurations.ilmenite-djacu.config.nix.settings.nix-path`
Expected: `["nixpkgs=/nix/store/qbr8hmkwvspln5nbs1qch660cfba6a1z-source"]`

- [ ] **Step 3: Record baseline 2, compare 1 with 2 using `--allow registry`.** Expected: five `home … allowed (registry.json only)` lines and `RESULT: OK`. Without the flag the same comparison must print `RESULT: FAIL`.

- [ ] **Step 4: Check the closure still holds the nixpkgs source.**

Run: `nix-store -q --requisites "$(grep '^home ilmenite-djacu' .superpowers/sdd/one-package-set/b2.txt | cut -d' ' -f3)" | grep -c 'qbr8hmkwvspln5nbs1qch660cfba6a1z-source$'`
Expected: `1`

- [ ] **Step 5: Commit.**

```
homeModules.theonecfg.users.djacu.programs.nix: take the nixpkgs path from pkgs

The registry entry and nix-path came from the nixpkgs flake input,
passed in through theonecfg.release. Read the source path from pkgs
instead, so no input has to reach home modules. builtins.path with the
name "source" gives the input's store path with string context.
Interpolating pkgs.path would copy nixpkgs into the store again, and
toString would drop the context that keeps the source in the home's
closure.

The registry entry loses rev, narHash and lastModified and becomes the
path-only form NixOS writes to the system registry. nix-path is
unchanged. registry.json is the only thing that changes in the five
homes.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 3: Host files become plain modules

**Files:**

- Modify: `nixosConfigurations/default.nix`
- Modify: `nixosConfigurations/{argentite,cassiterite,ilmenite,malachite,scheelite,test-vm,uraninite}/default.nix`

**Interfaces:**

- Produces: `./<host>` is importable as a NixOS module. `nixosConfigurations/default.nix` calls `inputs.nixpkgs-unstable.lib.nixosSystem` (Task 5 renames the input).

- [ ] **Step 1: Convert the seven host files.** Each is `inputs: { release = …; modules = <module>; }`. Make the file be `<module>` alone: delete the `inputs: {` line, the `release` block, the `modules =` key and the closing `}`. `nixpkgs.hostPlatform` stays for now (Task 7 removes it). `nix fmt` fixes the indentation.

- [ ] **Step 2: Change `nixosConfigurations/default.nix`.** Drop `hostInfo`. Call `inputs.nixpkgs-unstable.lib.nixosSystem` with `modules = [ <the hostname module, unchanged> inputs.self.nixosModules.default ./${host} ]` and the same `specialArgs`.

- [ ] **Step 3: Record baseline 3, compare 2 with 3.** Expected: `RESULT: OK` and no other line.

- [ ] **Step 4: Check nothing selects a release any more.** Run `grep -rn 'hostInfo\|release = \|\.release\.' nixosConfigurations` and expect no output.

- [ ] **Step 5: Commit.**

```
nixosConfigurations: make each host file a plain module

The flake carries one nixpkgs pin, so a host no longer chooses a
release. Each host file is now the module itself, and default.nix calls
nixosSystem from the one pin. No derivation changes.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 4: Home files become plain modules

**Files:**

- Modify: `homeConfigurations/default.nix`
- Modify: `homeConfigurations/{argentite,cassiterite,ilmenite,malachite,scheelite}/djacu/default.nix`

**Interfaces:**

- Consumes: Task 2 (nothing reads `theonecfg.release`).

- Produces: `./<host>/<user>` is importable as a home-manager module. `extraSpecialArgs` is `{ inherit (inputs.self) theonecfg; }`.

- [ ] **Step 1: Convert the five home files.** Each is `inputs: { system = …; release = …; modules = [ <module> ]; }` with exactly one module in the list. Make the file be `<module>` alone.

- [ ] **Step 2: Change `homeConfigurations/default.nix`.** Drop `hostUserInfo`. Call `inputs.home-manager-unstable.lib.homeManagerConfiguration` with `pkgs = import inputs.nixpkgs-unstable { system = "x86_64-linux"; overlays = [ inputs.self.overlays.default ]; }`, `modules = [ inputs.self.homeModules.${user} ./${host}/${user} ]` and `extraSpecialArgs = { inherit (inputs.self) theonecfg; }`. Put one comment at `"x86_64-linux"`: every home is x86_64 today, and this has to become a per-host value when an aarch64-linux host is added.

- [ ] **Step 3: Record baseline 4, compare 3 with 4.** Expected: `RESULT: OK` and no other line. Run `grep -rn 'hostUserInfo\|release = \|\.release\.' homeConfigurations homeModules theonecfg` and expect no output.

- [ ] **Step 4: Commit.**

```
homeConfigurations: make each home file a plain module

The flake carries one nixpkgs pin, so a home no longer chooses a
release. Each home file is now the module itself. The system, which
every home file used to return, is written out in default.nix. No
derivation changes.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 5: Rename the inputs

**Files:**

- Modify: `flake.nix`, `flake.lock`
- Modify: `legacyPackages/default.nix`, `hydra-jobs/common.nix`, `nixosConfigurations/default.nix`, `homeConfigurations/default.nix`
- Modify: `docs/runbooks/configure-nixd-for-option-completion.md:21`, `docs/runbooks/install-laptop-with-nixos-anywhere.md:146`

**Interfaces:**

- Produces: `inputs.nixpkgs` and `inputs.home-manager`. No file outside `docs/plans/completed/`, `docs/reports/` and `docs/plans/active/one-package-set*.md` names the old inputs.

- [ ] **Step 1: Rename in the Nix files and the runbooks.** `nixpkgs-unstable` becomes `nixpkgs` and `home-manager-unstable` becomes `home-manager` in the five Nix files (in `flake.nix` that is the two input declarations and four `follows` values) and in the two runbook lines. The nixpkgs URL keeps its `nixos-unstable` branch.

- [ ] **Step 2: Carry `flake.lock` over by hand.** Do not run `nix flake update` or a plain `nix flake lock` first; either would fetch new revisions. Run:

```sh
python3 -I - <<'PY'
import json
ren = {"nixpkgs-unstable": "nixpkgs", "home-manager-unstable": "home-manager"}
d = json.load(open("flake.lock"))
root = d["nodes"]["root"]["inputs"]
d["nodes"]["root"]["inputs"] = {ren.get(k, k): v for k, v in root.items()}
for node in d["nodes"].values():
    for k, v in node.get("inputs", {}).items():
        if isinstance(v, list) and v and v[0] in ren:
            node["inputs"][k] = [ren[v[0]]] + v[1:]
json.dump(d, open("flake.lock", "w"), indent=2, sort_keys=True)
open("flake.lock", "a").write("\n")
PY
```

- [ ] **Step 3: Check Nix accepts the lock without changing it.**

Run: `cp flake.lock .superpowers/sdd/one-package-set/lock-after-edit.json && nix flake lock --offline && cmp flake.lock .superpowers/sdd/one-package-set/lock-after-edit.json && echo UNCHANGED`
Expected: `UNCHANGED`, and no network access. The node labels inside the lock keep their old names; that is expected.

- [ ] **Step 4: Check no reference is left.**

Run: `grep -rn 'nixpkgs-unstable\|home-manager-unstable' --include='*.nix' --include='*.md' --include='*.yml' . | grep -v -E '^\./(docs/plans/completed|docs/reports|docs/plans/active/one-package-set)'`
Expected: no output.

- [ ] **Step 5: Record baseline 5, compare 4 with 5.** Expected: `RESULT: OK` and no other line. This includes all 31 pins.

- [ ] **Step 6: Commit.**

```
flake: rename nixpkgs-unstable and home-manager-unstable

With a single pin the suffix says nothing. The inputs are now nixpkgs
and home-manager. flake.lock is carried over by renaming the root's
input keys and the follows paths, so every input keeps its locked
revision. The two runbooks that name the inputs are updated.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 6: One nixpkgs config, with unfree packages by name

**Files:**

- Create: `legacyPackages/config.nix`
- Modify: `legacyPackages/default.nix`, `hydra-jobs/common.nix`

**Interfaces:**

- Produces: `legacyPackages/config.nix`, a plain attribute set (not a function). Tasks 7 and 8 rely on `self.legacyPackages.x86_64-linux` allowing exactly these seven names.

- [ ] **Step 1: Create `legacyPackages/config.nix`** and `git add` it. It holds `allowAliases = false;` and `allowUnfreePackages` with these names, each group under a comment naming the module that uses it:

| Names                                                    | Comment                               |
| -------------------------------------------------------- | ------------------------------------- |
| `nvidia-kernel-modules`, `nvidia-settings`, `nvidia-x11` | `nixosModules/hardware/nvidia-1080ti` |
| `claude-code`                                            | `homeModules/programs/claude`         |
| `discord`, `discord-unwrapped`, `slack`                  | `homeModules/packages/messaging`      |

A header comment says that this is the nixpkgs config of the package set every host and home uses, that `hydra-jobs/common.nix` imports it too, and that a newly used unfree package is added here by name. Move the existing remark about why aliases are disallowed from `hydra-jobs/common.nix` to this file.

- [ ] **Step 2: Use it.** `legacyPackages/default.nix`: `config = import ./config.nix;`. `hydra-jobs/common.nix`: `config = import ../legacyPackages/config.nix // { inHydra = true; };`.

- [ ] **Step 3: Record baseline 6, compare 5 with 6.** Expected: `RESULT: OK` and no other line.

- [ ] **Step 4: Check the two Hydra jobsets that use Hydra's package set.**

Run, for `packages` and then `vm-tests` in place of `<file>`:

```sh
nix shell .#nix-eval-jobs .#jq -c sh -c "nix-eval-jobs ./hydra-jobs/<file>.nix --arg supportedSystems '[\"x86_64-linux\"]' --force-recurse --workers 1 | jq -r 'select(.error != null) | .attr'"
```

Expected: exit 0 and no output for either file.

- [ ] **Step 5: Check the allowlist both ways.**

Run: `nix eval --raw .#claude-code.drvPath`
Expected: a store path.

Run: `nix eval --raw .#unrar.drvPath`
Expected: an error containing `has an unfree license`.

- [ ] **Step 6: Commit.**

```
legacyPackages: allow unfree packages by name, share the config with Hydra

The nixpkgs config moves to legacyPackages/config.nix, which
legacyPackages and hydra-jobs/common.nix both import. It lists the seven
unfree packages in use instead of allowing all of them. nix shell
.#<package> now refuses any other unfree package until its name is
added.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 7: Hosts take their package set from legacyPackages

**Files:**

- Modify: `nixosConfigurations/default.nix`
- Modify: `nixosConfigurations/*/default.nix` (seven), `nixosConfigurations/{argentite,cassiterite,ilmenite,malachite,scheelite}/hardware.nix`
- Modify: `nixosModules/default.nix`, `nixosModules/hardware/nvidia-1080ti/module.nix`

**Interfaces:**

- Consumes: Task 1 (no alias), Task 6 (allowlist).

- Produces: no NixOS module in the repository sets a `nixpkgs.*` option except `nixosConfigurations/default.nix`.

- [ ] **Step 1: Add the read-only module.** In `nixosConfigurations/default.nix`, put these two modules before `inputs.self.nixosModules.default`, with one comment at `x86_64-linux` like the one in Task 4:

```nix
inputs.nixpkgs.nixosModules.readOnlyPkgs
{ nixpkgs.pkgs = inputs.self.legacyPackages.x86_64-linux; }
```

- [ ] **Step 2: Remove the module definitions.** Delete every `nixpkgs.hostPlatform` line in the seven host files and the five `hardware.nix` files, the `nixpkgs.overlays` line in `nixosModules/default.nix`, and the `nixpkgs.config.allowUnfree` line in the nvidia module. Remove arguments and `let` bindings that become unused.

Run: `grep -rn 'nixpkgs\.\(config\|overlays\|hostPlatform\|system\)' --include='*.nix' nixosConfigurations nixosModules`
Expected: no output.

- [ ] **Step 3: Record baseline 7, compare 6 with 7 using `--allow manual`.** Expected: nine `allowed (manual sentence only)` lines (seven `host`, `iso uraninite`, `vm test-vm`) and `RESULT: OK`. Homes, the VM test and the pins are identical and not listed.

- [ ] **Step 4: Commit** (message below).

- [ ] **Step 5: Check that an ordinary definition is refused.** Add `nixpkgs.overlays = [ ];` to `nixosConfigurations/test-vm/default.nix`.

Run: `nix eval --raw .#nixosConfigurations.test-vm.config.system.build.toplevel.drvPath`
Expected: an error containing `` The option `nixpkgs.overlays' is defined multiple times while it's expected to be unique `` and `nixpkgs.overlays is set to read-only`.

- [ ] **Step 6: Check that a forced definition cannot change the package set.** Change that line to `nixpkgs.overlays = lib.mkForce [ ];` (take `lib` as a module argument).

Run the same command.
Expected: it evaluates, and the path equals the `host test-vm` line of `b7.txt`. Then `git restore nixosConfigurations/test-vm/default.nix`.

- [ ] **Step 7: Check the allowlist is what lets argentite evaluate.** Remove `"nvidia-x11"` from `legacyPackages/config.nix`.

Run: `nix eval --raw .#nixosConfigurations.argentite.config.system.build.toplevel.drvPath`
Expected: an error containing `nvidia-x11` and `unfree`. Then `git restore legacyPackages/config.nix` and confirm `git status --short` is empty.

Commit message for step 4:

```
nixosConfigurations: take every host's package set from legacyPackages

Hosts get nixpkgs' readOnlyPkgs module with nixpkgs.pkgs set to
legacyPackages, so no module can change the package set, and an
ordinary definition of nixpkgs.config or nixpkgs.overlays in a module is
an evaluation error. The module definitions of nixpkgs.overlays,
nixpkgs.hostPlatform and nixpkgs.config.allowUnfree are removed.

Each system changes in one sentence of the NixOS manual: the type text
of virtualisation.host.pkgs, which is copied from nixpkgs.pkgs and
worded differently by the read-only module. Nothing else changes.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 8: Homes take their package set from legacyPackages

**Files:**

- Modify: `homeConfigurations/default.nix`
- Modify: `homeModules/programs/claude/module.nix`, `homeModules/packages/messaging/module.nix`

**Interfaces:**

- Consumes: Task 6 (allowlist).

- Produces: no home module sets a `nixpkgs.*` option.

- [ ] **Step 1: Change `homeConfigurations/default.nix`.** `pkgs = inputs.self.legacyPackages.x86_64-linux;` (the Task 4 comment stays at it). Add one module to the list, after `inputs.self.homeModules.${user}`, with a comment saying that standalone home-manager would otherwise import nixpkgs again from `pkgs.path`:

```nix
{ _module.args.pkgs = mkForce inputs.self.legacyPackages.x86_64-linux; }
```

with `mkForce` inherited from `lib.modules` in the `let` block.

- [ ] **Step 2: Remove `nixpkgs.config.allowUnfree = true;`** from the claude and messaging modules.

Run: `grep -rn 'nixpkgs\.\(config\|overlays\)' --include='*.nix' homeModules homeConfigurations`
Expected: no output.

- [ ] **Step 3: Record baseline 8, compare 7 with 8.** Expected: `RESULT: OK` and no other line.

- [ ] **Step 4: Commit** (message below).

- [ ] **Step 5: Check that a home module cannot loosen the package set.** Remove `"claude-code"` from `legacyPackages/config.nix`, and add `nixpkgs.config.allowUnfree = true;` to `homeConfigurations/ilmenite/djacu/default.nix`.

Run: `nix eval --raw .#homeConfigurations.ilmenite-djacu.activationPackage.drvPath`
Expected: an error containing `claude-code` and `unfree`. Then `git restore legacyPackages/config.nix homeConfigurations/ilmenite/djacu/default.nix` and confirm `git status --short` is empty.

Commit message for step 4:

```
homeConfigurations: take every home's package set from legacyPackages

Standalone home-manager imports nixpkgs again from the pkgs it is given.
Force the pkgs module argument to legacyPackages so the homes use the
same instance as the hosts. The claude and messaging modules stop
setting nixpkgs.config.allowUnfree. No derivation changes.

Assisted-by: Claude Code (claude-fable-5-2)
```

### Task 9: Documentation and final checks

**Files:**

- Modify: `CLAUDE.md`, `README.md`

- [ ] **Step 1: `CLAUDE.md`.** Add a short section after "Naming" that states, in the file's existing voice:

  - every host and home uses `self.legacyPackages.x86_64-linux`, and `legacyPackages/config.nix` is its nixpkgs config;
  - modules never set `nixpkgs.config`, `nixpkgs.overlays` or `nixpkgs.hostPlatform`: on a host an ordinary definition fails evaluation, and in a home it is ignored;
  - a newly used unfree package is added by name to `legacyPackages/config.nix` under a comment naming its module;
  - the nixvimcfg package is built from nixvimcfg's own nixpkgs pin.

- [ ] **Step 2: `README.md`.** The `legacyPackages` section says it is the package set of every host and home and where its config lives. In the `overlays` section, the sentence "Currently used in `legacyPackages`, `nixosModules`, `homeConfigurations`, and `hydra-jobs/common.nix`." becomes a sentence naming `legacyPackages` and `hydra-jobs/common.nix` only.

- [ ] **Step 3: Record baseline 9, compare 8 with 9.** Expected: `RESULT: OK` and no other line.

- [ ] **Step 4: Compare the start with the end.** Compare 0 with 9 using `--allow manual --allow registry`. Expected: nine `allowed (manual sentence only)` lines, five `allowed (registry.json only)` lines and `RESULT: OK`.

- [ ] **Step 5: Project checks.**

Run: `nix flake check -L`
Expected: exit 0.

Run: `nix fmt -- --ci`
Expected: `0 changed`.

Run the `nix-eval-jobs` command from Task 6, step 4 for each of `packages`, `vm-tests`, `nixos-configurations` and `home-configurations`.
Expected: exit 0 and no output for any of them.

- [ ] **Step 6: Build what the owner will switch to.**

Run: `nix build --no-link .#nixosConfigurations.ilmenite.config.system.build.toplevel .#homeConfigurations.ilmenite-djacu.activationPackage`
Expected: exit 0. It rebuilds the NixOS manual and what depends on it.

- [ ] **Step 7: Commit.**

```
docs: describe the single package set

CLAUDE.md gains the rule that modules do not set nixpkgs options and
that unfree packages are allowed by name in legacyPackages/config.nix.
README.md says what uses legacyPackages.

Assisted-by: Claude Code (claude-fable-5-2)
```

- [ ] **Step 8: Hand over to the owner.** Report the nine commits, the two comparisons from steps 3 and 4, and what was not exercised: no host other than ilmenite was built, and nothing was activated. Also report one known leftover: the comment in `overlays/nixosTests/yubikey-live/package.nix` that says the flake's default NixOS module sets `nixpkgs.overlays` is now out of date, and the VM test wrapper work that follows this plan rewrites that file. The owner then runs `nixos-rebuild switch --flake .#ilmenite --sudo` and the home-manager switch from the worktree, and checks that `nix registry list` still shows `nixpkgs` at `/nix/store/qbr8hmkwvspln5nbs1qch660cfba6a1z-source`. Moving the two plan documents to `docs/plans/completed/` and opening the pull request come after that, with the owner's approval of the texts.
