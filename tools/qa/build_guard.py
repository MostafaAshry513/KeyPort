#!/usr/bin/env python3
"""The gate's APK has to be the commit the gate runs.

WHY. A results file whose build does not match is not evidence, and the gate is where that costs most. Run
47963927077 on main 2d8989a pulled APK build 47912355394, whose head_sha is 5d10b5b, eighteen commits behind: the
scripts came from 2d8989a and the product from 5d10b5b, so every row in that table carried a build id that was not
the tree it claimed to test. Nothing in the workflow compared the two, and the same stale id was passed to the fold
gate and to the matrix run before anyone noticed. This is that comparison, made once, before an emulator is spent:
the build run's head_sha against the commit the gate checks out.

WHAT IT ENFORCES, and nothing else:
  - the cited run is a `Build debug APK` run: a rows or host run has no APK this gate can test;
  - the build's head_sha equals the gate's ref sha, character for character;
  - neither sha is empty: an absent sha is not a match, and an unreadable build is not a pass.
The branch is printed, never compared: a branch build of the same commit is the same product source, and refusing
it would refuse the only builds the harness branches ever make.

WHAT IT DOES NOT DO. It does not decide whether the two trees differ in product code. It refuses the run, and says
which commit the APK actually came from, so the next step is a dispatch on the right build rather than a defence.

A SCHEDULED RUN IS THE OTHER, AND IT IS NOT A LOOSENING OF THE COMPARISON. On a schedule nobody names a build: the
workflow takes the newest successful one, so if any push landed after that build the guard would be comparing the tip to
its own parent and refusing every night that anything was pushed. That refusal is correct about the mismatch and wrong
about the conclusion - a nightly that measures yesterday's tip and says so is a reading, a nightly that refuses is
nothing. So on a schedule, and only there, a build whose sha is an ANCESTOR of this run's sha proceeds, and the run prints
both shas and how many commits the tip is ahead. Ancestor is the only relationship that makes the rows evidence of this
tree's history at that point; a side branch, an unrelated commit, or a build AHEAD of the ref still refuses, and a
dispatch that names a mismatched build still refuses by name - a human naming a build is a claim that the two match.
Where the ancestry is unknown the guard refuses, because an absent comparison is not an ancestor.

A HARNESS BRANCH IS THE ONE EXCEPTION, AND IT HAS TO BE DECLARED. The full gate compares the build to its own commit and
takes no override, because the gate is what certifies a tree. The four runners that take a build_run_id also get
dispatched from a harness branch against a build of main, which is legitimate work and was how every fix tonight was
verified. So they accept a declared product commit, and the run prints both commits: the one it says it is about and
the one its own checkout is at. A declared commit still has to be the build's commit, so the stale id is refused either
way.

Usage:
  build_guard.py --ref-sha SHA --build-run ID --build-name NAME --build-sha SHA
                 [--build-branch BR] [--workflow-sha SHA]
                 [--event NAME] [--build-rel identical|ahead|behind|diverged] [--build-ahead N]
  build_guard.py --self-test
"""
import argparse
import io
import sys

BUILD_NAME = "Build debug APK"


def guard(ref_sha, build_run, build_name, build_sha, build_branch=None, workflow_sha=None,
          event="", build_rel="", build_ahead=0, out=sys.stdout):
    problems = []
    if not build_run:
        problems.append("no build run was named: the gate cannot say which APK it tested")
    if build_name != BUILD_NAME:
        problems.append("run %s is %r, not a %r run: it has no APK this gate can test"
                        % (build_run, build_name, BUILD_NAME))
    if not ref_sha:
        problems.append("the gate has no ref sha: there is nothing to compare the build against")
    if not build_sha:
        problems.append("build run %s reports no head_sha, and an absent sha is not a match" % build_run)
    # A SCHEDULED RUN MEASURES THE NEWEST BUILD THERE IS, AND SAYS HOW FAR BACK IT IS. The three conditions are all
    # required: the event is the schedule (a dispatch is a claim that the two match and keeps being refused), the API
    # said this run's sha is ahead of the build (so the build is an ancestor), and the distance is positive. Anything
    # else - diverged, a build ahead of the ref, no comparison at all - falls through to the refusal below, because a
    # guard that cannot explain a mismatch must not wave it through.
    ancestor_pass = bool(ref_sha and build_sha and ref_sha != build_sha
                         and event == "schedule" and build_rel == "ahead" and build_ahead > 0)
    if ref_sha and build_sha and ref_sha != build_sha and not ancestor_pass:
        problems.append("build run %s built %s%s, but this gate runs %s: a results file whose build does not match "
                        "is not evidence" % (build_run, build_sha,
                                             " (%s)" % build_branch if build_branch else "", ref_sha))
    for p in problems:
        print("build guard: " + p, file=out)
    if problems:
        return 1
    if ancestor_pass:
        # BOTH SHAS AND THE DISTANCE, because a ledger read six weeks from now has to say whether it is looking at the
        # tip or two commits behind it without opening the run.
        print("build guard: the newest successful build, run %s, is %s%s - %d commit(s) behind this run's %s, and an "
              "ancestor of it, so this scheduled run measures the newest product there is and its rows are evidence of "
              "this history at that point rather than of the tip"
              % (build_run, build_sha, " (%s)" % build_branch if build_branch else "", build_ahead, ref_sha), file=out)
        return 0
    if workflow_sha and workflow_sha != build_sha:
        # A declared product commit on a harness branch: say both, so the log records which tree ran which product.
        print("build guard: build run %s is %s%s, the product commit this run declares; the workflow itself is at %s"
              % (build_run, build_sha, " (%s)" % build_branch if build_branch else "", workflow_sha), file=out)
    else:
        print("build guard: build run %s is %s%s, the same commit this run is about"
              % (build_run, build_sha, " (%s)" % build_branch if build_branch else ""), file=out)
    return 0


def self_test():
    cases = [
        # name, kwargs, want
        ("same commit",
         dict(ref_sha="a" * 40, build_run=1, build_name=BUILD_NAME, build_sha="a" * 40), 0),
        ("same commit, branch build",
         dict(ref_sha="a" * 40, build_run=1, build_name=BUILD_NAME, build_sha="a" * 40,
              build_branch="kp-branch"), 0),
        # A harness branch testing main's APK: the declared product commit matches the build, the workflow's own
        # commit does not, and that is a pass - the stale id is still refused.
        ("declared product on a branch",
         dict(ref_sha="a" * 40, build_run=1, build_name=BUILD_NAME, build_sha="a" * 40,
              build_branch="kp-branch", workflow_sha="c" * 40), 0),
        ("different commit",
         dict(ref_sha="a" * 40, build_run=47912355394, build_name=BUILD_NAME, build_sha="b" * 40), 1),
        ("not an APK build",
         dict(ref_sha="a" * 40, build_run=2, build_name="KeyPort multi-script QA", build_sha="a" * 40), 1),
        ("empty build sha",
         dict(ref_sha="a" * 40, build_run=3, build_name=BUILD_NAME, build_sha=""), 1),
        ("empty ref sha",
         dict(ref_sha="", build_run=4, build_name=BUILD_NAME, build_sha="a" * 40), 1),
        ("no build run",
         dict(ref_sha="a" * 40, build_run="", build_name=BUILD_NAME, build_sha="a" * 40), 1),
        # THE SCHEDULE'S CASE, AND THE FOUR WAYS IT CAN GO WRONG. On a schedule the build is the newest successful one,
        # which is an ancestor of the tip whenever anything landed after it.
        ("schedule, one commit back",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40,
              event="schedule", build_rel="ahead", build_ahead=1), 0),
        ("schedule, three commits back",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40,
              event="schedule", build_rel="ahead", build_ahead=3), 0),
        # A dispatch naming a build one commit back is a human claiming the two match, and the claim is still refused.
        ("dispatch, one commit back",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40,
              event="workflow_dispatch", build_rel="ahead", build_ahead=1), 1),
        # Not an ancestor: a side branch or an unrelated commit is not evidence of this tree's history.
        ("schedule, diverged",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40,
              event="schedule", build_rel="diverged", build_ahead=2), 1),
        # The build is NEWER than the ref the run was asked about: not an ancestor, so not a reading of this tip.
        ("schedule, build ahead of the ref",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40,
              event="schedule", build_rel="behind", build_ahead=4), 1),
        # No comparison: the API was not consulted or failed. An absent ancestry is not an ancestor.
        ("schedule, no comparison",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40, event="schedule"), 1),
        # The API contradicts itself: identical status with two different shas is not a fact to act on.
        ("schedule, identical but different shas",
         dict(ref_sha="a" * 40, build_run=9, build_name=BUILD_NAME, build_sha="b" * 40,
              event="schedule", build_rel="identical", build_ahead=0), 1),
    ]
    fails = 0
    # A GUARD THAT ONLY ADDS AN ASSERTION CANNOT FAIL BY NOT RUNNING, and that is what both guards below were: flipping
    # either condition removed the extra check, and a test that checks less still passes - which is why the mutation
    # harness reported them as flips that changed nothing observable. Counting the fixtures that reach each guard makes
    # skipping it a failure. The numbers are the fixture list's own: two ancestor passes and six refusal passes.
    ahead_checked = 0
    refusal_checked = 0
    for name, kw, want in cases:
        buf = io.StringIO()
        got = guard(out=buf, **kw)
        ok = got == want
        print("%-26s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
        if not ok:
            fails += 1
            print(buf.getvalue())
        # THE ANCESTOR PASS HAS TO SAY WHERE IT IS, not only that it is allowed: both commits and the distance, or a
        # ledger cannot tell the tip from three commits behind it.
        if want == 0 and kw.get("build_rel") == "ahead" and kw.get("build_ahead"):
            ahead_checked += 1
            text = buf.getvalue()
            if kw["build_sha"] not in text or kw["ref_sha"] not in text or str(kw["build_ahead"]) not in text:
                print("%-26s WRONG (the schedule pass does not name both commits and the distance)" % name)
                fails += 1
        # A refusal has to name both commits, or the reader cannot tell which tree the APK was.
        if want == 1 and kw.get("ref_sha") and kw.get("build_sha") and kw["ref_sha"] != kw["build_sha"]:
            refusal_checked += 1
            text = buf.getvalue()
            if kw["build_sha"] not in text or kw["ref_sha"] not in text:
                print("%-26s WRONG (the refusal does not name both commits)" % name)
                fails += 1
    for label, got_n, want_n in (('the ancestor pass', ahead_checked, 2), ('the refusal pass', refusal_checked, 6)):
        if got_n != want_n:
            print("%-26s WRONG (%s ran on %d fixture(s), the list has %d)" % (label, label, got_n, want_n))
            fails += 1
    if fails:
        print("build_guard self-test: %d of %d case(s) wrong" % (fails, len(cases)))
        return 1
    print("build_guard self-test: %d of %d cases as expected" % (len(cases), len(cases)))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--ref-sha", default="")
    ap.add_argument("--build-run", default="")
    ap.add_argument("--build-name", default="")
    ap.add_argument("--build-sha", default="")
    ap.add_argument("--build-branch", default="")
    ap.add_argument("--workflow-sha", default="")
    ap.add_argument("--event", default="")
    ap.add_argument("--build-rel", default="")
    ap.add_argument("--build-ahead", default="")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    # AN UNREADABLE DISTANCE IS ZERO, AND ZERO NEVER PASSES: the same rule as an absent comparison, one field down.
    try:
        ahead = int(a.build_ahead)
    except (TypeError, ValueError):
        ahead = 0
    return guard(a.ref_sha, a.build_run, a.build_name, a.build_sha, a.build_branch, a.workflow_sha,
                 a.event, a.build_rel, ahead)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
