#!/usr/bin/env python3
"""Every commit leaving this clone is authored and committed as Mostafa Ashry <MostafaAshry513@users.noreply.github.com>.

WHY THIS EXISTS, IN THE WORDS OF THE FAILURE. The rule has been recorded since 2026-11-29, with the exact name and the
exact address, including that the address is this noreply and not mostafaashry115@gmail.com, which belongs to a second
account. Nothing enforced it at push time. On 2026-12-20 an audit of main found 130 of 2426 commits carrying another
author or committer: integrator@local, fix-owner@keyport.invalid, agent@instinct.com, mostafa@keyport.local, "QA harness",
and four commits authored as "MustafaAshry513" - the misspelling - which is the one the record names by name. Every one
of those was a commit a person would have sworn was his.

So this is not a check because the rule was missing. It is a check because the rule was written down and nothing made it
true. A rule enforced only by remembering is enforced only until someone is in a hurry.

WHAT IT READS. The four fields git records for a commit: author name, author email, committer name, committer email. All
four have to be the identity in tools/qa/lib/identity.inc.sh, which is also what push.sh sets, so the check and the push
cannot disagree about who he is.

WHICH COMMITS. The ones about to leave: --range REV, or by default everything on HEAD that is not on origin/main (and,
when the checked-out branch is not main, everything not on its own upstream either). A commit already on the remote is
not re-judged here; the audit is what handles history.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
IDENTITY = os.path.join(HERE, 'lib', 'identity.inc.sh')


def identity():
    name = email = None
    with open(IDENTITY, encoding='utf-8') as fh:
        for line in fh:
            m = re.match(r"^(IDENTITY_NAME|IDENTITY_EMAIL)='(.*)'\s*$", line)
            if not m:
                continue
            if m.group(1) == 'IDENTITY_NAME':
                name = m.group(2)
            else:
                email = m.group(2)
    if not name or not email:
        raise SystemExit('commit_identity_check: %s does not define IDENTITY_NAME and IDENTITY_EMAIL' % IDENTITY)
    return name, email


def git(*args, cwd=None):
    p = subprocess.run(['git'] + list(args), cwd=cwd, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def commits_in(rng, cwd=None):
    # shlex.split, because a range is not always one revision: a force-push's fallback is "AFTER --not <other branch
    # heads>", and git reads that as arguments, not as one revision string. Hex shas and the literal --not carry no
    # quoting, so this splits the two shapes and nothing else.
    import shlex
    code, out, err = git('rev-list', '--reverse', *shlex.split(rng), cwd=cwd)
    if code != 0:
        return None, err.strip()
    return [l for l in out.splitlines() if l], ''


def fields(sha, cwd=None):
    code, out, err = git('log', '-1', '--format=%an%x00%ae%x00%cn%x00%ce', sha, cwd=cwd)
    if code != 0:
        return None
    return out.rstrip('\n').split('\x00')


def ci_range():
    """The range a push event carried, from the event GitHub hands the job.

    WHY THIS EXISTS. In this sandbox git is invoked with core.hooksPath=/dev/null on every command line, so a pre-push
    hook cannot fire here no matter where it is installed. The enforcement that binds on this box is therefore the gate:
    host_all runs this check, and in CI the range is the push's own before..HEAD, so a commit with someone else's identity
    turns the build red instead of leaving quietly. A red build is a refusal a person sees.
    """
    path = os.environ.get('GITHUB_EVENT_PATH')
    if not path or not os.path.exists(path):
        return None
    try:
        import json
        with open(path, encoding='utf-8') as fh:
            ev = json.load(fh)
    except (OSError, ValueError):
        return None
    before = (ev.get('before') or '').strip()
    if not before or set(before) == {'0'}:
        # A new branch: judge the tip's own commit rather than nothing. A branch creation carries its whole history,
        # which the audit handles; what a build can refuse is the commit it is about.
        return 'HEAD~1..HEAD'
    return '%s..HEAD' % before


def default_range(cwd=None):
    """What is about to leave: HEAD minus origin/main, and the branch's upstream only when origin/main does not exist.

    ONE BASE, THE HIGHEST ONE - NOT THE MERGE OF SEVERAL. This used to take `merge-base --octopus` of origin/main AND the
    checked-out branch's upstream, which is the LOWEST commit both share with HEAD. On a harness branch whose upstream
    sits behind main that answer is older than main itself: on 2026-12-21 it produced f6a78b63..HEAD - 41 commits - so
    the check judged history that was already on the remote, two commits pushed before the rule existed failed it, and
    every push was refused. A guard that asks about commits it is not pushing refuses the pushes that are right.

    origin/main is what a push adds to, so it is the base. The upstream is the fallback for a clone that has no
    origin/main at all, and it is used as a ref, not as a merge base: `ref..HEAD` is exactly the commits reachable from
    HEAD and not from ref, which is the set the push carries.
    """
    r = ci_range()
    if r:
        return r
    code, out, _ = git('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}', cwd=cwd)
    upstream = out.strip() if code == 0 and out.strip() else None
    for ref in ('origin/main', upstream):
        if ref and git('rev-parse', '--verify', '--quiet', ref, cwd=cwd)[0] == 0:
            return '%s..HEAD' % ref
    return None


def introduced_by(rng, cwd=None):
    """What a force-push introduced, from a range whose base is no longer in the repository. None when it cannot tell.

    WHY THIS EXISTS. A force-push rewrites the commits the remote had, so the push event's `before` is not an ancestor of
    `after` and is usually not in the repository at all: `git rev-list before..after` answers "Invalid revision range" and
    the check could not judge the push at all. On 2026-12-21 the force-push at 11:35 reddened identity-on-push with
    exactly that message - the check failed closed on the one operation where a wrong committer could slip in unseen.

    WHICH SHAPE, AND WHY THIS ONE. Two were possible: exclude every other ref AND tag, or exclude every other BRANCH HEAD
    only. This takes the second, because the first can be fooled: a tag pointing into the rewritten history would exclude
    every commit it reaches - and those are exactly the commits the push just introduced - so a tag would become a way to
    hide a commit from this check. A branch head cannot do that dishonestly: if another branch already carries a commit,
    that commit is genuinely published and this push is not the thing publishing it.

    WHAT IT COSTS, SAID PLAINLY. After a rewrite this judges everything reachable from `after` and from no other branch
    head, which includes older commits inside the rewritten history that were published before the rule existed. That is
    the strict direction: a false refusal is visible and arguable, and a silent pass is neither. It only applies when the
    range cannot be read, so a normal push is judged exactly as before.
    """
    parts = rng.split('..')
    after = parts[-1].strip() if parts else ''
    if not after or git('rev-parse', '--verify', '--quiet', after + '^{commit}', cwd=cwd)[0] != 0:
        return None
    full = git('rev-parse', after, cwd=cwd)[1].strip()
    code, out, _ = git('for-each-ref', '--format=%(objectname) %(refname)', 'refs/heads', 'refs/remotes', cwd=cwd)
    if code != 0:
        return None
    others = []
    for line in out.splitlines():
        bits = line.split(None, 1)
        if len(bits) != 2:
            continue
        sha, ref = bits
        if ref.endswith('/HEAD') or sha == full or sha in others:
            continue
        others.append(sha)
    if not others:
        return after
    return '%s --not %s' % (after, ' '.join(others))


def readable_range(rng, cwd=None):
    """(range to judge, the error the original raised) - the original when it reads, what the push introduced otherwise."""
    shas, err = commits_in(rng, cwd=cwd)
    if shas is not None:
        return rng, None
    alt = introduced_by(rng, cwd=cwd)
    if alt is None:
        return None, err
    shas2, err2 = commits_in(alt, cwd=cwd)
    if shas2 is None:
        return None, err2
    return alt, err


def judge(rng, name, email, cwd=None):
    """(bad, checked) where bad is [(sha, subject, field, value)]. No network, no state: a pure read of the range."""
    shas, err = commits_in(rng, cwd=cwd)
    if shas is None:
        raise SystemExit('commit_identity_check: cannot read %s: %s' % (rng, err))
    bad = []
    for sha in shas:
        f = fields(sha, cwd=cwd)
        if f is None:
            continue
        subject = git('log', '-1', '--format=%s', sha, cwd=cwd)[1].strip()
        for field, want, got in (('author name', name, f[0]), ('author email', email, f[1]),
                                 ('committer name', name, f[2]), ('committer email', email, f[3])):
            if got != want:
                bad.append((sha, subject, field, got, want))
    return bad, len(shas)


def self_test():
    """The check has to be seen failing on the shape it exists for: a wrong author, and a wrong committer."""
    fails = []
    root = tempfile.mkdtemp()

    def run_git(*args):
        return subprocess.run(['git'] + list(args), cwd=root, capture_output=True, text=True)

    def commit(path, msg, an, ae, cn, ce):
        with open(os.path.join(root, path), 'w') as fh:
            fh.write(msg + '\n')
        run_git('add', path)
        # THE FIXTURE'S IDENTITY IS SET IN THE ENVIRONMENT, NOT ONLY IN -c, AND THE INHERITED ONE IS REMOVED. push.sh
        # exports GIT_AUTHOR_NAME/EMAIL and GIT_COMMITTER_NAME/EMAIL so a commit cannot inherit the sandbox's identity -
        # and an environment variable beats `-c user.name`, so inside the offline pass the fixture commit was authored as
        # him, the check correctly passed it, and this self-test failed on the case it exists for. A self-test that
        # inherits the environment it is testing against is not isolated from it.
        # THE AMBIENT IDENTITY IS PUT THERE BEFORE IT IS FILTERED OUT. The filter below exists because push.sh exports these
        # four variables; on a box that does not, the filter removes nothing, both settings of the `not in` produce the same
        # environment, and the mutation harness reports it as a flip that changed no observable - which is true here and
        # false on the runner the case was written for. Seeding the sentinels makes the case say the same thing on every
        # box: the filter has something to remove, and the check below fails if it does not.
        ambient = dict(os.environ)
        ambient.update(GIT_AUTHOR_NAME='sandbox-name', GIT_AUTHOR_EMAIL='sandbox@example.invalid',
                       GIT_COMMITTER_NAME='sandbox-name', GIT_COMMITTER_EMAIL='sandbox@example.invalid')
        env = {k: v for k, v in ambient.items()
               if k not in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')}
        inherited = [k for k in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')
                     if k in env]
        if inherited:
            raise SystemExit('self-test fixture inherited the sandbox git identity: %s' % ', '.join(inherited))
        env.update(GIT_AUTHOR_NAME=an, GIT_AUTHOR_EMAIL=ae, GIT_COMMITTER_NAME=cn, GIT_COMMITTER_EMAIL=ce)
        p = subprocess.run(['git', '-c', 'user.name=' + an, '-c', 'user.email=' + ae,
                            'commit', '-q', '-m', msg], cwd=root, capture_output=True, text=True, env=env)
        if p.returncode != 0:
            raise SystemExit('self-test could not commit: %s' % p.stderr.strip())

    name, email = identity()
    run_git('init', '-q')
    commit('a', 'root', name, email, name, email)
    base = run_git('rev-parse', 'HEAD').stdout.strip()

    # 1. A clean range is not red: otherwise this self-test would pass by being red everywhere.
    commit('b', 'clean', name, email, name, email)
    bad, n = judge('%s..HEAD' % base, name, email, cwd=root)
    if bad or n != 1:
        fails.append('a conforming commit was judged bad: %r' % (bad,))

    # 2. A wrong AUTHOR name and address is named, with the sha and the value it saw.
    commit('c', 'wrong author', 'integrator', 'integrator@local', name, email)
    bad, n = judge('%s..HEAD' % base, name, email, cwd=root)
    if not bad:
        fails.append('a commit authored by integrator <integrator@local> passed')
    elif not any(b[2] == 'author email' and b[3] == 'integrator@local' for b in bad):
        fails.append('the wrong author email was not named: %r' % (bad,))

    # 3. A right author with a wrong COMMITTER is caught too: the committer is what the rewrite had to fix in 11 commits.
    commit('d', 'wrong committer', name, email, 'Instinct Agent', 'agent@instinct.com')
    bad, n = judge('%s..HEAD' % base, name, email, cwd=root)
    if not any(b[2] == 'committer email' and b[3] == 'agent@instinct.com' for b in bad):
        fails.append('a commit committed by Instinct Agent was not caught on the committer email: %r' % (bad,))

    # THE RANGE IS WHAT THE PUSH ADDS, NOT EVERYTHING THAT SHARES AN ANCESTOR WITH IT. The fixture below has a
    # wrong-committer commit that is ALREADY on origin/main and a branch upstream that sits behind it - the shape that
    # refused every push on 2026-12-21, because merge-base --octopus answered the upstream and the bad commit came back
    # into the range. Both directions are held: the old commit must not be judged, and a NEW wrong one must be.
    r2 = tempfile.mkdtemp()

    def run2(*args):
        return subprocess.run(['git'] + list(args), cwd=r2, capture_output=True, text=True)

    def commit2(path, msg, an, ae, cn, ce):
        with open(os.path.join(r2, path), 'w') as fh:
            fh.write(msg + '\n')
        run2('add', path)
        # THE AMBIENT IDENTITY IS PUT THERE BEFORE IT IS FILTERED OUT. The filter below exists because push.sh exports these
        # four variables; on a box that does not, the filter removes nothing, both settings of the `not in` produce the same
        # environment, and the mutation harness reports it as a flip that changed no observable - which is true here and
        # false on the runner the case was written for. Seeding the sentinels makes the case say the same thing on every
        # box: the filter has something to remove, and the check below fails if it does not.
        ambient = dict(os.environ)
        ambient.update(GIT_AUTHOR_NAME='sandbox-name', GIT_AUTHOR_EMAIL='sandbox@example.invalid',
                       GIT_COMMITTER_NAME='sandbox-name', GIT_COMMITTER_EMAIL='sandbox@example.invalid')
        env = {k: v for k, v in ambient.items()
               if k not in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')}
        inherited = [k for k in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')
                     if k in env]
        if inherited:
            raise SystemExit('self-test fixture inherited the sandbox git identity: %s' % ', '.join(inherited))
        env.update(GIT_AUTHOR_NAME=an, GIT_AUTHOR_EMAIL=ae, GIT_COMMITTER_NAME=cn, GIT_COMMITTER_EMAIL=ce)
        q = subprocess.run(['git', 'commit', '-q', '-m', msg], cwd=r2, capture_output=True, text=True, env=env)
        if q.returncode != 0:
            raise SystemExit('self-test could not commit: %s' % q.stderr.strip())
        return run2('rev-parse', 'HEAD').stdout.strip()

    run2('init', '-q')
    behind = commit2('r0', 'root', name, email, name, email)
    old_bad = commit2('r1', 'wrong committer, already on the remote', name, email, 'Instinct Agent', 'agent@instinct.com')
    commit2('r2', 'clean one', name, email, name, email)
    commit2('r3', 'clean two', name, email, name, email)
    run2('update-ref', 'refs/remotes/origin/main', old_bad)
    run2('update-ref', 'refs/remotes/origin/harness', behind)
    # A REMOTE-TRACKING REF IS NOT AN UPSTREAM UNTIL GIT CAN MAP ONE TO THE OTHER. Without this refspec, `@{u}` answers
    # "upstream branch 'refs/heads/harness' not stored as a remote-tracking branch" and resolves to nothing - so the first
    # cut of this case had no upstream at all and passed for a reason that had nothing to do with the defect.
    run2('config', 'remote.origin.url', r2)
    run2('config', 'remote.origin.fetch', '+refs/heads/*:refs/remotes/origin/*')
    branch = run2('symbolic-ref', '--short', 'HEAD').stdout.strip()
    run2('config', 'branch.%s.remote' % branch, 'origin')
    run2('config', 'branch.%s.merge' % branch, 'refs/heads/harness')
    # THE CASE MUST NOT READ THE CI ENVIRONMENT IT RUNS IN. On the gate runner GITHUB_EVENT_PATH is set, so ci_range()
    # answered for this fixture - 'HEAD~1..HEAD' when the event's before is all zeros - and default_range() never reached
    # origin/main at all. The case then redded on main with the very sentence it prints for the defect, on a tree where
    # the defect was fixed: full gate 50787525850, job self-tests-can-fail, "the range over a behind upstream is
    # 'HEAD~1..HEAD', not origin/main..HEAD". Same trap as the GIT_* identity variables above, one environment variable
    # over, so the variable is removed for this fixture and the removal is asserted rather than trusted.
    _ev = os.environ.pop('GITHUB_EVENT_PATH', None)
    try:
        if ci_range() is not None:
            fails.append('the fixture still sees a CI push event (%r), so it is not judging its own tree' % (ci_range(),))
        rng2 = default_range(cwd=r2)
        if rng2 != 'origin/main..HEAD':
            fails.append('the range over a behind upstream is %r, not origin/main..HEAD' % (rng2,))
        bad2, n2 = judge(rng2, name, email, cwd=r2)
        if bad2 or n2 != 2:
            fails.append('a commit already on the remote was judged: %d bad of %d in %s (%r)'
                         % (len(bad2), n2, rng2, bad2[:1]))
        # THE OLD SHAPE, ON THE SAME FIXTURE, IS THE RED THIS CASE EXISTS FOR - computed here so the case states the
        # defect rather than trusting that it was there.
        octo = run2('merge-base', '--octopus', 'origin/main', 'origin/harness', 'HEAD').stdout.strip()
        old_bad_range = '%s..HEAD' % octo
        old_bad_judged, _ = judge(old_bad_range, name, email, cwd=r2)
        if not old_bad_judged:
            fails.append('the fixture does not reproduce the defect: %s does not judge the remote commit' % old_bad_range)
        # AND A NEW WRONG COMMIT STILL FAILS, on the range the fix chose.
        commit2('r4', 'new, wrong committer', name, email, 'Instinct Agent', 'agent@instinct.com')
        bad3, _ = judge(default_range(cwd=r2), name, email, cwd=r2)
        if not any(b[2] == 'committer email' and b[3] == 'agent@instinct.com' for b in bad3):
            fails.append('a NEW commit with the wrong committer was not caught: %r' % (bad3,))
    finally:
        if _ev is not None:
            os.environ['GITHUB_EVENT_PATH'] = _ev

    # A FORCE-PUSH REWRITES THE BASE THE PUSH EVENT NAMES, so before..after cannot be read at all and the check used to
    # fail closed on it - the one operation where a wrong committer could slip in unseen. This fixture is a real
    # force-push: a bare remote, two commits, then the branch is reset and force-pushed, and the clone the check runs in
    # has never seen the old tip. Four cases, and the plain push is one of them, because a regression there would be
    # worse than the bug.
    r3 = tempfile.mkdtemp()
    remote, work = os.path.join(r3, 'remote.git'), os.path.join(r3, 'w')
    clone = os.path.join(r3, 'c')

    def g3(cwd, *args):
        return subprocess.run(['git'] + list(args), cwd=cwd, capture_output=True, text=True)

    def commit3(path, msg, cn, ce):
        with open(os.path.join(work, path), 'w') as fh:
            fh.write(msg + '\n')
        g3(work, 'add', path)
        # THE AMBIENT IDENTITY IS PUT THERE BEFORE IT IS FILTERED OUT. The filter below exists because push.sh exports these
        # four variables; on a box that does not, the filter removes nothing, both settings of the `not in` produce the same
        # environment, and the mutation harness reports it as a flip that changed no observable - which is true here and
        # false on the runner the case was written for. Seeding the sentinels makes the case say the same thing on every
        # box: the filter has something to remove, and the check below fails if it does not.
        ambient = dict(os.environ)
        ambient.update(GIT_AUTHOR_NAME='sandbox-name', GIT_AUTHOR_EMAIL='sandbox@example.invalid',
                       GIT_COMMITTER_NAME='sandbox-name', GIT_COMMITTER_EMAIL='sandbox@example.invalid')
        env = {k: v for k, v in ambient.items()
               if k not in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')}
        inherited = [k for k in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')
                     if k in env]
        if inherited:
            raise SystemExit('self-test fixture inherited the sandbox git identity: %s' % ', '.join(inherited))
        env.update(GIT_AUTHOR_NAME=name, GIT_AUTHOR_EMAIL=email, GIT_COMMITTER_NAME=cn, GIT_COMMITTER_EMAIL=ce)
        q = subprocess.run(['git', 'commit', '-q', '-m', msg], cwd=work, capture_output=True, text=True, env=env)
        if q.returncode != 0:
            raise SystemExit('self-test could not commit: %s' % q.stderr.strip())
        return g3(work, 'rev-parse', 'HEAD').stdout.strip()

    subprocess.run(['git', 'init', '-q', '--bare', remote])
    subprocess.run(['git', 'init', '-q', '-b', 'main', work])
    a1 = commit3('a', 'first', name, email)
    b1 = commit3('b', 'second', name, email)
    g3(work, 'remote', 'add', 'origin', remote)
    g3(work, 'push', '-q', 'origin', 'main')
    # THE BARE REPO'S HEAD STILL POINTS AT ITS INIT DEFAULT, so a clone of it checks nothing out and the plain-push case
    # below would commit into no worktree. Point it at main, which is what a remote whose default branch was pushed has.
    g3(remote, 'symbolic-ref', 'HEAD', 'refs/heads/main')
    g3(work, 'checkout', '-q', '-B', 'main', a1)
    c1 = commit3('c', 'rewritten, clean', name, email)
    g3(work, 'push', '-q', '--force', 'origin', 'main')
    # A LOCAL CLONE COPIES THE OBJECT DATABASE, unreachable commits included, so the old tip would still be here and the
    # range would read fine - the fixture would reproduce nothing. The file:// URL forces the transport, which sends only
    # what the remote's refs reach: the shape the runner is in after a force-push.
    subprocess.run(['git', 'clone', '-q', 'file://' + remote, clone])
    # THE OLD TIP IS NOT HERE: that is what makes the range unreadable, and it is asserted rather than assumed.
    if g3(clone, 'cat-file', '-e', b1).returncode == 0:
        fails.append('the force-push fixture still carries the old tip, so it does not reproduce the defect')
    rng3 = '%s..%s' % (b1, c1)
    if commits_in(rng3, cwd=clone)[0] is not None:
        fails.append('the force-push fixture range %s is readable, so it does not reproduce the defect' % rng3)
    got3, _ = readable_range(rng3, cwd=clone)
    bad3, n3 = judge(got3, name, email, cwd=clone) if got3 else ([('', '', '', '', '')], 0)
    if got3 is None or bad3:
        fails.append('a force-push of clean commits did not pass: range %r, bad %r' % (got3, bad3[:1]))
    if n3 != 2:
        fails.append('the force-push judged %d commit(s), expected the two the new tip publishes' % n3)
    # A TAG INSIDE THE REWRITTEN HISTORY MUST NOT HIDE ANYTHING. Excluding tags would drop every commit a tag reaches,
    # which is exactly the set the push introduced, so the tag is placed on the oldest commit and the count must not move.
    g3(clone, 'tag', 'inside', a1)
    got4, _ = readable_range(rng3, cwd=clone)
    bad4, n4 = judge(got4, name, email, cwd=clone) if got4 else ([('', '', '', '', '')], 0)
    if bad4 or n4 != 2:
        fails.append('a tag inside the rewritten history changed the judged set: %d commit(s), bad %r' % (n4, bad4[:1]))
    # AND A FORCE-PUSH THAT INTRODUCES A WRONG COMMITTER STILL FAILS.
    g3(work, 'checkout', '-q', '-B', 'main', a1)
    d1 = commit3('d', 'rewritten, wrong committer', 'Instinct Agent', 'agent@instinct.com')
    g3(work, 'push', '-q', '--force', 'origin', 'main')
    subprocess.run(['git', 'clone', '-q', 'file://' + remote, clone + '2'])
    got5, _ = readable_range('%s..%s' % (b1, d1), cwd=clone + '2')
    bad5, _ = judge(got5, name, email, cwd=clone + '2') if got5 else ([], 0)
    if not any(b[2] == 'committer email' and b[3] == 'agent@instinct.com' for b in bad5):
        fails.append('a force-push that introduced a wrong committer was not caught: %r' % (bad5,))
    # THE PLAIN PUSH IS UNTOUCHED: a readable range is judged as it was, with no fallback line and no exclusions.
    with open(os.path.join(clone, 'e'), 'w') as fh:
        fh.write('plain\n')
    g3(clone, 'add', 'e')
    g3(clone, '-c', 'user.name=' + name, '-c', 'user.email=' + email, 'commit', '-q', '-m', 'plain push')
    e1 = g3(clone, 'rev-parse', 'HEAD').stdout.strip()
    plain = '%s..%s' % (c1, e1)
    got6, why6 = readable_range(plain, cwd=clone)
    if got6 != plain or why6 is not None:
        fails.append('a readable range was rewritten by the fallback: %r (error %r)' % (got6, why6))
    bad6, n6 = judge(got6, name, email, cwd=clone)
    if bad6 or n6 != 1:
        fails.append('a plain push of one clean commit judged %d commit(s), bad %r' % (n6, bad6[:1]))

    for m in fails:
        print('FAIL:', m)
    print('commit_identity_check --self-test: 9 checks, %d failed' % len(fails))
    return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--range', default=None, help='revision range to judge (default: what HEAD has over origin/main)')
    ap.add_argument('--commits', nargs='+', default=None,
                    help='explicit shas to judge (the pre-push hook uses this for a ref with no remote side yet)')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    name, email = identity()
    if a.commits:
        bad = []
        for sha in a.commits:
            f = fields(sha)
            if f is None:
                raise SystemExit('commit_identity_check: cannot read %s' % sha)
            subject = git('log', '-1', '--format=%s', sha)[1].strip()
            for field, want, got in (('author name', name, f[0]), ('author email', email, f[1]),
                                     ('committer name', name, f[2]), ('committer email', email, f[3])):
                if got != want:
                    bad.append((sha, subject, field, got, want))
        for sha, subject, field, got, want in bad:
            print('::error::%s %s - %s is %r, must be %r' % (sha[:9], subject[:70], field, got, want))
        if bad:
            print('commit_identity_check: REFUSED - %d of %d commit(s) carry an identity that is not his.'
                  % (len(bad), len(a.commits)))
            return 1
        print('commit identity: %d commit(s), all authored and committed as %s <%s>' % (len(a.commits), name, email))
        return 0
    rng = a.range or default_range()
    if not rng:
        print('commit_identity_check: no range and no origin/main to compare against; nothing to judge is not a pass '
              'for a check that decides whether a push may leave, so pass --range')
        return 2
    readable, why = readable_range(rng)
    if readable is None:
        print('commit_identity_check: cannot read %s: %s' % (rng, why))
        return 2
    if readable != rng:
        # SAID OUT LOUD, because a range that is not the one the caller asked for must never look like the one it asked
        # for: this line is how a reader tells a force-push judgement from a plain one.
        print('commit identity: %s is not readable in this clone - a force-push rewrote its base - so the commits this '
              'push introduced are judged instead: %s' % (rng, readable))
    rng = readable
    bad, n = judge(rng, name, email)
    for sha, subject, field, got, want in bad:
        print('::error::%s %s - %s is %r, must be %r (%s)'
              % (sha[:9], subject[:70], field, got, want, 'author and committer are both his'))
    if bad:
        # THE NUMERATOR COUNTS COMMITS, NOT FIELDS. It counted the violation list, so one commit with a wrong committer
        # name AND address read "2 of 2 commit(s)" - two offenders where there was one, and on a two-commit range the
        # denominator made it look like the whole push. A red that overstates how much is wrong is read as a bigger
        # problem than it is, and the per-field lines above already say exactly which fields.
        print('commit_identity_check: REFUSED - %d of %d commit(s) in %s carry an identity that is not his. '
              'Re-author them (trees and messages unchanged) before this push leaves.'
              % (len({b[0] for b in bad}), n, rng))
        return 1
    print('commit identity: %d commit(s) in %s, all authored and committed as %s <%s>' % (n, rng, name, email))
    return 0


if __name__ == '__main__':
    sys.exit(main())
