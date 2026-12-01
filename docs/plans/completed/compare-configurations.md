# Plan: a tool that compares what two revisions build

**Status:** Completed 2026-11-30; the tool is `pkgs.theonecfg-compare-configurations`. What was built differently from the first design is listed under "As built".
**Started:** 2026-11-30
**Owner:** djacu
**Branch:** `djacu/compare-configurations`

## Summary

`theonecfg-compare-configurations` takes two git revisions, evaluates every
Hydra job of the repo at both, and reports which jobs changed and which
derivations caused each change. It replaces the throwaway scripts written for
the one package set work.

## Why

A refactor is safe when the hosts, homes, packages and tests still evaluate to
the same derivations, or differ only where intended. Checking that by hand
took a set of scripts (`baseline.sh`, `compare.py`, `lock-pins.py`) that lived
outside the repo, knew the list of hosts by name, and could only compare the
checked-out tree with a saved file. The owner also wants to compare two
revisions when neither is checked out.

## Goals

1. `nix run .#theonecfg-compare-configurations -- [OLD [NEW]]` compares two
   revisions. `OLD` defaults to `main`, `NEW` to `HEAD`. Each is anything
   `git rev-parse` accepts.
1. Each revision is checked out in a temporary git worktree of its own, which
   is removed when the tool exits, also after an error or an interrupt. The
   checked-out tree is not touched.
1. Every job of the four `hydra-jobs/` files (packages, VM tests, hosts,
   homes) is compared by derivation path. A new host or package is covered
   without changing the tool.
1. Flake lock pins are compared by input path, so a renamed lock node is not
   a difference.
1. For every changed job the tool prints its root causes, and for every root
   cause the jobs it affects.
1. `--expect NAME` declares a root cause as intended. The exit status is 0
   when nothing differs or every difference is expected.
1. `--explain` runs `nix-diff` from `pkgs.nix-diff-rs` on each root cause.

## Non-goals

- Comparing uncommitted changes. Both sides are commits. When `NEW` is `HEAD`
  and the tree is dirty the tool says so on stderr and goes on.
- Building anything. Only evaluation.
- A CI job.
- The measurement scripts (`mem.sh`, `time.sh`) and the reviewer's stricter
  comparison (`strict.py`). They stay in the archive.

## Anti-goals

- No list of hosts, homes or packages in the tool. The jobsets are the list.
- No allowance that looks inside a derivation, as `compare.py --allow manual`
  did. An intended difference is named with `--expect` and read with
  `--explain`.

## Approaches

1. Two temporary worktrees, `nix-eval-jobs` on the jobset files in each.
   Chosen: the owner asked for two revisions and two worktrees, the jobsets
   already list everything CI builds, and a trial listed all 39 jobs with
   their derivations in 31 s.
1. One worktree for `OLD`, the checked-out tree for `NEW`. Covers uncommitted
   work but not two arbitrary revisions.
1. `nix eval` per flake output, as `baseline.sh` did. Needs the list of hosts
   in the tool and one evaluator start per output.

## Design

One Python file, packaged under
`overlays/topLevel/theonecfg-compare-configurations/` with `nix-eval-jobs`,
`nix-diff-rs`, `git` and `nix` on its path.

Steps:

1. Resolve `OLD` and `NEW` to commits. If they are the same commit, say so
   and exit 0.
1. `git worktree add --detach` each commit, by its hash, into a temporary
   directory. No branch is checked out there, so a revision that is a branch
   checked out in another worktree works.
1. In each worktree run `nix-eval-jobs` on `hydra-jobs/packages.nix`,
   `vm-tests.nix`, `nixos-configurations.nix` and `home-configurations.nix`
   with `supportedSystems` set to the system the tool was built for. A job is
   named `<jobset>.<attr>`.
1. Read both `flake.lock` files and list pins by input path.
1. Compare. A job is unchanged, changed, only in `OLD`, only in `NEW`, or
   failed to evaluate on a side.
1. For a changed job, a root cause is a derivation that is only in the new
   closure and none of whose direct inputs is only in the new closure. This
   is the rule `compare.py` used.
1. Print the pins that changed, the jobs that changed with their root causes,
   and each root cause once with the jobs it affects.
1. With `--explain`, pair each root cause with the derivation of the same
   name that is only in the old closure and run `nix-diff` on the pair. If
   there is not exactly one such derivation, list the candidates instead.

`--expect NAME` matches a root cause by derivation name without hash and
`.drv`, or a job that exists on one side only by job name. It can be given
more than once. An expected name that matched nothing is reported.

Exit status follows `diff`: 0 no unexpected difference, 1 unexpected
difference, 2 trouble (a revision that does not resolve, a job that fails to
evaluate).

Options passed through to `nix-eval-jobs`: `--workers N` and
`--max-memory-size MB`, with the defaults of
`theonecfg-verify-hydra-jobset` (1 and 4096).

The root cause rule and the lock pin walk are plain functions. The package's
check phase runs them on small made-up inputs.

`README.md` gets a section on the tool. `CLAUDE.md` gets one line: check a
refactor with it before opening a PR.

## As built

- A root cause is a store path, not only a derivation: a changed patch or
  script is reported by its own name. `--explain` runs `diff` on such a
  pair and `nix-diff` on a pair of derivations.
- `--expect NAME` also matches a changed flake input by its input path.
- The two revisions are evaluated at the same time.
- A revision with none of the four jobset files is trouble, exit status 2.
- Lists are cut short where an input bump makes them long: eight names per
  changed job and in the result line, and a count in place of the old
  candidates when more than three paths share a root cause's name.

## Verification

1. `OLD` = the parent of the merge of #67, `NEW` = that merge: the only
   changed job is the yubikey-live test, its only root cause is
   `users-groups.json`, exit status 1. With `--expect users-groups.json`
   exit status 0. With `--explain` the output shows the `text` attribute
   changing.
1. `OLD` = `NEW`: exit status 0, nothing evaluated.
1. The branch point against this branch: the only differences are the jobs
   for `nix-diff-rs` and for the tool, both only in `NEW`. (`main` itself
   moved during the work and differs in more.)
1. After a run, `git worktree list` shows no temporary worktree, also when
   the run is interrupted.
1. `nix build .#theonecfg-compare-configurations` passes, including its
   check phase.
1. `nix flake check` and `nix fmt -- --ci` pass.

## Results

Run on 2026-11-30 on ilmenite.

- Verification 1: as written. 31 jobs, 35 s.
- Verification 2: as written.
- Verification 3: with the package commit only, `packages.nix-diff-rs` is the
  one difference.
- Verification 4: no worktree and no temporary directory left after a normal
  run, a bad revision, `SIGINT` and `SIGTERM` during evaluation.
- Verifications 5 and 6: pass.
- Across the input bump f777e6a: 16 pins changed, all 22 jobs changed, 317
  root causes with 287 distinct names, 85 s. The scheelite job of both revisions needs
  `--max-memory-size 8192`; with the default it is reported as failed to
  evaluate and the exit status is 2.
- A commit that adds a patch to a package (0d573ee): the patch file is the
  root cause.
