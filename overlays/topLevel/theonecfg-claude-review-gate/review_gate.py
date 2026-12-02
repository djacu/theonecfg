"""Review drafts and documents with clean reviewer processes, and stamp the reviewed text."""

import argparse
import concurrent.futures
import contextlib
import dataclasses
import difflib
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse

DRAFT_KINDS = ("post", "commit-message")
DOCUMENT_KINDS = ("design", "plan", "report", "none")
HEADER_NAMES = ("Type", "To", "Title", "Edits", "Rules")

FIELD_LINE = re.compile(r"\*\*[^*]+:\*\*")
TYPE_LINE = re.compile(r"\*\*Type:\*\* (\w+)\s*$")
BOLD_OPENING = re.compile(r"\s*(?:[-*+]|\d+[.)])?\s*(?:\[[ xX]\]\s*)?\*\*[^*]+\*\*")
LIST_ITEM = re.compile(r"\s*(?:[-*+]|\d+[.)])\s")
SO_OPENING = re.compile(r"(?:^\s*(?:(?:[-*+]|\d+[.)]) )?(?:\[[ xX]\] )?|(?<=[.!?] ))So[ ,](?!far\b|long as\b)")
MENTION = re.compile(r"(?<![\w/.])@[A-Za-z0-9][A-Za-z0-9-]*")
CODE_SPAN = re.compile(r"`[^`]*`")
EXISTING_THREAD = re.compile(r"/(issues|pull|merge_requests|work_items)/\d+")
EM_DASH = "—"


@dataclasses.dataclass
class Text:
    kind: str
    headers: dict[str, list[str]]
    body: str


def read_text(path) -> Text:
    """Return the kind of the text in a file and the part of it that is reviewed."""
    lines = pathlib.Path(path).read_text().replace("\r\n", "\n").split("\n")
    if lines[0].rstrip() in [f"Type: {kind}" for kind in DRAFT_KINDS]:
        # The header ends at the first line that is not a header line, so no text can hide in it.
        headers: dict[str, list[str]] = {}
        rest = list(lines)
        while rest and rest[0].partition(": ")[1] and rest[0].partition(": ")[0] in HEADER_NAMES:
            name, _, value = rest.pop(0).partition(": ")
            headers.setdefault(name, []).append(value.strip())
        while rest and not rest[0].strip():
            rest.pop(0)
        title = headers.get("Title", [])
        body = "\n".join(title + [""] * len(title) + rest)
        return Text(headers["Type"][0], headers, body)
    for line in _above_first_heading(lines):
        match = TYPE_LINE.match(line)
        if match and match.group(1) in DOCUMENT_KINDS:
            return Text(match.group(1), {}, "\n".join(lines))
    return Text("", {}, "\n".join(lines))


def _above_first_heading(lines):
    for line in lines:
        if line.startswith("## "):
            return
        yield line


def _field_line_numbers(text: Text) -> set[int]:
    """The field lines of a document, such as its status, which are neither reviewed nor checksummed."""
    if text.kind not in DOCUMENT_KINDS:
        return set()
    above = _above_first_heading(text.body.split("\n"))
    return {number for number, line in enumerate(above) if FIELD_LINE.match(line)}


def _normalised(body: str) -> list[str]:
    lines = [line.rstrip() for line in body.replace("\r\n", "\n").split("\n")]
    while lines and not lines[-1]:
        lines.pop()
    return lines


def checksum(text: Text) -> str:
    """The name of a text's stamp: unchanged by line endings, field lines and ticked boxes."""
    skipped = _field_line_numbers(text)
    lines = [line for number, line in enumerate(_normalised(text.body)) if number not in skipped]
    if text.kind in DOCUMENT_KINDS:
        lines = _untick(lines)
    return hashlib.sha256("\n".join(lines).encode()).hexdigest()


def word_count(text: Text, posted=None) -> int:
    """Count the words that the forty-word rule is about."""
    lines = _normalised(text.body)[len(text.headers.get("Title", [])) :]
    if posted is not None:
        old = set(_normalised(posted))
        lines = [line for line in lines if line not in old]
    return sum(len(line.split()) for line in lines if not line.startswith("Assisted-by:"))


def evidence_path(path) -> pathlib.Path:
    path = pathlib.Path(path)
    return path.with_name(path.stem + ".evidence.md")


def is_evidence(path) -> bool:
    return pathlib.Path(path).name.endswith(".evidence.md")


def evidence_checksum(path) -> str:
    """A checksum of the evidence file of a text, or nothing when it has none."""
    file = evidence_path(path)
    if not file.exists():
        return ""
    return hashlib.sha256("\n".join(_normalised(file.read_text())).encode()).hexdigest()


def own_checks(text: Text) -> list[dict]:
    """The checks that need no judgement. Code and the field lines of a document are not checked."""
    findings = []

    def found(line, problem):
        findings.append({"passage": line.strip(), "problem": problem})

    skipped = _field_line_numbers(text)
    written = _normalised(text.body)
    lines = []
    fenced = False
    for number, line in enumerate(written):
        if line.lstrip().startswith(("```", "~~~")):
            fenced = not fenced
            lines.append("")
        elif fenced or number in skipped:
            lines.append("")
        else:
            lines.append(CODE_SPAN.sub("", line))
    is_draft = text.kind in DRAFT_KINDS
    # A line is checked without its code, and reported as it is written, so that it can be found.
    for number, line in enumerate(lines):
        if EM_DASH in line:
            found(written[number], "em dash")
        opens = number == 0 or not lines[number - 1] or LIST_ITEM.match(line)
        # In a document a list item may open with a bolded label, as plan steps and lists of decisions do.
        if opens and BOLD_OPENING.match(line) and (is_draft or not LIST_ITEM.match(line)):
            found(written[number], "a paragraph or list item opens with a bolded phrase")
        if SO_OPENING.search(line):
            found(written[number], 'a sentence opens with "So"')
        if is_draft:
            for mention in MENTION.findall(line):
                found(written[number], f"mention {mention} notifies that account")
            if line.lower().startswith("co-authored-by:") and "claude" in line.lower():
                found(written[number], "Co-Authored-By line for Claude")
    if is_draft:
        last = next((line for line in reversed(lines) if line), "")
        if not last.startswith("Assisted-by:"):
            found(last, "the last line is not an Assisted-by line")
    to = (text.headers.get("To") or [""])[0]
    if text.kind == "post" and to.startswith("http"):
        if not EXISTING_THREAD.search(to):
            if not text.headers.get("Rules"):
                found(f"To: {to}", "a new issue or request names no Rules file with the project's template or rules")
        elif not (GITHUB.match(to) or GITLAB.match(to)):
            found(
                f"To: {to}",
                "the thread at this address cannot be fetched, since only GitHub and GitLab addresses are, "
                "so the reading reviewer will not see what the post answers",
            )
    return findings


class Refused(Exception):
    """The program will not do what was asked; the message says why."""


def state() -> pathlib.Path:
    """The storage directory. Read on every call so that a test can point it elsewhere."""
    return pathlib.Path(os.environ.get("REVIEW_GATE_STATE") or "~/.local/state/claude-review-gate").expanduser()


def key(path) -> str:
    return hashlib.sha256(str(pathlib.Path(path).resolve()).encode()).hexdigest()[:16]


def _record_file(path) -> pathlib.Path:
    return state() / "records" / f"{key(path)}.json"


def load_record(path) -> dict:
    file = _record_file(path)
    if file.exists():
        return json.loads(file.read_text())
    return {"path": str(pathlib.Path(path).resolve()), "steps": [], "findings": [], "stamped_at": 0, "pending": None}


def save_record(record: dict) -> None:
    file = _record_file(record["path"])
    file.parent.mkdir(parents=True, exist_ok=True)
    temporary = file.with_suffix(".tmp")
    temporary.write_text(json.dumps(record, indent=1))
    temporary.replace(file)


def _last(record: dict, kind: str):
    return next((step for step in reversed(record["steps"]) if step["type"] == kind), None)


def next_step(record: dict, checksum: str, evidence: str = "") -> str:
    """What a review does next. Changes nothing, so asking cannot use up a reading."""
    if any(finding["outcome"] is None for finding in record["findings"]):
        return "open"
    steps = record["steps"]
    if steps and steps[-1]["type"] == "substance":
        return "reading"
    substance = _last(record, "substance")
    if steps and checksum == substance["checksum"] == _last(record, "reading")["checksum"]:
        # A fix made only in the evidence file has to be read by a substance step too.
        if substance.get("evidence", "") == evidence:
            return "stamp"
    return "substance"


def readings(record: dict) -> int:
    """The reading steps that ran a reviewer since the last stamp."""
    return sum(1 for step in record["steps"][record["stamped_at"] :] if step["type"] == "reading" and step["runs"])


def _add_finding(record: dict, step, reviewer: str, finding: dict, outcome=None) -> None:
    number = max((f["number"] for f in record["findings"]), default=0) + 1
    record["findings"].append(
        {
            "number": number,
            "step": step,
            "reviewer": reviewer,
            "passage": finding["passage"],
            "problem": finding["problem"],
            "outcome": outcome,
            "reason": "",
        }
    )


def add_step(record: dict, kind: str, checksum: str, body: str, runs: list, evidence: str = "") -> None:
    """Record a finished step. The third reading and the substance step before it end the review."""
    outcome = "unresolved" if readings(record) >= 2 else None
    for run in runs:
        for finding in run["findings"]:
            _add_finding(record, len(record["steps"]), run["reviewer"], finding, outcome)
    summaries = [{name: run[name] for name in ("reviewer", "seconds", "cost", "model")} for run in runs]
    step = {"type": kind, "checksum": checksum, "evidence": evidence, "body": body, "runs": summaries}
    record["steps"].append(step)
    record["pending"] = None


def refresh_own_findings(record: dict, text: Text) -> None:
    """Replace the open findings of the program's own checks with what the checks find now."""
    # Only a rejected finding is kept. One marked as fixed is either gone or found again.
    record["findings"] = [f for f in record["findings"] if f["reviewer"] != "checks" or f["outcome"] == "rejected"]
    rejected = {(f["problem"], f["passage"]) for f in record["findings"] if f["reviewer"] == "checks"}
    for finding in own_checks(text):
        if (finding["problem"], finding["passage"]) not in rejected:
            _add_finding(record, None, "checks", finding)


def resolve(record: dict, numbers, outcome: str, reason: str) -> None:
    if outcome not in ("fixed", "rejected"):
        raise ValueError(f"the outcome is fixed or rejected, not {outcome}")
    if not reason.strip():
        raise ValueError("a reason is required")
    by_number = {finding["number"]: finding for finding in record["findings"]}
    if numbers == "all":
        numbers = [number for number, finding in by_number.items() if finding["outcome"] is None]
    missing = [number for number in numbers if number not in by_number]
    if missing:
        raise ValueError(f"no finding has the number {missing[0]}")
    for number in numbers:
        by_number[number].update(outcome=outcome, reason=reason.strip())


def has_stamp(checksum: str) -> bool:
    return (state() / "stamps" / checksum).exists()


def write_stamp(record: dict, checksum: str) -> None:
    file = state() / "stamps" / checksum
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(json.dumps({"path": record["path"], "time": time.strftime("%Y-%m-%dT%H:%M:%S%z")}))
    record["stamped_at"] = len(record["steps"])


def _lock_file(path) -> pathlib.Path:
    return state() / "locks" / key(path)


def lock_alive(path) -> bool:
    try:
        os.kill(int(_lock_file(path).read_text()), 0)
    except (FileNotFoundError, ValueError, ProcessLookupError):
        return False
    except PermissionError:
        return True
    return True


@contextlib.contextmanager
def locked(path):
    """Hold the lock of a file for the length of a review."""
    if lock_alive(path):
        raise Refused(f"a review of {path} is already running")
    file = _lock_file(path)
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(str(os.getpid()))
    try:
        yield
    finally:
        file.unlink(missing_ok=True)


class ReviewFailed(Exception):
    """A reviewer process did not give an answer the program can use."""


PROMPTS = pathlib.Path(__file__).resolve().parent / "plugin" / "prompts"
ADVERSARIES = ("adversary-source", "adversary-content", "adversary-plan")
LIMITS = {"claims": 10, "adversary-source": 30, "adversary-content": 12, "adversary-plan": 12}
FIRST_READING_LIMIT = 8
LATER_READING_LIMIT = 6
TIME_READER = 600
TIME_ADVERSARY = 1800
KEPT_COMMENTS = 30
FINDINGS_SCHEMA = {
    "type": "object",
    "properties": {
        "findings": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {"passage": {"type": "string"}, "problem": {"type": "string"}},
                "required": ["passage", "problem"],
                "additionalProperties": False,
            },
        }
    },
    "required": ["findings"],
    "additionalProperties": False,
}


def run_process(prompt, message: str, cwd, arguments: list, schema: dict, seconds: int) -> dict:
    """Start one clean Claude process and return the data it answered with."""
    command = ["claude", "-p", "--safe-mode", "--strict-mcp-config", "--no-session-persistence"]
    command += ["--system-prompt-file", str(prompt), "--output-format", "json", "--json-schema", json.dumps(schema)]
    environment = {name: value for name, value in os.environ.items() if name != "CLAUDECODE"}
    name = pathlib.Path(prompt).stem
    start = time.monotonic()
    try:
        done = subprocess.run(
            command + arguments, input=message, capture_output=True, text=True, cwd=cwd, env=environment, timeout=seconds
        )
    except subprocess.TimeoutExpired:
        raise ReviewFailed(f"{name} did not answer within {seconds} seconds") from None
    except OSError as error:
        raise ReviewFailed(f"{name} could not be started: {error}") from None
    if done.returncode != 0:
        cause = (done.stderr.strip() or done.stdout.strip())[-300:]
        raise ReviewFailed(f"{name} ended with {done.returncode}: {cause}")
    try:
        report = json.loads(done.stdout)
    except ValueError:
        raise ReviewFailed(f"{name} did not print a report: {done.stdout.strip()[:300]}") from None
    if not isinstance(report, dict) or report.get("is_error") or not isinstance(report.get("structured_output"), dict):
        raise ReviewFailed(f"{name} reported an error or no answer in the form asked for")
    return {
        "output": report["structured_output"],
        "seconds": round(time.monotonic() - start, 2),
        "cost": report.get("total_cost_usd"),
        "model": ", ".join(report.get("modelUsage") or {}),
    }


def run_reviewer(name: str, message: str, cwd, limit: int) -> dict:
    """Run one reviewer. An adversary may read the files under cwd; any other reviewer sees no files."""
    prompt = PROMPTS / f"{name.split('#')[0]}.md"
    if prompt.stem in ADVERSARIES:
        arguments = ["--tools", "Read,Grep,Glob", "--disallowedTools", "Read(~/.claude/**)"]
        result = run_process(prompt, message, cwd, arguments, FINDINGS_SCHEMA, TIME_ADVERSARY)
    else:
        with tempfile.TemporaryDirectory() as empty:
            result = run_process(prompt, message, empty, ["--tools", ""], FINDINGS_SCHEMA, TIME_READER)
    findings = result["output"].get("findings")
    if not isinstance(findings, list) or not all(
        isinstance(f, dict) and isinstance(f.get("passage"), str) and isinstance(f.get("problem"), str) for f in findings
    ):
        raise ReviewFailed(f"{name} returned no list of findings")
    return {"findings": findings[:limit], "seconds": result["seconds"], "cost": result["cost"], "model": result["model"]}


def build_message(parts: dict, limit: int) -> str:
    """The message a reviewer gets: its limit, then each part that applies under a line that names it."""
    named = [f"===== {name} =====\n{content.rstrip()}\n" for name, content in parts.items() if content]
    return "\n".join([f"At most {limit} findings.\n"] + named)


def repo_root(path) -> pathlib.Path:
    """The nearest directory above a document that holds a .git entry, or the document's own directory."""
    path = pathlib.Path(path).resolve()
    return next((parent for parent in path.parents if (parent / ".git").exists()), path.parent)


# An address may carry a further path such as /files, a query and an anchor. The last group is the anchor.
_ADDRESS_END = r"(?:/[^#?]*)?(?:\?[^#]*)?(?:#(.*))?$"
GITHUB = re.compile(r"https?://(?:www\.)?github\.com/([^/]+)/([^/]+)/(?:issues|pull)/(\d+)" + _ADDRESS_END)
GITLAB = re.compile(r"https?://([^/]+)/(.+?)/-/(issues|merge_requests|work_items)/(\d+)" + _ADDRESS_END)


def _api(tool: str, *arguments: str):
    """Ask GitHub or GitLab through its command line tool. Several pages come back as several JSON values."""
    try:
        done = subprocess.run([tool, "api", *arguments], capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise Refused(f"could not fetch {arguments[-1]}: {error}") from None
    if done.returncode != 0:
        raise Refused(f"could not fetch {arguments[-1]}: {done.stderr.strip()[-300:]}")
    values, text, decoder = [], done.stdout.strip(), json.JSONDecoder()
    while text:
        value, end = decoder.raw_decode(text)
        values.append(value)
        text = text[end:].lstrip()
    if len(values) == 1:
        return values[0]
    return [item for value in values for item in value]


def _gitlab(match) -> tuple:
    host, project, kind, number, _ = match.groups()
    # Newer GitLab shows an issue under /-/work_items/<n>; the API serves it as an issue with the same number.
    kind = "issues" if kind == "work_items" else kind
    return ("--hostname", host), f"projects/{urllib.parse.quote(project, safe='')}/{kind}/{number}"


def _page(title: str, body: str, comments: list) -> str:
    kept = comments[-KEPT_COMMENTS:]
    return "\n\n".join([f"# {title}", body or ""] + [f"--- comment by {who} ---\n{text}" for who, text in kept])


def fetch_thread(address: str):
    """The issue, pull request or merge request at an address, with its last comments. None for any other address."""
    address = address.strip()
    match = GITHUB.match(address)
    if match:
        path = f"repos/{match[1]}/{match[2]}/issues/{match[3]}"
        issue = _api("gh", path)
        comments = _api("gh", "--paginate", f"{path}/comments")
        return _page(issue["title"], issue["body"], [(c["user"]["login"], c["body"]) for c in comments])
    match = GITLAB.match(address)
    if match:
        host, path = _gitlab(match)
        issue = _api("glab", *host, path)
        notes = _api("glab", *host, "--paginate", f"{path}/notes?sort=asc&per_page=100")
        comments = [(n["author"]["username"], n["body"]) for n in notes if not n.get("system")]
        return _page(issue["title"], issue["description"], comments)
    return None


def fetch_posted(address: str) -> str:
    """The text that is posted at an address, which an edit changes."""
    address = address.strip()
    match = GITHUB.match(address)
    if match:
        owner, repo, number, anchor = match.groups()
        comment = re.fullmatch(r"(issuecomment-|discussion_r)(\d+)", anchor or "")
        if comment:
            kind = "issues/comments" if comment[1] == "issuecomment-" else "pulls/comments"
            return _api("gh", f"repos/{owner}/{repo}/{kind}/{comment[2]}")["body"] or ""
        if not anchor or anchor.startswith("issue-"):
            return _api("gh", f"repos/{owner}/{repo}/issues/{number}")["body"] or ""
    match = match or GITLAB.match(address)
    if match and match.re is GITLAB:
        host, path = _gitlab(match)
        note = re.fullmatch(r"note_(\d+)", match[5] or "")
        if note:
            return _api("glab", *host, f"{path}/notes/{note[1]}")["body"] or ""
        if not match[5]:
            return _api("glab", *host, path)["description"] or ""
    raise Refused(f"cannot fetch the posted text at {address}")


def _untick(lines: list) -> list:
    return [re.sub(r"^(\s*(?:[-*+]|\d+[.)]) )\[[xX]\]", r"\1[ ]", line) for line in lines]


def _difference(old: str, new: str) -> str:
    return "\n".join(difflib.unified_diff(_normalised(old), _normalised(new), "before", "now", lineterm=""))


def _owner_description() -> str:
    file = state() / "owner.md"
    if not file.exists():
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text((PROMPTS / "owner.md").read_text())
    return file.read_text()


def _step_reviewers(record: dict, text: Text, kind: str, short: bool, more: list, evidence: str) -> list:
    """The reviewers of the next step, extra copies named like adversary-content#2."""
    previous = _last(record, kind)
    is_draft = text.kind in DRAFT_KINDS
    if kind == "reading" or is_draft:
        if more:
            raise Refused("--more names adversaries, and the next step runs none")
    names = []
    unread = previous is None or previous["checksum"] != checksum(text)
    if kind == "substance" and previous is not None and previous.get("evidence", "") != evidence:
        unread = True
    if unread:
        if kind == "reading":
            names = ["reader"]
        elif is_draft:
            names = [] if short else ["claims"]
        elif previous is not None:
            names = ["adversary-source"]
        else:
            names = list(ADVERSARIES if text.kind == "plan" else ADVERSARIES[:2])
    for name in more:
        if name not in ADVERSARIES:
            raise Refused(f"--more takes one of {', '.join(ADVERSARIES)}")
        copies = sum(1 for other in names if other.split("#")[0] == name)
        names.append(f"{name}#{copies + 1}" if copies else name)
    return names


def _step_messages(record: dict, path: pathlib.Path, text: Text, kind: str, posted, names: list) -> dict:
    """The message for each reviewer of a step."""
    previous = _last(record, kind)
    is_draft = text.kind in DRAFT_KINDS
    parts = {"TEXT": text.body}
    if posted is not None:
        parts["DIFF"] = _difference(posted, text.body)
    elif previous is not None and not is_draft:
        parts["DIFF"] = _difference(previous["body"], text.body)
    evidence = evidence_path(path)
    messages = {}
    for name in names:
        mine = dict(parts)
        if name != "reader":
            mine["EVIDENCE"] = evidence.read_text() if evidence.exists() else ""
            messages[name] = build_message(mine, LIMITS[name.split("#")[0]])
            continue
        if is_draft:
            mine["PAGE"] = fetch_thread((text.headers.get("To") or [""])[0])
            mine["RULES"] = "\n\n".join((path.parent / rules).read_text() for rules in text.headers.get("Rules", []))
        else:
            mine["READER"] = _owner_description()
            if previous is not None:
                rejected = [f for f in record["findings"] if f["outcome"] == "rejected" and f["reviewer"] != "checks"]
                mine["REJECTED"] = "\n".join(f"- {f['passage']}: {f['problem']} ({f['reason']})" for f in rejected)
        messages[name] = build_message(mine, FIRST_READING_LIMIT if previous is None else LATER_READING_LIMIT)
    return messages


def _run_step(record: dict, path: pathlib.Path, text: Text, kind: str, posted, short: bool, more: list) -> None:
    """Carry out one step. Answers are saved as they arrive, so a second call repeats only what failed."""
    current = checksum(text)
    evidence = evidence_checksum(path) if kind == "substance" else ""
    pending = record.get("pending")
    if not pending or (pending["type"], pending["checksum"], pending["evidence"]) != (kind, current, evidence):
        names = _step_reviewers(record, text, kind, short, more, evidence)
        pending = {"type": kind, "checksum": current, "evidence": evidence, "names": names, "runs": {}}
        record["pending"] = pending
        save_record(record)
    elif more:
        raise Refused("this step is half done and keeps its reviewers: run it again without --more")
    names = pending["names"]
    messages = _step_messages(record, path, text, kind, posted, [name for name in names if name not in pending["runs"]])
    root = repo_root(path)
    saving = threading.Lock()
    failures = []

    def run(name: str) -> None:
        limit = int(messages[name].split()[2])
        try:
            result = run_reviewer(name, messages[name], root, limit)
        except ReviewFailed as error:
            failures.append(error)
            return
        with saving:
            pending["runs"][name] = dict(result, reviewer=name)
            save_record(record)

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(len(messages), 1)) as pool:
        list(pool.map(run, messages))
    if failures:
        raise failures[0]
    add_step(record, kind, current, text.body, [pending["runs"][name] for name in names], evidence)
    save_record(record)


def _stop_at_open(record: dict, path: pathlib.Path) -> int:
    _print_findings("Open", [f for f in record["findings"] if f["outcome"] is None])
    print("Check each finding against the code or the evidence. Fix the text or reject the finding, then record it:")
    print(f'  review-gate resolve {path} <numbers|all> fixed|rejected "<reason>"')
    print(f"Then run again: review-gate review {path}")
    return 1


def cmd_review(arguments) -> int:
    path = pathlib.Path(arguments.path).resolve()
    text = read_text(path)
    if text.kind in ("", "none"):
        raise Refused(f"{path} is neither a draft nor a document with a Type line")
    is_draft = text.kind in DRAFT_KINDS
    more = list(arguments.more)
    unknown = [name for name in more if name not in ADVERSARIES]
    if unknown:
        raise Refused(f"--more takes one of {', '.join(ADVERSARIES)}, not {unknown[0]}")
    if text.headers.get("Edits") and text.headers.get("Title"):
        raise Refused("a draft with an Edits line has no Title line")
    missing = [rules for rules in text.headers.get("Rules", []) if not (path.parent / rules).is_file()]
    if missing:
        raise Refused(f"the Rules file {missing[0]} does not exist beside the draft")
    with locked(path):
        record = load_record(path)
        record["kind"] = text.kind
        refresh_own_findings(record, text)
        save_record(record)
        if more and next_step(record, checksum(text), evidence_checksum(path)) != "substance":
            raise Refused("--more names adversaries, and the next step runs none")
        if any(f["outcome"] is None and f["reviewer"] == "checks" for f in record["findings"]):
            return _stop_at_open(record, path)
        posted = None
        if text.headers.get("Edits"):
            posted = fetch_posted(text.headers["Edits"][0])
            if _untick(_normalised(posted)) == _untick(_normalised(text.body)):
                if next_step(record, checksum(text)) == "open":
                    return _stop_at_open(record, path)
                write_stamp(record, checksum(text))
                save_record(record)
                print(f"STAMPED: {path} (only ticked boxes differ from the posted text)")
                return 0
        short = is_draft and word_count(text, posted) < 40
        if is_draft and not short and not evidence_path(path).exists():
            raise Refused(f"{evidence_path(path)} is missing: a text of forty words or more needs an evidence file")
        while True:
            answer = next_step(record, checksum(text), evidence_checksum(path))
            if answer == "open":
                return _stop_at_open(record, path)
            if answer == "stamp":
                write_stamp(record, checksum(text))
                save_record(record)
                print(f"STAMPED: {path}")
                return 0
            _run_step(record, path, text, answer, posted, short, more)
            more = []


def _print_findings(title: str, findings: list) -> None:
    print(f"{title}:")
    for finding in findings:
        print(f"  {finding['number']} [{finding['reviewer']}] {finding['passage']}")
        print(f"      {finding['problem']}")
        if finding["reason"]:
            print(f"      reason: {finding['reason']}")


def cmd_resolve(arguments) -> int:
    record = load_record(arguments.path)
    numbers = "all" if arguments.numbers == "all" else [int(number) for number in arguments.numbers.split(",")]
    resolve(record, numbers, arguments.outcome, " ".join(arguments.reason))
    save_record(record)
    return 0


def cmd_status(arguments) -> int:
    record = load_record(arguments.path)
    print("Next:", next_step(record, checksum(read_text(arguments.path)), evidence_checksum(arguments.path)))
    for title, outcome in (("Open", None), ("Rejected", "rejected"), ("Unresolved", "unresolved")):
        _print_findings(title, [f for f in record["findings"] if f["outcome"] == outcome])
    return 0


def cmd_withdraw(arguments) -> int:
    file = _record_file(arguments.path)
    if file.exists():
        file.rename(file.with_name(f"{key(arguments.path)}.{time.strftime('%Y%m%dT%H%M%S')}.json"))
    return 0


VERDICTS_SCHEMA = {
    "type": "object",
    "properties": {
        "verdicts": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "objection": {"type": "integer"},
                    "raised": {"type": "string", "enum": ["yes", "partly", "no"]},
                    "finding": {"type": "integer"},
                },
                "required": ["objection", "raised", "finding"],
                "additionalProperties": False,
            },
        }
    },
    "required": ["verdicts"],
    "additionalProperties": False,
}


def cmd_judge(arguments) -> int:
    """Ask a clean process which of the owner's objections the recorded findings raised."""
    record = load_record(arguments.path)
    if not record["steps"]:
        raise Refused(f"{arguments.path} has no record of a review")
    objections = pathlib.Path(arguments.objections).read_text().rstrip()
    findings = "\n".join(f"{f['number']}. {f['passage']}\n   {f['problem']}" for f in record["findings"])
    message = f"===== OBJECTIONS =====\n{objections}\n\n===== FINDINGS =====\n{findings}\n"
    with tempfile.TemporaryDirectory() as empty:
        result = run_process(PROMPTS / "judge.md", message, empty, ["--tools", ""], VERDICTS_SCHEMA, TIME_READER)
    verdicts = result["output"].get("verdicts")
    if not isinstance(verdicts, list):
        raise ReviewFailed("judge returned no list of verdicts")
    numbers = {finding["number"] for finding in record["findings"]}
    for place, verdict in enumerate(verdicts, 1):
        # shortcut: a list that stops early passes, since the objections are not counted here.
        usable = (
            isinstance(verdict, dict)
            and verdict.get("objection") == place
            and verdict.get("raised") in ("yes", "partly", "no")
            and (verdict.get("finding") == 0 if verdict["raised"] == "no" else verdict.get("finding") in numbers)
        )
        if not usable:
            raise ReviewFailed(f"judge returned a verdict that cannot be used: {verdict!r}")
    print(json.dumps(verdicts, indent=1))
    return 0


def hook_session_start(event: dict) -> dict:
    """The trial hook: leave a file that shows the plugin's hooks are run."""
    state().mkdir(parents=True, exist_ok=True)
    (state() / "hooks-loaded").write_text(f"{time.strftime('%Y-%m-%dT%H:%M:%S%z')} {event['session_id']}\n")
    return {"systemMessage": "review-gate: hooks loaded"}


HOOKS = {"session-start": hook_session_start}


def cmd_hook(arguments) -> int:
    """Run one hook. A hook that fails must not hold Claude up, so the failure is only written down."""
    payload = ""
    try:
        payload = sys.stdin.read()
        answer = HOOKS[arguments.event](json.loads(payload))
        if answer:
            print(json.dumps(answer))
    except Exception as error:  # noqa: BLE001
        try:
            state().mkdir(parents=True, exist_ok=True)
            with (state() / "hook-errors.log").open("a") as log:
                log.write(f"{time.strftime('%Y-%m-%dT%H:%M:%S%z')} {arguments.event}: {error!r} given {payload[:500]!r}\n")
        except OSError:
            pass
    return 0


def main(argv) -> int:
    """Run one command and return the number the program ends with."""
    parser = argparse.ArgumentParser(prog="review-gate", description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    command = commands.add_parser("review", help="carry a review forward until findings are open or the text is stamped")
    command.add_argument("path")
    command.add_argument("--more", action="append", default=[], metavar="ADVERSARY")
    command.set_defaults(run=cmd_review)
    command = commands.add_parser("resolve", help="record the outcome of findings")
    command.add_argument("path")
    command.add_argument("numbers", help="numbers separated by commas, or all")
    command.add_argument("outcome", choices=("fixed", "rejected"))
    command.add_argument("reason", nargs="+")
    command.set_defaults(run=cmd_resolve)
    command = commands.add_parser("status", help="show the state of a review and its findings")
    command.add_argument("path")
    command.set_defaults(run=cmd_status)
    command = commands.add_parser("withdraw", help="give up on a text, or free its file for another")
    command.add_argument("path")
    command.set_defaults(run=cmd_withdraw)
    command = commands.add_parser("judge", help="say which of the owner's objections the recorded findings raised")
    command.add_argument("objections")
    command.add_argument("path")
    command.set_defaults(run=cmd_judge)
    command = commands.add_parser("hook", help="run one hook on the event given on standard input")
    command.add_argument("event")
    command.set_defaults(run=cmd_hook)
    arguments = parser.parse_args(argv)
    try:
        return arguments.run(arguments)
    except (Refused, ReviewFailed, ValueError, OSError) as error:
        print(f"review-gate: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
