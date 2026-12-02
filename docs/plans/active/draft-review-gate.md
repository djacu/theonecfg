# Plan: review online posts and documents before the owner relies on them

**Status:** Design, waiting for approval
**Type:** design
**Started:** 2026-12-01
**Owner:** djacu
**Branch:** `djacu/draft-review-gate`

## For the reader

### What will be built

A Claude Code plugin in this repo, installed by home-manager. It has a
skill, a program and hooks.

- The skill is loaded by Claude when it writes an online post or a
  document for the owner. It holds the shapes these texts must have and
  the steps of the review.
- The program, `review-gate`, has a text read by reviewers. A reviewer is
  a separate Claude process, started without the session's conversation,
  instructions or memory. The program stamps the text when the review is
  complete.
- The hooks remind Claude that a review is due, and tell the owner when a
  text was shown without one.

Nothing stops a post from being sent. The owner approves every post
before Claude sends it, as today.

### Assumptions

| Assumption                                                                                                          | Checked?                                                                                                                                                      |
| ------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A reviewer can be started from inside a session, with no tools or with read-only tools, and none of the session     | Tried twice on 2026-12-01. By their own account, both processes had no instructions, memory or plugin text                                                    |
| A reviewer catches the problems the owner has caught                                                                | Not known. Stage 2 measures whether objections the owner made in the past are raised again. New faults are not measured                                       |
| Claude Code loads the hooks of a plugin installed by home-manager                                                   | Not known. home-manager builds the plugin directory out of links, and Claude Code may refuse a link that leads outside a plugin                               |
| A hook runs after Claude writes a file, sees the path and the session's identifier, and can add a note Claude reads | Read in the documentation; not tried                                                                                                                          |
| A hook at the end of a turn sees Claude's last reply, can make Claude continue, and can show the owner a line       | Read in the documentation; not tried                                                                                                                          |
| In plan mode Claude writes the plan to a file before showing it, and a hook that runs at that moment can refuse     | Read in the documentation; not tried                                                                                                                          |
| An adversary's reading tools reach only files inside the repo                                                       | Not tried. If they reach further, an adversary could read the memory notes and the stored records, and would no longer judge the document from the repo alone |
| A program that Claude starts in the background wakes Claude when it exits                                           | Seen several times in the session of 2026-12-01                                                                                                               |
| A hook that runs when a session starts can show the owner a line                                                    | Read in the documentation; not tried                                                                                                                          |

"Read in the documentation" means an agent downloaded the Claude Code
documentation on 2026-12-01 and quoted the lines. Each such point is tried
for real in the stage that first relies on it.

### Decisions that are the owner's

None are open. The owner decided these on 2026-12-01.

1. The owner's own accounts are `djacu` on GitHub, and `djacu` and
   `djacu-revel` on GitLab. A commit message for a project under any other
   account is reviewed.
1. The reviewer that reads as the owner is given this description, kept in
   a file the owner can change at any time: "Knows Nix, NixOS,
   home-manager and git well. Knows Python well. Has learned Rust but
   written little. Has used Linux for over ten years and is very
   comfortable as a user. Has not explored how its low-level parts work.
   Is familiar with systemd. Uses Claude Code daily and has set up its
   global instructions, plugins, MCP servers and language servers. Knows
   that skills, hooks, agents and memory exist and roughly what each is
   for, but not their details: hook events and their inputs, how plugins
   are loaded, command line flags, or the names of a session's tools.
   Does not know anything that was said or named only in a session."
1. The bar for stage 2: every objection the owner raised in the past is
   raised again by a reviewer. There is no number for the findings a
   reviewer makes on a text the owner had approved. The owner reads those
   findings and judges whether they are worth the time.
1. Posting is not gated, on GitHub or anywhere else.
1. The plugin goes on ilmenite first.

### What could go wrong, and what is not covered

- The owner can see a text before it is reviewed. The hook at the end of a
  turn runs after Claude's reply is on the screen.
- A stamp shows that reviewers read the text and that Claude recorded an
  outcome for each finding. It does not show that the outcomes are true:
  nothing checks a finding that is recorded as fixed but was not fixed, or
  one that was rejected for a bad reason. The owner's check is the list of
  rejected findings. Claude could also write a stamp file by hand.
- In the review of this design, the first four reviewers that read as the
  owner each made as many findings as their prompt allowed. The next three
  were told to report only what would stop or mislead the reader. They
  made 10 findings of 12 allowed, 6 of 8, and 6 of 6. Reviews may
  therefore always end with findings left over, and handling them takes
  Claude's time and some of the owner's. Stage 2 shows how large that
  cost is.
- A text that Claude pastes into the chat without writing a file is seen
  by nothing. Nor is a page or document that Claude publishes on claude.ai
  with its Artifact or Docs tools.
- A file that Claude writes or changes with a shell command, not with its
  file tools, is not put on the session's list.
- The hook at the end of a turn does not run when the owner interrupts
  Claude, and it lets things through when it crashes. After `/clear` the
  session has a new identifier, and the files the old one wrote are no
  longer looked at.
- A document with no `**Type:**` line is not reviewed. The only thing that
  catches it is one reminder, described under "The hooks".
- Reviews take time. Starting a reviewer and getting a short answer took
  13 and 19 seconds in the two trials. Reading this design took a reviewer
  between 68 and 142 seconds. The four agents that checked earlier
  versions against the code and the documentation took between 6 and 13
  minutes each.
- A machine whose home is built from the work repo does not get the
  plugin. Sessions in the work checkout on ilmenite do.

## Why

The owner has corrected the same faults many times: posts a stranger
cannot follow, statements that go further than what was seen, and prose
with the habits of a language model. Designs and plans written for the
owner have the same faults. The corrections are recorded in two memory
notes, `public-writeups-need-test-context` and
`close-open-items-before-posting`, in
`~/.claude/projects/-home-djacu-dev-djacu-theonecfg/memory/`, and partly
in the global instructions. Claude has to remember to apply them. On
2026-12-01 it did not, for a pull request text and for an issue comment,
and the owner had to ask for the review both times.

## Goals

1. Claude does not have to remember. When it writes one of these texts, it
   is told at that moment that a review is due.
1. When Claude ends a turn whose reply names such a text, either the text
   is reviewed, or the screen shows a line that says it is unreviewed or
   that its review is still running. The cases where this fails are
   listed above.
1. The owner sees the text and two short lists: the findings Claude
   rejected, with the reason, and the points still unresolved.
1. Documents for the owner have a fixed shape, and a reviewer checks it.
1. It works in any repo, wherever that repo keeps its documents.

## Non-goals

- Commit messages in the owner's own repos. The global instructions cover
  them.
- What Claude writes to the owner in the chat.
- Checking text the owner writes or edits.

## Approaches

Who reviews:

1. Separate Claude processes started by the program. Chosen. See "The
   reviewers".
1. Agents that Claude starts inside the session. Not chosen. Two of the
   agents that reviewed this design reported that they had been given the
   project's instructions and the index of the memory notes, so such an
   agent is not a stranger. Claude would also write the stamp itself.
1. Claude rereading its own text. Not chosen: the author already knows
   what was meant and does not notice what is missing.

How statements of fact are checked:

1. Claude writes an evidence file beside the text, and a reviewer checks
   every statement in the text against it. Chosen by the owner.
1. The reviewer runs the commands again. Not chosen: slow, and much cannot
   be run again, such as what the owner saw on a screen.
1. The program looks up the evidence in the session's transcript, the file
   in which Claude Code records the session. Considered and dropped: the
   evidence file is itself written into the transcript, so the lookup
   always succeeds.

Whether posting is stopped:

1. It is not. Chosen by the owner. No post is known to have gone out
   without the owner's approval.
1. A program that sends only stamped texts, with wrappers around `gh` and
   `glab` that refuse to send text directly. Designed in an earlier
   version and dropped: it was the largest part of the design and guarded
   against a failure that has not happened.

How the hooks find a document:

1. The document says what it is, in a header line. Chosen by the owner.
1. A list of directories for each repo. Not chosen: every repo differs.
1. Guessing from headings. Counted on this repo and dropped: a rule of
   three out of five typical headings matched 1 of the 22 tracked
   documents in `docs/plans/active/` and none of the repo's 7
   implementation plans.

What the hook at the end of a turn does:

1. It makes Claude continue once, and after that lets the turn end with a
   line on the screen. Chosen by the owner.
1. It blocks until a stamp exists. Not chosen: Claude could not end a turn
   to ask a question while a half-written document exists, and a mistake
   in the hook would hold every turn.

## Design

### What is reviewed

| Text                                                                             | How it is marked                                      |
| -------------------------------------------------------------------------------- | ----------------------------------------------------- |
| Issues, comments, descriptions of pull or merge requests, review comments        | a draft file with `Type: post`                        |
| Forum posts and emails to mailing lists, which Claude drafts and the owner sends | a draft file with `Type: post`                        |
| A change to something already posted                                             | a draft file with `Type: post` and `Edits: <address>` |
| A commit message with a body, for a project that is not the owner's              | a draft file with `Type: commit-message`              |
| Designs and plans, including a plan shown through plan mode                      | `**Type:** design` or `**Type:** plan` in the header  |
| Investigations and reports                                                       | `**Type:** report` in the header                      |

A draft file starts with a few header lines: the type, the address it goes
to (`To:`), and the title if it has one. The text below them is what is
reviewed and, after the owner's approval, sent. A draft can be in any
directory where the session may write without asking the owner.

A text of fewer than forty words, such as "Fixed in #123", needs no
evidence file. The program's own checks run on it, and of the reviewers
only the reading reviewer reads it.

### The shapes

A document for the owner starts with a header that has a `**Type:**` line,
then a section for the reader.

- In a design or a plan: what will be built, in a few lines; the
  assumptions and whether each was checked; the decisions that are the
  owner's, with a recommendation for each; and what could go wrong or is
  not covered.
- In an investigation or a report: the question; the answer in a few
  lines; how sure the answer is; and what was not checked.

The later sections do not say again what that section says. In a plan,
every task begins with a few plain sentences on what the task does and
why, before the instructions for the agent that carries it out. Where
another skill prescribes a different header or layout, this shape takes
precedence.

A post is written for a reader who was not in the session and has only the
post and the pages it links: the setup with versions and hardware, the
procedure as numbered steps, the result of each run with times, and what
each piece of evidence shows.

### The evidence file

Beside a post or a commit message, Claude writes a second file, named
after the first: `<name>.evidence.md` beside `<name>.md`. The hooks know
an evidence file by that name. It lists
each statement of fact in the text and how it is known:

- ran: the command and the line of its output that shows it;
- seen by the owner: the owner's words;
- read in source: the file and the line;
- inferred: the reasoning, and what would prove it wrong.

A document gets an evidence file too when it makes statements about a
running system, since a reviewer can read the repo but not the machine.

### The reviewers

Each reviewer is a new process: `claude -p --safe-mode` with a fixed
prompt from the plugin. `-p` makes Claude Code answer one prompt and exit.
According to the output of `claude --help`, `--safe-mode` starts it with
the global and the project's instructions, skills, plugins, hooks and MCP
servers switched off. That output does not mention memory. That the
memory notes are not loaded rests only on what the two trial processes
reported. A third flag, `--tools`, names the built-in tools the process
may use: none for a reviewer that only reads the text, and the three that
read and search files for an adversary.

An adversary can read any file in the repo, the project's instructions
included. That is intended: an adversary checks the document against the
repo and its rules, and only the reading reviewer has to be a stranger.
An adversary's prompt tells it to stay inside the repo.

The two trials were one in an empty directory
with no tools and one inside this repo with tools that read files. Each
process was asked what it had been given. Both reported the account's
email address, the date, the working directory, and the operating system
and shell. The first also reported its model, which was the session's.

A reviewer answers in a fixed form: a list of findings, each with the
passage it is about, in order of how much each would cost the reader. The
prompt sets the most findings it may make. An answer in any other form, or
none, counts as a failed review and gives no stamp.

1. The claims checker, for posts and commit messages. It gets the text and
   the evidence file, and no tools. For every statement in the text it
   reports whether the evidence supports it, supports something weaker, or
   is missing. A statement marked "inferred" must not read as if it was
   seen.
1. The adversaries, for documents. Each gets the document, the evidence
   file if there is one, and tools that read the repo. A design or a
   report gets two. One checks every statement about the code or the
   system against the source. One argues against the content: bad
   assumptions, alternatives that were missed, ways of doing things that
   differ from the rest of the repo without a reason. A plan gets a third,
   which checks that the plan would work: the order of the steps, names
   that agree between tasks, tests that would fail if the code were wrong.
   Claude may ask for more.
1. The reading reviewer, for every text, last. It gets no tools, only what
   the real reader has: the text, and for a comment the page it will be
   posted on, which the program fetches. For a post or a commit message it
   is told it is a stranger. For a document it is given the description of
   the owner. It reports only what would stop the reader, make them
   reread, or leave them with a wrong idea. Prose habits are the
   exception: it reports every one it finds. Its checklist:
   - Can the reader follow it? Everything is named in full at first use.
     Terms, log fields and column labels are explained. Nothing points at
     something the reader cannot see. For a document, only what the owner
     as described could not follow is a finding.
   - Is it honest about what is known? Seen, measured, reported by the
     owner and inferred are kept apart. What was not run is said.
   - Is the prose plain? No fragment that sets up a reveal after a colon,
     no rhetorical contrast, no closing punchline. Every sentence helps
     the reader understand or decide.
   - Does it fit where it goes? A post follows the target project's
     template and rules, which the program hands over. A document has the
     shape described above, and its later sections do not repeat the
     section for the reader. No question is left open.

The program itself checks what needs no judgement.

- In every text: em dashes, a sentence that opens with "So", and a
  paragraph that opens with a bolded phrase. In a post or a commit
  message a list item that opens with a bolded phrase is found as well. The header block of a document, which is everything
  above its first `##` heading, is not checked, so its bold field names
  stay.
- In a post or a commit message: a mention with `@`, a missing
  `Assisted-by` line at the end, and a `Co-Authored-By` line for Claude.

These findings are handled like a reviewer's. Claude can reject one with
a reason, for example a mention that is meant.

### The review, step by step

1. Claude writes the text and the evidence file. A document is run through
   the repo's formatter first, so that formatting later does not change a
   reviewed text.
1. The program runs its own checks, then the claims checker or the
   adversaries. For a document this can take many minutes, so Claude
   starts the program in the background. Claude may go on with other work
   or end its turn. If its reply names the file, the owner sees the
   `REVIEW RUNNING` line. Claude Code wakes Claude when the program
   finishes, and Claude's next reply gives the result.
1. Claude checks each finding against the code or the evidence before
   acting on it. It fixes the text or rejects the finding, and records
   which and why.
1. The program runs the reading reviewer. This is the first reading.
   Claude handles its findings the same way.
1. If the text changed after a reviewer read it, the changed parts are
   checked again: by the claims checker for a post, by the adversary that
   checks against the source for a document, and then by a reading
   reviewer. A post is read whole each time. A document is read as a
   difference, and the reading reviewer is given the rejected findings so
   that it does not raise them again. The third reading is the last. What
   it finds is recorded as unresolved, and the text is not changed again.
   The claims checker and the adversary are run again only before the
   second and the third reading, so at most twice. What they find before
   the third reading is also recorded as unresolved.
1. The program writes the stamp when two things hold: reviewers have read
   the text as it now is, in full or as full text plus later differences,
   and every finding has a recorded outcome. The outcomes are: fixed,
   rejected, or unresolved.
1. Claude shows the owner the text, the rejected findings and the
   unresolved points. If the owner asks for a change, the changed parts
   are checked again as in step 5, and the count of readings starts over.

A change to a posted text is read as a difference from the posted text,
which the program fetches. If the only change is ticked boxes, the
program's own checks are enough.

### What the program stores

Everything is under `~/.local/state/claude-review-gate/`, outside the
repos.

- Stamps: one small file for each reviewed text, named by a checksum of
  the text. Line endings and spaces at the ends of lines do not count.
- Records: for each text, what every reviewer reported, and the outcome of
  each finding with the reason.
- Session lists: for each session, the files Claude wrote.
- A lock file for each review that is running.
- The description of the owner, and the past cases used for testing. The
  cases quote conversations with the owner, so they are not in the repo.

For a document, the checksum leaves out the header lines other than the
title, and whether task boxes are ticked. Ticking a box or changing the
status or a date does not make a reviewed document unreviewed.

### The hooks

The writing hook runs after each use of Claude's file tools. It adds the
file to the session's list. The first time it sees a file that carries one
of the type lines, it tells Claude that the text needs a review before it
is shown or described. The first time it sees a new Markdown file of more
than forty lines without a type line, it asks Claude once to add the line,
or `**Type:** none`.

The end-of-turn hook runs when Claude ends a turn. It looks at the files
on the session's list that are drafts or carry a `**Type:**` line other
than `none`. Evidence files do not count. Of these it takes the ones that
have no stamp and whose file name appears in Claude's last reply. For
each of them:

- if a review of it is running, it shows the owner
  `REVIEW RUNNING: <path>`;
- the first time otherwise, it makes Claude continue, with a message that
  names the file and the command to run;
- after that it lets the turn end and shows the owner
  `UNREVIEWED: <path>`.

A text that Claude gives up on is taken off the list with
`review-gate withdraw <path>`.

The plan hook runs before Claude shows a plan through plan mode. The plan
is a file like any other plan, in this repo under `docs/plans/active/`
because of the setting `plansDirectory`. The hook looks for a stamp for
the file's text. It refuses once if there is none, and after that lets the
plan through with the `UNREVIEWED` line.

### Posting

Claude posts as it does today: from the reviewed draft, after the owner
has approved it, and then compares the posted text with the draft.

A commit message with a body, for a project that is not the owner's, is
reviewed like a post. Claude writes it as a draft file, the reviewers
read it, and the hooks treat the draft like any other. Claude then makes
the commit from the reviewed draft. As with a post, no hook stops the
`git commit` command itself.

### Where the code lives

- `overlays/topLevel/theonecfg-claude-review-gate/`: the plugin as a
  package: the skill, the reviewers' prompts, the hook configuration, and
  the program and the hooks as Python scripts. The package's check phase
  runs their tests.
- `homeModules/programs/claude/module.nix`: a new option, off by default,
  `theonecfg.programs.claude.reviewGate.enable`. It installs the plugin
  and adds two lines to the global instructions that name the skill.
- The memory notes stay as they are.

## Stages of the work

Each stage is used before the next is built. An implementation plan,
written and reviewed in the shape described here, follows this design.

1. The plugin with the skill, the program's reviewing and stamping, and
   one trial hook. The trial hook runs when a session starts. It writes
   the time into a file in the program's storage directory, and it tries
   to show the owner the line `review-gate: hooks loaded`. The owner runs
   `home-manager switch` on ilmenite and starts a new session. The file
   shows whether Claude Code loads the hooks of a plugin installed by
   home-manager. If it is not written, the way of installing changes and
   the owner is asked first. The line shows whether a hook at the start of
   a session can put text on the owner's screen. If the file is written
   and the line is not shown, the work goes on, since the design does not
   use that kind of hook. Whether the hook at the end of a turn can show a
   line is tried first thing in stage 3.
1. The reviewers on past cases. The session transcripts hold first drafts,
   the owner's objection to each, and the text that was finally posted or
   approved. A copy of the transcripts was put in
   `~/.local/state/claude-review-gate/transcripts-archive/` on 2026-12-01,
   because the documentation says Claude Code deletes transcripts after 30
   days unless told otherwise. Claude starts agents that search the
   transcripts for such cases. A past post has no evidence file, so for
   each case an agent writes one, using only the transcript up to the
   first draft. That way it cannot contain what was learned later. A
   separate process, given the owner's objection
   and the reviewer's report, says whether the objection was raised. The
   owner gets a table of the cases, the objections, the verdicts and every
   finding made on an approved text, and decides whether to go on. The aim
   is at least eight posts and four documents. If the transcripts hold
   fewer, the owner is told the number and decides whether the stage goes
   ahead with it.
1. The hooks: writing, end of turn, plan mode.

How well the gate works is judged after two weeks of use, by how often the
owner still has to object to a text that carries a stamp.

## Verification

1. The unit tests of the program and the hooks pass in the package build.
   They feed each one the input it will get. Examples: a ticked box does
   not change a document's checksum; a changed sentence does; an answer
   from a reviewer in the wrong form gives no stamp; the end-of-turn hook
   continues once and then shows the line.
1. `nix fmt -- --ci` and `nix flake check` pass.
   `nix run .#theonecfg-compare-configurations -- origin/main HEAD`, which
   lists the build jobs that differ between two revisions, shows the new
   package, and a changed home only once the option is switched on for it.
1. After each stage, the new part is used once for real in a session: a
   reviewer run on a real draft; the reminder on writing a draft; the
   `UNREVIEWED` line.
1. The owner has the table of stage 2.

## How this design was reviewed

The plugin does not exist yet, so the review was done by hand on
2026-12-01. It differed from the design in these ways.

- The four adversaries, two on the first version and two on the second,
  were agents started inside the session.
- This is the tenth version. The third to tenth were not checked against
  the source again.
- The reading reviewers were `--safe-mode` processes as described. There
  were seven readings, four more than the design allows. They made 25,
  10, 10, 10, 10, 6 and 6 findings. All were fixed, or fell away when the
  owner cut the posting stage.
- The fixes for the seventh reading's six findings, which made this tenth
  version, were not read by a reviewer. The owner chose to stop there.

Findings of the adversaries that Claude rejected:

- Use fewer adversaries on a plan, and drop the option of more. The owner
  asked that their number not be limited.
- Make the section for the reader the only part the owner must read. The
  owner reads the whole document.
- Drop the review of commit messages. The owner had asked for it, so it
  stays.
- Stop reviewing a document once the owner has approved it. Text added
  later, such as results, is also read by the owner.

No finding of a reviewer is left unresolved.
