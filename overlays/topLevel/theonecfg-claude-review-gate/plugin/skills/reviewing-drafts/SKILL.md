---
name: reviewing-drafts
description: Use when writing an issue, a comment, a pull or merge request description, a review comment, a forum post, a mailing list email, a commit message with a body for a project that is not the owner's, or a design, plan, investigation or report for the owner.
---

# Reviewing drafts

A text of one of these kinds is written to a file, reviewed by `review-gate`, and only then shown to the owner. The reviewers are separate Claude processes that have none of this session, so they read the text the way its reader will.

## What is reviewed

| Text                                                              | How the file is marked                                    |
| ----------------------------------------------------------------- | --------------------------------------------------------- |
| Issue, comment, pull or merge request description, review comment | first line `Type: post`                                   |
| Forum post, mailing list email                                    | first line `Type: post`                                   |
| A change to something already posted                              | `Type: post`, and `Edits: <address>`, and no `Title` line |
| Commit message with a body, for a project that is not the owner's | first line `Type: commit-message`                         |
| Design, plan (also one shown through plan mode)                   | `**Type:** design` or `**Type:** plan` under the title    |
| Investigation, report                                             | `**Type:** report` under the title                        |

The owner's own accounts are `djacu` on GitHub, and `djacu` and `djacu-revel` on GitLab. A commit message for a project under any other account is reviewed.

A draft starts with header lines, then an empty line, then the text that is sent:

```
Type: post
To: https://github.com/owner/repo/issues/12
Title: only for a new issue or request
Rules: template.md

The text.
```

`To` is the address the text goes to. Write the draft where the session may write without asking, such as its scratch directory. A Markdown file that is not a document for the owner gets `**Type:** none`.

## The shapes

A document starts with its title and field lines, one of them the `**Type:**` line, then a section "For the reader".

- In a design or a plan that section says what will be built, in a few lines. It lists the assumptions and whether each was checked, the decisions that are the owner's with a recommendation for each, and what could go wrong or is not covered.
- In an investigation or a report it gives the question, the answer in a few lines, how sure the answer is, and what was not checked.

Later sections do not say again what that section says. In a plan, every task begins with a few plain sentences on what the task does and why, before its instructions. This shape takes precedence over the header or layout another skill prescribes.

A post is written for a reader who was not in the session and has only the post and the pages it links. It gives the setup with versions and hardware, the procedure as numbered steps, the result of each run with times, and what each piece of evidence shows. It ends with the `Assisted-by` line.

Every text is plain prose: no em dashes, no bolded phrase at the start of a paragraph, no fragment that sets up a reveal after a colon, no sentence that opens with "So", no rhetorical contrast, no closing punchline. In a document a list item may open with a bolded label. In a post it may not.

## The evidence file

Beside `<name>.md`, write `<name>.evidence.md`. It lists each statement of fact in the text and how it is known:

```
- "The hook ran after the switch." ran: `cat hooks-loaded` printed `2026-12-01T21:40:03 s1`
- "The line appeared on the screen." seen by the owner: "yes, at the top"
- "The module links each plugin." read in source: modules/programs/claude-code/lib.nix:59
- "The cause is the missing variable." inferred: the error names it; a run with it set that still fails would prove this wrong
```

A post or a commit message of forty words or more needs one. A document needs one when it makes statements about a running system, which a reviewer cannot look at.

## The steps

1. Write the text and the evidence file. For a new issue or a pull or merge request, save the project's template and contribution rules to files and name each in a `Rules` line. If the project has none, the program's finding about it is rejected with that reason.
1. For a document, run the repo's formatter before every review, so that formatting later does not change a reviewed text.
1. Run `review-gate review <path>`. For a document this takes many minutes, so run it in the background.
1. It stops with numbered findings. Check each one against the code or the evidence before acting on it. Do not trust a finding blindly. Then fix the text, or reject the finding.
1. Record each outcome: `review-gate resolve <path> <numbers|all> fixed|rejected "<reason>"`.
1. Run `review-gate review <path>` again. Repeat until it prints `STAMPED`. The third reading is the last: its findings are recorded as unresolved, and the text is not changed after it.
1. Show the owner the text, and the rejected and unresolved findings that `review-gate status <path>` prints.

`review-gate review <path> --more adversary-content` runs one more adversary in the next step. The names are `adversary-source`, `adversary-content` and `adversary-plan`.

`review-gate withdraw <path>` is for a text that is given up, and for a draft file that is about to hold a different text.

A change to a stamped text, whoever asked for it, is reviewed by running `review` again. A document is then read as a difference, and a post or a commit message is read whole again.

## Posting

Posting stays as it is: the owner approves the text first. Post from the reviewed draft, then compare the posted text with it. A commit for someone else's project is made from the reviewed draft.

## A text without a stamp

A text that `review-gate` has not stamped is called unreviewed whenever it is shown or described to the owner.

## When the owner objects to a stamped text

The gate is on trial. Each time the owner objects to a text that `review-gate` had stamped, append an entry to `~/.local/state/claude-review-gate/objections.md`: the date, the path of the text, the objection in the owner's words, and whether a finding that `review-gate status <path>` prints had raised it, with its number. Then change the text and run `review` again.
