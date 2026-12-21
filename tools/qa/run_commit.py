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


def head_sha(run, repo=None, token=None, timeout=20):
    repo = repo or os.environ.get("GITHUB_REPOSITORY")
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if not repo or not token:
        raise SystemExit(4)
    url = "https://api.github.com/repos/%s/actions/runs/%s" % (repo, run)
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token,
                                              "Accept": "application/vnd.github+json",
                                              "X-GitHub-Api-Version": "2022-11-28",
                                              "User-Agent": "keyport-run-commit"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            body = r.read()
    except (urllib.error.URLError, OSError):
        return ""
    try:
        return json.loads(body.decode("utf-8")).get("head_sha") or ""
    except ValueError:
        return ""


def self_test():
    cases = [
        ("a run's own answer is the commit", head_sha_of('{"head_sha": "abc123"}'), "abc123"),
        ("a null commit is nothing, not the string null", head_sha_of('{"head_sha": null}'), ""),
        ("an answer without the field is nothing", head_sha_of('{"conclusion": "success"}'), ""),
        ("a body that is not JSON is nothing", head_sha_of('not json'), ""),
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


def head_sha_of(body):
    """The same parse, over a body a test supplies instead of a request."""
    try:
        return json.loads(body).get("head_sha") or ""
    except ValueError:
        return ""


def main(argv):
    if "--self-test" in argv:
        return self_test()
    run = next((a for a in argv if not a.startswith("-")), "")
    if not run:
        print("run_commit: a run id is required: the commit is the run's own answer, never this job's", file=sys.stderr)
        return 4
    sha = head_sha(run)
    if not sha:
        print("run_commit: run %s did not report the commit it checked out, so its tree cannot be named" % run,
              file=sys.stderr)
        return 4
    print(sha)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
