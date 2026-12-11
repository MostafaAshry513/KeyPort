#!/usr/bin/env python3
"""Fail when a QA harness script sources a file that is not in the same tree.

WHAT THIS PROVES
    Every file sourced by a shell script under tools/qa resolves to a file that exists in this checkout. It
    names every missing file, not just the first, and prints the sourcing line that wants it, so the report is
    a list of edits rather than a list of greps.

WHAT IT DOES NOT PROVE
    That the sourced file is the right one, or a current one. A stale copy is present and self-consistent: it
    sources what it needs and says nothing. That class is drift, not absence, and it is what --compare-dir is
    for. Neither mode proves a row ran; both are wiring, not behaviour.

WHY IT EXISTS
    2026-12-06: tools/qa drifted across branches while every dispatch read from one branch and the record
    named another. diff_frames.sh on kp-harness-recon sources lib_cell.sh, which main does not have; r12_rows.sh
    on kp-lsp-kotlin-fix sources lib/welcome.sh and has an edpoint the main copy has never seen. Merging one
    file without its helper leaves a script that dies at its first source line; merging nothing leaves a run
    with a row quietly absent. A row that is absent is quieter than a row that fails, so it needs a check.

USAGE
    python3 tools/qa/wiring_tests.py                      # scan this checkout's tools/qa
    python3 tools/qa/wiring_tests.py --root DIR           # scan DIR/tools/qa
    python3 tools/qa/wiring_tests.py --compare-dir DIR    # drift against another tools/qa tree
    python3 tools/qa/wiring_tests.py --self-check         # red control for this file itself

EXIT
    0  clean
    1  at least one missing source, or drift in --compare-dir
    2  the scan itself is broken (no scripts found, bad root) - never reported as green
"""
import argparse
import hashlib
import re
import sys
import tempfile
from pathlib import Path

# A source directive: the `source` keyword or a bare `.` used as one. The token is taken by first_token()
# rather than by this regex, because the usual form - . "$(dirname "$0")/lib/cell.sh" - has a space inside
# its own quotes and a naive [^\s]+ capture splits it at that space.
SOURCE_RE = re.compile(r"^\s*(?:source|\.)\s+(.*)$")
# $(dirname "$0")/x, $(dirname "${BASH_SOURCE[0]}")/x, $(cd "$(dirname ...)" && pwd)/x -> script-dir relative.
SCRIPT_DIR_RE = re.compile(r"\)\s*(/.*)$")
VAR_PREFIX_RE = re.compile(r"^(\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*)/")
# A variable the script sets itself, and the form of its value: a directory (dirname/pwd) or a written-down path.
ASSIGN_RE = re.compile(r"(?m)^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
VAR_TOKEN_RE = re.compile(r"^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?(?:/(.*))?$")


def script_vars(text):
    """Variables this script assigns a path to, so a source directive that names one can be resolved.

    `. "$HERE/lib/logcount.inc.sh"` is a path the script sets itself (HERE=$(cd "$(dirname "$0")" && pwd)), and the
    check can resolve it exactly. A variable it does not assign - "$ROWS", "$1" - is handed in at run time and stays
    unjudged. The difference is whether this file contains the answer.
    """
    out = {}
    for m in ASSIGN_RE.finditer(text):
        name, val = m.group(1), m.group(2).strip()
        val = val.strip("\"'")
        if not val:
            continue
        if "dirname" in val or "pwd" in val:
            out[name] = ("dir", None)
        elif "$" not in val:
            out[name] = ("path", val)
    return out


def first_token(rest):
    """The sourced path from a directive's remainder, keeping quoted forms with inner $( ) intact."""
    rest = rest.lstrip()
    if not rest:
        return ""
    if rest[0] not in "\"'":
        return rest.split()[0]
    q = rest[0]
    depth = 0
    i = 1
    while i < len(rest):
        ch = rest[i]
        if ch == "$" and i + 1 < len(rest) and rest[i + 1] == "(":
            depth += 1
            i += 2
            continue
        if ch == "(" and depth:
            depth += 1
        elif ch == ")" and depth:
            depth -= 1
        elif ch == q and depth == 0:
            return rest[: i + 1]
        i += 1
    return rest


def resolve(token, script, qa_dir, root, svars=None):
    """Return (kind, path, candidates). kind is 'ok', 'missing', 'runtime' or 'external'."""
    t = token.strip().strip("\"'")
    if not t:
        return "external", t, []
    m = SCRIPT_DIR_RE.search(t)
    if m and ("dirname" in t or "pwd" in t):
        rest = m.group(1)
        cands = [script.parent / rest.lstrip("/")]
    elif t.startswith("/"):
        return "external", t, []
    elif svars and VAR_TOKEN_RE.match(t) and VAR_TOKEN_RE.match(t).group(1) in svars:
        name = VAR_TOKEN_RE.match(t).group(1)
        rest = VAR_TOKEN_RE.match(t).group(2) or ""
        kind, val = svars[name]
        cands = [script.parent / rest] if kind == "dir" else (
            [root / val / rest] if rest else [root / val, script.parent / val])
        for c in cands:
            if c.is_file():
                return "ok", c, cands
        return "missing", cands[0], cands
    elif "$" in t:
        # A PATH THE SCRIPT IS HANDED AT RUN TIME IS NOT A MISSING FILE. `. "$ROWS"` in verdict_selftest.sh names the
        # rows file its harness passes in, `"$1"` in dump_selftest.sh is the caller's argument, and `"$tmp/consume.sh"`
        # in f19_dumpfail_selftest.sh is written a few lines above the source line. Calling those missing is the same
        # defect as an arity check that read one file's definition and reported every other call site as passing: the
        # instrument reports on a subject it never reached. They are unjudged, and printed by name so the number is a
        # fact rather than a silence.
        return "runtime", t, []
    else:
        t = VAR_PREFIX_RE.sub("", t)
        while t.startswith("./"):
            t = t[2:]
        cands = [script.parent / t, qa_dir / t, root / t]
    for c in cands:
        if c.is_file():
            return "ok", c, cands
    return "missing", cands[0], cands


def scan(qa_dir, root):
    """Return (directives, missing, external, runtime, scripts_scanned)."""
    scripts = sorted(p for p in qa_dir.rglob("*.sh") if p.is_file())
    if not scripts:
        return [], [], [], [], 0
    directives, missing, external, runtime = [], [], [], []
    for script in scripts:
        try:
            text = script.read_text(encoding="utf-8", errors="replace")
        except OSError as e:
            missing.append((script, 0, f"<unreadable: {e}>", []))
            continue
        for n, line in enumerate(text.splitlines(), 1):
            m = SOURCE_RE.match(line)
            if not m:
                continue
            token = first_token(m.group(1))
            if not token or token in ("/dev/null",):
                continue
            kind, path, cands = resolve(token, script, qa_dir, root, script_vars(text))
            directives.append((script, n, token, kind, path))
            if kind == "missing":
                missing.append((script, n, token, cands))
            elif kind == "external":
                external.append((script, n, token))
            elif kind == "runtime":
                runtime.append((script, n, token))
    return directives, missing, external, runtime, len(scripts)


def rel(p, root):
    try:
        return str(p.relative_to(root))
    except ValueError:
        return str(p)


def report_missing(missing, root):
    # Grouped by the file that is missing, because that is the thing to add; the line is the reason.
    by_target = {}
    for script, n, token, cands in missing:
        key = str(cands[0]) if cands else token
        by_target.setdefault(key, []).append((script, n, token))
    for target in sorted(by_target):
        print(f"MISSING {rel(Path(target), root)}")
        for script, n, token in sorted(by_target[target]):
            print(f"    wanted by {rel(script, root)}:{n}  ->  {token}")


def compare(qa_dir, other_dir, root):
    """Drift between this tree and another tools/qa tree. Returns a list of failure lines."""
    fails = []
    mine = {rel(p, qa_dir): p for p in qa_dir.rglob("*") if p.is_file()}
    theirs = {rel(p, other_dir): p for p in other_dir.rglob("*") if p.is_file()}
    for name in sorted(theirs):
        if name not in mine:
            fails.append(f"ABSENT-HERE {name}  (present in {other_dir})")
            continue
        a = hashlib.sha256(mine[name].read_bytes()).hexdigest()
        b = hashlib.sha256(theirs[name].read_bytes()).hexdigest()
        if a != b:
            la = len(mine[name].read_bytes().splitlines())
            lb = len(theirs[name].read_bytes().splitlines())
            fails.append(f"DIFFERS {name}  (here {la} lines, other {lb} lines)")
    return fails


def self_check():
    """The red control: a synthetic tree with a missing source must fail, and an empty tree must be broken."""
    ok = True
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        qa = root / "tools" / "qa"
        (qa / "lib").mkdir(parents=True)
        (qa / "lib" / "cell.sh").write_text("cell() { :; }\n")
        (qa / "good.sh").write_text('. "$(dirname "$0")/lib/cell.sh"\n')
        directives, missing, external, runtime, n = scan(qa, root)
        print(f"self-check control 1: one directive, no missing -> "
              f"{n} scripts, {len(directives)} directives, {len(missing)} missing")
        if len(directives) != 1 or missing:
            print("  FAIL the clean case did not parse as clean")
            ok = False
        (qa / "bad.sh").write_text(
            '. "$(dirname "$0")/lib/cell.sh"\n'
            '. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/gone.sh"\n'
            '. ./also_gone.sh\n'
            'source ./third_gone.sh\n')
        directives, missing, external, runtime, n = scan(qa, root)
        print(f"self-check control 2: 4 directives, 3 missing -> "
              f"{len(directives)} directives, {len(missing)} missing")
        if len(missing) != 3:
            print(f"  FAIL wanted 3 missing, got {len(missing)} (both source forms and the bare dot form must be seen)")
            ok = False
        (qa / "lib" / "gone.sh").write_text(": \n")
        (qa / "also_gone.sh").write_text(": \n")
        (qa / "third_gone.sh").write_text(": \n")
        directives, missing, external, runtime, n = scan(qa, root)
        print(f"self-check control 3: helpers added -> {len(missing)} missing")
        if missing:
            print(f"  FAIL still missing after the files were added: {missing}")
            ok = False
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        (root / "tools" / "qa").mkdir(parents=True)
        directives, missing, external, runtime, n = scan(root / "tools" / "qa", root)
        print(f"self-check control 4: empty tools/qa -> {n} scripts scanned")
        if n != 0:
            print("  FAIL an empty tree must scan zero scripts so the caller can call it broken")
            ok = False
    # CONTROL 5: A PATH THE SCRIPT IS HANDED IS UNJUDGED, AND A PATH THAT IS WRITTEN DOWN AND ABSENT IS STILL MISSING.
    # Both halves are required: without the first this check reds a green tree on four run-time paths, and without the
    # second it would pass everything and prove nothing.
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        qa = root / "tools" / "qa"
        (qa / "lib").mkdir(parents=True)
        (qa / "rt.sh").write_text('. "$ROWS"\n. "$tmp/consume.sh"\n. "$1"\n. ./really_gone.sh\n')
        directives, missing, external, runtime, n = scan(qa, root)
        print(f"self-check control 5: 4 directives, 3 handed in at run time -> "
              f"{len(runtime)} unjudged, {len(missing)} missing")
        if len(runtime) != 3 or len(missing) != 1:
            print(f"  FAIL wanted 3 unjudged and 1 missing, got {len(runtime)} and {len(missing)}: a path the script is "
                  f"handed at run time is not a missing file, and one written down and absent still is")
            ok = False
    print("self-check: PASS" if ok else "self-check: FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".", help="repository root (default: .)")
    ap.add_argument("--compare-dir", help="another tools/qa directory to compare against (drift)")
    ap.add_argument("--self-check", action="store_true", help="red control for this file itself")
    args = ap.parse_args()

    if args.self_check:
        return self_check()

    root = Path(args.root).resolve()
    qa_dir = root / "tools" / "qa"
    if not qa_dir.is_dir():
        print(f"BROKEN no tools/qa under {root}")
        return 2

    directives, missing, external, runtime, n = scan(qa_dir, root)
    print(f"scanned {n} shell scripts under {rel(qa_dir, root)}, "
          f"{len(directives)} source directives, {len(external)} external (not checked), "
          f"{len(runtime)} unjudged (a path the script is handed at run time)")

    if n == 0:
        print("BROKEN the scan found no shell scripts - the detector is broken, not green")
        return 2

    for script, line, token in external:
        print(f"SKIP {rel(script, root)}:{line} -> {token} (outside this checkout)")

    for script, line, token in runtime:
        print(f"UNJUDGED {rel(script, root)}:{line} -> {token} "
              f"(named at run time, so this check cannot say whether it exists)")

    if len(directives) == 0:
        print("WARN no source directives parsed at all; if you expected any, the parser is broken")

    status = 0
    if missing:
        report_missing(missing, root)
        print(f"FAIL {len(missing)} missing source(s) across {len({m[0] for m in missing})} script(s)")
        status = 1
    else:
        print("PASS every sourced file is present")

    if args.compare_dir:
        other = Path(args.compare_dir).resolve()
        if not other.is_dir():
            print(f"BROKEN --compare-dir {other} is not a directory")
            return 2
        fails = compare(qa_dir, other, root)
        if fails:
            for f in fails:
                print(f"DRIFT {f}")
            print(f"FAIL {len(fails)} file(s) differ from {other} - the merge is nearly complete, not complete")
            status = 1
        else:
            print(f"PASS no drift against {other}")

    return status


if __name__ == "__main__":
    sys.exit(main())
