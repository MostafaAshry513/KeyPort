#!/usr/bin/env python3
"""The commit a run checked out, for every writer of a gate entry's run_commit.

WHY THIS IS ONE PROGRAM AND NOT TWO STEPS
    An entry's run_commit is documented as "the commit the passing run checked out", and two workflows fill it. One read
    it from the run over the API; the other passed its own GITHUB_SHA, which is the same commit only when the run being
    certified IS the job writing the entry. So the field meant one thing in one workflow and another thing in the other,
    and an entry written from a refresh named a tree its run never measured - invisible to every other check, because the
    script hashes identically at both commits (gap_rows.sh is the same blob at both ends of one real instance).

    Two callers of one program cannot drift the way two copies of a shell line can, and gate_entry_check refuses a
    --run-commit that is not the cited run's own, so a third caller that hand-rolls the value fails loudly instead of
    writing a plausible label.

USAGE  run_commit.py RUN        print the commit; exit 4 when the run did not report one
       run_commit.py --self-test
"""
import json
import os
import sys
import urllib.error
import urllib.request


def fetch(run, repo=None, token=None, timeout=20):
    """The run's API answer as bytes, or b"" when it cannot be read. Reading and judging are separate on purpose."""
    repo = repo or os.environ.get("GITHUB_REPOSITORY")
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if not repo or not token:
        return b""
    url = "https://api.github.com/repos/%s/actions/runs/%s" % (repo, run)
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token,
                                              "Accept": "application/vnd.github+json",
                                              "X-GitHub-Api-Version": "2022-11-28",
                                              "User-Agent": "keyport-run-commit"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.read()
    except (urllib.error.URLError, OSError):
        return b""


def answer_of(body):
    """The answer as a mapping, {} when it is not JSON at all - a body nobody can parse names no commit."""
    try:
        got = json.loads(body.decode("utf-8") if isinstance(body, bytes) else body)
    except (ValueError, AttributeError):
        return {}
    return got if isinstance(got, dict) else {}


def resolve(answer):
    """(commit, exit code) for one run's answer - the whole decision this program makes, in one comparison.

    A run that did not report the commit it checked out cannot have its tree named, and the caller must get exit 4
    rather than an empty string that reads like a commit. Written as a comparison so the mutation harness can invert it:
    inverted, an answer naming no commit resolves to ("", 0), and the self-test's cases go red - which is the only thing
    that shows this decision can fail.
    """
    sha = (answer or {}).get("head_sha") or ""
    return (sha, 0) if sha != "" else ("", 4)


def self_test():
    cases = [
        ("a run's own answer is the commit",
         resolve(answer_of('{"head_sha": "abc123"}')), ("abc123", 0)),
        ("a null commit is nothing, and the caller is told to stop", resolve(answer_of('{"head_sha": null}')), ("", 4)),
        ("an answer without the field names no commit", resolve(answer_of('{"conclusion": "success"}')), ("", 4)),
        ("a body that is not JSON names no commit", resolve(answer_of('not json')), ("", 4)),
        ("an answer that is not an object names no commit", resolve(answer_of('[1, 2]')), ("", 4)),
    ]
    bad = 0
    for name, got, want in cases:
        if got == want:
            print("  ok   %s" % name)
        else:
            print("  FAIL %s (got %r, want %r)" % (name, got, want))
            bad += 1
    print("run_commit self-test: %d passed, %d failed" % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    if "--self-test" in argv:
        return self_test()
    run = next((a for a in argv if not a.startswith("-")), "")
    if not run:
        print("run_commit: a run id is required: the commit is the run's own answer, never this job's", file=sys.stderr)
        return 4
    sha, rc = resolve(answer_of(fetch(run)))
    if rc:
        print("run_commit: run %s did not report the commit it checked out, so its tree cannot be named" % run,
              file=sys.stderr)
        return rc
    print(sha)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
