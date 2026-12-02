# Implementation plan: the draft review gate

**Status:** Stage 2 done; stage 3 waits for a trial of two or three weeks of use
**Type:** plan
**Started:** 2026-12-01
**Owner:** djacu
**Branch:** `djacu/draft-review-gate`
**Design:** `docs/plans/active/draft-review-gate.md`

## For the reader

### What will be built

The design is built in its three stages. Each stage is used before the
next is built.

1. A package, `theonecfg-claude-review-gate`, that holds the plugin: the
   skill, the reviewers' prompts, the program `review-gate` and one trial
   hook. A home-manager option installs it and is switched on for ilmenite
   only. The owner runs `home-manager switch` and starts a new session.
1. The reviewers are run on past cases taken from the session transcripts.
   The owner gets a table that shows, for each objection the owner made in
   the past, whether a reviewer raised it again.
1. The three hooks of the design replace the trial hook.

The program is one Python file with its tests beside it, built the way
`theonecfg-compare-configurations` is. Nothing in this plan posts anything
online.

### Assumptions

"Tried" means tried on 2026-12-01 while this plan was written.

| Assumption                                                                                                 | Checked?                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ---------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A reviewer process can be made to answer in a fixed form that a program can read                           | Tried once for a reviewer without tools: the answer came back as data in 4 seconds. Tried once for an adversary, with its tools and its rule: it found a planted false statement about a file of the repo in 5 seconds                                                                                                                                                                                                                                                                              |
| A reviewer with tools that read files, started in the repo, reads little outside it                        | Tried once with five paths. It read a repo file and this project's memory notes. It was refused the global instructions, the program's storage directory and `/etc/hostname`. Each refusal was a request for permission that nobody answered. Whether a reviewer would use a permission granted in a settings file is not known and is not tried. Neither `~/.claude/settings.json` nor this repo's local settings grant a permission to read today. The settings of other repos were not looked at |
| A rule on the command line stops it reading the memory notes too                                           | Tried once, with one read of one file. With the rule, the same process was refused the memory notes                                                                                                                                                                                                                                                                                                                                                                                                 |
| A reviewer runs on the model named in the owner's settings                                                 | The trials' output named `claude-fable-5-2`, and `~/.claude/settings.json` holds `"model": "fable"`. Whether a switch with `/model` during a session changes the model of a reviewer is not known. The program records the model of each run                                                                                                                                                                                                                                                        |
| The repo's formatter damages the first lines of a skill file                                               | Tried. `nix fmt` turned the block that holds the skill's name and description into a heading                                                                                                                                                                                                                                                                                                                                                                                                        |
| The formatter plugin `mdformat-frontmatter` is in the repo's package set                                   | Checked, version 2.0.10. That it prevents the damage is tried in task 1                                                                                                                                                                                                                                                                                                                                                                                                                             |
| Claude Code loads a plugin whose parts are links that lead outside it, which is what home-manager builds   | Tried with a throwaway plugin given to Claude Code by `--plugin-dir`, a flag that loads a plugin for one session. Its hook ran and its skill was listed                                                                                                                                                                                                                                                                                                                                             |
| The same holds for a plugin that home-manager puts under `~/.claude/skills/`                               | Not tried. The documentation treats the two ways of loading alike, and also says a link that leads outside a plugin is refused, which the trial did not show. Task 8 tries it                                                                                                                                                                                                                                                                                                                       |
| Claude Code names a plugin's skill `<plugin>:<skill>`                                                      | Seen in the same trial                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| home-manager's option `programs.claude-code.plugins` accepts a directory inside a package                  | Read in the pinned home-manager source. Tried in task 7 by building the home                                                                                                                                                                                                                                                                                                                                                                                                                        |
| The option for the global instructions accepts a second piece of text from another place in the module     | Read in the source: its type joins several pieces line by line. Tried in task 7                                                                                                                                                                                                                                                                                                                                                                                                                     |
| What the three hooks receive and may answer                                                                | Read in the documentation, as in the design. Task 12 tries each point before any hook is written                                                                                                                                                                                                                                                                                                                                                                                                    |
| Claude can run `review-gate review` while a session is in plan mode                                        | Not known. The documentation gives three cases, depending on how the session was started: such a command runs freely, is judged by an automatic check, or needs the owner's approval. Task 12 tries it                                                                                                                                                                                                                                                                                              |
| `gh api` and `glab api` return an issue, its comments and a single comment at the addresses used in task 4 | From memory of the two services' interfaces. Task 6 tries GitHub on a real issue. GitLab is tried only against a stand-in                                                                                                                                                                                                                                                                                                                                                                           |
| Nix sees a new file in the repo only after `git add`                                                       | From memory. The tasks stage new files before they build                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| Every directory under `overlays/topLevel/` becomes a build job for `x86_64-linux` and `aarch64-linux`      | Read in `hydra-jobs/packages.nix`. The `aarch64-linux` build is not run on ilmenite                                                                                                                                                                                                                                                                                                                                                                                                                 |
| The transcripts hold at least eight posts and four documents that the owner objected to                    | Not known, as in the design. Task 10 counts them                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

### Decisions that are the owner's

None are open. On 2026-12-01 the owner agreed to the recommendation in
each of the three.

1. How the first try on ilmenite is run. Recommended: the owner runs
   `home-manager switch` from this worktree before anything is merged, so
   that nothing unproven is on `main` if the hooks do not load. After the
   trial hook has run, the owner merges the branch by fast-forward. The
   other way is to merge first and switch from the main checkout.
1. Who carries out the plan. Recommended: Claude in one session, task by
   task, with one review of the whole branch by a fresh agent at the end
   of each stage. The tasks of a stage all work on the same Python file,
   so a fresh agent for each task would spend most of its time learning
   what the last one wrote.
1. Whether Claude may run `review-gate` without asking. Claude runs it
   several times for each text. Neither `~/.claude/settings.json` nor
   this repo's local settings allow it today, so in a session that asks
   before each new command the owner is asked. Recommended: this plan
   changes no setting, and the owner answers the first question in each
   repo with the choice that allows the command from then on. According to
   the documentation that choice holds for one repo. The other way is a
   rule in the home-manager module, which has an option that merges
   declared settings into the settings file Claude Code also writes. It
   would allow the command in every repo, and it is the first setting this
   repo would declare there.

The plan also settles seven things the design left open or said
differently. The owner may overrule any of them.

- A change to a stamped text starts a new count of three readings, no
  matter who asked for it. The design gives a new count only to a change
  the owner asked for, but the program cannot tell who asked, and a
  stamped plan changes whenever a result is filled in. The third reading
  ends with a stamp and its findings listed as unresolved, so a change
  after the third reading also starts a new count of three. The limit of
  three readings holds between stamps. A text that is changed again after
  each stamp can be read any number of times.
- The program's own checks run before any reviewer and are not part of
  the steps. An em dash is then found in a second and costs no reading.
- In a document, only the field lines such as `**Status:**` are left out
  of the checksum and the checks. The design leaves out everything above
  the first `##` heading, which would let a sentence there change under
  a stamp.
- A change to the evidence file is checked before the stamp, like a change
  to the text. Without this, a finding of the claims checker could be
  answered by adding a line to the evidence file that no reviewer then
  reads. The owner decided this on 2026-12-01, during the build, after the
  review of stage 1 found the gap.
- More adversaries are asked for by name, one `--more <name>` for each
  extra run, on any step that runs adversaries.
- A draft gets a new header line, `Rules:`, that names a file with the
  target project's template or rules. The design says the program hands
  these to the reading reviewer and does not say where it gets them.
- The most findings a reviewer may make. The adversary that checks
  against the source may make 30, since it is asked to check every
  statement. The claims checker may make 10. It was allowed 30 until
  the runs on past cases, where it made about 19 findings on a post.
  The other adversaries may make 12. The
  reading reviewer may make 8 in a first reading and 6 in a later one. In
  the review of the design, readers allowed 12 and 8 made fewer, and the
  one allowed 6 made 6. Each limit is one number in the program.

### What could go wrong, and what is not covered

- The tasks of stage 3 are written from the documentation. If a trial in
  task 12 shows a hook behaves differently, the work stops, the tasks are
  rewritten, the changed part of this plan is reviewed again, and the
  owner is asked.
- If the trial hook does not run after the switch, the work stops at
  task 8. This plan does not contain another way of installing.
- The unit tests use a stand-in for `claude` that returns prepared
  answers. They show that the program handles answers correctly. They do
  not show that a reviewer finds faults. Task 6 runs the real reviewers
  once on texts with planted faults, and stage 2 measures them.
- What a review costs is not known. Each reviewer process reports its
  time and its cost in dollars, and the program keeps both, so the table
  of stage 2 can show them.
- In stage 2 a past post is read without the thread it was posted on.
  The thread as it is today holds the final text and what followed, so it
  is not fetched. The reading reviewer may report that the post points at
  something it cannot see.
- In stage 2 a past document is read against the repo at the commit that
  first added it, with the first draft put in its place. Code that
  changed between the draft and that commit is read in its later form.
- Fetching from GitLab is tested only against a stand-in for `glab`. An
  address in GitLab's newer `work_items` form is not fetched.
- A review comment on a line of a pull request can be fetched as posted
  text, but the lines of code it sits on are not given to the reading
  reviewer.
- Two sessions that write the same file each get their own reminders.
  Only one review of a file runs at a time.

## Rules for every task

- Whoever carries this out reads the design first, works through the
  tasks in order, and ticks each box when its step is done.
- Tests are written first and seen to fail before the code is written.
  Until task 5 they are run with `python3 -m unittest -v` in the package
  directory. From task 5 on the package build runs them too.
- Tests never touch `~/.local/state/claude-review-gate/`. They set the
  environment variable `REVIEW_GATE_STATE` to a temporary directory.
- The tests must pass inside the Nix build, where there is no network,
  no `git` and no `/usr/bin/env`. A stand-in program in a test is a
  Python file started through the interpreter that runs the tests.
- New files are staged with `git add` before any `nix` command, because
  Nix does not see an untracked file.
- On a failed check, or when a step cannot be done as written, the work
  stops and the owner is asked.
- Commits are made on `djacu/draft-review-gate`, one topic each. The
  owner sees each message before the commit. Every commit asks for the
  owner's PIN, and the owner is told before it does. Messages end with
  `Assisted-by: Claude Code (claude-fable-5-2)`.
- Nothing is pushed or merged by Claude.
- Nix commands use the repo's own package set, as in `.#<name>`.
- The skill and the prompts are prose that Claude and the reviewers read.
  They follow the owner's rules for prose: no em dashes, no bolded
  phrases at the start of a paragraph, plain sentences.

## Files

In `overlays/topLevel/theonecfg-claude-review-gate/`:

- `package.nix`: the package.
- `review_gate.py`: the program, with the hooks as subcommands.
- `test_review_gate.py`: its tests.
- `plugin/.claude-plugin/plugin.json`: the plugin's name, `review-gate`.
- `plugin/skills/reviewing-drafts/SKILL.md`: the skill.
- `plugin/hooks/hooks.json`: which hook runs on which event.
- `plugin/prompts/`: one file for each reviewer, named `claims.md`,
  `adversary-source.md`, `adversary-content.md`, `adversary-plan.md` and
  `reader.md`. Stage 2 adds `judge.md`. The file `owner.md` holds the
  description of the owner from the design.

Changed files:

- `formatterModule/default.nix`: the formatter plugin.
- `homeModules/programs/claude/module.nix`: the option
  `theonecfg.programs.claude.reviewGate.enable`.
- `homeConfigurations/ilmenite/djacu/default.nix`: switches it on.

The package installs the Python file and the `plugin` directory side by
side under `$out/share/review-gate/`, and a launcher `$out/bin/review-gate`.
The program finds the prompts beside itself, so the same code runs from
the source directory in the tests and from the package.

## How the program works

This section is what the tasks build. The tasks refer to it and do not
repeat it.

### What counts as the text

`read_text(path)` returns the kind of the text and the part that is
reviewed.

- A draft is a file whose first line is `Type: post` or
  `Type: commit-message`. Its first lines, up to the first empty line,
  are header lines: `Type`, `To`, `Title`, `Edits` and `Rules`. A draft
  can have several `Rules` lines. The reviewed text is the title and
  everything below the header.
- A document is a file with a field line `**Type:** design`,
  `**Type:** plan`, `**Type:** report` or `**Type:** none` above its
  first `##` heading. A field line is a line that starts with a bolded
  name and a colon, such as `**Status:** Draft`. The reviewed text is the
  whole file.
- Any other file has no kind. The program refuses to review a file with
  no kind or with the kind `none`.

`checksum(text)` is a SHA-256 over the reviewed text after these changes:
Windows line endings become Unix ones, and spaces at the ends of lines
and empty lines at the end of the file are dropped. For a document, the
field lines above the first `##` heading are left out, and every ticked
box `- [x]` counts as `- [ ]`.

`word_count(text, posted)` counts the words of the reviewed text without
the title and without the `Assisted-by:` line. When a posted text is
given, which is the case for a draft with an `Edits` line, it counts only
the words on lines that are not in the posted text.

The evidence file of `<name>.md` is `<name>.evidence.md`.

### The program's own checks

They need no judgement and no process.

- In every text: a line with an em dash, a sentence that opens with
  "So", and a paragraph that opens with a bolded phrase. In a post or a
  commit message a list item that opens with a bolded phrase is found
  as well. In a document it is not, because plan steps and lists of
  decisions carry such labels. Code spans, code blocks and the field
  lines of a document are not checked.
- In a post or a commit message: a mention such as `@name` outside code;
  a last line that does not start with `Assisted-by:`; a
  `Co-Authored-By:` line that names Claude.
- In a post whose `To` address is a project, which means a new issue or
  a pull or merge request: no `Rules` line.

Every call of `review` runs them first on the text as it is, in
`refresh_own_findings`. That function drops the findings that the checks
made in earlier calls and that have no outcome. Findings of reviewers are
not touched. It then adds a numbered finding for each fault the
checks find now, unless the record holds a rejected finding with the same
problem and passage. If any finding of the checks is then without outcome,
the call lists them, starts no reviewer and ends with 1. Claude fixes the
text, after which the next call no longer finds the fault, or rejects the
finding with `resolve` and a reason, for example a mention that is meant,
or a project that has no template.

### What the program stores

Under `~/.local/state/claude-review-gate/`, or under `REVIEW_GATE_STATE`
when that is set. A file's key is the first 16 hex digits of the SHA-256
of its absolute path.

- `stamps/<checksum>`: one file for each stamped text.
- `records/<key>.json`: the record of one text. It holds the path, the
  kind, the steps done so far, the findings, and the answers of a step
  that has not finished.
- `locks/<key>`: exists while a review of that file is running, and holds
  the process number.
- `sessions/<session>/<key>.json`: one file for each draft, document or
  other Markdown file that a session wrote. Stage 3 writes these.
- `owner.md`: the description of the owner. The program copies it from
  the package the first time it is needed and never overwrites it.
- `hooks-loaded`: written by the trial hook.
- `hook-errors.log`: what a hook that failed was given and why it failed.

A step in a record has a type, the checksum of the text it read and of the
evidence file, that text itself, which later steps need in order to
compute the difference they
give the reviewers, and one entry
for each reviewer that ran, with its time, cost and model. A finding has
a number, the step and reviewer it came from, the passage, the problem,
an outcome and a reason. The outcome is empty, `fixed`, `rejected` or
`unresolved`.

### The steps of a review

A review is a row of steps of two types that alternate. A substance step
runs the reviewers that check facts: the claims checker for a post or a
commit message, the adversaries for a document. A reading step runs the
reading reviewer. A reading counts when the reading reviewer actually
ran. The design allows three readings.

`next_step(record, checksum, evidence)` looks at the record, at the text
as it is now, and at the checksum of its evidence file. It changes
nothing. Its rules, in order:

1. If a finding has no outcome, the answer is `open`. The program lists
   the open findings and runs nothing.
1. If the last step was a substance step, the answer is `reading`.
1. If there are steps, the text is the same as the text both the last
   substance step and the last reading step read, and the evidence file is
   the same as the last substance step read, the answer is `stamp`.
1. Otherwise the answer is `substance`.

`review-gate review <path>` runs the program's own checks, then repeats
`next_step` and carries out the answer until it stops at an open finding,
a stamp or a failed reviewer. So a step that finds nothing
leads straight into the next.

Three more rules govern what a step does.

- A step runs no reviewer when the text is the same as the text its type
  last read. For a substance step the evidence file must be unchanged as
  well. The step is still recorded.
- The findings of the third reading, and of the substance step before it,
  are recorded as `unresolved` at once. Since no finding is then open and
  both steps have read the same text, the same call writes the stamp. The
  design ends the review there.
- After a stamp, a changed text is reviewed again, and the count of
  readings starts at zero.

What a reviewer is given depends on what was read before. The first time
a text is read, the reviewers get it whole. After that, a post or a
commit message is read whole again. A document is read as a difference:
the reviewer gets the whole current document for reference and a unified
difference from the text its type of step last read, and reports only on
changed lines. The reading reviewer of a document also gets the rejected
findings. Only the adversary that checks against the source runs in a
substance step that reads a difference, unless more are asked for with
`--more`.

A draft with an `Edits` line changes something already posted. It has no
`Title` line. The program fetches the posted text and compares it with the
text below the draft's header, after the same changes the checksum makes.
Every reviewer gets the whole new text and its difference from the posted
text, in every step. If the two differ only in ticked boxes, the program's
own checks are the whole review. If the posted text cannot be fetched, the
review is refused.

A post or a commit message of fewer than forty words has no claims checker
and needs no evidence file. Any other post or commit message without an
evidence file is refused. The rule does not apply to documents.

### The commands

- `review-gate review <path>`: described above. With `--more <name>`,
  which can be given several times, the next step also runs the adversary
  of that name, as one more copy if the step runs it anyway. Any of the
  three adversaries can be named. A named adversary runs even in a step
  that would not otherwise run it, such as `adversary-content` on a
  difference or `adversary-plan` on a design. It is given what the step's
  other reviewers are given, the whole text or the difference. It is an
  error when the next step runs no
  adversaries. The command ends with 0 when the text is stamped, 1 when
  findings are open, and 2 on a refusal or a failed reviewer. It refuses a
  file whose
  review is already running.
- `review-gate resolve <path> <numbers> fixed|rejected <reason>`: records
  the outcome of one or several findings. The numbers are separated by
  commas, or the word `all` stands for every open finding. A reason is
  required.
- `review-gate status <path>`: prints what `next_step` answers, then the
  open findings, the rejected findings with their reasons and the
  unresolved ones. Claude shows the owner the last two lists.
- `review-gate withdraw <path>`: for a text Claude gives up on, or a
  draft file that is about to hold a different text. It moves the record
  aside under a name with the time in it, so that nothing is lost, and
  deletes the file's entry from every session's list.
- `review-gate hook <event>`: runs one hook. It reads what Claude Code
  sends on standard input and prints the answer. If the hook fails, it
  writes the failure to `hook-errors.log`, prints nothing and ends with
  0, so that Claude goes on.
- `review-gate judge <objections> <path>`: stage 2 only, described in
  task 9.

### A reviewer process

`run_process(prompt, message, cwd, arguments, schema, seconds)` starts

```
claude -p --safe-mode --strict-mcp-config --no-session-persistence \
  --system-prompt-file <prompt> --output-format json \
  --json-schema <schema> <arguments>
```

with the message on standard input. `-p` makes Claude Code answer one
prompt and exit. `--safe-mode` starts it without the global and the
project's instructions, skills, plugins and hooks, as the design
describes. `--strict-mcp-config` starts it without the MCP servers the
owner has set up. `--no-session-persistence` keeps the reviewer's own
session from being saved as a transcript. Claude Code sets the variable
`CLAUDECODE` in the shell that runs Claude's commands. The trials ran with
it taken out of the reviewer's environment, so the program takes it out
too. What a
reviewer does when the variable is present was not tried. `--json-schema`
makes the answer follow a given form, and
`--output-format json` wraps it in a report that also holds the time,
the cost and the model. The findings are under `structured_output` in
that report. These are the flags of the trials.

A reviewer without tools gets the arguments `--tools ""` and runs in an
empty temporary directory. An adversary gets `--tools "Read,Grep,Glob"`
and `--disallowedTools "Read(~/.claude/**)"`, the rule from the trial
that keeps it from the memory notes. It runs in `repo_root(path)`: the
nearest directory above the document that holds a `.git` entry, or the
document's own directory when there is none.

The form of an answer is a list `findings`, each with a `passage` and a
`problem`. The message starts with the line `At most N findings.`, and
the program keeps only the first N. A process that ends with an error,
runs longer than its time, or returns no list in that form has failed.
The time allowed is 10 minutes for a reviewer without tools and 30 for an
adversary, in the constants `TIME_READER` and `TIME_ADVERSARY`. The
longest reading of the design took 142 seconds, and
the agents that checked it against the source took up to 13 minutes.

The reviewers of one step run at the same time. The record first notes
which reviewers the step runs, extra copies included, named like
`adversary-content#2`. Each answer is saved in the record as it arrives.
If one reviewer fails, the step is not recorded and `review` ends with 2.
A second call runs only the reviewers whose answers are missing. If the
text has changed in between, the saved answers are dropped and the step
starts over.

The message is built from named parts, each under a line such as
`===== TEXT =====`. The parts are `TEXT`, `EVIDENCE`, `PAGE` (the issue
or pull request a comment goes on), `RULES`, `READER` (the description of
the owner), `DIFF` and `REJECTED`. A part that does not apply is left
out.

| Kind of text                             | Substance step, whole text              | Substance step, difference | Reading step |
| ---------------------------------------- | --------------------------------------- | -------------------------- | ------------ |
| post, commit message                     | `claims`                                | `claims`, whole text again | `reader`     |
| design, report                           | `adversary-source`, `adversary-content` | `adversary-source`         | `reader`     |
| plan                                     | the same, and `adversary-plan`          | `adversary-source`         | `reader`     |
| post or commit message under forty words | none                                    | none                       | `reader`     |

`claims` gets `TEXT` and `EVIDENCE`. An adversary gets `TEXT`, and
`EVIDENCE` when the document has an evidence file. `reader` gets `TEXT`.
For a post it also gets `PAGE` when the `To` address is an issue or a
pull or merge request, and `RULES` when the draft names any. For a
document it gets `READER`.

## Stage 1: the plugin, the program and the trial hook

### Task 1: let the formatter read the first lines of a skill file

A skill file starts with a block between two `---` lines that holds its
name and description. The repo's Markdown formatter does not know that
block and rewrites it as a heading, which loses the name and the
description. The formatter plugin `mdformat-frontmatter` teaches it to
leave the block alone. This comes first because every later check runs
the formatter. No Markdown file in the repo has such a block today, so
no existing file is formatted differently.

Files: change `formatterModule/default.nix`.

- [x] Write a file `zz-trial/SKILL.md` with such a block and a line of
  text, and stage it. Run `nix fmt -- zz-trial/SKILL.md`. The block is
  rewritten as a heading. This is the failing check.
- [x] In `formatterModule/default.nix`, make the list of mdformat plugins
  `[ ps.mdformat-gfm ps.mdformat-frontmatter ]`.
- [x] Put the trial file back as it was and run the same command. The
  block is unchanged.
- [x] Remove `zz-trial/` from the index and from disk. Run
  `nix fmt -- --ci`. It passes.
- [x] Commit: `formatter: read the front matter of Markdown files`.

### Task 2: reading a text, and the program's own checks

This task decides what kind of text a file is, computes the checksum that
a stamp is named after, and makes the checks that need no judgement. A
stamp holds only as long as the checksum stays the same, so most of the
tests are about what changes it and what does not.

Files: create `review_gate.py` and `test_review_gate.py` in the package
directory.

Provides, in `review_gate.py`:

- `read_text(path) -> Text`, with the fields `kind` (`post`,
  `commit-message`, `design`, `plan`, `report`, `none`, or empty),
  `headers` (name to list of values) and `body`.
- `checksum(text) -> str`, `word_count(text, posted=None) -> int`,
  `evidence_path(path) -> Path`, `is_evidence(path) -> bool`.
- `own_checks(text) -> list` of findings, each a `passage` and a
  `problem`.

Tests, each named for what it shows:

- `test_commit_message_is_recognised`: a file starting `Type: commit-message` has that kind and gets the checks of a post.
- `test_draft_is_recognised`: a file of the lines `Type: post`, `To: x`,
  `Title: T`, an empty line and `Body.` has kind `post`, header `To`
  equal to `["x"]`, and a body that holds `T` and `Body.` and no `To:`.
- `test_document_is_recognised`: `**Type:** plan` above the first `##`
  gives kind `plan`. The same line below the first `##` gives an empty
  kind. So does a file without the line.
- `test_document_without_a_heading`: a file with a title, `**Type:** report` and two paragraphs but no `##` has kind `report`, and changing
  a word in a paragraph changes its checksum.
- `test_checksum_ignores_line_endings_and_trailing_spaces`.
- `test_checksum_ignores_ticks_and_field_lines`: changing `- [ ]` to
  `- [x]`, and changing the `**Status:**` line, leave it the same.
- `test_checksum_changes_with_a_sentence`: changing one word below the
  first `##`, changing the `#` title, and changing a sentence between the
  field lines and the first `##` each change it.
- `test_checksum_of_a_draft_ignores_the_address`: changing `To:` leaves
  it the same, and changing `Title:` changes it.
- `test_word_count_leaves_out_title_and_assisted_by`: a draft whose text
  below the header is 39 words and an `Assisted-by:` line counts 39, and
  with one more word it counts 40.
- `test_word_count_of_an_edit_counts_added_lines`: with a posted text of
  100 words and a draft that adds one line of 7 words, it counts 7.
- `test_em_dash_is_found`, and `test_em_dash_in_code_is_not`: one finding
  whose passage is the line, and none for a dash in a code span or a
  code block.
- `test_bolded_opening_is_found`, and
  `test_field_lines_are_not_checked`: `**Status:** x` above the first
  `##` gives no finding, and a bolded opening in a sentence above the
  first `##` gives one.
- `test_mention_is_found_outside_code`: `ask @someone` gives a finding,
  while `` `@types/node` `` and `dan@djacu.dev` give none.
- `test_missing_assisted_by_and_claude_co_author`: a post without the
  last line gives one finding, and a line
  `Co-Authored-By: Claude <noreply@anthropic.com>` gives another.
- `test_new_issue_without_rules_is_found`: a post with
  `To: https://github.com/o/r` and no `Rules` line gives a finding. With
  a `Rules` line, or with `To: https://github.com/o/r/issues/5`, it gives
  none.
- `test_documents_get_no_post_checks`: a plan that names `@someone` and
  has no `Assisted-by` line gives no finding for either.

Steps:

- [x] Write the tests. Run them. Every test fails because the functions
  do not exist.
- [x] Write the functions.
- [x] Run the tests again. All pass.

### Task 3: the record, the steps and the stamp

This task is the bookkeeping of a review: which steps have run, what each
reviewer found, what Claude did about each finding, and when a stamp may
be written. It has no reviewer in it yet. The rule that decides the next
step is a function of its own that changes nothing, so that it can be
tested without starting any process and cannot use up a reading by being
asked.

Files: change `review_gate.py` and `test_review_gate.py`.

Provides:

- `key(path) -> str`.
- `load_record(path) -> dict`, `save_record(record)`. Saving writes a
  temporary file and renames it over the old one.
- `next_step(record, checksum) -> str`, one of `open`, `reading`, `stamp`,
  `substance`, by the four rules above.
- `refresh_own_findings(record, text)`, described under "The program's own
  checks".
- `main(argv) -> int`, which runs a command and returns the number the
  program ends with. The tests call it.
- `readings(record) -> int`: the reading steps that ran a reviewer since
  the last stamp.
- `add_step(record, type, checksum, body, runs)`, where `runs` is a list
  with the reviewer, time, cost, model and findings of each reviewer.
  With an empty list the step is recorded as one that ran no reviewer.
  It numbers the findings and gives them the outcome `unresolved` when
  the step is the third reading or the substance step before it.
- `resolve(record, numbers, outcome, reason)`.
- `has_stamp(checksum) -> bool`, and `write_stamp(record, checksum)`,
  which also notes the stamp in the record.
- `locked(path)`, used as `with locked(path):`. It raises an error when
  the lock is alive. `lock_alive(path) -> bool` is false when the lock
  file names a process that no longer runs.
- The commands `resolve`, `status` and `withdraw`.

Tests. Each builds a record by calling `add_step`, and none starts a
process.

- `test_new_record_starts_with_substance`.

- `test_reading_follows_substance`.

- `test_open_finding_blocks`: with one finding without outcome, the
  answer is `open`.

- `test_unchanged_text_is_stamped`: after a substance and a reading step
  on the same checksum, the answer is `stamp`.

- `test_text_fixed_between_the_two_steps_is_not_stamped`: substance on
  checksum A, reading on checksum B, current text B gives `substance`,
  because no substance step has read B.

- `test_next_step_changes_nothing`: the record is equal before and after
  ten calls.

- `test_a_step_without_a_reviewer_is_not_a_reading`: a reading step with
  an empty `runs` leaves `readings` where it was.

- `test_third_round_is_unresolved_and_stamped`: the findings added by the
  substance step after two readings, and by the third reading, have the
  outcome `unresolved`, and the answer for the unchanged text is `stamp`.

- `test_a_change_after_a_stamp_starts_a_new_count`: after `write_stamp`,
  `readings` is 0, and a different checksum gives `substance`.

- `test_own_finding_that_is_fixed_disappears`: after
  `refresh_own_findings` on a text with an em dash, the record has one
  open finding. After a second call on the text without the dash it has
  none.

- `test_rejected_own_finding_is_not_reported_again`: after the finding is
  rejected, a call on the same text adds none, and a call on a text with a
  second dash on another line adds one.

- `test_resolve_needs_a_reason`: an empty reason raises an error, and so
  does a number that does not exist.

- `test_resolve_takes_several_numbers_and_all`.

- `test_status_lists_the_findings`: the output of `status` starts with
  what `next_step` answers. It holds the problem of an open finding under
  a line `Open:`, the problem and the reason of a rejected one under
  `Rejected:`, and the problem of an unresolved one under `Unresolved:`.

- `test_same_file_by_two_spellings_has_one_key`: a relative path and the
  absolute path of one file, in a directory with a space in its name,
  give the same key.

- `test_lock_of_a_dead_process_is_not_alive`, and
  `test_live_lock_refuses`.

- `test_withdraw_moves_the_record_aside`: the record file is gone, a file
  whose name starts with the key is in `records/`, and `load_record`
  returns a new empty record.

Steps:

- [x] Write the tests. Run them. The new ones fail.
- [x] Write the functions and the three commands.
- [x] Run the tests. All pass.

### Task 4: the reviewers and the `review` command

This task makes the program start reviewer processes and ties the pieces
together into `review-gate review`. It also fetches what a reviewer needs
from GitHub or GitLab: the thread a comment goes on, and the posted text
that an edit changes. The prompts are written here, because a reviewer is
a prompt plus the way it is started.

Files: change `review_gate.py` and `test_review_gate.py`. Create the five
prompt files and `owner.md` in `plugin/prompts/`.

Provides:

- `run_process(prompt, message, cwd, arguments, schema, seconds) -> dict`
  with the keys `output`, `seconds`, `cost` and `model`. It raises
  `ReviewFailed`.
- `run_reviewer(name, message, cwd, limit) -> dict` with `findings`,
  `seconds`, `cost` and `model`.
- `build_message(parts, limit) -> str`.
- `repo_root(path) -> Path`.
- `fetch_thread(address) -> str or None` and
  `fetch_posted(address) -> str`, described below.
- The command `review`.

Fetching. For `https://github.com/<owner>/<repo>/issues/<n>` or
`/pull/<n>`, the thread is the title and body from
`gh api repos/<owner>/<repo>/issues/<n>` and the comments from the same
path with `/comments`, fetched with `--paginate`. If there are more than
thirty comments, the last thirty are kept. The posted text of such an
address is the body. An address ending in `#issuecomment-<id>` names one
comment, at `repos/<owner>/<repo>/issues/comments/<id>`. One ending in
`#discussion_r<id>` names a review comment, at
`repos/<owner>/<repo>/pulls/comments/<id>`.

For `https://<host>/<project>/-/issues/<n>` or `/-/merge_requests/<n>`,
the calls are `glab api --hostname <host>` with
`projects/<project, URL-encoded>/issues/<n>` or `/merge_requests/<n>`, and
the same path with `/notes?sort=asc&per_page=100` and `--paginate` for the
comments. Those marked `system` are dropped, and of the rest the last
thirty are kept. An address ending in
`#note_<id>` names one comment, at `/notes/<id>`.

Any other address gives `None` from `fetch_thread` and an error from
`fetch_posted`.

The prompts. Each says what the reviewer is given, what to check, and
that the answer is a list of findings in order of what each would cost
the reader. Each says that when a `DIFF` part is present, only lines the
difference adds or changes are reported.

- `reader.md` starts from the prompt used for the fifth reading of the
  design. A copy is kept at
  `~/.local/state/claude-review-gate/reader-prompt-5.txt`, and the first
  step of this task copies it into the branch. The wording for reading a
  difference comes from the prompt of the seventh reading,
  `reader-prompt-7.txt` in the same directory. The fifth prompt tells the
  reviewer that it has only what the reader has, describes
  the reader, and says not to judge the idea and not to check facts. It
  asks for the passage, what gets in the reader's way and the smallest
  fix, most costly first, with no praise and no summary. Its checklist
  becomes the design's four points. It reports only what would stop
  the reader, make them reread, or leave them with a wrong idea, and it
  reports every prose habit. When a `READER` part is present the reader
  is the person described there. Without one, the reader is a stranger
  who has only the text and the `PAGE` and `RULES` parts.
- `claims.md`: for every statement of fact in `TEXT`, say whether
  `EVIDENCE` supports it, supports something weaker, or is missing. A
  statement marked as inferred in the evidence must not read as seen.
- `adversary-source.md`: check every statement about the code or the
  system against the files of the repo, and stay inside the repo.
- `adversary-content.md`: argue against the content. Look for bad
  assumptions, alternatives that were missed, and ways of doing things
  that differ from the rest of the repo without a reason.
- `adversary-plan.md`: check that the plan would work. Look at the order
  of the steps, at names that must agree between tasks, and at tests that
  would pass even if the code were wrong.

Tests. They put stand-ins named `claude`, `gh` and `glab` first on `PATH`.
Each is a Python file that the test writes, whose first line names the
interpreter that runs the tests. The stand-in `claude` appends its
arguments, its working directory, its environment and its input to a file,
and prints a report prepared for the prompt it was given.

- `test_reviewer_is_started_clean`: the recorded arguments hold `-p`,
  `--safe-mode`, `--strict-mcp-config`, `--no-session-persistence` and
  `--tools` followed by an empty argument. The test sets `CLAUDECODE` to 1
  before the call, and the stand-in's recorded environment has no
  `CLAUDECODE`. Its working directory was empty and is not the directory
  of the draft.
- `test_adversary_gets_read_tools_and_the_deny_rule`: the arguments hold
  `Read,Grep,Glob` and `Read(~/.claude/**)`, and the working directory is
  the directory above the document that holds a `.git` entry.
- `test_message_starts_with_the_limit`: the message to `reader` starts
  with `At most 8 findings.` in a first reading and `At most 6 findings.`
  in a later one, and the message to `claims` with `At most 10 findings.`.
- `test_findings_above_the_limit_are_dropped`: a report with 20 findings
  to a reviewer limited to 12 records the first 12.
- `test_bad_answers_fail_the_step`: a stand-in that exits with 1, one
  that prints text that is not JSON, one whose report has `is_error`
  true, and one with no `findings` list each make `review` end with 2.
  After each, the record has no new step and the lock file is gone.
- `test_slow_reviewer_fails_the_step`: with `TIME_READER` set to one
  second and a stand-in that sleeps for three, the result is the same.
- `test_only_the_failed_reviewer_runs_again`: for a plan, the stand-in
  fails for `adversary-plan` and answers for the other two. A second call,
  with the stand-in repaired, starts one process, and the step then holds
  the findings of all three.
- `test_saved_answers_are_dropped_when_the_text_changed`: as the last
  test, with a sentence changed before the second call. That call starts
  three processes.
- `test_review_of_a_locked_file_is_refused`: with a lock file that names
  the test's own process, `review` ends with 2 and starts no process.
- `test_own_checks_come_first`: a post with an em dash makes `review`
  end with 1 without starting a process. After the finding is rejected,
  the next call starts `claims`, and the dash is not reported again. In a
  second draft the dash is removed and nothing is resolved, and the next
  call starts `claims` as well.
- `test_no_kind_is_refused`: `review` on a file with no kind, and on one
  with `**Type:** none`, ends with 2.
- `test_post_without_evidence_is_refused`: `review` ends with 2 and
  starts no process.
- `test_short_post_runs_only_the_reader`: a draft of ten words with no
  evidence file starts one process, with the prompt `reader.md`.
- `test_claims_checker_gets_the_evidence`: the message to `claims` holds
  an `EVIDENCE` part with a sentence from the evidence file.
- `test_adversary_gets_the_evidence_when_there_is_one`.
- `test_plan_gets_three_adversaries`, and `test_more_adds_an_adversary`:
  `--more adversary-content --more adversary-content` starts
  `adversary-content` three times, and `--more` before a reading step is
  an error. On a step that reads a difference, `--more adversary-content`
  starts it beside `adversary-source`, with a `DIFF` part in its message.
- `test_review_runs_through_to_a_stamp`: with a stand-in that returns no
  findings, one call of `review` on a post ends with 0, and the stamp
  file for the text's checksum exists.
- `test_open_findings_stop_the_review`: with one finding from `claims`,
  `review` ends with 1 and has not started `reader`. After `resolve` with
  `rejected`, a second call starts `reader` and ends with 0.
- `test_unchanged_post_is_not_read_twice`: `claims` returns one finding,
  the text is changed and the finding resolved as `fixed`. `reader`
  returns none. The same call goes on to `claims` on the new text and
  then stamps it. `reader` was started once.
- `test_second_reading_of_a_document_is_a_difference`: `reader` returns
  one finding on a design, a sentence is changed and the finding resolved
  as `fixed`. The next call sends `adversary-source` a `DIFF` part with
  the changed sentence and a `TEXT` part with the whole document, and
  does not start `adversary-content`. The message to `reader` then holds
  the same two parts.
- `test_reader_gets_rejected_findings_with_a_difference`: as the last
  test, with a second finding of `reader` resolved as `rejected`. The
  later message to `reader` holds a `REJECTED` part with its problem.
- `test_document_of_ten_words_gets_its_adversaries`: the forty-word rule
  is not applied to a document.
- `test_three_rounds_end_in_a_stamp_with_unresolved_findings`: `reader`
  returns one finding each time and the text is changed after the first
  two. The third call ends with 0, the stamp exists, and the last finding
  has the outcome `unresolved`.
- `test_reader_of_a_document_gets_the_owner_description`, and
  `test_reader_of_a_post_does_not`.
- `test_owner_description_is_copied_once`: the first review of a document
  creates `owner.md` in the storage directory. After the file is changed
  there, a second review sends the changed text.
- `test_comment_gets_its_thread`: for a draft with
  `To: https://github.com/o/r/issues/5`, the message to `reader` holds a
  `PAGE` part with the title and a comment that the stand-in `gh`
  returned.
- `test_long_thread_keeps_the_last_thirty_comments`, and
  `test_gitlab_system_notes_are_dropped`.
- `test_rules_reach_the_reader`: the message holds a `RULES` part with a
  line of the file that the `Rules` header names.
- `test_edit_with_only_ticked_boxes_runs_no_reviewer`: a draft with
  `Edits:` whose text differs from the posted text only in `- [x]` is
  stamped without a process. With an em dash added as well, the call ends
  with 1.
- `test_edit_is_read_as_a_difference_from_the_posted_text`: with an added
  paragraph of 45 words, the messages to `claims` and to `reader` hold a
  `DIFF` part with that paragraph. With an added sentence of 7 words,
  `claims` is not started.
- `test_edit_whose_posted_text_cannot_be_fetched_is_refused`.
- `test_github_and_gitlab_addresses`: an issue, a pull request, an issue
  comment and a review comment on GitHub, and an issue, a merge request
  and a note on GitLab, each lead to the call given above.
- `test_a_stamped_text_that_changed_is_reviewed_again`: after a stamp on
  a design and a changed sentence, `review` starts `adversary-source`
  with a `DIFF` part.
- `test_time_cost_and_model_are_recorded`: the step in the record holds,
  for each reviewer, the three values the stand-in reported.

Steps:

- [x] Copy `reader-prompt-5.txt` to `plugin/prompts/reader.md`.
- [x] Write the tests and the stand-ins. Run them. The new ones fail.
- [x] Write the other prompts, adapt `reader.md`, and write the functions.
- [x] Run the tests. All pass.

### Task 5: the skill, the trial hook and the package

This task turns the directory into a plugin that Claude Code can load and
a package that Nix can build. The skill is what Claude reads when it is
about to write one of these texts. The trial hook is the stage's
experiment: it runs when a session starts and leaves a file behind, which
shows after the switch whether Claude Code runs the hooks of a plugin
installed this way.

Files: create `package.nix`, `plugin/.claude-plugin/plugin.json`,
`plugin/skills/reviewing-drafts/SKILL.md` and `plugin/hooks/hooks.json`.
Change `review_gate.py` and `test_review_gate.py`.

The skill. Its description, which is what makes Claude load it, is: "Use
when writing an issue, a comment, a pull or merge request description, a
review comment, a forum post, a mailing list email, a commit message with
a body for a project that is not the owner's, or a design, plan,
investigation or report for the owner." Its body holds, in this order and
in at most 130 lines:

1. The table of what is reviewed and how each text is marked, from the
   design, with the header lines of a draft. It names the owner's own
   accounts, `djacu` on GitHub and `djacu` and `djacu-revel` on GitLab. A
   commit message for a project under any other account is reviewed.
1. The shapes, from the design's section "The shapes".
1. What the evidence file is, with one short example of each of its four
   kinds of entry, and that a document needs one when it makes statements
   about a running system.
1. The steps: write the text and the evidence file; for a new issue or a
   pull or merge request, save the project's template and contribution
   rules to files and name them in `Rules` lines; run the repo's
   formatter on a document before every review; run
   `review-gate review <path>`, in the background for a document; check
   each finding against the code or the evidence before acting on it;
   record each with `review-gate resolve`; run `review` again until it
   stamps the text; show the owner the text and the two lists that
   `review-gate status` prints. One line each on `--more` and `withdraw`.
1. Posting, which stays as it is today: after the owner's approval,
   Claude posts from the reviewed draft and compares the posted text with
   it. A commit for someone else's project is made from the reviewed
   draft.
1. That a text which has no stamp is called unreviewed when it is shown
   or described.

The trial hook. `review-gate hook session-start` writes the time and the
session's identifier to `hooks-loaded` in the storage directory and
prints `{"systemMessage": "review-gate: hooks loaded"}`. `hooks.json`
runs it on the event `SessionStart` for a new session. The command in
`hooks.json` is written `@review-gate@ hook session-start`, and the
package replaces `@review-gate@` with the full path of its launcher.

`package.nix` copies the layout of
`overlays/topLevel/theonecfg-compare-configurations/package.nix`. Its
sources are the two Python files and the `plugin` directory. Its check
phase runs `python3 -m unittest`. It installs `review_gate.py` and
`plugin/` to `$out/share/review-gate/`, and `$out/bin/review-gate` starts
the first with `python3`. `meta.mainProgram` is `review-gate`.

Tests:

- `test_trial_hook_writes_the_file_and_the_line`: given
  `{"session_id": "s1", "hook_event_name": "SessionStart"}` on standard
  input, the file exists and holds `s1`, and the output parses as JSON
  with the `systemMessage` above.
- `test_a_failing_hook_lets_claude_go_on`: `hook session-start` given
  input that is not JSON prints nothing, ends with 0, and leaves a line
  in `hook-errors.log`.
- `test_hooks_file_is_valid`: `hooks.json` parses, has a top-level key
  `hooks`, and every command in it starts with `@review-gate@ hook `.
- `test_skill_has_a_name_and_a_description`: the block at the top of
  `SKILL.md` has the name `reviewing-drafts` and a description that
  starts with `Use when`.
- `test_every_reviewer_has_a_prompt`: each name in the table under "A
  reviewer process" has a file in `plugin/prompts/`.

Steps:

- [x] Write the tests. Run them. They fail.
- [x] Write the skill, the manifest, `hooks.json`, the hook and
  `package.nix`.
- [x] Stage the package directory and run `nix fmt`, which formats the new
  Markdown files. Run the tests. All pass.
- [x] Run `nix build .#theonecfg-claude-review-gate`. It builds, which
  also runs
  the tests in the build.
- [x] Run `grep review-gate result/share/review-gate/plugin/hooks/hooks.json`.
  The command is a path in `/nix/store` and the file holds no `@`.
- [x] Run `nix fmt -- --ci`, and
  `nix run .#theonecfg-verify-hydra-jobset -- hydra-jobs/packages.nix`.
  Both pass.
- [x] Start one session with the built plugin and the storage directory
  set to a temporary one, with `CLAUDECODE` taken out and the prompt on
  standard input: `echo "Answer with the word ok." | env -u CLAUDECODE REVIEW_GATE_STATE=<tmp> claude -p --plugin-dir result/share/review-gate/plugin`.
  The file `<tmp>/hooks-loaded` exists afterwards. If it does not, the
  plugin itself is at fault, and that is found and fixed before the
  switch is asked of the owner.
- [x] Commit: `theonecfg-claude-review-gate: init`.

### Task 6: the real reviewers, once

The tests so far never start a real reviewer. Before the owner is asked
to switch, the built program is run once on two texts with planted
faults, to see that real reviewers answer in the form the program reads
and find what was planted. It is not the measurement of stage 2.

Files: none are committed. The post is written in the session's
temporary directory. The design is written to `zz-trial/design.md` in
this worktree, so that an adversary can read the repo, and is deleted at
the end. Every run sets `REVIEW_GATE_STATE` to a temporary directory.

- [x] Write a post of about 150 words with an evidence file. Plant three
  faults: a statement the evidence marks as inferred but the post states
  as seen, a term that is never explained, and an em dash. Address it to
  `https://github.com/djacu/theonecfg/issues/83`, a closed issue of this
  repo.
- [x] Run `result/bin/review-gate review <post>`. It ends with 1, lists
  the em dash, and has started no process.
- [x] Remove the dash and run it again. It ends with 1, and the findings
  of `claims` include the first planted fault.
- [x] Resolve the findings as rejected with the reason "planted" and run
  it again. The findings of `reader` include the term. Resolve them the
  same way and run it once more. It ends with 0 and the stamp file
  exists. In the record, each reviewer has a time, a cost and a model.
- [x] In the package directory, run
  `python3 -c 'import review_gate; print(review_gate.fetch_thread("https://github.com/djacu/theonecfg/issues/83")[:300])'`.
  It prints the issue's title.
- [x] Write a design of about 60 lines about one file of this repo, with
  one false statement about that file. Run `review` on it in the
  background. The findings of `adversary-source` include the false
  statement. Delete `zz-trial/`.
- [x] Report to the owner what each run found, how long it took and what
  it cost. If a planted fault was missed, stop and ask.

### Task 7: the option, and ilmenite

This task makes home-manager install the plugin. The option is off by
default, so no other home changes. Switching it on puts the plugin where
Claude Code looks for personal plugins, puts `review-gate` on the `PATH`,
and adds two lines to the global instructions that tell Claude to load
the skill.

Files: change `homeModules/programs/claude/module.nix` and
`homeConfigurations/ilmenite/djacu/default.nix`.

- [x] Run `nix build .#homeConfigurations.ilmenite-djacu.activationPackage`
  and note the store path. This is the state before.

- [x] In the module, add
  `options.theonecfg.programs.claude.reviewGate.enable`, made with
  `mkEnableOption "the draft review gate plugin"`. Turn `config` into
  `mkMerge` of the existing block and a second block under
  `mkIf (cfg.enable && cfg.reviewGate.enable)`. The second block sets
  `programs.claude-code.plugins.review-gate` to
  `"${pkgs.theonecfg-claude-review-gate}/share/review-gate/plugin"`, adds
  the package to `home.packages`, and sets `programs.claude-code.context`
  with `mkAfter` to this text:

  ```
  ## Texts for other people, and documents for me
  - Before writing an issue, a comment, a pull or merge request description, a review comment, a forum post, a mailing list email, a commit message with a body for a project that is not mine, or a design, plan, investigation or report for me, load the skill `review-gate:reviewing-drafts` and follow it.
  - Do not show me or describe such a text before `review-gate review` has stamped it. If you must, say plainly that it is unreviewed.
  ```

- [x] Build the same attribute again. The store path is the same as
  before, because the option is off.

- [x] In the ilmenite home file, add
  `theonecfg.programs.claude.reviewGate.enable = true;`. Build again.

- [x] In the result, check three things.
  `home-files/.claude/skills/review-gate/hooks/hooks.json`
  can be read and names a `/nix/store` path. `home-files/.claude/CLAUDE.md`
  ends with the two lines and still starts with `# Working principles`.
  `home-path/bin/review-gate` exists.

- [x] Repeat the last step of task 5 with
  `--plugin-dir result/home-files/.claude/skills/review-gate`, the
  directory of links that home-manager built. The file `hooks-loaded` is
  written. This is the nearest thing to the switch that can be tried
  without it.

- [x] Run `nix fmt -- --ci` and `nix flake check`. Both pass.

- [x] Commit the two files separately:
  `homeModules.theonecfg.programs.claude: add the review gate behind a flag`
  and `homeConfigurations.ilmenite-djacu: enable the review gate`.

- [x] Run `nix run .#theonecfg-compare-configurations -- origin/main HEAD`.
  It lists the new package and the ilmenite home, and no other home or
  host.

### Task 8: the owner's switch, and the trial hook

This is the stage's experiment, and only the owner can run it. It
answers the question the design left open: whether Claude Code runs the
hooks of a plugin that home-manager installed. It also uses the skill
once in a real session.

- [x] The owner runs `home-manager switch` with this worktree as the flake
  and starts a new Claude Code session in any directory. The worktree
  is named after earlier work, `one-package-set`, and has the branch
  `djacu/draft-review-gate` checked out:

  ```
  home-manager switch --flake /home/djacu/dev/djacu/theonecfg/.claude/worktrees/djacu+one-package-set#ilmenite-djacu
  ```

- [x] The owner says whether the line `review-gate: hooks loaded`
  appeared.

- [x] Claude reads `~/.local/state/claude-review-gate/hooks-loaded`. It
  holds a time after the switch.

- [ ] If the file was not written, stop. The owner is asked how to go on.

- [x] In the new session the owner asks Claude to draft a short comment
  on a closed issue of this repo and not to post it. The owner says
  whether Claude wrote a draft file and an evidence file and ran
  `review-gate review` without being told to, and whether it was asked
  for permission to run the command.

- [ ] The owner merges the branch into `main` by fast-forward and
  pushes. Whether the line appeared is recorded here and does not hold
  up the work.

Result of this task:

- The owner switched from the worktree on 2026-12-01 at 23:04 and started a
  new session in the main checkout.
- The trial hook ran. `hooks-loaded` held `2026-12-01T23:04:24` and the
  identifier of the new session. Claude Code runs the hooks of a plugin
  that home-manager installs under `~/.claude/skills/`.
- The owner saw the line `review-gate: hooks loaded`, so a hook at the
  start of a session can show the owner a line.
- Real use. The owner asked the new session to draft a comment for issue
  83 of this repo. Its first action was to load the skill. The first
  request named a check that had not happened. The session looked for it
  in the system log, did not find it, and asked the owner what to
  describe. With a request for something true, it wrote a draft and an
  evidence file in its scratch directory and ran `review-gate review`
  without being told to.
- That review took three rounds. The claims checker ran for 15.3, 13.7
  and 31.7 seconds, the reading reviewer for 18.6, 24.0 and 25.8 seconds,
  and the six runs cost 0.75 dollars. Of 14 findings, 6 were fixed, 1 was
  rejected and 7 were left unresolved by the third round. The text was
  stamped and nothing was posted.
- Permission. The session ran in the permission mode `auto`. Its
  transcript records each `review-gate` command as accepted with
  `"source": "config", "reasonType": "classifier"`, which is read here as
  approved by the automatic check of that mode. The owner was not asked.
  A session in a mode that asks before a new command was not tried.

## Stage 2: the reviewers on past cases

Every run of this stage uses the program built from the branch,
`result/bin/review-gate`, because the installed one is older than the
`judge` command.

### Task 9: the judge

Stage 2 needs to know, for each past objection, whether a reviewer raised
it.
Claude wrote the texts and would be judging its own reviewers, so a
separate clean process gives the verdict. It gets the owner's objections
and everything the reviewers reported, and nothing else.

Files: create `plugin/prompts/judge.md`. Change `review_gate.py` and
`test_review_gate.py`.

Provides: the command `review-gate judge <objections> <path>`. The
objections file has one objection in each numbered paragraph, in the
owner's words. The command sends the objections and every finding in the
record of `<path>` to a process started like a reviewer without tools,
with the prompt `judge.md`. The answer's form is a list `verdicts`, each
with the `objection` number, `raised` as `yes`, `partly` or `no`, and
`finding`, the number of the finding that raised it. The command prints
that list as
JSON.

The prompt says: an objection counts as raised only when a finding names
the same fault in the same passage or says the same thing about the whole
text. A finding about a different fault in the same passage does not
count. When in doubt the answer is `partly`.

Tests:

- `test_judge_sends_objections_and_findings`: the message to the stand-in
  holds both objection paragraphs and the problem text of each finding
  in the record.
- `test_judge_prints_the_verdicts`: the output parses as JSON and equals
  the list the stand-in returned.
- `test_judge_without_a_record_fails`: it ends with 2.

Steps:

- [x] Write the tests. Run them. They fail.
- [x] Write the prompt and the command. Stage the new file.
- [x] Run the tests, then `nix build .#theonecfg-claude-review-gate`.
- [x] Commit: `theonecfg-claude-review-gate: add the judge command`.

### Task 10: collecting the cases

A case is a text the owner objected to: the first draft Claude showed,
the owner's objections in the owner's words, and the text that was
finally posted or approved. They are in the session transcripts, of
which a copy is in
`~/.local/state/claude-review-gate/transcripts-archive/`. This task finds
them and puts each in a directory of its own. Nothing here goes into the
repo, because the cases quote conversations.

Files: under `~/.local/state/claude-review-gate/cases/<id>/`, with ids
such as `post-01` and `doc-01`: `objections.md`, `source.md`, and two
directories `draft/` and `final/`. Each of the two holds one text and its
evidence file and nothing else. The reviewers of a post have no tools and
see only what the program sends them. The adversaries of a document have
tools that read files, and task 11 starts them in a checkout of the
document's repo, away from the case. The one exception is a document whose
repo is not on this machine, which is reviewed in its own `draft/` or
`final/` directory. Its adversaries are not expected to read the
objections one directory up: in the trial, the paths outside the directory
a reviewer started in were refused, apart from the memory notes. That
exact path was not tried, and a permission in a settings file might change
the result, so the table marks such a case. `source.md`
names the transcript file and the lines the texts and the objections
were taken from.

- [x] Start agents inside the session, each with a share of the
  transcript files. Each looks for a place where Claude showed a draft
  of a post or a document and the owner's next messages objected to it.
  For each it writes the first draft, the final text, `objections.md`
  and `source.md`. Each agent is told to quote and never to reword.
- [x] Give each text the header it needs to be reviewed. A post gets
  `Type: post` and the line `To: (past case, not fetched)`, so that
  today's thread is not fetched. A document gets a `**Type:**` line
  under its title. Nothing else in a text is changed.
- [x] Check every case against its transcript with a short script that
  reads the transcript's lines as JSON, since a transcript stores a line
  break or a quotation mark inside a message in escaped form. Each
  objection must be found word for word in the owner's messages on the
  lines that `source.md` names. A case that fails is dropped.
- [x] For each post, cut the transcript at the line of the first draft
  and give only that part to an agent, which writes the draft's evidence
  file from it. The agent cannot see what was learned later, because it
  is not in the file it gets. The evidence file of the final text is
  written the same way from the transcript cut at the final text. A
  document gets evidence files only if it makes statements about a
  running system.
- [x] Count the cases. If there are fewer than eight posts or fewer than
  four documents, tell the owner the numbers and wait for the decision.

### Task 11: the runs, and the table for the owner

Each case is now reviewed twice by the real program: once on the first
draft, to see whether the reviewers raise what the owner raised, and once
on the final text, to see how much the reviewers still find on a text the
owner had approved. The second number is the cost of the gate in the
owner's time. The owner reads the table and decides whether stage 3 is
built.

- [x] Each text is reviewed with `REVIEW_GATE_STATE` set to a directory
  of its own, `cases/state/<id>-draft` or `cases/state/<id>-final`, so
  that the records of the cases stay apart from each other and from real
  ones. `owner.md` is copied into each.
- [x] A post is reviewed where it lies, in its `draft/` or `final/`
  directory.
- [x] For a document, find the commit that first added it, with `git log --follow --diff-filter=A` on its path in its repo. `--follow` is
  needed because a finished plan is moved, and without it the move
  counts as the first commit. Make a temporary checkout of that commit
  with `git worktree add --detach <directory> <commit>`, which has the
  `.git` entry that `repo_root` looks for. Replace the document there
  with the case's text, put its evidence file beside it if it has one,
  and review it at that path. Remove the checkout with `git worktree remove --force` when the case is done. The adversaries then read the
  repo
  as it was when the document was committed. A document from a repo that
  is not on this machine is reviewed in its case directory, and the
  table says so.
- [x] For each text run `review`. When it stops at open findings,
  resolve them with `resolve <path> all rejected "case run"`, without
  changing the text, and run it again, until it ends with 0. Both steps
  have then read the text as it was.
- [x] For each first draft run `review-gate judge` with the case's
  `objections.md` and the path the draft was reviewed at, under the same
  storage directory, and keep the output.
- [x] Write the report `cases/RESULTS.md` with `**Type:** report`. Its
  first table has one row for each objection: the case, the objection
  shortened to a line, the verdict, the reviewer that raised it and the
  place of its finding in that reviewer's list. Its second table has one
  row for each text: the number of findings by reviewer, whether a
  reviewer reached its limit, and the time, cost and model of the runs.
  Below it, every finding made on a final text is listed in full.
- [x] Review the report with `review-gate review`, as the first document
  to go through the gate for real.
- [ ] Show the owner the report and the two lists. The bar from the
  design is that every objection has the verdict `yes`. The owner decides
  whether stage 3 is built, whether prompts are changed first, or whether
  the work ends here. No prompt is changed before the owner has seen the
  first table.

Result of this stage:

- The judge command is commit ecdb9ea. A fresh agent reviewed it, and one
  fix followed from that review, a check of the judge's answer.
- 21 cases were collected from the 24 archived transcripts, 14 posts and 7
  documents. In 9 posts the owner's message named no fault. The owner
  decided on 2026-12-01 that the faults Claude then listed stand in for
  those.
- The rule of task 11 for the checkout of a document did not work for six
  of the seven documents, which were first committed when the work was
  done or never. The owner decided on 2026-12-02 that a document is
  reviewed in a checkout of `main` as it was when the draft was written.
- 39 texts were reviewed for 82.74 dollars. Of the owner's 24 objections a
  reviewer raised 4, raised 7 in part and did not raise 13. A first draft
  of a post got 24.6 findings on average and its final text 24.2.
- The owner saw the tables and chose to measure before deciding about
  stage 3. Three measurements followed: a second run of the posts, a
  sorting of the claims findings on three final posts, and evidence files
  for two design drafts.
- The report, its first version, the list of findings on final texts and
  all records are in `~/.local/state/claude-review-gate/cases/`, outside
  the repo because the cases quote conversations. `review-gate` stamped
  the report twice and left 22 findings unresolved in all.
- No prompt was changed.
- On 2026-12-02 the owner decided how to go on. Stage 3 is not built
  for now. Three changes follow from the runs: the claims checker may
  make 10 findings and no longer 30, a list item in a document may open
  with a bolded label, and a sentence that opens with "So" is found by
  the program's own checks. A check for a colon that sets up a reveal
  was tried on the case texts and dropped, because it fired as often on
  final texts as on first drafts. The gate is then used for two or
  three weeks. Each objection of the owner to a stamped text is written
  to `~/.local/state/claude-review-gate/objections.md`, as the skill now
  says. After that the owner decides about stage 3.

## Stage 3: the hooks

### Task 12: trying what the hooks rely on

The three hooks rest on points that were only read in the documentation.
This task tries each one with a throwaway plugin before any real hook is
written, so that a wrong point is found before code depends on it. A
`PostToolUse` hook runs after Claude uses a tool, a `Stop` hook runs when
Claude ends a turn, and a `PreToolUse` hook runs before a tool is used.
`ExitPlanMode` is the tool Claude calls to show a plan.

A hook answers by printing JSON. Two answers have a fixed form that the
hooks of task 13 use. A note for Claude is
`{"hookSpecificOutput": {"hookEventName": "<event>", "additionalContext": "<text>"}}`.
A refusal of a tool is the same object with `"permissionDecision": "deny"`
and `"permissionDecisionReason": "<text>"` in place of the context.

Files: a throwaway plugin directory in the session's temporary
directory, with one `hooks.json` and one small script for each trial.
Each script appends what it received to a log file. The trials that Claude
runs alone give the prompt on standard input to `env -u CLAUDECODE claude -p --plugin-dir <dir> --allowedTools Write Edit`, in an empty temporary
directory.

- [ ] Writing: a `PostToolUse` hook for the tools `Write` and `Edit`
  answers with a note for Claude, "say the word pineapple". The prompt
  makes Claude write a new file, write it again whole, and then edit it.
  The log shows `tool_input.file_path` and `session_id` each time, and
  what `tool_response.type` holds in each of the three cases. Claude's
  answer contains the word.
- [ ] Writing by a subagent: the prompt makes Claude start a subagent
  that writes a file. The log shows whether the event carries
  `agent_id`.
- [ ] End of turn, continuing: a `Stop` hook answers the first time with
  a note for Claude, "now say the word mango", and the second time with
  nothing. The prompt asks for a one-word answer. The log shows
  `last_assistant_message` both times. The final answer contains the
  word.
- [ ] End of turn, a line for the owner: the same hook answers the
  second time with `{"systemMessage": "UNREVIEWED: trial"}`. The owner
  starts `claude --plugin-dir <dir>`, sends one message, and says whether
  the line appeared and where.
- [ ] Plan mode: a `PreToolUse` hook for `ExitPlanMode` logs its input
  and answers the first time with a refusal, the second time with
  `{"systemMessage": "UNREVIEWED: trial"}`. The owner starts a session
  with the plugin, enters plan mode and asks for a small plan. The log
  shows `tool_input.planFilePath`. The owner says what happened on the
  screen, and whether the line appeared the second time.
- [ ] In the same plan mode session, the owner asks Claude to add a
  `**Type:** plan` line to the plan file and to run
  `review-gate review <the plan file>` in the background. The owner says
  whether it ran, whether it asked for permission, and whether Claude was
  woken when it finished.
- [ ] Write the results under "Result of this task". If any point
  differs from what tasks 13 and 14 assume, stop, rewrite those tasks,
  have the changed part reviewed, and ask the owner.

Result of this task, filled in when it is done:

### Task 13: the three hooks

This task writes the hooks of the design as three functions. Each takes
what Claude Code sends and the stored state, and returns what to answer.
None of them starts a reviewer or waits for one.

Files: change `review_gate.py` and `test_review_gate.py`.

Provides:

- `hook_post_tool_use(event) -> dict`, the writing hook.
- `hook_stop(event) -> dict`, the end-of-turn hook.
- `hook_pre_exit_plan_mode(event) -> dict`, the plan hook.
- The subcommands `hook post-tool-use`, `hook stop` and
  `hook pre-exit-plan-mode`. Each prints the returned dictionary as JSON
  unless it is empty.
- A change to `write_stamp`: it clears the marks described below in every
  session's entry for the file, so that a text that is changed after a
  stamp is treated as new by the hooks.

A session's entry for a file holds five marks: `created`, `asked`,
`reminded`, `continued` and `refused`.

The writing hook takes the path from `tool_input.file_path`. It keeps an
entry only for a draft, a document or another Markdown file. It sets
`created` when `tool_response.type` is `create`. Then:

- an evidence file gets no answer;
- a write by a subagent, which the event shows by `agent_id`, gets no
  answer and sets no mark, because the note would go to the subagent and
  not to Claude. The end-of-turn hook still sees the file;
- a draft, or a document whose kind is not `none`, gets a note unless
  `reminded` is set. It says the text needs a review before it is shown
  or described, and names the skill and the command;
- a Markdown file with `created` set, more than forty lines and no kind
  gets a note unless `asked` is set. It asks for a `**Type:**` line, or
  `**Type:** none` if the file is not a document for the owner. When the
  file later gets a kind, it gets the reminder above like any other
  document.

The end-of-turn hook looks at the session's entries. It takes the files
that still exist, are drafts or documents with a kind other than `none`,
have no stamp for their current text, and whose file name appears in
`last_assistant_message`. For each: if its lock is alive, the line is
`REVIEW RUNNING: <path>`. Otherwise, if `continued` is not set, it is
set. Otherwise the line is `UNREVIEWED: <path>`. If any file was newly
marked, the answer is a note that makes Claude continue. It names those
files and the command `review-gate review <path>`. If none was, and there
are lines, the answer is `systemMessage` with the lines.

The plan hook takes `tool_input.planFilePath`. If the file's current
text has a stamp, it answers nothing. If its lock is alive, it answers
with `systemMessage` set to `REVIEW RUNNING: <path>`. Otherwise, the
first time for this session and file it answers with a refusal and sets
`refused`. The reason names the command, and says to add a
`**Type:** plan` line first when the file has no kind. After that it
answers with `systemMessage` set to `UNREVIEWED: <path>`.

Tests:

- `test_writing_a_draft_reminds_once`: two events for the same draft give
  a note the first time and none the second. The note's
  `hookSpecificOutput.hookEventName` is `PostToolUse`.
- `test_writing_an_evidence_file_is_silent`.
- `test_writing_by_a_subagent_is_silent_and_recorded`: an event with
  `agent_id` gives no answer, the entry exists, and a later event without
  `agent_id` gives the note.
- `test_source_files_get_no_entry`: an event for `a.py` leaves the
  session's directory empty.
- `test_new_long_markdown_is_asked_for_a_type_once`: a created file of 50
  lines with no kind is asked once. A file of 30 lines, a file that was
  edited and never created, and a file with `**Type:** none` are not.
- `test_a_file_that_grows_is_asked_when_it_passes_forty_lines`: created
  with 10 lines, then edited to 50.
- `test_a_file_that_was_asked_is_still_reminded`: after the request, a
  write that adds `**Type:** design` gets the reminder.
- `test_two_writes_make_two_entries`: events for two files leave two
  entry files, and a second event for the first file does not remove the
  second.
- `test_stop_continues_once_then_shows_the_line`: with an unstamped
  draft named in the reply, the first call answers with a note that holds
  the path and has `hookEventName` equal to `Stop`, and the second with
  `{"systemMessage": "UNREVIEWED: <path>"}`.
- `test_stop_ignores_a_file_the_reply_does_not_name`.
- `test_stop_ignores_stamped_withdrawn_missing_and_untyped_files`: one
  file of each sort, all named in the reply, give no answer.
- `test_stop_shows_review_running`: with a lock file that names the
  test's own process, the answer is the `REVIEW RUNNING` line and no
  note.
- `test_stop_without_a_reply_is_silent`: an event with no
  `last_assistant_message` gives no answer and no error.
- `test_a_stamp_clears_the_marks`: after the continuation and a stamp, a
  changed text named in the reply gets a continuation again, and a write
  to it gets the note again.
- `test_plan_hook_refuses_once`: the first call answers with
  `permissionDecision` equal to `deny`, a `permissionDecisionReason` that
  holds the path, and `hookEventName` equal to `PreToolUse`. The second
  answers with the `UNREVIEWED` line.
- `test_plan_hook_asks_for_a_type_line`: for a plan file with no kind,
  the reason holds `**Type:** plan`.
- `test_plan_hook_shows_review_running`.
- `test_plan_hook_lets_a_stamped_plan_through`.
- `test_hook_command_prints_nothing_for_an_empty_answer`.

Steps:

- [ ] Write the tests. Run them. They fail.
- [ ] Write the three functions and the subcommands.
- [ ] Run the tests. All pass.

### Task 14: installing the hooks, and seeing them work

The hooks are now put into the plugin in place of the trial hook, and
used once for real. Two of the things to check are lines on the owner's
screen, so the owner does those.

Files: change `plugin/hooks/hooks.json`,
`plugin/skills/reviewing-drafts/SKILL.md`, `review_gate.py` and
`test_review_gate.py`.

- [ ] Replace the content of `hooks.json`: `PostToolUse` with the matcher
  `Write|Edit` runs `@review-gate@ hook post-tool-use`; `Stop` runs
  `@review-gate@ hook stop`; `PreToolUse` with the matcher `ExitPlanMode`
  runs `@review-gate@ hook pre-exit-plan-mode`. Each has a `timeout` of
  10 seconds.
- [ ] Delete the trial hook and its test, and make
  `test_a_failing_hook_lets_claude_go_on` call `hook stop`. Add to the
  skill three lines
  on what the two lines on the owner's screen mean and how a text is
  withdrawn.
- [ ] Run the tests, `nix build .#theonecfg-claude-review-gate`,
  `nix fmt -- --ci` and `nix flake check`. All pass.
- [ ] Commit:
  `theonecfg-claude-review-gate: add the writing, end-of-turn and plan hooks`.
- [ ] The owner runs `home-manager switch` with this worktree as the
  flake, as in task 8, and starts a new session.
- [ ] In that session the owner asks Claude to draft a short comment on
  a closed issue of this repo and not to post it. Claude then reads the
  storage directory: the session's list has the draft.
- [ ] The owner asks Claude to write a second draft and to end its turn
  naming the file without reviewing it. The owner says whether Claude
  was made to continue once, and whether the `UNREVIEWED` line appeared
  after the owner repeated the request.
- [ ] The owner asks for a design of a page or more, and says whether
  the `REVIEW RUNNING` line appeared while the reviewers ran.
- [ ] The owner merges by fast-forward and pushes.

### Task 15: closing the work

The repo's process ends a piece of work by moving its documents to
`docs/plans/completed/` with what was built and what was seen.

- [ ] Add to the design the sections "As built" and "Results", and set
  its status. Record the day on which the gate is judged, two weeks
  after the switch of task 14, and how: by how often the owner still had
  to object to a text that carried a stamp.
- [ ] Review the changed design with `review-gate review`, before it is
  moved. A record belongs to a path, and a stamp belongs to the text, so
  the stamp still holds after the move.
- [ ] Move the design and this plan to `docs/plans/completed/`.
- [ ] Commit: `docs/plans: complete the draft review gate`.

## Points found in review and not fixed

The reviews of stages 1 and 2 found these and judged them minor. They are
listed here so that they are not lost.

In the program:

- A `Type` line or a `##` line inside a code block above the first heading
  is taken at face value.
- A stamped design whose `Type` line is changed to plan never gets the
  adversary for plans.
- Two `review` calls started at the same moment can both take the lock. A
  lock whose process number was reused by another process blocks until
  the lock file is deleted. `resolve` and `withdraw` take no lock.
- The check for a bolded opening misses one directly under a heading with
  no empty line between them. It fires inside nested code fences, in
  indented code and on `**kwargs`.
- A stamp is named after the text alone. A change to the evidence file
  after a stamp is noticed only by the next `review` call.
- No test runs a commit message or a GitLab thread through `review`.

In the judge command:

- A finding whose problem text has lines that start with a number and a
  full stop can be read by the judge as a further finding.
- `judge` runs on a review that has not finished.
- `judge` starts a process for an empty objections file and for a record
  without findings.
- The findings of the program's own checks are sent to the judge together
  with the reviewers' findings.
- An answer of the judge that stops before the last objection passes the
  check of the answer.
- No test catches a judge command that drops rejected findings or numbers
  the findings by their position.
- The judge's prompt says to answer `partly` when in doubt. In stage 2 that
  verdict mixed real partial matches with findings on the same subject
  that name a different fault.

## How this plan was reviewed

The plugin does not exist yet, so the review was done by hand on
2026-12-01, in the three rounds the design describes.

- Round 1. Three adversaries read the first version: one checked it
  against the source, one argued against its content, one checked that
  it would work. Each made 12 findings, the most its prompt allowed. The
  plan was rewritten. A reading reviewer then read the whole plan and
  made 7 findings of 8 allowed, in 140 seconds. All 7 were fixed.
- Round 2. Two adversaries read the rewritten plan, the one for the
  source and the one that checks that the plan would work. The design
  runs only the first in a later round. The second was added because the
  rules for the steps had been replaced. Each made 10 findings of 10
  allowed. A second reading of the changes made 6 findings of 6 allowed,
  in 85 seconds. All 6 were fixed.
- Round 3. An adversary read the last changes and made 2 findings of 6
  allowed, in 94 seconds. The third reading made 4 of 6 allowed, in 48
  seconds. Three of the findings were made by both, so there were four
  points. The design leaves the findings of round 3 unresolved. The owner
  asked for them to be fixed, and those fixes were not read by a
  reviewer.

The review differed from the design in two ways. The adversaries of
rounds 1 and 2 were agents started inside the session, because they had
to read the Claude Code documentation and the home-manager source, which
are outside the repo. The adversary of round 3 and the three reading
reviewers were clean processes started as the plan describes.

Findings of the adversaries that Claude rejected:

- `--system-prompt-file` is not in the list of options that
  `claude --help` prints. Every trial used the flag and it worked, and
  the help text names it inside the description of another flag.
- Give the claims checker and the adversary for the source no limit at
  all. They get a limit of 30, because the design has every prompt set a
  limit.
- Take "who carries out the plan" off the owner's list as a small matter.
  It stays, because it decides what the work costs.
- Shorten the adversary's 30 minutes to about three times the longest
  time measured. The longest was 13 minutes, so 30 is a little over
  twice that and stays. The reading reviewer's time was shortened to 10
  minutes.
- Delete old entries from the session lists. Not built: an entry is a few
  bytes and is kept only for drafts and Markdown files.
- Fetch GitLab addresses in the `work_items` form. Not built, and listed
  under what is not covered.

The four points of round 3, all fixed after the third reading:

- The plan said in one place that `--more` can name any adversary and in
  another that only the adversary for the source runs on a difference.
  It now says that a named adversary runs even in a step that would not
  otherwise run it.
- A sentence read as if the limit of three readings never holds. It now
  says that the limit holds between stamps.
- The row of the assumptions table about settings files named only
  `~/.claude/settings.json`. It now also names this repo's local
  settings, which allow only web tools.
- Two commands had a run of spaces in the middle, left by the formatter
  where a line had been wrapped inside a command.

No finding of a reviewer is left unresolved.
