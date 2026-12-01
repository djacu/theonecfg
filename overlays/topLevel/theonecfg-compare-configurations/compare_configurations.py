#!/usr/bin/env python3
"""Compare what two git revisions of this repository build.

Every job of the Hydra jobsets under hydra-jobs/ is evaluated at both revisions, each in a temporary git
worktree, and compared by derivation path. Flake lock pins are compared by input path. For a job that changed,
the root causes are printed: the store paths that are only in the new closure and whose direct references are
all in the old closure as well.

Exit status: 0 no unexpected difference, 1 unexpected difference, 2 trouble.
"""

import argparse
import concurrent.futures
import contextlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile

JOBSETS = ["packages", "vm-tests", "nixos-configurations", "home-configurations"]
SYSTEM = "@system@"

RUNNING = set()


class Trouble(Exception):
    pass


def run(*command):
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    RUNNING.add(process)
    try:
        out, err = process.communicate()
    finally:
        RUNNING.discard(process)
    if process.returncode != 0:
        raise Trouble(f"{' '.join(command)} failed:\n{err.strip()}")
    return out


def store_name(path):
    """/nix/store/<hash>-users-groups.json.drv -> users-groups.json"""
    return os.path.basename(path)[33:].removesuffix(".drv")


def parse_graph(dot):
    """Direct references of every path in the output of `nix-store --query --graph`, by base name."""
    references = {}
    for line in dot.splitlines():
        edge = re.match(r'"([^"]+)" -> "([^"]+)"', line)
        node = re.match(r'"([^"]+)" \[', line)
        if edge:
            references.setdefault(edge[2], set()).add(edge[1])
            references.setdefault(edge[1], set())
        elif node:
            references.setdefault(node[1], set())
    return references


def root_causes(old_closure, references):
    """Paths of the new closure that are not in the old one and whose direct references all are."""
    return {path for path, refs in references.items() if path not in old_closure and not refs - old_closure}


def lock_pins(lock):
    """Every flake input's pin by its path from the root. Node labels in flake.lock are arbitrary."""
    nodes = lock["nodes"]

    def resolve(path):
        node = "root"
        for name in path:
            target = nodes[node]["inputs"][name]
            node = target if isinstance(target, str) else resolve(target)
        return node

    pins = {}

    def walk(node, path, seen):
        for name, target in nodes[node].get("inputs", {}).items():
            follows = not isinstance(target, str)
            child = resolve(target) if follows else target
            locked = nodes[child].get("locked", {})
            pin = locked["rev"][:7] if "rev" in locked else locked.get("narHash", "-")
            pins["/".join(path + [name])] = pin + (f" (follows {'/'.join(target)})" if follows else "")
            if not follows and child not in seen:
                walk(child, path + [name], seen | {child})

    walk("root", [], {"root"})
    return pins


def resolve_commit(revision):
    try:
        return run("git", "rev-parse", "--verify", "--quiet", revision + "^{commit}").strip()
    except Trouble:
        raise Trouble(f"{revision!r} is not a revision of this repository") from None


@contextlib.contextmanager
def worktree(commit):
    """A temporary detached worktree. No branch is checked out in it."""
    parent = tempfile.mkdtemp(prefix="theonecfg-compare-")
    tree = os.path.join(parent, "tree")
    try:
        run("git", "worktree", "add", "--detach", tree, commit)
        yield tree
    finally:
        # --force: the worktree is ours and holds nothing to keep.
        removed = subprocess.run(["git", "worktree", "remove", "--force", tree], capture_output=True, text=True)
        if removed.returncode != 0 and os.path.exists(tree):
            print(f"warning: could not remove the worktree {tree}: {removed.stderr.strip()}", file=sys.stderr)
        shutil.rmtree(parent, ignore_errors=True)


def evaluate(label, tree, workers, max_memory_size):
    """The derivation of every job, and the first line of the error of every job that does not evaluate."""
    jobs, errors = {}, {}
    files = {jobset: os.path.join(tree, "hydra-jobs", jobset + ".nix") for jobset in JOBSETS}
    if not any(map(os.path.exists, files.values())):
        raise Trouble(f"{label} has none of the jobsets under hydra-jobs/, so there is nothing to compare")
    for jobset, file in files.items():
        if not os.path.exists(file):
            print(f"{label}: no hydra-jobs/{jobset}.nix", file=sys.stderr)
            continue
        print(f"{label}: evaluating {jobset}", file=sys.stderr)
        out = run(
            "nix-eval-jobs", file,
            "--arg", "supportedSystems", json.dumps([SYSTEM]),
            "--force-recurse",
            "--workers", str(workers),
            "--max-memory-size", str(max_memory_size),
        )
        for line in out.splitlines():
            job = json.loads(line)
            name = f"{jobset}.{job['attr']}"
            if "drvPath" in job:
                jobs[name] = job["drvPath"]
            else:
                errors[name] = (job.get("error", "no derivation").strip().splitlines() or ["no derivation"])[0]
    return jobs, errors, json.load(open(os.path.join(tree, "flake.lock")))


def evaluate_both(old, new, workers, max_memory_size):
    with worktree(old) as old_tree, worktree(new) as new_tree:
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            sides = [
                pool.submit(evaluate, label, tree, workers, max_memory_size)
                for label, tree in (("OLD", old_tree), ("NEW", new_tree))
            ]
            try:
                return [side.result() for side in sides]
            except BaseException:
                # One side failed or the run was interrupted: do not wait for the other evaluator.
                for process in list(RUNNING):
                    process.terminate()
                raise


def compare_closures(old_drv, new_drv):
    """Root causes of a changed job, each with the old paths of the same name that are gone."""
    old_closure = {os.path.basename(path) for path in run("nix-store", "--query", "--requisites", old_drv).split()}
    references = parse_graph(run("nix-store", "--query", "--graph", new_drv))
    gone = {}
    for path in old_closure - references.keys():
        gone.setdefault(store_name(path), set()).add(path)
    return {root: gone.get(store_name(root), set()) for root in root_causes(old_closure, references)}


def shorten(names):
    """The first eight names. An input bump has hundreds of root causes."""
    return ", ".join(names[:8]) + (f", and {len(names) - 8} more" if len(names) > 8 else "")


def explain(store, old_paths, new_path):
    if len(old_paths) != 1:
        print(f"    nothing to compare with: {len(old_paths)} paths of this name are only in OLD")
        return
    sys.stdout.flush()
    old = os.path.join(store, next(iter(old_paths)))
    new = os.path.join(store, new_path)
    tool = ["nix-diff"] if new.endswith(".drv") else ["diff", "--recursive", "--unified", "--no-dereference"]
    if subprocess.run([*tool, old, new]).returncode > 1:
        print(f"warning: {tool[0]} failed on {old} {new}", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(
        description="Compare what two git revisions of this repository build.",
        epilog="Exit status: 0 no unexpected difference, 1 unexpected difference, 2 trouble.",
    )
    parser.add_argument("old", nargs="?", default="main", metavar="OLD", help="base revision (default: main)")
    parser.add_argument("new", nargs="?", default="HEAD", metavar="NEW", help="revision to check (default: HEAD)")
    parser.add_argument(
        "--expect", action="append", default=[], metavar="NAME",
        help="an intended difference: the name of a root cause, of a job that exists on one side only, "
        "or of a changed flake input; can be repeated",
    )
    parser.add_argument("--explain", action="store_true", help="show what changed in each root cause")
    parser.add_argument("--workers", type=int, default=1, metavar="N", help="nix-eval-jobs workers (default: 1)")
    parser.add_argument(
        "--max-memory-size", type=int, default=4096, metavar="MB",
        help="memory per nix-eval-jobs worker (default: 4096)",
    )
    args = parser.parse_args()

    old_commit, new_commit = resolve_commit(args.old), resolve_commit(args.new)
    print(f"OLD {args.old} {old_commit[:7]}")
    print(f"NEW {args.new} {new_commit[:7]}")
    if old_commit == new_commit:
        print("Both are the same commit.")
        return 0
    if resolve_commit("HEAD") in (old_commit, new_commit) and run("git", "status", "--porcelain").strip():
        print("warning: the working tree has uncommitted changes; they are not compared", file=sys.stderr)

    (old, old_errors, old_lock), (new, new_errors, new_lock) = evaluate_both(
        old_commit, new_commit, args.workers, args.max_memory_size
    )

    old_pins, new_pins = lock_pins(old_lock), lock_pins(new_lock)
    pins = {
        path: (old_pins.get(path, "absent"), new_pins.get(path, "absent"))
        for path in sorted(old_pins.keys() | new_pins.keys())
        if old_pins.get(path) != new_pins.get(path)
    }

    failed = old_errors.keys() | new_errors.keys()
    only_old = sorted(old.keys() - new.keys() - failed)
    only_new = sorted(new.keys() - old.keys() - failed)
    both = sorted(old.keys() & new.keys())
    changed = {job: compare_closures(old[job], new[job]) for job in both if old[job] != new[job]}

    roots = {}  # root cause -> (old paths of the same name, jobs)
    for job, causes in changed.items():
        for root, old_paths in causes.items():
            entry = roots.setdefault(root, (set(), []))
            entry[0].update(old_paths)
            entry[1].append(job)

    differences = {store_name(root) for root in roots} | set(only_old) | set(only_new) | pins.keys()
    expected = set(args.expect)
    unexpected = sorted(differences - expected)

    print()
    print("Lock pins: same" if not pins else "Lock pins changed:")
    for path, (before, after) in pins.items():
        print(f"  {path}: {before} -> {after}")
    print(
        f"Jobs: {len(both) - len(changed)} same, {len(changed)} changed, {len(only_old)} only in OLD, "
        f"{len(only_new)} only in NEW, {len(failed)} failed to evaluate"
    )
    if changed:
        print("\nChanged jobs:")
        for job, causes in changed.items():
            print(f"  {job}")
            print(f"    {shorten(sorted({store_name(root) for root in causes}))}")
    for title, jobs in (("Only in OLD", only_old), ("Only in NEW", only_new)):
        if jobs:
            print(f"\n{title}:")
            for job in jobs:
                print(f"  {job}" + ("  [expected]" if job in expected else ""))
    if failed:
        print("\nFailed to evaluate:")
        for label, errors in (("OLD", old_errors), ("NEW", new_errors)):
            for job, error in sorted(errors.items()):
                print(f"  {label} {job}: {error}")
    if roots:
        store = os.path.dirname(next(iter(new.values())))
        print("\nRoot causes:")
        for root in sorted(roots, key=lambda path: (store_name(path), path)):
            old_paths, jobs = roots[root]
            name = store_name(root)
            mark = "  [expected]" if name in expected else ""
            print(f"  {name}, in {len(jobs)} job{'s' if len(jobs) > 1 else ''}{mark}")
            if len(old_paths) > 3:
                # A name like "source" is shared by many unrelated paths.
                print(f"    - {len(old_paths)} paths of this name are only in OLD")
            for path in sorted(old_paths) if len(old_paths) <= 3 else []:
                print(f"    - {os.path.join(store, path)}")
            print(f"    + {os.path.join(store, root)}")
            if args.explain:
                explain(store, old_paths, root)

    print()
    for name in sorted(expected - differences):
        print(f"Expected but not found: {name}")
    if failed:
        print("Result: trouble, some jobs do not evaluate")
        return 2
    if unexpected:
        plural = "s" if len(unexpected) > 1 else ""
        print(f"Result: {len(unexpected)} unexpected difference{plural}: {shorten(unexpected)}")
        return 1
    print("Result: no unexpected difference")
    return 0


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(2))
    try:
        sys.exit(main())
    except Trouble as trouble:
        print(f"error: {trouble}", file=sys.stderr)
        sys.exit(2)
    except KeyboardInterrupt:
        sys.exit(130)
