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
    code, out, err = git('rev-list', '--reverse', rng, cwd=cwd)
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
    """What is about to leave: HEAD minus origin/main, and minus this branch's upstream when it has one."""
    r = ci_range()
    if r:
        return r
    code, out, _ = git('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}', cwd=cwd)
    upstream = out.strip() if code == 0 and out.strip() else None
    bases = []
    for ref in ('origin/main', upstream):
        if ref and git('rev-parse', '--verify', '--quiet', ref, cwd=cwd)[0] == 0:
            bases.append(ref)
    if not bases:
        return None
    code, out, _ = git('merge-base', '--octopus', *bases + ['HEAD'], cwd=cwd)
    if code != 0:
        return None
    return '%s..HEAD' % out.strip()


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
        env = {k: v for k, v in os.environ.items()
               if k not in ('GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL')}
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

    for m in fails:
        print('FAIL:', m)
    print('commit_identity_check --self-test: 3 checks, %d failed' % len(fails))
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
    bad, n = judge(rng, name, email)
    for sha, subject, field, got, want in bad:
        print('::error::%s %s - %s is %r, must be %r (%s)'
              % (sha[:9], subject[:70], field, got, want, 'author and committer are both his'))
    if bad:
        print('commit_identity_check: REFUSED - %d of %d commit(s) in %s carry an identity that is not his. '
              'Re-author them (trees and messages unchanged) before this push leaves.' % (len(bad), n, rng))
        return 1
    print('commit identity: %d commit(s) in %s, all authored and committed as %s <%s>' % (n, rng, name, email))
    return 0


if __name__ == '__main__':
    sys.exit(main())
