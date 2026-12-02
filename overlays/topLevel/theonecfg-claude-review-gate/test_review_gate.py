import contextlib
import copy
import io
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import review_gate

WORDS = "one two three four five six seven eight nine ten"

DOCUMENT = """# Title

**Status:** Draft
**Type:** plan

Opening sentence above the first heading.

## First

A sentence in the first section.

- [ ] a task
"""


class TextCase(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.dir = pathlib.Path(directory.name)

    def text(self, content, name="text.md"):
        path = self.dir / name
        path.write_text(content)
        return review_gate.read_text(path)

    def checksum(self, content):
        return review_gate.checksum(self.text(content))

    def problems(self, content):
        return [f["problem"] for f in review_gate.own_checks(self.text(content))]


class ReadTextTests(TextCase):
    def test_draft_is_recognised(self):
        text = self.text("Type: post\nTo: x\nTitle: T\n\nBody.\n")
        self.assertEqual(text.kind, "post")
        self.assertEqual(text.headers["To"], ["x"])
        self.assertIn("T", text.body)
        self.assertIn("Body.", text.body)
        self.assertNotIn("To:", text.body)

    def test_commit_message_is_recognised(self):
        text = self.text("Type: commit-message\nTo: x\n\nfix: a thing\n\nAsk @someone.\n")
        self.assertEqual(text.kind, "commit-message")
        problems = [f["problem"] for f in review_gate.own_checks(text)]
        self.assertTrue(any("mention" in p for p in problems), problems)
        self.assertTrue(any("Assisted-by" in p for p in problems), problems)

    def test_document_is_recognised(self):
        self.assertEqual(self.text(DOCUMENT).kind, "plan")
        below = "# Title\n\n## First\n\n**Type:** plan\n"
        self.assertEqual(self.text(below).kind, "")
        self.assertEqual(self.text("# Title\n\n## First\n\nText.\n").kind, "")

    def test_document_without_a_heading(self):
        report = "# Title\n\n**Type:** report\n\nFirst paragraph.\n\nSecond paragraph.\n"
        self.assertEqual(self.text(report).kind, "report")
        self.assertNotEqual(self.checksum(report), self.checksum(report.replace("Second", "Other")))

    def test_evidence_path(self):
        path = pathlib.Path("/a/comment.md")
        self.assertEqual(review_gate.evidence_path(path), pathlib.Path("/a/comment.evidence.md"))
        self.assertTrue(review_gate.is_evidence(pathlib.Path("/a/comment.evidence.md")))
        self.assertFalse(review_gate.is_evidence(path))


class ChecksumTests(TextCase):
    def test_checksum_ignores_line_endings_and_trailing_spaces(self):
        changed = DOCUMENT.replace("\n", "\r\n").replace("first section.", "first section.  ")
        self.assertEqual(self.checksum(DOCUMENT), self.checksum(changed + "\r\n\r\n"))

    def test_checksum_ignores_ticks_and_field_lines(self):
        self.assertEqual(self.checksum(DOCUMENT), self.checksum(DOCUMENT.replace("- [ ]", "- [x]")))
        self.assertEqual(self.checksum(DOCUMENT), self.checksum(DOCUMENT.replace("Draft", "Done")))

    def test_checksum_changes_with_a_sentence(self):
        base = self.checksum(DOCUMENT)
        self.assertNotEqual(base, self.checksum(DOCUMENT.replace("first section", "last section")))
        self.assertNotEqual(base, self.checksum(DOCUMENT.replace("# Title", "# Other")))
        self.assertNotEqual(base, self.checksum(DOCUMENT.replace("Opening", "Closing")))

    def test_checksum_of_a_draft_ignores_the_address(self):
        draft = "Type: post\nTo: x\nTitle: T\n\nBody.\n"
        self.assertEqual(self.checksum(draft), self.checksum(draft.replace("To: x", "To: y")))
        self.assertNotEqual(self.checksum(draft), self.checksum(draft.replace("Title: T", "Title: U")))


class WordCountTests(TextCase):
    def draft(self, words):
        body = " ".join(["word"] * words)
        return f"Type: post\nTo: x\nTitle: A title of five words\n\n{body}\n\nAssisted-by: Claude Code (model)\n"

    def test_word_count_leaves_out_title_and_assisted_by(self):
        self.assertEqual(review_gate.word_count(self.text(self.draft(39))), 39)
        self.assertEqual(review_gate.word_count(self.text(self.draft(40))), 40)

    def test_word_count_of_an_edit_counts_added_lines(self):
        posted = "\n".join(" ".join(["old"] * 10) for _ in range(10))
        draft = f"Type: post\nTo: x\nEdits: y\n\n{posted}\nseven new words are on this line\n"
        self.assertEqual(review_gate.word_count(self.text(draft), posted), 7)


class OwnCheckTests(TextCase):
    POST = "Type: post\nTo: https://github.com/o/r/issues/5\n\n{}\n\nAssisted-by: Claude Code (model)\n"

    def test_clean_post_has_no_findings(self):
        self.assertEqual(self.problems(self.POST.format("A plain sentence.")), [])

    def test_em_dash_is_found(self):
        findings = review_gate.own_checks(self.text(self.POST.format("It works — mostly.")))
        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["passage"], "It works — mostly.")

    def test_em_dash_in_code_is_not(self):
        self.assertEqual(self.problems(self.POST.format("The log says `a — b`.")), [])
        self.assertEqual(self.problems(self.POST.format("```\na — b\n```")), [])

    def test_bolded_opening_is_found(self):
        self.assertEqual(len(self.problems(self.POST.format("**Result:** it works."))), 1)
        self.assertEqual(len(self.problems(self.POST.format("- **Result:** it works."))), 1)
        self.assertEqual(self.problems(self.POST.format("It **really** works.")), [])

    def test_bolded_list_label_in_a_document_is_not_a_finding(self):
        label = DOCUMENT.replace("- [ ] a task", "- **Profile.** The unit reads the file.\n- [ ] **Step 1: write the test**")
        self.assertEqual(self.problems(label), [])
        paragraph = DOCUMENT.replace("A sentence in the first section.", "**Result.** It works.")
        self.assertEqual(len(self.problems(paragraph)), 1)

    def test_sentence_opening_with_so_is_found(self):
        for body in ("So the fix works.", "It works. So we ship it.", "- So, it works.", "1. So it works."):
            with self.subTest(body=body):
                findings = review_gate.own_checks(self.text(self.POST.format(body)))
                self.assertEqual([f["problem"] for f in findings], ['a sentence opens with "So"'])
                self.assertEqual(findings[0]["passage"], body)
        for body in ("So far it works.", "It is so easy. Sorry.", "The log says `So what`.", "Do so. Solve it."):
            with self.subTest(body=body):
                self.assertEqual(self.problems(self.POST.format(body)), [])
        document = DOCUMENT.replace("A sentence in the first section.", "So the plan has one task.")
        self.assertEqual(self.problems(document), ['a sentence opens with "So"'])

    def test_field_lines_are_not_checked(self):
        self.assertEqual(review_gate.own_checks(self.text(DOCUMENT)), [])
        # A bolded name with a colon would be a field line, so the opening has none.
        bolded = DOCUMENT.replace("Opening sentence", "**Opening** sentence")
        self.assertEqual(len(review_gate.own_checks(self.text(bolded))), 1)

    def test_mention_is_found_outside_code(self):
        self.assertEqual(len(self.problems(self.POST.format("Please ask @someone."))), 1)
        self.assertEqual(self.problems(self.POST.format("Install `@types/node`.")), [])
        self.assertEqual(self.problems(self.POST.format("Write to dan@djacu.dev.")), [])

    def test_missing_assisted_by_and_claude_co_author(self):
        post = "Type: post\nTo: https://github.com/o/r/issues/5\n\nA sentence.\n"
        self.assertEqual(len(self.problems(post)), 1)
        co_author = self.POST.format("A sentence.\n\nCo-Authored-By: Claude <noreply@anthropic.com>")
        self.assertEqual(len(self.problems(co_author)), 1)

    def test_new_issue_without_rules_is_found(self):
        new_issue = self.POST.replace("/issues/5", "").format("A sentence.")
        self.assertEqual(len(self.problems(new_issue)), 1)
        with_rules = new_issue.replace("\n\nA sentence", "\nRules: template.md\n\nA sentence")
        self.assertEqual(self.problems(with_rules), [])
        self.assertEqual(self.problems(self.POST.format("A sentence.")), [])

    def test_documents_get_no_post_checks(self):
        plan = DOCUMENT + "\nAsk @someone about it.\n"
        self.assertEqual(review_gate.own_checks(self.text(plan)), [])


def run(reviewer, *problems):
    """One reviewer's answer, as add_step takes it."""
    findings = [{"passage": f"passage of {problem}", "problem": problem} for problem in problems]
    return {"reviewer": reviewer, "seconds": 1.5, "cost": 0.25, "model": "model-x", "findings": findings}


class StateCase(TextCase):
    """A test with its own storage directory and one draft file."""

    def setUp(self):
        super().setUp()
        self.state = self.dir / "state"
        patcher = mock.patch.dict(os.environ, {"REVIEW_GATE_STATE": str(self.state)})
        patcher.start()
        self.addCleanup(patcher.stop)
        self.path = self.dir / "draft.md"
        self.path.write_text("Type: post\nTo: x\n\nBody.\n\nAssisted-by: Claude Code (model)\n")

    def record(self):
        return review_gate.load_record(self.path)

    def main(self, *arguments):
        """Run a command; return what it ends with and what it printed."""
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            code = review_gate.main([str(argument) for argument in arguments])
        return code, output.getvalue()


class RecordTests(StateCase):
    def test_new_record_starts_with_substance(self):
        self.assertEqual(review_gate.next_step(self.record(), "A"), "substance")

    def test_reading_follows_substance(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "text", [run("claims")])
        self.assertEqual(review_gate.next_step(record, "A"), "reading")

    def test_open_finding_blocks(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "text", [run("claims", "a fault")])
        self.assertEqual(review_gate.next_step(record, "A"), "open")

    def test_unchanged_text_is_stamped(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "text", [run("claims")])
        review_gate.add_step(record, "reading", "A", "text", [run("reader")])
        self.assertEqual(review_gate.next_step(record, "A"), "stamp")

    def test_text_fixed_between_the_two_steps_is_not_stamped(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "text", [run("claims")])
        review_gate.add_step(record, "reading", "B", "text b", [run("reader")])
        self.assertEqual(review_gate.next_step(record, "B"), "substance")

    def test_next_step_changes_nothing(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "text", [run("claims")])
        review_gate.add_step(record, "reading", "A", "text", [run("reader")])
        before = copy.deepcopy(record)
        for _ in range(10):
            review_gate.next_step(record, "B")
        self.assertEqual(record, before)

    def test_a_step_without_a_reviewer_is_not_a_reading(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "text", [run("claims")])
        review_gate.add_step(record, "reading", "A", "text", [run("reader")])
        self.assertEqual(review_gate.readings(record), 1)
        review_gate.add_step(record, "substance", "B", "text b", [run("claims")])
        review_gate.add_step(record, "reading", "B", "text b", [])
        self.assertEqual(review_gate.readings(record), 1)

    def three_rounds(self):
        record = self.record()
        for checksum in "AB":
            review_gate.add_step(record, "substance", checksum, checksum, [run("claims")])
            review_gate.add_step(record, "reading", checksum, checksum, [run("reader")])
        review_gate.add_step(record, "substance", "C", "C", [run("claims", "late claim")])
        review_gate.add_step(record, "reading", "C", "C", [run("reader", "late habit")])
        return record

    def test_third_round_is_unresolved_and_stamped(self):
        record = self.three_rounds()
        self.assertEqual([f["outcome"] for f in record["findings"]], ["unresolved", "unresolved"])
        self.assertEqual(review_gate.next_step(record, "C"), "stamp")

    def test_earlier_rounds_leave_findings_open(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "early claim")])
        self.assertEqual(record["findings"][0]["outcome"], None)

    def test_a_change_after_a_stamp_starts_a_new_count(self):
        record = self.three_rounds()
        review_gate.write_stamp(record, "C")
        self.assertTrue(review_gate.has_stamp("C"))
        self.assertFalse(review_gate.has_stamp("D"))
        self.assertEqual(review_gate.readings(record), 0)
        self.assertEqual(review_gate.next_step(record, "D"), "substance")
        review_gate.add_step(record, "substance", "D", "D", [run("claims", "new claim")])
        self.assertEqual(record["findings"][-1]["outcome"], None)

    def test_findings_are_numbered_across_steps(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "one", "two")])
        review_gate.resolve(record, "all", "rejected", "reason")
        review_gate.add_step(record, "reading", "A", "A", [run("reader", "three")])
        self.assertEqual([f["number"] for f in record["findings"]], [1, 2, 3])
        self.assertEqual(record["findings"][2]["reviewer"], "reader")
        self.assertEqual(record["steps"][0]["runs"][0]["cost"], 0.25)

    def test_own_finding_that_is_fixed_disappears(self):
        record = self.record()
        dashed = self.text("Type: post\nTo: x\n\nIt works — mostly.\n\nAssisted-by: x\n")
        review_gate.refresh_own_findings(record, dashed)
        self.assertEqual([f["outcome"] for f in record["findings"]], [None])
        review_gate.refresh_own_findings(record, review_gate.read_text(self.path))
        self.assertEqual(record["findings"], [])

    def test_rejected_own_finding_is_not_reported_again(self):
        record = self.record()
        dashed = "Type: post\nTo: x\n\nIt works — mostly.\n\nAssisted-by: x\n"
        review_gate.refresh_own_findings(record, self.text(dashed))
        review_gate.resolve(record, "all", "rejected", "quoted from a log")
        review_gate.refresh_own_findings(record, self.text(dashed))
        self.assertEqual(len(record["findings"]), 1)
        twice = dashed.replace("mostly.", "mostly.\n\nAnd here — too.")
        review_gate.refresh_own_findings(record, self.text(twice))
        self.assertEqual([f["outcome"] for f in record["findings"]], ["rejected", None])

    def test_refresh_leaves_reviewer_findings_alone(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "a fault")])
        review_gate.refresh_own_findings(record, review_gate.read_text(self.path))
        self.assertEqual(len(record["findings"]), 1)

    def test_resolve_needs_a_reason(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "a fault")])
        with self.assertRaises(ValueError):
            review_gate.resolve(record, [1], "rejected", " ")
        with self.assertRaises(ValueError):
            review_gate.resolve(record, [7], "rejected", "reason")
        with self.assertRaises(ValueError):
            review_gate.resolve(record, [1], "unresolved", "reason")

    def test_resolve_takes_several_numbers_and_all(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "one", "two", "three")])
        review_gate.resolve(record, [1, 2], "fixed", "reworded")
        self.assertEqual([f["outcome"] for f in record["findings"]], ["fixed", "fixed", None])
        review_gate.resolve(record, "all", "rejected", "meant")
        self.assertEqual(record["findings"][2]["outcome"], "rejected")
        self.assertEqual(record["findings"][0]["reason"], "reworded")

    def test_record_is_saved_and_loaded(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "a fault")])
        review_gate.save_record(record)
        self.assertEqual(self.record(), record)

    def test_same_file_by_two_spellings_has_one_key(self):
        directory = self.dir / "with space"
        directory.mkdir()
        (directory / "a.md").write_text("x")
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(directory)
        self.assertEqual(review_gate.key("a.md"), review_gate.key(directory / "a.md"))
        self.assertNotEqual(review_gate.key("a.md"), review_gate.key(self.path))

    def test_lock_of_a_dead_process_is_not_alive(self):
        child = subprocess.Popen([sys.executable, "-c", "pass"])
        child.wait()
        lock = self.state / "locks" / review_gate.key(self.path)
        lock.parent.mkdir(parents=True)
        lock.write_text(str(child.pid))
        self.assertFalse(review_gate.lock_alive(self.path))
        with review_gate.locked(self.path):
            self.assertTrue(review_gate.lock_alive(self.path))
        self.assertFalse(lock.exists())

    def test_live_lock_refuses(self):
        with review_gate.locked(self.path):
            with self.assertRaises(review_gate.Refused):
                with review_gate.locked(self.path):
                    pass
            self.assertTrue(review_gate.lock_alive(self.path))


class CommandTests(StateCase):
    def setUp(self):
        super().setUp()
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "open fault", "meant fault")])
        review_gate.save_record(record)

    def test_resolve_command(self):
        code, _ = self.main("resolve", self.path, "2", "rejected", "it", "is", "meant")
        self.assertEqual(code, 0)
        finding = self.record()["findings"][1]
        self.assertEqual((finding["outcome"], finding["reason"]), ("rejected", "it is meant"))
        code, output = self.main("resolve", self.path, "9", "fixed", "reason")
        self.assertEqual(code, 2)
        self.assertIn("9", output)

    def test_status_lists_the_findings(self):
        record = self.record()
        review_gate.resolve(record, [2], "rejected", "it is meant")
        record["findings"].append(dict(record["findings"][0], number=3, problem="late fault", outcome="unresolved"))
        review_gate.save_record(record)
        code, output = self.main("status", self.path)
        self.assertEqual(code, 0)
        self.assertTrue(output.startswith("Next: open"), output)
        is_open, rejected, unresolved = (output.index(name) for name in ("Open:", "Rejected:", "Unresolved:"))
        self.assertTrue(is_open < output.index("open fault") < rejected)
        self.assertTrue(rejected < output.index("meant fault") < output.index("it is meant") < unresolved)
        self.assertTrue(unresolved < output.index("late fault"))

    def test_withdraw_moves_the_record_aside(self):
        code, _ = self.main("withdraw", self.path)
        self.assertEqual(code, 0)
        key = review_gate.key(self.path)
        names = [path.name for path in (self.state / "records").iterdir()]
        self.assertNotIn(f"{key}.json", names)
        self.assertEqual(len([name for name in names if name.startswith(key)]), 1)
        self.assertEqual(self.record()["steps"], [])


# A stand-in for `claude`. It records how it was started and prints the report prepared for its prompt.
CLAUDE_STAND_IN = r"""
import json, os, sys, time

args = sys.argv[1:]
message = sys.stdin.read()
prompt = os.path.basename(args[args.index("--system-prompt-file") + 1])[:-3]
try:
    earlier = [json.loads(line)["prompt"] for line in open(CALLS)].count(prompt)
except FileNotFoundError:
    earlier = 0
call = {"prompt": prompt, "args": args, "cwd": os.getcwd(), "entries": os.listdir("."), "message": message}
call["claudecode"] = os.environ.get("CLAUDECODE")
with open(CALLS, "a") as calls:
    calls.write(json.dumps(call) + "\n")
answer = json.load(open(ANSWERS)).get(prompt, {"findings": []})
if isinstance(answer, list):
    answer = answer[min(earlier, len(answer) - 1)]
time.sleep(answer.get("sleep", 0))
if "raw" in answer:
    print(answer["raw"])
    sys.exit(answer.get("exit", 0))
if "exit" in answer:
    sys.exit(answer["exit"])
report = {
    "is_error": answer.get("is_error", False),
    "structured_output": answer.get("output", {"findings": answer.get("findings", [])}),
    "total_cost_usd": 0.5,
    "modelUsage": {"model-x": {}},
}
print(json.dumps(report))
"""

# A stand-in for `gh` and `glab`. It prints the answer prepared for the path it is asked for.
API_STAND_IN = r"""
import json, os, sys

args = sys.argv[1:]
with open(API_CALLS, "a") as calls:
    calls.write(json.dumps({"tool": os.path.basename(sys.argv[0]), "args": args}) + "\n")
answers = json.load(open(API))
if args[-1] not in answers:
    sys.exit("HTTP 404")
answer = answers[args[-1]]
if isinstance(answer, dict) and "pages" in answer:
    # The real tools print one JSON value for each page, one after the other.
    print("".join(json.dumps(page) for page in answer["pages"]))
else:
    print(json.dumps(answer))
"""

SENTENCE = "The fix was tested on one laptop and it worked there."
BODY = " ".join([SENTENCE] * 5)
ASSISTED = "Assisted-by: Claude Code (model)"
DESIGN = """# A design

**Type:** design

## For the reader

The first sentence of the design.

The second sentence of the design.
"""


def finding(problem):
    return {"passage": f"passage of {problem}", "problem": problem}


def part(message, name):
    """The content of one named part of a message, or None."""
    marker = f"===== {name} =====\n"
    if marker not in message:
        return None
    return message.split(marker, 1)[1].split("\n===== ", 1)[0]


class ReviewCase(StateCase):
    """A test that runs `review` against stand-ins for claude, gh and glab."""

    def setUp(self):
        super().setUp()
        self.bin = self.dir / "bin"
        self.bin.mkdir()
        self.calls_file = self.dir / "calls.jsonl"
        self.api_calls_file = self.dir / "api-calls.jsonl"
        self.answers_file = self.dir / "answers.json"
        self.api_file = self.dir / "api.json"
        self.answers = {}
        self.api = {}
        self.answers_file.write_text("{}")
        self.api_file.write_text("{}")
        paths = (
            f"CALLS = {str(self.calls_file)!r}\nANSWERS = {str(self.answers_file)!r}\n"
            f"API_CALLS = {str(self.api_calls_file)!r}\nAPI = {str(self.api_file)!r}\n"
        )
        for name, source in (("claude", CLAUDE_STAND_IN), ("gh", API_STAND_IN), ("glab", API_STAND_IN)):
            file = self.bin / name
            file.write_text(f"#!{sys.executable}\n{paths}{source}")
            file.chmod(0o755)
        environment = {"PATH": f"{self.bin}{os.pathsep}{os.environ['PATH']}", "CLAUDECODE": "1"}
        patcher = mock.patch.dict(os.environ, environment)
        patcher.start()
        self.addCleanup(patcher.stop)

    def answer(self, prompt, value):
        self.answers[prompt] = value
        self.answers_file.write_text(json.dumps(self.answers))

    def serve(self, path, value):
        self.api[path] = value
        self.api_file.write_text(json.dumps(self.api))

    def calls(self, prompt=None):
        if not self.calls_file.exists():
            return []
        calls = [json.loads(line) for line in self.calls_file.read_text().splitlines()]
        return [call for call in calls if prompt in (None, call["prompt"])]

    def prompts(self):
        return [call["prompt"] for call in self.calls()]

    def api_calls(self):
        if not self.api_calls_file.exists():
            return []
        return [json.loads(line) for line in self.api_calls_file.read_text().splitlines()]

    def post(self, body=BODY, headers="To: x", name="post.md", evidence="The laptop run: seen by the owner."):
        path = self.dir / name
        path.write_text(f"Type: post\n{headers}\n\n{body}\n\n{ASSISTED}\n")
        if evidence:
            review_gate.evidence_path(path).write_text(evidence)
        return path

    def document(self, content=DESIGN, name="design.md"):
        repo = self.dir / "repo"
        (repo / ".git").mkdir(parents=True, exist_ok=True)
        (repo / "docs").mkdir(exist_ok=True)
        path = repo / "docs" / name
        path.write_text(content)
        return path

    def review(self, path, *arguments):
        return self.main("review", path, *arguments)[0]

    def change(self, path, old, new):
        content = path.read_text()
        self.assertIn(old, content)
        path.write_text(content.replace(old, new))

    def stamped(self, path):
        return review_gate.has_stamp(review_gate.checksum(review_gate.read_text(path)))


class ReviewerProcessTests(ReviewCase):
    def test_reviewer_is_started_clean(self):
        path = self.post()
        self.assertEqual(self.review(path), 0)
        call = self.calls("claims")[0]
        for flag in ("-p", "--safe-mode", "--strict-mcp-config", "--no-session-persistence"):
            self.assertIn(flag, call["args"])
        self.assertEqual(call["args"][call["args"].index("--tools") + 1], "")
        self.assertEqual(call["args"][call["args"].index("--output-format") + 1], "json")
        schema = json.loads(call["args"][call["args"].index("--json-schema") + 1])
        self.assertIn("findings", schema["properties"])
        self.assertIsNone(call["claudecode"])
        self.assertEqual(call["entries"], [])
        self.assertNotEqual(pathlib.Path(call["cwd"]).resolve(), path.parent.resolve())

    def test_adversary_gets_read_tools_and_the_deny_rule(self):
        path = self.document()
        self.assertEqual(self.review(path), 0)
        call = self.calls("adversary-source")[0]
        self.assertEqual(call["args"][call["args"].index("--tools") + 1], "Read,Grep,Glob")
        self.assertEqual(call["args"][call["args"].index("--disallowedTools") + 1], "Read(~/.claude/**)")
        self.assertEqual(pathlib.Path(call["cwd"]).resolve(), (self.dir / "repo").resolve())

    def test_message_starts_with_the_limit(self):
        path = self.post()
        self.answer("reader", [{"findings": [finding("a habit")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        self.change(path, "laptop", "desktop")
        self.main("resolve", path, "all", "fixed", "reworded")
        self.assertEqual(self.review(path), 0)
        readers = self.calls("reader")
        self.assertTrue(readers[0]["message"].startswith("At most 8 findings.\n"))
        self.assertTrue(readers[1]["message"].startswith("At most 6 findings.\n"))
        self.assertTrue(self.calls("claims")[0]["message"].startswith("At most 10 findings.\n"))

    def test_findings_above_the_limit_are_dropped(self):
        path = self.document()
        self.answer("adversary-content", {"findings": [finding(f"p{n}") for n in range(20)]})
        self.assertEqual(self.review(path), 1)
        problems = [f["problem"] for f in review_gate.load_record(path)["findings"]]
        self.assertEqual(problems, [f"p{n}" for n in range(12)])

    def test_bad_answers_fail_the_step(self):
        bad = ({"exit": 1}, {"raw": "this is not JSON"}, {"is_error": True}, {"output": {"other": 1}})
        for number, answer in enumerate(bad):
            with self.subTest(answer=answer):
                path = self.post(name=f"post-{number}.md")
                self.answer("claims", answer)
                self.assertEqual(self.review(path), 2)
                self.assertEqual(review_gate.load_record(path)["steps"], [])
                self.assertFalse((self.state / "locks" / review_gate.key(path)).exists())

    def test_slow_reviewer_fails_the_step(self):
        path = self.post()
        self.answer("claims", {"sleep": 3})
        with mock.patch.object(review_gate, "TIME_READER", 1):
            self.assertEqual(self.review(path), 2)
        self.assertEqual(review_gate.load_record(path)["steps"], [])
        self.assertFalse((self.state / "locks" / review_gate.key(path)).exists())

    def failing_plan(self):
        path = self.document(DESIGN.replace("**Type:** design", "**Type:** plan"), "plan.md")
        self.answer("adversary-source", {"findings": [finding("from source")]})
        self.answer("adversary-content", {"findings": [finding("from content")]})
        self.answer("adversary-plan", {"exit": 1})
        self.assertEqual(self.review(path), 2)
        self.assertEqual(len(self.calls()), 3)
        self.answer("adversary-plan", {"findings": [finding("from plan")]})
        return path

    def test_only_the_failed_reviewer_runs_again(self):
        path = self.failing_plan()
        self.assertEqual(self.review(path), 1)
        self.assertEqual(self.prompts()[3:], ["adversary-plan"])
        record = review_gate.load_record(path)
        self.assertEqual(len(record["steps"]), 1)
        problems = sorted(f["problem"] for f in record["findings"])
        self.assertEqual(problems, ["from content", "from plan", "from source"])

    def test_saved_answers_are_dropped_when_the_text_changed(self):
        path = self.failing_plan()
        self.change(path, "second sentence", "other sentence")
        self.assertEqual(self.review(path), 1)
        self.assertEqual(len(self.calls()), 6)

    def test_time_cost_and_model_are_recorded(self):
        path = self.post()
        self.assertEqual(self.review(path), 0)
        runs = [run for step in review_gate.load_record(path)["steps"] for run in step["runs"]]
        self.assertEqual([run["reviewer"] for run in runs], ["claims", "reader"])
        for one in runs:
            self.assertEqual((one["cost"], one["model"]), (0.5, "model-x"))
            self.assertGreater(one["seconds"], 0)


class ReviewCommandTests(ReviewCase):
    def test_review_runs_through_to_a_stamp(self):
        path = self.post()
        self.assertFalse(self.stamped(path))
        self.assertEqual(self.review(path), 0)
        self.assertTrue(self.stamped(path))
        self.assertEqual(self.prompts(), ["claims", "reader"])

    def test_open_findings_stop_the_review(self):
        path = self.post()
        self.answer("claims", {"findings": [finding("says more than the evidence")]})
        code, output = self.main("review", path)
        self.assertEqual(code, 1)
        self.assertIn("says more than the evidence", output)
        self.assertEqual(self.prompts(), ["claims"])
        self.main("resolve", path, "1", "rejected", "the evidence covers it")
        self.assertEqual(self.review(path), 0)
        self.assertEqual(self.prompts(), ["claims", "reader"])

    def test_review_of_a_locked_file_is_refused(self):
        path = self.post()
        lock = self.state / "locks" / review_gate.key(path)
        lock.parent.mkdir(parents=True)
        lock.write_text(str(os.getpid()))
        self.assertEqual(self.review(path), 2)
        self.assertEqual(self.calls(), [])

    def test_own_checks_come_first(self):
        path = self.post(BODY + " It works — mostly.")
        code, output = self.main("review", path)
        self.assertEqual(code, 1)
        self.assertIn("em dash", output)
        self.assertEqual(self.calls(), [])
        self.main("resolve", path, "all", "rejected", "quoted from a log")
        self.assertEqual(self.review(path), 0)
        self.assertEqual(self.prompts()[0], "claims")
        checks = [f for f in review_gate.load_record(path)["findings"] if f["reviewer"] == "checks"]
        self.assertEqual(len(checks), 1)
        second = self.post(BODY + " It works — mostly.", name="second.md")
        self.assertEqual(self.review(second), 1)
        self.change(second, " —", ",")
        self.assertEqual(self.review(second), 0)
        self.assertEqual(review_gate.load_record(second)["findings"], [])

    def test_no_kind_is_refused(self):
        plain = self.dir / "plain.md"
        plain.write_text("# Notes\n\nSome notes.\n")
        self.assertEqual(self.review(plain), 2)
        none = self.document(DESIGN.replace("**Type:** design", "**Type:** none"))
        self.assertEqual(self.review(none), 2)
        self.assertEqual(self.calls(), [])

    def test_post_without_evidence_is_refused(self):
        path = self.post(evidence=None)
        self.assertEqual(self.review(path), 2)
        self.assertEqual(self.calls(), [])

    def test_short_post_runs_only_the_reader(self):
        path = self.post("Fixed in the commit named above, as far as tested.", evidence=None)
        self.assertEqual(self.review(path), 0)
        self.assertEqual(self.prompts(), ["reader"])

    def test_claims_checker_gets_the_evidence(self):
        path = self.post()
        self.review(path)
        message = self.calls("claims")[0]["message"]
        self.assertIn("The laptop run: seen by the owner.", part(message, "EVIDENCE"))
        self.assertIn(SENTENCE, part(message, "TEXT"))
        self.assertIsNone(part(self.calls("reader")[0]["message"], "EVIDENCE"))

    def test_adversary_gets_the_evidence_when_there_is_one(self):
        path = self.document()
        self.review(path)
        self.assertIsNone(part(self.calls("adversary-source")[0]["message"], "EVIDENCE"))
        other = self.document(name="other.md")
        review_gate.evidence_path(other).write_text("The service runs: ran systemctl status.")
        self.review(other)
        self.assertIn("ran systemctl status", part(self.calls("adversary-source")[1]["message"], "EVIDENCE"))

    def test_plan_gets_three_adversaries(self):
        path = self.document(DESIGN.replace("**Type:** design", "**Type:** plan"), "plan.md")
        self.assertEqual(self.review(path), 0)
        prompts = self.prompts()
        self.assertEqual(sorted(prompts[:3]), ["adversary-content", "adversary-plan", "adversary-source"])
        self.assertEqual(prompts[3:], ["reader"])
        design = self.document(name="other.md")
        self.review(design)
        self.assertEqual(sorted(self.prompts()[4:6]), ["adversary-content", "adversary-source"])

    def test_more_adds_an_adversary(self):
        path = self.document()
        self.assertEqual(self.review(path, "--more", "adversary-content", "--more", "adversary-content"), 0)
        self.assertEqual(len(self.calls("adversary-content")), 3)
        runs = review_gate.load_record(path)["steps"][0]["runs"]
        self.assertIn("adversary-content#3", [one["reviewer"] for one in runs])

    def test_more_before_a_reading_step_is_an_error(self):
        path = self.post()
        self.answer("claims", {"findings": [finding("a claim")]})
        self.assertEqual(self.review(path), 1)
        self.main("resolve", path, "all", "rejected", "covered")
        self.assertEqual(self.review(path, "--more", "adversary-source"), 2)
        self.assertEqual(self.prompts(), ["claims"])

    def test_more_on_a_difference_runs_the_named_adversary(self):
        path = self.document()
        self.answer("reader", [{"findings": [finding("a habit")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        self.change(path, "second sentence", "other sentence")
        self.main("resolve", path, "all", "fixed", "reworded")
        self.assertEqual(self.review(path, "--more", "adversary-content"), 0)
        self.assertEqual(len(self.calls("adversary-source")), 2)
        extra = self.calls("adversary-content")
        self.assertEqual(len(extra), 2)
        self.assertIn("other sentence", part(extra[1]["message"], "DIFF"))

    def test_unchanged_post_is_not_read_twice(self):
        path = self.post()
        self.answer("claims", [{"findings": [finding("a claim")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        self.change(path, "laptop", "desktop")
        self.main("resolve", path, "all", "fixed", "reworded")
        self.assertEqual(self.review(path), 0)
        self.assertEqual(self.prompts(), ["claims", "reader", "claims"])
        self.assertTrue(self.stamped(path))
        self.assertEqual(review_gate.readings(review_gate.load_record(path)), 0)

    def reader_finds_then_fixed(self, *first_findings):
        path = self.document()
        self.answer("reader", [{"findings": [finding(f) for f in first_findings]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        self.change(path, "second sentence", "other sentence")
        return path

    def test_second_reading_of_a_document_is_a_difference(self):
        path = self.reader_finds_then_fixed("a habit")
        self.main("resolve", path, "all", "fixed", "reworded")
        self.assertEqual(self.review(path), 0)
        self.assertEqual(len(self.calls("adversary-content")), 1)
        for prompt in ("adversary-source", "reader"):
            first, second = (call["message"] for call in self.calls(prompt))
            self.assertIsNone(part(first, "DIFF"))
            self.assertIn("+The other sentence of the design.", part(second, "DIFF"))
            self.assertIn("The first sentence of the design.", part(second, "TEXT"))
            self.assertIn("The other sentence of the design.", part(second, "TEXT"))

    def test_reader_gets_rejected_findings_with_a_difference(self):
        path = self.reader_finds_then_fixed("a habit", "a term nobody knows")
        self.main("resolve", path, "1", "fixed", "reworded")
        self.main("resolve", path, "2", "rejected", "the owner knows the term")
        self.assertEqual(self.review(path), 0)
        first, second = (call["message"] for call in self.calls("reader"))
        self.assertIsNone(part(first, "REJECTED"))
        self.assertIn("a term nobody knows", part(second, "REJECTED"))
        self.assertNotIn("a habit", part(second, "REJECTED"))

    def test_document_of_ten_words_gets_its_adversaries(self):
        path = self.document("# Short\n\n**Type:** report\n\n## Answer\n\nYes.\n", "report.md")
        self.assertEqual(self.review(path), 0)
        self.assertIn("adversary-source", self.prompts())

    def test_three_rounds_end_in_a_stamp_with_unresolved_findings(self):
        path = self.post()
        self.answer("reader", {"findings": [finding("a habit")]})
        for word in ("desktop", "server"):
            self.assertEqual(self.review(path), 1)
            self.change(path, "laptop" if word == "desktop" else "desktop", word)
            self.main("resolve", path, "all", "fixed", "reworded")
        self.assertEqual(self.review(path), 0)
        self.assertTrue(self.stamped(path))
        outcomes = [f["outcome"] for f in review_gate.load_record(path)["findings"]]
        self.assertEqual(outcomes, ["fixed", "fixed", "unresolved"])
        self.assertEqual(len(self.calls("reader")), 3)

    def test_a_stamped_text_that_changed_is_reviewed_again(self):
        path = self.document()
        self.assertEqual(self.review(path), 0)
        self.change(path, "second sentence", "other sentence")
        self.assertFalse(self.stamped(path))
        self.assertEqual(self.review(path), 0)
        self.assertTrue(self.stamped(path))
        self.assertIn("other sentence", part(self.calls("adversary-source")[1]["message"], "DIFF"))
        self.assertEqual(len(self.calls("adversary-content")), 1)

    def test_reader_of_a_document_gets_the_owner_description(self):
        self.review(self.document())
        self.assertIn("Knows Nix", part(self.calls("reader")[0]["message"], "READER"))

    def test_reader_of_a_post_does_not(self):
        self.review(self.post())
        self.assertIsNone(part(self.calls("reader")[0]["message"], "READER"))

    def test_owner_description_is_copied_once(self):
        self.review(self.document())
        owner = self.state / "owner.md"
        self.assertIn("Knows Nix", owner.read_text())
        owner.write_text("A changed reader.")
        self.review(self.document(name="other.md"))
        self.assertIn("A changed reader.", part(self.calls("reader")[1]["message"], "READER"))


class FetchTests(ReviewCase):
    ISSUE = "https://github.com/o/r/issues/5"

    def serve_issue(self, comments):
        self.serve("repos/o/r/issues/5", {"title": "The title", "body": "The issue body.", "user": {"login": "a"}})
        self.serve("repos/o/r/issues/5/comments", [{"body": c, "user": {"login": "b"}} for c in comments])

    def test_comment_gets_its_thread(self):
        self.serve_issue(["The first comment."])
        self.review(self.post(headers=f"To: {self.ISSUE}"))
        page = part(self.calls("reader")[0]["message"], "PAGE")
        for expected in ("The title", "The issue body.", "The first comment."):
            self.assertIn(expected, page)
        self.assertIsNone(part(self.calls("claims")[0]["message"], "PAGE"))
        self.assertTrue(any("--paginate" in call["args"] for call in self.api_calls()))

    def test_long_thread_keeps_the_last_thirty_comments(self):
        self.serve_issue([f"c{n:02d}." for n in range(40)])
        page = review_gate.fetch_thread(self.ISSUE)
        self.assertIn("c10.", page)
        self.assertIn("c39.", page)
        self.assertNotIn("c09.", page)

    def test_gitlab_work_item_address_is_an_issue(self):
        # Newer GitLab shows an issue under /-/work_items/<n>; its API still serves it as an issue.
        self.serve("projects/g%2Fp/issues/3", {"title": "The title", "description": "The description."})
        self.serve("projects/g%2Fp/issues/3/notes?sort=asc&per_page=100", [])
        self.serve("projects/g%2Fp/issues/3/notes/9", {"body": "posted"})
        address = "https://gitlab.example/g/p/-/work_items/3"
        self.assertIn("The description.", review_gate.fetch_thread(address))
        self.assertEqual(review_gate.fetch_posted(f"{address}#note_9"), "posted")
        post = f"Type: post\nTo: {address}\n\nA plain sentence.\n\nAssisted-by: Claude Code (model)\n"
        self.assertEqual(review_gate.own_checks(self.text(post)), [])

    def test_gitlab_system_notes_are_dropped(self):
        self.serve("projects/g%2Fp/issues/3", {"title": "The title", "description": "The description."})
        notes = [
            {"body": "A real note.", "system": False, "author": {"username": "u"}},
            {"body": "changed the label", "system": True, "author": {"username": "u"}},
        ]
        self.serve("projects/g%2Fp/issues/3/notes?sort=asc&per_page=100", notes)
        page = review_gate.fetch_thread("https://gitlab.example/g/p/-/issues/3")
        self.assertIn("The description.", page)
        self.assertIn("A real note.", page)
        self.assertNotIn("changed the label", page)
        arguments = self.api_calls()[-1]["args"]
        self.assertEqual(arguments[arguments.index("--hostname") + 1], "gitlab.example")
        self.assertIn("--paginate", arguments)

    def test_rules_reach_the_reader(self):
        (self.dir / "template.md").write_text("Fill in the checklist.\n")
        self.review(self.post(headers="To: x\nRules: template.md"))
        self.assertIn("Fill in the checklist.", part(self.calls("reader")[0]["message"], "RULES"))

    def edit(self, posted, body, name="edit.md", evidence=None):
        self.serve("repos/o/r/issues/5", {"title": "The title", "body": posted, "user": {"login": "a"}})
        self.serve("repos/o/r/issues/5/comments", [])
        return self.post(body, f"To: {self.ISSUE}\nEdits: {self.ISSUE}", name, evidence)

    def test_edit_with_only_ticked_boxes_runs_no_reviewer(self):
        posted = f"- [ ] one\n- [ ] two\n\n{ASSISTED}\n"
        path = self.edit(posted, "- [x] one\n- [ ] two")
        self.assertEqual(self.review(path), 0)
        self.assertTrue(self.stamped(path))
        self.assertEqual(self.calls(), [])
        dashed = self.edit(posted, "- [x] one — done\n- [ ] two", "dashed.md")
        self.assertEqual(self.review(dashed), 1)
        self.assertEqual(self.calls(), [])

    def test_edit_is_read_as_a_difference_from_the_posted_text(self):
        posted = f"The old paragraph.\n\n{ASSISTED}\n"
        added = " ".join(["An added paragraph of nine words in this edit."] * 5)
        path = self.edit(posted, f"The old paragraph.\n\n{added}", evidence="Seen by the owner.")
        self.assertEqual(self.review(path), 0)
        for prompt in ("claims", "reader"):
            message = self.calls(prompt)[0]["message"]
            self.assertIn("+" + added, part(message, "DIFF"))
            self.assertIn("The old paragraph.", part(message, "TEXT"))
        short = self.edit(posted, "The old paragraph.\n\nSeven new words are in this edit.", "short.md")
        self.assertEqual(self.review(short), 0)
        self.assertEqual(self.prompts()[2:], ["reader"])

    def test_edit_whose_posted_text_cannot_be_fetched_is_refused(self):
        path = self.post(headers=f"To: {self.ISSUE}\nEdits: {self.ISSUE}")
        self.assertEqual(self.review(path), 2)
        self.assertEqual(self.calls(), [])

    def test_github_and_gitlab_addresses(self):
        gitlab = "https://gitlab.example/g/sub/p/-"
        cases = (
            ("https://github.com/o/r/issues/5", "gh", "repos/o/r/issues/5", {"body": "posted"}),
            ("https://github.com/o/r/pull/7", "gh", "repos/o/r/issues/7", {"body": "posted"}),
            ("https://github.com/o/r/issues/5#issuecomment-11", "gh", "repos/o/r/issues/comments/11", {"body": "posted"}),
            ("https://github.com/o/r/pull/7#discussion_r12", "gh", "repos/o/r/pulls/comments/12", {"body": "posted"}),
            (f"{gitlab}/issues/3", "glab", "projects/g%2Fsub%2Fp/issues/3", {"description": "posted"}),
            (f"{gitlab}/merge_requests/4", "glab", "projects/g%2Fsub%2Fp/merge_requests/4", {"description": "posted"}),
            (f"{gitlab}/issues/3#note_9", "glab", "projects/g%2Fsub%2Fp/issues/3/notes/9", {"body": "posted"}),
        )
        for address, tool, path, answer in cases:
            with self.subTest(address=address):
                self.serve(path, answer)
                self.assertEqual(review_gate.fetch_posted(address), "posted")
                call = self.api_calls()[-1]
                self.assertEqual((call["tool"], call["args"][0], call["args"][-1]), (tool, "api", path))
        self.assertIsNone(review_gate.fetch_thread("https://example.org/forum/topic"))
        with self.assertRaises(review_gate.Refused):
            review_gate.fetch_posted("https://example.org/forum/topic")


class HelperTests(TextCase):
    def test_repo_root(self):
        (self.dir / "repo" / ".git").mkdir(parents=True)
        nested = self.dir / "repo" / "docs" / "plans"
        nested.mkdir(parents=True)
        self.assertEqual(review_gate.repo_root(nested / "a.md"), (self.dir / "repo").resolve())
        with tempfile.TemporaryDirectory() as directory:
            alone = pathlib.Path(directory).resolve() / "a.md"
            if not any((parent / ".git").exists() for parent in alone.parents):
                self.assertEqual(review_gate.repo_root(alone), alone.parent)

    def test_build_message(self):
        message = review_gate.build_message({"TEXT": "The text.\n", "EVIDENCE": "", "PAGE": None}, 8)
        self.assertEqual(message, "At most 8 findings.\n\n===== TEXT =====\nThe text.\n")


class ReviewFindingsTests(ReviewCase):
    """Cases found by the review of the whole change."""

    def test_own_finding_marked_fixed_but_still_there_is_reported_again(self):
        path = self.post(BODY + " It works — mostly.")
        self.assertEqual(self.review(path), 1)
        self.main("resolve", path, "all", "fixed", "removed the dash")
        self.assertEqual(self.review(path), 1)
        self.assertEqual(self.calls(), [])
        self.assertEqual([f["outcome"] for f in review_gate.load_record(path)["findings"]], [None])

    def test_more_that_would_be_dropped_is_an_error(self):
        path = self.document()
        self.assertEqual(self.review(path, "--more", "bogus"), 2)
        self.assertEqual(self.calls(), [])
        self.answer("adversary-source", {"findings": [finding("a wrong path")]})
        self.assertEqual(self.review(path), 1)
        started = len(self.calls())
        self.assertEqual(self.review(path, "--more", "adversary-plan"), 2)
        self.main("resolve", path, "all", "rejected", "the path exists")
        self.assertEqual(self.review(path), 0)
        started = len(self.calls())
        self.assertEqual(self.review(path, "--more", "adversary-content"), 2)
        self.assertEqual(len(self.calls()), started)

    def test_more_on_a_half_done_step_is_an_error(self):
        path = self.document(DESIGN.replace("**Type:** design", "**Type:** plan"), "plan.md")
        self.answer("adversary-plan", {"exit": 1})
        self.assertEqual(self.review(path), 2)
        self.answer("adversary-plan", {"findings": []})
        started = len(self.calls())
        self.assertEqual(self.review(path, "--more", "adversary-content"), 2)
        self.assertEqual(len(self.calls()), started)
        self.assertEqual(self.review(path), 0)

    def test_address_variants_get_the_thread(self):
        self.serve("repos/o/r/issues/5", {"title": "The title", "body": "The issue body.", "user": {"login": "a"}})
        self.serve("repos/o/r/issues/5/comments", [])
        variants = (
            "https://github.com/o/r/issues/5/",
            "https://github.com/o/r/issues/5?x=1",
            "https://github.com/o/r/pull/5/files",
            "http://github.com/o/r/issues/5",
            "https://www.github.com/o/r/issues/5",
            "https://github.com/o/r/issues/5#issue-99",
            "https://github.com/o/r/pull/5#pullrequestreview-9",
        )
        for address in variants:
            with self.subTest(address=address):
                self.assertIn("The title", review_gate.fetch_thread(address))
        self.assertEqual(review_gate.fetch_posted("https://github.com/o/r/issues/5/"), "The issue body.")
        with self.assertRaises(review_gate.Refused):
            review_gate.fetch_posted("https://github.com/o/r/pull/5#pullrequestreview-9")
        self.review(self.post(headers="To: https://github.com/o/r/issues/5 "))
        self.assertIn("The title", part(self.calls("reader")[0]["message"], "PAGE"))

    def test_gitlab_address_variants(self):
        self.serve("projects/g%2Fp/merge_requests/4", {"title": "The title", "description": "The description."})
        self.serve("projects/g%2Fp/merge_requests/4/notes?sort=asc&per_page=100", [])
        for tail in ("", "/", "/diffs", "?tab=x"):
            with self.subTest(tail=tail):
                page = review_gate.fetch_thread(f"https://gitlab.example/g/p/-/merge_requests/4{tail}")
                self.assertIn("The description.", page)

    def test_thread_that_cannot_be_fetched_is_an_own_finding(self):
        post = "Type: post\nTo: https://codeberg.org/o/r/issues/5\n\nA sentence.\n\nAssisted-by: x\n"
        problems = [f["problem"] for f in review_gate.own_checks(self.text(post))]
        self.assertEqual(len(problems), 1)
        self.assertIn("cannot be fetched", problems[0])

    def test_pages_of_an_answer_are_joined(self):
        self.serve("repos/o/r/issues/5", {"title": "The title", "body": "Body.", "user": {"login": "a"}})
        pages = [[{"body": f"c{n:02d}.", "user": {"login": "b"}} for n in range(start, start + 20)] for start in (0, 20)]
        self.serve("repos/o/r/issues/5/comments", {"pages": pages})
        page = review_gate.fetch_thread("https://github.com/o/r/issues/5")
        self.assertIn("c39.", page)
        self.assertIn("c10.", page)
        self.assertNotIn("c09.", page)

    def test_missing_file_ends_with_2(self):
        for command in ("review", "status"):
            code, output = self.main(command, self.dir / "nope.md")
            self.assertEqual(code, 2, output)
            self.assertNotIn("Traceback", output)

    def test_missing_rules_file_is_refused_before_any_reviewer(self):
        path = self.post(headers="To: x\nRules: nope.md")
        self.assertEqual(self.review(path), 2)
        self.assertEqual(self.calls(), [])

    def test_two_rules_files_reach_the_reader(self):
        (self.dir / "template.md").write_text("Fill in the checklist.\n")
        (self.dir / "contributing.md").write_text("Sign your commits.\n")
        self.review(self.post(headers="To: x\nRules: template.md\nRules: contributing.md"))
        rules = part(self.calls("reader")[0]["message"], "RULES")
        self.assertIn("Fill in the checklist.", rules)
        self.assertIn("Sign your commits.", rules)

    def test_claude_not_found_fails_the_step(self):
        path = self.post()
        (self.bin / "claude").unlink()
        with mock.patch.dict(os.environ, {"PATH": str(self.bin)}):
            code, output = self.main("review", path)
        self.assertEqual(code, 2, output)
        self.assertEqual(review_gate.load_record(path)["steps"], [])
        self.assertFalse((self.state / "locks" / review_gate.key(path)).exists())

    def test_reviewer_error_message_names_a_cause(self):
        path = self.post()
        self.answer("claims", {"raw": "the account is over its limit", "exit": 1})
        code, output = self.main("review", path)
        self.assertEqual(code, 2)
        self.assertIn("over its limit", output)

    def test_forty_words_need_evidence(self):
        words = " ".join(["word"] * 39)
        self.assertEqual(self.review(self.post(words, name="a.md", evidence=None)), 0)
        self.assertEqual(self.prompts(), ["reader"])
        self.assertEqual(self.review(self.post(words + " more", name="b.md", evidence=None)), 2)

    def test_edit_with_a_title_is_refused(self):
        self.serve("repos/o/r/issues/5", {"title": "The title", "body": "- [ ] one", "user": {"login": "a"}})
        address = "https://github.com/o/r/issues/5"
        path = self.post("- [x] one", f"To: {address}\nTitle: New title\nEdits: {address}", evidence=None)
        self.assertEqual(self.review(path), 2)
        self.assertEqual(self.calls(), [])

    def test_rejected_own_findings_are_not_sent_to_the_reader(self):
        path = self.document(DESIGN + "\nThe log says a — b.\n")
        self.answer("reader", [{"findings": [finding("a habit")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        self.main("resolve", path, "all", "rejected", "quoted from a log")
        self.assertEqual(self.review(path), 1)
        self.change(path, "second sentence", "other sentence")
        self.main("resolve", path, "all", "rejected", "the owner knows it")
        self.assertEqual(self.review(path), 0)
        rejected = part(self.calls("reader")[1]["message"], "REJECTED")
        self.assertIn("a habit", rejected)
        self.assertNotIn("em dash", rejected)

    def test_status_names_the_next_step(self):
        path = self.post()
        self.answer("claims", {"findings": [finding("a claim")]})
        self.review(path)
        self.assertTrue(self.main("status", path)[1].startswith("Next: open"))
        self.main("resolve", path, "all", "rejected", "covered")
        self.assertTrue(self.main("status", path)[1].startswith("Next: reading"))


class TextFindingsTests(TextCase):
    """Cases found by the review of the whole change."""

    def test_text_right_after_the_header_is_part_of_the_body(self):
        text = self.text("Type: post\nTo: x \nFirst paragraph.\n\nSecond paragraph.\n")
        self.assertEqual(text.headers["To"], ["x"])
        self.assertIn("First paragraph.", text.body)
        self.assertIn("Second paragraph.", text.body)

    def test_passage_is_the_line_as_written(self):
        line = "The `log` says a — b."
        findings = review_gate.own_checks(self.text(f"Type: post\nTo: x\n\n{line}\n\nAssisted-by: x\n"))
        self.assertEqual([f["passage"] for f in findings], [line])

    def test_checksum_ignores_ticks_in_numbered_lists(self):
        numbered = DOCUMENT + "\n1. [ ] a numbered task\n"
        self.assertEqual(self.checksum(numbered), self.checksum(numbered.replace("1. [ ]", "1. [x]")))

    def test_ticks_count_in_a_draft(self):
        draft = "Type: post\nTo: x\n\n- [ ] one\n"
        self.assertNotEqual(self.checksum(draft), self.checksum(draft.replace("[ ]", "[x]")))

    def test_lower_case_co_author_line_is_found(self):
        post = "Type: post\nTo: x\n\nA sentence.\n\nco-authored-by: Claude <x@y.z>\n\nAssisted-by: x\n"
        self.assertEqual(len(review_gate.own_checks(self.text(post))), 1)


class EvidenceTests(ReviewCase):
    """A change to the evidence file is checked before the stamp, like a change to the text."""

    def test_changed_evidence_is_not_stamped(self):
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims")], evidence="e1")
        review_gate.add_step(record, "reading", "A", "A", [run("reader")])
        self.assertEqual(review_gate.next_step(record, "A", "e1"), "stamp")
        self.assertEqual(review_gate.next_step(record, "A", "e2"), "substance")

    def test_fix_in_the_evidence_file_is_checked_again(self):
        path = self.post()
        self.answer("claims", [{"findings": [finding("not in the evidence")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        evidence = review_gate.evidence_path(path)
        evidence.write_text(evidence.read_text() + "\nThe second machine: seen by the owner.\n")
        self.main("resolve", path, "all", "fixed", "added the entry")
        self.assertEqual(self.review(path), 0)
        self.assertEqual(self.prompts(), ["claims", "reader", "claims"])
        self.assertIn("The second machine", part(self.calls("claims")[1]["message"], "EVIDENCE"))
        self.assertTrue(self.stamped(path))

    def test_unchanged_evidence_is_not_checked_again(self):
        path = self.post()
        self.answer("claims", [{"findings": [finding("not in the evidence")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        self.main("resolve", path, "all", "rejected", "the evidence covers it")
        self.assertEqual(self.review(path), 0)
        self.assertEqual(self.prompts(), ["claims", "reader"])

    def test_changed_evidence_of_a_document_runs_the_source_adversary_again(self):
        path = self.document()
        evidence = review_gate.evidence_path(path)
        evidence.write_text("The service runs: ran systemctl status.\n")
        self.answer("adversary-source", [{"findings": [finding("says more than the evidence")]}, {"findings": []}])
        self.assertEqual(self.review(path), 1)
        evidence.write_text("The service runs: ran systemctl status, which printed active.\n")
        self.main("resolve", path, "all", "fixed", "gave the output")
        self.assertEqual(self.review(path), 0)
        again = self.calls("adversary-source")[1]["message"]
        self.assertIn("printed active", part(again, "EVIDENCE"))
        self.assertIn("The first sentence of the design.", part(again, "TEXT"))
        self.assertEqual(len(self.calls("adversary-content")), 1)
        self.assertEqual(len(self.calls("reader")), 1)

    def test_saved_answers_are_dropped_when_the_evidence_changed(self):
        path = self.post()
        self.answer("claims", {"exit": 1})
        self.assertEqual(self.review(path), 2)
        pending = review_gate.load_record(path)["pending"]
        review_gate.evidence_path(path).write_text("Other evidence.\n")
        self.answer("claims", {"findings": []})
        self.assertEqual(self.review(path), 0)
        self.assertNotEqual(review_gate.load_record(path)["steps"][0]["evidence"], pending["evidence"])


class RecordFindingsTests(StateCase):
    def test_findings_after_the_third_reading_stay_unresolved(self):
        record = self.record()
        for checksum in "ABC":
            review_gate.add_step(record, "substance", checksum, checksum, [run("claims")])
            review_gate.add_step(record, "reading", checksum, checksum, [run("reader")])
        self.assertEqual(review_gate.readings(record), 3)
        review_gate.add_step(record, "substance", "D", "D", [run("claims", "a late claim")])
        self.assertEqual(record["findings"][-1]["outcome"], "unresolved")


class JudgeTests(ReviewCase):
    OBJECTIONS = "1. The first objection, in the owner's words.\n\n2. The second objection.\n"
    VERDICTS = [{"objection": 1, "raised": "yes", "finding": 2}, {"objection": 2, "raised": "no", "finding": 0}]

    def judge(self):
        """Run `judge` on a record with two findings; return what it ends with and what it printed."""
        record = self.record()
        review_gate.add_step(record, "substance", "A", "A", [run("claims", "a claim without support")])
        review_gate.add_step(record, "reading", "A", "A", [run("reader", "a habit of wording")])
        review_gate.save_record(record)
        objections = self.dir / "objections.md"
        objections.write_text(self.OBJECTIONS)
        self.answer("judge", {"output": {"verdicts": self.VERDICTS}})
        return self.main("judge", objections, self.path)

    def test_judge_sends_objections_and_findings(self):
        self.assertEqual(self.judge()[0], 0)
        message = self.calls("judge")[0]["message"]
        self.assertIn("The first objection, in the owner's words.", part(message, "OBJECTIONS"))
        self.assertIn("The second objection.", part(message, "OBJECTIONS"))
        findings = part(message, "FINDINGS")
        self.assertIn("1. passage of a claim without support\n   a claim without support", findings)
        self.assertIn("2. passage of a habit of wording\n   a habit of wording", findings)

    def test_judge_is_started_without_tools(self):
        self.judge()
        call = self.calls("judge")[0]
        self.assertEqual(call["args"][call["args"].index("--tools") + 1], "")
        self.assertEqual(call["entries"], [])

    def test_judge_prints_the_verdicts(self):
        code, output = self.judge()
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(output), self.VERDICTS)

    def test_judge_refuses_an_answer_it_cannot_use(self):
        bad = (
            [{"objection": 1, "raised": "maybe", "finding": 1}],
            [{"objection": 1, "raised": "yes", "finding": 99}],
            [{"objection": 1, "raised": "no", "finding": 2}],
            [{"objection": 1, "raised": "yes", "finding": 0}],
            [{"objection": 2, "raised": "yes", "finding": 1}],
            [{"objection": 1, "raised": "yes", "finding": 1}, {"objection": 1, "raised": "no", "finding": 0}],
            [{"objection": "one", "raised": "yes", "finding": 1}],
            ["text"],
        )
        for verdicts in bad:
            with self.subTest(verdicts=verdicts):
                self.VERDICTS = verdicts
                code, output = self.judge()
                self.assertEqual(code, 2)
                self.assertIn("judge", output)

    def test_judge_without_a_record_fails(self):
        objections = self.dir / "objections.md"
        objections.write_text(self.OBJECTIONS)
        self.assertEqual(self.main("judge", objections, self.path)[0], 2)
        self.assertEqual(self.calls("judge"), [])


PLUGIN = pathlib.Path(review_gate.__file__).resolve().parent / "plugin"


class HookCase(StateCase):
    def hook(self, name, event):
        """Run one hook with an event on standard input; return what it ends with and what it printed."""
        payload = event if isinstance(event, str) else json.dumps(event)
        with mock.patch("sys.stdin", io.StringIO(payload)):
            return self.main("hook", name)


class TrialHookTests(HookCase):
    def test_trial_hook_writes_the_file_and_the_line(self):
        code, output = self.hook("session-start", {"session_id": "s1", "hook_event_name": "SessionStart"})
        self.assertEqual(code, 0)
        self.assertIn("s1", (self.state / "hooks-loaded").read_text())
        self.assertEqual(json.loads(output), {"systemMessage": "review-gate: hooks loaded"})

    def test_a_failing_hook_lets_claude_go_on(self):
        code, output = self.hook("session-start", "this is not JSON")
        self.assertEqual((code, output), (0, ""))
        self.assertIn("session-start", (self.state / "hook-errors.log").read_text())
        self.assertFalse((self.state / "hooks-loaded").exists())

    def test_hook_never_ends_with_an_error(self):
        event = {"session_id": "s1", "hook_event_name": "SessionStart"}
        self.assertEqual(self.hook("no-such-hook", event), (0, ""))
        unreadable = mock.Mock()
        unreadable.read.side_effect = UnicodeDecodeError("utf-8", b"\xff", 0, 1, "invalid start byte")
        with mock.patch("sys.stdin", unreadable):
            self.assertEqual(self.main("hook", "session-start"), (0, ""))
        # The storage directory cannot be created below a file, so the hook cannot even write its log.
        with mock.patch.dict(os.environ, {"REVIEW_GATE_STATE": str(self.path / "state")}):
            self.assertEqual(self.hook("session-start", event), (0, ""))


class PluginFileTests(unittest.TestCase):
    def test_hooks_file_is_valid(self):
        hooks = json.loads((PLUGIN / "hooks" / "hooks.json").read_text())["hooks"]
        commands = [hook["command"] for groups in hooks.values() for group in groups for hook in group["hooks"]]
        self.assertTrue(commands)
        for command in commands:
            self.assertTrue(command.startswith("@review-gate@ hook "), command)

    def test_manifest_names_the_plugin(self):
        manifest = json.loads((PLUGIN / ".claude-plugin" / "plugin.json").read_text())
        self.assertEqual(manifest["name"], "review-gate")

    def test_skill_has_a_name_and_a_description(self):
        lines = (PLUGIN / "skills" / "reviewing-drafts" / "SKILL.md").read_text().split("\n")
        self.assertEqual(lines[0], "---")
        block = lines[1 : lines.index("---", 1)]
        self.assertIn("name: reviewing-drafts", block)
        self.assertTrue(any(line.startswith("description: Use when") for line in block), block)
        self.assertLessEqual(len(lines), 130)

    def test_every_reviewer_has_a_prompt(self):
        for name in ("claims", "reader", "owner", "judge", *review_gate.ADVERSARIES):
            self.assertTrue((PLUGIN / "prompts" / f"{name}.md").is_file(), name)


if __name__ == "__main__":
    unittest.main()
