#!/usr/bin/env python3
"""The aggregate's pinned job list is the gate's job list.

WHY. The aggregate reads one results artifact per name in its EXPECTED list and reports a row for it. A name in EXPECTED
that the gate no longer runs reds every aggregate for a job that cannot produce an artifact; a job the gate runs that is
missing from EXPECTED is worse, because the aggregate never reads it, never counts its rows, and the gate prints a green
table with a member silently absent. That happened: ime_overlay_rows.sh joined the rows matrix at 6c9a77c and EXPECTED
was not extended, so run 47963927077's aggregate reported eleven jobs and left the overlay out of the table entirely -
its red was found by reading the artifact, not by the gate.

WHAT IT COMPARES
  the rows matrix's script list, plus the jobs that produce a results artifact outside the matrix (apk-static)
      against
  the EXPECTED="..." string in the aggregate job.
Both directions are reported by name. A missing EXPECTED line is a defect, not an empty expectation.

Usage:
  aggregate_expected_check.py [--workflow PATH]
  aggregate_expected_check.py --self-test
"""
import argparse
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
WORKFLOW = os.path.join(ROOT, ".github/workflows/qa-full-gate.yml")

# Jobs that upload a results artifact but are not matrix members. Named here rather than discovered, because a job that
# stops uploading one would otherwise drop out of both sides of the comparison at once and look consistent.
NON_MATRIX_RESULT_JOBS = ["apk-static"]


def gate_jobs(text):
    """The job names whose rows the aggregate has to read, read from the workflow itself."""
    m = re.search(r"^\s*script:\s*\[(.*?)\]\s*$", text, re.M)
    if not m:
        raise SystemExit("aggregate expected: the workflow has no `script: [...]` matrix line to read")
    scripts = [s.strip() for s in m.group(1).split(",") if s.strip()]
    return scripts + list(NON_MATRIX_RESULT_JOBS)


def expected_list(text):
    """The EXPECTED="..." string the aggregate pins, or None when there is not one."""
    m = re.search(r'EXPECTED="([^"]*)"', text)
    if not m:
        return None
    return [s for s in m.group(1).split() if s]


def check(path=WORKFLOW, out=sys.stdout):
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        print("aggregate expected: cannot read %s (%s)" % (path, e), file=out)
        return 1
    jobs = gate_jobs(text)
    expected = expected_list(text)
    if expected is None:
        print("aggregate expected: %s has no EXPECTED=\"...\" list in its aggregate, so nothing pins the job list"
              % path, file=out)
        return 1
    problems = []
    for j in jobs:
        if j not in expected:
            problems.append("%s runs in the gate and is not in the aggregate's EXPECTED: its rows are never counted"
                            % j)
    for j in expected:
        if j not in jobs:
            problems.append("%s is in the aggregate's EXPECTED and the gate does not run it: the aggregate would red "
                            "for an artifact that cannot exist" % j)
    if len(expected) != len(set(expected)):
        dupes = sorted({x for x in expected if expected.count(x) > 1})
        problems.append("the aggregate's EXPECTED names %s more than once" % ", ".join(dupes))
    for p in problems:
        print("aggregate expected: " + p, file=out)
    if problems:
        return 1
    print("aggregate expected: the aggregate pins %d jobs and the gate runs the same %d" % (len(expected), len(jobs)),
          file=out)
    return 0


SELFTEST_WF = """jobs:
  rows:
    strategy:
      matrix:
        script: [a_rows.sh, b_rows.sh]
  apk-static:
    runs-on: ubuntu-latest
  aggregate:
    needs: [rows, apk-static]
    steps:
      - run: |
          EXPECTED="%s"
          for j in $EXPECTED; do echo $j; done
"""


def self_test():
    import tempfile
    d = tempfile.mkdtemp(prefix="aggregate-expected-selftest-")
    # THE REASON, NOT ONLY THE EXIT CODE. "no EXPECTED line" and "EXPECTED=\"\"" both exit 1, so the exit code alone
    # could not tell a missing list from an empty one - and flipping `expected is None` turned the missing-line fixture
    # into an empty EXPECTED and left the case green, which is the opposite of what this file's own docstring says
    # ("A missing EXPECTED line is a defect, not an empty expectation"). The third column is the phrase the reason has
    # to carry, None where the exit code is the whole claim.
    cases = [
        ("complete", "a_rows.sh b_rows.sh apk-static", 0, None),
        ("matrix member missing", "a_rows.sh apk-static", 1, "b_rows.sh runs in the gate"),
        ("non-matrix job missing", "a_rows.sh b_rows.sh", 1, "apk-static runs in the gate"),
        ("name the gate does not run", "a_rows.sh b_rows.sh apk-static gone_rows.sh", 1, "gone_rows.sh is in the"),
        ("duplicate name", "a_rows.sh b_rows.sh apk-static a_rows.sh", 1, "more than once"),
        # AN EMPTY LIST IS A THIRD ROUTE, NOT THE MISSING ONE AND NOT A CLEAN TREE. `EXPECTED=""` pins a list that names
        # no job, so every job in the gate is reported missing from it - exit 1 with a reason that says which job, not a
        # reason that says the list is absent. It is also the fixture the `expected is None` flip actually produces: the
        # flip turns the missing-line case into EXPECTED="" and only a phrase check tells the two apart. Without this case
        # the fourth column could distinguish "no EXPECTED line" from EXPECTED="" and still had nothing that named the
        # empty list as its own shape.
        ("empty EXPECTED list", "", 1, "a_rows.sh runs in the gate and is not in the aggregate's EXPECTED"),
        ("no EXPECTED line", None, 1, "has no EXPECTED="),
    ]
    fails = 0
    for name, expected, want, reason in cases:
        p = os.path.join(d, re.sub(r"\W+", "_", name) + ".yml")
        body = SELFTEST_WF % ("" if expected is None else expected)
        if expected is None:
            body = body.replace('          EXPECTED=""\n', '          echo no-expected-line\n')
        with open(p, "w", encoding="utf-8") as f:
            f.write(body)
        buf = io.StringIO()
        got = check(p, out=buf)
        ok = got == want and (reason is None or reason in buf.getvalue())
        print("%-26s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
        if not ok:
            fails += 1
            print(buf.getvalue())
            print("%-26s WRONG (wanted exit %d and a reason saying %r)" % (name, want, reason))
    if fails:
        print("aggregate_expected_check self-test: %d of %d case(s) wrong" % (fails, len(cases)))
        return 1
    print("aggregate_expected_check self-test: %d of %d cases as expected" % (len(cases), len(cases)))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--workflow", default=WORKFLOW)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    return check(a.workflow)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
