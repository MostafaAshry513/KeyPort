#!/usr/bin/env python3
"""Every self-test in the tree must be able to fail.

WHY THIS EXISTS
  gate_entry_check.py's self-test printed "45 of 45 cases as expected" over three lines that read WRONG, and exited 0:
  its loop printed WRONG without incrementing the counter the exit read, and its final assertion read ok and buf left
  over from the last iteration. Nothing ever asked that file to fail, so it rotted in place and every run of it said
  the entries were fine. A self-test that cannot fail is worse than no self-test: it is a signature on work nobody did.

WHAT IT DOES
  For every subject - a python module with a self_test, or a *_selftest.sh - it runs the subject and requires exit 0,
  then flips one case and requires a non-zero exit, then puts the tree back. A subject where the flip does not change
  the exit is reported with the file and the case it tried, so a red points at the harness rather than at this runner.

  PYTHON: the flip is a comparison inside self_test, inverted in a copy of the module written into tools/qa (so its
  sibling imports still resolve) and removed afterwards. Candidates are tried in order until one reds the subject; the
  case that did is named by its line and its source text. A module where no comparison can red it is a finding: its
  self-test cannot fail.

  SHELL: the flip is the subject's own sabotage switch, SABOTAGE=1 (or VIOLATION=1 for the ones that spell it that
  way). A *_selftest.sh with no switch is a finding: it has no case that can be flipped, which is the constraint that
  keeps a new harness from joining untested.

A SWITCH IS NOT A CASE
  A comparison that turns on sabotage or violation mode is control, not expectation: flipping it proves the switch works,
  not that a case can fail. ledger_collect.py's `os.environ.get('SABOTAGE') == '1'` put the subject into its own sabotage
  mode, where printing failures and exiting 0 is the required behaviour, and this harness read that as a dead case. Those
  comparisons are skipped by name.

WHAT IT IS NOT
  Not a coverage tool and not a proof that the cases are the right ones. It answers one question: would this file tell
  you if the thing it tests broke.

USAGE
  python3 tools/qa/mutation_harness.py                 # every subject
  python3 tools/qa/mutation_harness.py --only NAME     # one file (with or without its extension)
  python3 tools/qa/mutation_harness.py --only NAME --name-silent   # and name each flip that changed nothing
  python3 tools/qa/mutation_harness.py --self-test
"""
import json
import os
import re
import sys
import time
import ast
import glob
import shutil
import tempfile
import subprocess

QA = os.path.dirname(os.path.abspath(__file__))
PY = sys.executable or 'python3'
TIMEOUT = 180

INVERT = {
    'Eq': '!=', 'NotEq': '==', 'Lt': '>=', 'Gt': '<=', 'LtE': '>', 'GtE': '<',
    'Is': 'is not', 'IsNot': 'is', 'In': 'not in', 'NotIn': 'in',
}
ORIGINAL = {v: k for k, v in INVERT.items()}


# A MUTATION THAT OUTLIVES THE RUN IS A BROKEN LIBRARY IN THE WORKTREE. On 2026-12-12 a pre-push pass was killed at its
# 115-second limit while this harness was walking the shell subjects; the parent died, the walk did not, and for two
# minutes tools/qa/lib/type_verified.inc.sh held `-ge` where it should hold `-lt` while ready.inc.sh and anr.inc.sh were
# being rewritten in turn. Nothing pushed - push_sha refuses a dirty tree - but that guard exists for a different reason
# and only happened to cover this one: a commit taken in that window from a script instead of a hand would have shipped a
# mutated library. So the restore is registered before the first write, and it fires on EXIT, SIGTERM, SIGINT and SIGHUP
# alike. A restore that only fires on the happy path is not a restore.
_INFLIGHT = {}
# SCRATCH COPIES THE OPERATOR WRITES AND MUST DELETE ITSELF. The mutated copy of a python subject is written beside it and
# removed in a finally - and a finally does not run on SIGKILL, and it does run on SIGTERM but only after the tree has
# already been read by whoever is watching. Worse, the name was derived from the subject's: `_hmut_fixture_lint.py` is a
# TRACKED file in this tree (a leftover from a run that wrote its temp copy here and had it committed), so the operator
# wrote over a committed file and then deleted it. The worktree showed "D tools/qa/_hmut_fixture_lint.py" and the
# restore-on-kill subject read that as the harness failing to restore.
_SCRATCH = set()

# A COPY WRITTEN BESIDE ITS SUBJECT IS A FILE IN THE WORKTREE, AND A KILLED PASS LEAVES IT THERE. A finally does not run on
# SIGKILL, and the pre-push pass kills a subject on the wall clock, so the copy outlives the process that wrote it. On
# 2026-12-25 one appeared as a 1518-line _hmut_row_population_check.py and was swept into a 98KB patch by `git add -A
# tools/qa`; it was caught by a reader, not by a check. The prefixes above make a leftover harmless to the NEXT run, but
# they cannot make it absent from the tree between the kill and that run - which is the window a directory staging sees.
# So the copy is written into a temporary directory OUTSIDE the tree: nothing stages it, no instrument walks it, and a
# killed pass leaves the worktree exactly as it was. A .gitignore line would hide the next one instead of stopping it.
#
# THE COPY STILL HAS TO RUN AS IF IT SAT BESIDE ITS SUBJECT. A copy written to /tmp and run from there loses the
# subject's import path - proven 2026-12-18: control_assert.py's flipped copy exits non-zero from /tmp and
# byte-identically to its baseline from tools/qa - and a subject that derives its own directory from __file__ would
# look in the wrong place. So the copy is executed by a wrapper that sets __file__ to the subject's real path and puts
# that directory on sys.path: the code under test is the mutated one, and everything it derives from its own location
# is what it derives in place.
_OPERATOR_TMP = None
_OPERATOR_WRAPPER = None

WRAPPER_SOURCE = """\
import os, sys
copy, real = sys.argv[1], sys.argv[2]
sys.argv = [copy] + sys.argv[3:]
sys.path.insert(0, os.path.dirname(os.path.abspath(copy)))
src = open(copy, encoding='utf-8', errors='replace').read()
g = {'__file__': copy, '__name__': '__main__', '__doc__': None, '__package__': None, '__builtins__': __builtins__}
exec(compile(src, copy, 'exec'), g)
"""


def operator_copy_dir():
    """A temporary MIRROR of the tree the operator writes its copies into: outside the repository, nothing to stage.

    TWO THINGS __file__ HAS TO MEAN AT ONCE, AND A TEMP DIRECTORY CANNOT DO BOTH. A copy has to keep the subject's import
    path and the paths the subject derives from its own location - proven 2026-12-18 - so the first version of this set
    __file__ to the subject's real path. That broke every subject that drives ITSELF as a subprocess: anr_window.py's
    cases run `python3 os.path.abspath(__file__)` and read the key=value line the child prints, so the child re-ran the
    unmutated original and agreed with the baseline at all twenty of its comparisons. The walk then reported "cannot be
    made to fail" about a subject it had stopped being able to see - the defect this harness exists to catch, produced by
    the harness.

    So the copy lives in a MIRROR of the repository instead: every entry at the repository root, in tools, and in
    tools/qa is a symlink to the real one, and the copy is a real file inside the mirrored tools/qa. A self-re-exec then
    runs the mutated copy, dirname(__file__) resolves every sibling, and dirname(dirname(__file__)) is a directory that
    holds the repository's own entries - which is what a subject computing a repo root from its own path expects.
    """
    global _OPERATOR_TMP, _OPERATOR_WRAPPER
    if _OPERATOR_TMP is None or not os.path.isdir(_OPERATOR_TMP):
        root = os.path.dirname(os.path.dirname(QA))
        _OPERATOR_TMP = tempfile.mkdtemp(prefix='qa-operator-')
        qa_mirror = os.path.join(_OPERATOR_TMP, 'tools', 'qa')
        os.makedirs(qa_mirror)
        for name in os.listdir(root):
            if name in ('tools', '.git'):
                continue
            try:
                os.symlink(os.path.join(root, name), os.path.join(_OPERATOR_TMP, name))
            except OSError:
                pass
        for name in os.listdir(os.path.dirname(QA)):
            if name == 'qa':
                continue
            try:
                os.symlink(os.path.join(os.path.dirname(QA), name), os.path.join(_OPERATOR_TMP, 'tools', name))
            except OSError:
                pass
        for name in os.listdir(QA):
            try:
                os.symlink(os.path.join(QA, name), os.path.join(qa_mirror, name))
            except OSError:
                pass
        _OPERATOR_WRAPPER = os.path.join(_OPERATOR_TMP, '_run_copy.py')
        with open(_OPERATOR_WRAPPER, 'w') as f:
            f.write(WRAPPER_SOURCE)
    return _OPERATOR_TMP


def operator_copy(stem, prefix):
    """A path in the mirror of tools/qa for the mutated copy of <stem>.py."""
    return os.path.join(operator_copy_dir(), 'tools', 'qa', '%s%s.py' % (prefix, stem))


def drop_operator_dir():
    """Remove the out-of-tree directory the copies were written into.

    Best effort, and not a guarantee: a SIGKILL leaves it in /tmp, which is the point - it is not in the tree, so
    nothing stages it, and the next run makes its own directory rather than reusing whatever a killed one left.
    """
    global _OPERATOR_TMP, _OPERATOR_WRAPPER
    if _OPERATOR_TMP:
        shutil.rmtree(_OPERATOR_TMP, ignore_errors=True)
    _OPERATOR_TMP = None
    _OPERATOR_WRAPPER = None


# A SHELL SUBJECT CANNOT BE RUN FROM A TEMP DIRECTORY THE WAY A PYTHON ONE CAN. It finds its library with
# "$(dirname "$0")/lib/...", so a copy of the subject alone loses it, and five of the eight that source a library also
# reach above tools/qa - ROOT=, git -C, or a cd to the repository root - so a copy of the two files is not enough either.
# The answer is a DETACHED WORKTREE AT THE COMMIT UNDER TEST: real directories at every level, a real tools, a real repo
# root, objects shared with the main repository so it costs nothing to make, and a write inside it lands in the worktree
# instead of travelling a symlink back into the tree this harness is measuring.
#
# THE COMMIT IS RESOLVED TO A SHA FIRST. A worktree at a branch name is a moving target, and a flip applied while the
# branch moved would be measuring two different trees. Measured 2026-12-25: a subject run in a worktree at the same sha
# reds on the same sabotage as it does in place, and input_checked_selftest.sh - which reads through ROOT and cds to the
# repository root - passes there, 13 of 13.
#
# THE MAIN TREE'S INDEX AND HEAD ARE NOT REACHABLE FROM IT. A worktree carries its own index and HEAD under
# .git/worktrees/<name>/, and `git status`, `git rev-parse` and `git add` run inside one leave the main tree's index and
# HEAD byte-identical (checked by hash on 2026-12-25).
_WORKTREE = None


def shell_worktree():
    """A detached checkout of the commit under test, outside the tree, for shell subjects to be broken in."""
    global _WORKTREE
    if _WORKTREE is not None:
        return _WORKTREE or None
    sha = subprocess.run(['git', '-C', QA, 'rev-parse', 'HEAD'],
                         capture_output=True, text=True).stdout.strip()
    if not sha:
        _WORKTREE = ''
        return None
    d = tempfile.mkdtemp(prefix='qa-worktree-')
    os.rmdir(d)
    r = subprocess.run(['git', '-C', QA, 'worktree', 'add', '--detach', d, sha],
                       capture_output=True, text=True)
    if r.returncode != 0:
        # A WORKTREE THAT CANNOT BE MADE IS NOT A REASON TO STOP MEASURING. The in-place path below still works and is
        # still journalled; this one just does not get the protection.
        _WORKTREE = ''
        return None
    _WORKTREE = d
    return d


def drop_shell_worktree():
    """Remove the worktree a run made, and prune one a kill left behind."""
    global _WORKTREE
    if _WORKTREE:
        subprocess.run(['git', '-C', QA, 'worktree', 'remove', '--force', _WORKTREE],
                       capture_output=True)
    subprocess.run(['git', '-C', QA, 'worktree', 'prune'], capture_output=True)
    _WORKTREE = None


def _tracked(path):
    """True when git knows this path, so a scratch copy may never take its name."""
    r = subprocess.run(['git', '-C', QA, 'ls-files', '--error-unmatch', os.path.relpath(path, QA)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return r.returncode == 0


def free_scratch(preferred):
    """A path the operator may write and delete: the preferred name only when nothing is there AND git does not know it."""
    base, ext = os.path.splitext(preferred)
    for k in range(0, 1000):
        cand = preferred if k == 0 else '%s-%d%s' % (base, k, ext)
        if not os.path.exists(cand) and not _tracked(cand):
            return cand
    raise RuntimeError('no free scratch name beside %s' % preferred)


def drop_scratch():
    """Remove every scratch copy this process made. Called from the same place restore_inflight is."""
    for path in list(_SCRATCH):
        try:
            os.remove(path)
        except OSError:
            pass
        _SCRATCH.discard(path)

# THE MEMORY IS NOT ENOUGH, BECAUSE SIGKILL DOES NOT RUN A HANDLER. install_traps covers EXIT, SIGTERM, SIGINT and SIGHUP,
# and the pre-push pass's wall sends SIGKILL to a chunk that has outlived it: the process dies with a lib mutated, no
# handler runs, and the next chunk rightly refuses the tree as carrying the harness's own edit - which cost two restores
# by hand on 16 December. So the same registration is written to a journal OUTSIDE the tree before the write, and the next
# run reads it, puts the file back and names what it put back: debris that can be proved instead of a dirty tree to guess
# at. THE JOURNAL STORES THE PATH RELATIVE TO THE QA DIRECTORY, not the absolute path: a journal written by a run in a
# scratch worktree would otherwise restore a file in whatever tree that absolute path pointed at, and the two trees a
# pre-push pass uses are exactly the case that would hit.
# IT LIVES WHERE THE PRE-PUSH RECORD LIVES, NOT IN tmp. A cleared /tmp, a different TMPDIR or a reboot leaves nothing to
# recover from, and the tree is simply dirty again - the journal has to outlive the thing that killed the run. ~/.cache is
# where prepush keeps the record it relies on across chunks, and that directory has already proved it survives what tmp
# does not. Same file format and the same keys as before: this is the location, not the mechanism.
JOURNAL = os.path.join(os.path.expanduser('~'), '.cache', 'keyport-qa-mutation-inflight.json')
# THE WALKED SET, SO A WALL DOES NOT THROW AWAY WHAT WAS MEASURED. A plain run always starts at subject 1, so successive
# windows re-measure the same cheapest slice and the debt number never moves - measured on 2026-12-25, where three runs in
# a row each reported "measured 19 of 142". It lives beside the journal for the journal's own reason: a cleared /tmp or a
# reboot must not silently forget it.
#
# IT CARRIES THE TREE IT WAS WALKED ON, AND THAT IS THE WHOLE SAFETY OF IT. A skip list from another sha would skip
# subjects nobody measured on this tip and the line would read complete while it is not, so a different sha voids the set
# and the run says so out loud rather than restarting quietly.
WALKED = os.path.join(os.path.expanduser('~'), '.cache', 'keyport-qa-mutation-walked.json')


def tree_sha():
    """The commit this walk is measuring, or '' when the tree is not a git checkout."""
    try:
        p = subprocess.run(['git', 'rev-parse', 'HEAD'],
                           cwd=os.path.dirname(os.path.abspath(__file__)),
                           capture_output=True, text=True)
    except OSError:
        return ''
    return p.stdout.strip() if p.returncode == 0 else ''


def load_walked():
    try:
        return json.load(open(WALKED, encoding='utf-8'))
    except (OSError, ValueError):
        return {}


def save_walked(sha, names):
    if not sha:
        return                      # no sha, no safe skip list
    try:
        os.makedirs(os.path.dirname(WALKED), exist_ok=True)
        with open(WALKED, 'w', encoding='utf-8') as f:
            json.dump({'sha': sha, 'subjects': sorted(names)}, f)
    except OSError:
        pass


def journal_write(path, original, subject):
    try:
        data = json.load(open(JOURNAL, encoding='utf-8')) if os.path.exists(JOURNAL) else {}
    except (OSError, ValueError):
        data = {}
    data[os.path.relpath(path, QA)] = {'original': original, 'subject': subject, 'pid': os.getpid()}
    try:
        os.makedirs(os.path.dirname(JOURNAL), exist_ok=True)
        with open(JOURNAL, 'w', encoding='utf-8') as f:
            json.dump(data, f)
    except OSError:
        pass


def journal_clear(path):
    try:
        data = json.load(open(JOURNAL, encoding='utf-8')) if os.path.exists(JOURNAL) else {}
    except (OSError, ValueError):
        data = {}
    data.pop(os.path.relpath(path, QA), None)
    try:
        if data:
            with open(JOURNAL, 'w', encoding='utf-8') as f:
                json.dump(data, f)
        elif os.path.exists(JOURNAL):
            os.remove(JOURNAL)
    except OSError:
        pass


def journal_recover(qa=None):
    """Put back anything a killed run left mutated, and name it. Called before any subject is walked."""
    qa = qa or QA
    if not os.path.exists(JOURNAL):
        return []
    try:
        data = json.load(open(JOURNAL, encoding='utf-8'))
    except (OSError, ValueError):
        data = {}
    restored, unrestored = [], []
    for rel, rec in sorted(data.items()):
        path = os.path.join(qa, rel)
        # A JOURNAL THAT NAMES A PATH OUTSIDE THE QA DIRECTORY RESTORES NOTHING, and is not a finding about the tree: it
        # is a record this harness did not write, or one written by a tree at a different path. Refusing over it would
        # stop a run for something it cannot have caused.
        if os.path.commonpath([os.path.abspath(path), os.path.abspath(qa)]) != os.path.abspath(qa):
            continue
        try:
            now = open(path, errors='replace').read()
        except OSError:
            unrestored.append('%s (%s): the file is gone, so what the journal holds cannot be put back'
                              % (rel, rec.get('subject', '?')))
            continue
        if now != rec.get('original', ''):
            try:
                with open(path, 'w', encoding='utf-8') as f:
                    f.write(rec.get('original', ''))
                if open(path, errors='replace').read() != rec.get('original', ''):
                    unrestored.append('%s (%s): the restore did not land' % (rel, rec.get('subject', '?')))
                else:
                    restored.append('%s (%s, pid %s)' % (rel, rec.get('subject', '?'), rec.get('pid', '?')))
            except OSError as e:
                unrestored.append('%s (%s): %s' % (rel, rec.get('subject', '?'), e))
    try:
        os.remove(JOURNAL)
    except OSError:
        pass
    if unrestored:
        return restored + ['UNRESTORED ' + u for u in unrestored]
    return restored

def restore_inflight(*_a):
    """Put every file this process has mutated back, whatever killed it - and remove the copies it wrote."""
    drop_scratch()
    for path, body in list(_INFLIGHT.items()):
        try:
            with open(path, 'w') as f:
                f.write(body)
        except OSError:
            pass
        journal_clear(path)
        _INFLIGHT.pop(path, None)


# A SUBJECT AT OR OVER THIS COST IS PRINTED BY NAME, so a shard that is still a wedge says which subject did it.
# A SUBJECT MAY NOT EAT THE WALK. One module on this tree has 104 comparisons to flip at 2.9s a run, which is five minutes
# for one subject of 124: the walk then reaches the wall with nothing printed, and the subject that reds is the one whose
# job is to catch decorative self-tests. The budget is per subject and it is a CEILING, not a pass: a subject that runs out
# is reported as unproven and still reds, because a slow subject that came back green would be the same lie as a case that
# cannot fail. Override with --subject-budget SECONDS.
SUBJECT_BUDGET_SECONDS = 900.0
SLOW_SUBJECT_SECONDS = 10.0

# THE SUBJECTS THAT COST MORE THAN A SHARD MAY, MEASURED AND NAMED. Sharding by index cannot help these: pty_vline_selftest.sh
# alone is 58.9s of the walk, so whichever slice it lands in is a wedge, and a slice that is a wedge can never be
# recorded - the shape that stopped every push on 16 December. They are excluded from the index shards and walked as their
# own subject, which is declared NOT MEASURED HERE in the pre-push pass with these numbers, printed, and run by the gate's
# host job. A subject that leaves this list is measured again by the shards.
# THE NUMBERS ARE FOR THE WALK THE SHARDS SLICE, WHICH IS --helper. Measured 2026-12-17 by walking every subject alone with
# `--helper --only <subject>` and reading this harness's own "slow <name> <cost>s" line, never a wall clock. The tree is the
# one gate run 49980026591 ran, re-checked on 35cd19da, which moves only gate_entry.json; the other 91 subjects are under
# SLOW_SUBJECT_SECONDS in that walk. The unsharded self-test walk has slow subjects of its own - control_assert.py 82.6s and
# gate_entry_check.py over 114s among them - and they are NOT this dict's business: listing one here takes it out of the
# helper shards too, so the dict is rebuilt from the walk it slices, never from whichever walk was measured last.
# A SLOW SUBJECT THAT IS NOT ON THIS LIST WEDGES WHICHEVER SHARD HOLDS IT, and the wedge is silent: the slow line prints
# after the subject finishes, so a shard cut by the wall never prints the number that would have named it.
SLOW_SUBJECTS = {
    'pty_vline_selftest.sh': 58.9,
    'fresh_certified_selftest.sh': 18.3,
    # MEASURED 2026-12-26, and it is here because a declaration made it a real walk: debug_row_selftest.sh had no target in
    # helper_targets.py, so it cost nothing and was reported as a finding; now the operator walks its 86 helper candidates,
    # and inside a shard that was over 115 seconds with the subject still running. On its own with the declaration it is
    # 37 s, which is more than a shard of six can hold beside the five around it. It moves here rather than shrinking every
    # shard below its cost: the slow subject is one subject, judged by the gate's host job, and that is written down.
    'debug_row_selftest.sh': 37.0,
}


def report_incomplete():
    """SAY WHAT THE WALK COVERED, AT ANY WALL. A pass killed at the wall used to print no summary at all, so a stage that
    measured 35 of 139 subjects and one that measured all 139 read the same from the outside: the log simply stopped. The
    count travels with its population here too - measured, unmeasured, and the unmeasured named - because a fragment
    reported as a whole is the same defect as a count with no subject behind it. On 2026-12-25 a 110-second window
    measured 35 of 139 and nothing said so.
    """
    st = globals().get('WALK_STATE')
    if not st or st.get('done'):
        return
    done = st['idx']
    left = st['names'][done:]
    shown = ', '.join(left) if len(left) <= 12 else ', '.join(left[:12]) + ', ...'
    carried = st.get('carried', 0)
    print('mutation harness: INCOMPLETE - measured %d this pass%s of %d subject(s); %d unmeasured and carried as debt: %s'
          % (done, (' plus %d carried from an earlier pass on this tree' % carried) if carried else '',
             st['total'], len(left), shown))
    sys.stdout.flush()


def install_traps():
    import atexit
    import signal
    atexit.register(report_incomplete)
    atexit.register(restore_inflight)
    atexit.register(drop_operator_dir)
    atexit.register(drop_shell_worktree)
    for name in ('SIGTERM', 'SIGINT', 'SIGHUP'):
        sig = getattr(signal, name, None)
        if sig is None:
            continue
        try:
            signal.signal(sig, lambda s, f: (restore_inflight(), drop_operator_dir(), drop_shell_worktree(), sys.exit(128 + s)))
        except (ValueError, OSError):
            pass


# THE OPERATOR WRITES TWO KINDS OF COPY, AND BOTH ARE THE SAME HAZARD. The case operator writes _mut_<stem>.py and the
# helper operator writes _hmut_<stem>.py, each beside the file it is attacking, each removed in a finally - which a
# SIGKILL, a runner timeout or a killed CI step never reaches. This tuple is the only place the prefixes are named:
# clean_leftovers removes them and subjects() skips them, so one edit covers both halves of the rule. Until 13 Dec it
# held only _mut_, and the helper operator's copies were invisible to both: not removed at entry, and counted as
# subjects the walk cannot flip, which is the same self-poisoning the _mut_ rule was written for.
OPERATOR_COPY_PREFIXES = ('_mut_', '_hmut_')


def is_operator_copy(name):
    """True for a file the operator wrote beside a subject, whatever kind of operator it was."""
    return os.path.basename(name).startswith(OPERATOR_COPY_PREFIXES)


def clean_leftovers(qa=None):
    """Delete the operator's own copies left behind by an interrupted pass, and say which.

    SKIPPING THE PREFIX IS NOT ENOUGH. A killed pass leaves _mut_<stem>.py or _hmut_<stem>.py beside the file it was
    attacking; the skip stops the next run from counting it as a subject, but the file is still in the tree, and the
    next instrument that walks the tree - a lint counting definitions, a doc index, a citation check - reports a
    finding about a file nobody wrote. So a run starts by removing them. It only ever removes the operator's own
    prefixes, never a subject.
    """
    qa = qa or QA
    gone = []
    for pre in OPERATOR_COPY_PREFIXES:
        for p in sorted(glob.glob(os.path.join(qa, pre + '*'))):
            try:
                os.remove(p)
                gone.append(os.path.basename(p))
            except OSError:
                pass
    return sorted(gone)


def subjects():
    out = []
    for p in sorted(glob.glob(os.path.join(QA, '*.py'))):
        if os.path.basename(p) == os.path.basename(__file__):
            continue
        # A COPY OF A SUBJECT IS NOT A SUBJECT. The operator writes _mut_<stem>.py or _hmut_<stem>.py beside the file
        # it is attacking and removes it when it is done - but an interrupted pass leaves one behind, and the next run
        # then counts it as a NEW subject it cannot flip, redding on its own leftovers (which is exactly what happened
        # at 11:16 after a run was killed mid-pass). Skipping the prefixes makes a killed run harmless instead of
        # poisoning the next one.
        if is_operator_copy(p):
            continue
        try:
            src = open(p, errors='replace').read()
        except OSError:
            continue
        if re.search(r'^def self_test\s*\(', src, re.M):
            out.append(('python', p))
    for p in sorted(glob.glob(os.path.join(QA, '*_selftest.sh'))):
        out.append(('shell', p))
    return out


def run(cmd, env=None, cwd=None):
    e = dict(os.environ)
    if env:
        e.update(env)
    try:
        p = subprocess.run(cmd, cwd=cwd or os.path.dirname(os.path.dirname(QA)), capture_output=True, text=True, timeout=TIMEOUT, env=e)
        return p.returncode, (p.stdout or '') + (p.stderr or '')
    except subprocess.TimeoutExpired:
        return 124, 'timeout after %ds' % TIMEOUT


def py_command(path, real=None):
    """The command that runs a subject, or a mutated copy of one.

    A copy is run through the wrapper, which gives it the subject's own __file__ and import path; the baseline is run
    directly. `real` is the subject the copy was made from, and passing it is what makes the two runs comparable.
    """
    text = open(path, errors='replace').read()
    args = ['--self-test'] if '--self-test' in text else []
    if real is None:
        return [PY, path] + args
    operator_copy_dir()
    return [PY, _OPERATOR_WRAPPER, path, real] + args


def flip_candidates(src):
    """(line, text, mutated_source) for each single comparison inside self_test that can be inverted.

    A MUTATED COPY MUST BE RUN FROM THE DIRECTORY ITS SUBJECT LIVES IN. Proven on 2026-12-18: control_assert.py's flipped
    copy, written to /tmp and run from there, exits non-zero - because the copy loses the subject's import path, not
    because the flip was reached - while the same copy written beside the subject gives byte-identical output and exits 0.
    The trap cuts both ways: a silent flip looks live, and a live flip looks broken. The walk writes its copies into the
    subject's own directory (QA) for exactly this reason; a hand reproduction that does not will lie about both.
    """
    try:
        tree = ast.parse(src)
    except SyntaxError:
        return []
    fn = None
    for node in tree.body:
        if isinstance(node, ast.FunctionDef) and node.name == 'self_test':
            fn = node
            break
    if fn is None:
        return []
    lines = source_lines(src)
    starts = line_starts(lines)
    out = []
    for node in ast.walk(fn):
        if not isinstance(node, ast.Compare) or len(node.ops) != 1:
            continue
        seg0 = source_segment(lines, node) or ''
        if 'SABOTAGE' in seg0 or 'VIOLATION' in seg0:
            # A SWITCH IS NOT A CASE. Flipping `os.environ.get('SABOTAGE') == '1'` puts the subject into its own sabotage
            # mode, where it is SUPPOSED to print failures and exit 0 - ledger_collect did exactly that, and the harness
            # read it as a dead case. The switch is how the sabotage legs are driven, not a case of its own.
            continue
        want = INVERT.get(type(node.ops[0]).__name__)
        if not want:
            continue
        seg = source_segment(lines, node)
        if not seg:
            continue
        # the operator as it is written in the segment
        cur = {'Eq': '==', 'NotEq': '!=', 'Lt': '<', 'Gt': '>', 'LtE': '<=', 'GtE': '>=',
               'Is': 'is', 'IsNot': 'is not', 'In': 'in', 'NotIn': 'not in'}[type(node.ops[0]).__name__]
        pat = re.compile(r'(?<![\w=!<>])%s(?![\w=])' % re.escape(cur)) if cur.isalpha() or cur in ('in', 'is') \
            else re.compile(re.escape(cur))
        m = pat.search(seg)
        if not m:
            continue
        mutated_seg = seg[:m.start()] + want + seg[m.end():]
        start = starts[node.lineno - 1] + node.col_offset
        end = start + len(seg)
        out.append((node.lineno, seg.strip()[:70], src[:start] + mutated_seg + src[end:]))
    return out


def source_lines(src):
    """The lines of src, split the way the parser splits them, ONCE.

    ast.get_source_segment re-splits the whole file on every call, and its splitter is a character loop in Python: on this
    tree's largest subject (gate_entry_check.py, 3,275 lines) one call costs 20ms, so the 110-candidate walk paid it 110
    times to build the candidate list and twice more per candidate to attribute the flip - 4.5s of a pass whose actual work
    is 0.08s, and the reason a 6s budget recorded one candidate and a full walk took eight minutes. The split is a function
    of the source alone, so it is computed once here and handed to every reader. The algorithm is CPython's
    ast._splitlines_no_ff, copied rather than imported because it is private.
    """
    idx = 0
    lines = []
    next_line = ''
    n = len(src)
    while idx < n:
        c = src[idx]
        next_line += c
        idx += 1
        if c == '\r' and idx < n and src[idx] == '\n':
            next_line += '\n'
            idx += 1
        if c in '\r\n':
            lines.append(next_line)
            next_line = ''
    if next_line:
        lines.append(next_line)
    return lines


def line_starts(lines):
    """The character offset at which each line begins, so a node's position is a lookup and not a sum over the file."""
    out = []
    pos = 0
    for l in lines:
        out.append(pos)
        pos += len(l)
    return out


def source_segment(lines, node):
    """What ast.get_source_segment returns, from lines already split. Same slicing, same byte offsets."""
    try:
        if node.end_lineno is None or node.end_col_offset is None:
            return None
        lineno = node.lineno - 1
        end_lineno = node.end_lineno - 1
        col_offset = node.col_offset
        end_col_offset = node.end_col_offset
    except AttributeError:
        return None
    if end_lineno == lineno:
        return lines[lineno].encode()[col_offset:end_col_offset].decode()
    first = lines[lineno].encode()[col_offset:].decode()
    last = lines[end_lineno].encode()[:end_col_offset].decode()
    return ''.join([first] + lines[lineno + 1:end_lineno] + [last])


def compare_segments(src, lines=None):
    """The source segment of every Compare node inside self_test, in ast.walk order.

    THE INDEX IS THE FLIP'S IDENTITY. A flip is confirmed by re-parsing the mutated file and comparing the segment at the
    same index, which is correct for a comparison whose operator sits on a later line - the case the old guard got wrong by
    reading the node's START line and comparing that one line's text, so the named line was untouched, the guard fired, and
    the whole subject went unmeasured.
    """
    try:
        tree = ast.parse(src)
    except SyntaxError:
        return []
    fn = next((n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == 'self_test'), None)
    if fn is None:
        return []
    lines = source_lines(src) if lines is None else lines
    return [source_segment(lines, n) or '' for n in ast.walk(fn) if isinstance(n, ast.Compare)]


def first_changed_line(before_seg, after_seg):
    """(before, after) for the first line of the two segments that differs - a two-line flip must not record two identical
    strings, which reads in a ledger like a no-op."""
    bl, al = before_seg.splitlines(), after_seg.splitlines()
    for i in range(min(len(bl), len(al))):
        if bl[i] != al[i]:
            return bl[i].strip(), al[i].strip()
    return (bl[0].strip() if bl else ''), (al[0].strip() if al else '')


SUBJECT_DEADLINE = None   # set per subject in main(); None means no budget


# A WALK THAT CANNOT FIT ONE WINDOW SHOULD NOT HAVE TO. gate_entry_check.py carries 113 comparisons at about four seconds
# a run, which is seven and a half minutes - longer than any single window this harness is given - and it prints nothing
# until it finishes, so a run cut at the wall learns nothing at all and the next one starts from the first comparison
# again. So each candidate's outcome is written to a ledger as it is decided, OUTSIDE the tree, and a later run picks up
# at the first candidate with no record. The same shape as the mutation journal and the row ledgers: write as you go, so a
# cut run leaves a partial table instead of nothing.
#
# THE LEDGER IS KEYED BY THE TREE AND THE SUBJECT, NEVER BY THE SUBJECT ALONE. A comparison's verdict is a fact about one
# version of one file, so the key is the commit under test plus a hash of the subject's own bytes: change either and the
# ledger is discarded rather than resumed into a subject that no longer matches it. A resumed verdict that outlived its
# tree would be a green number measuring the file that used to be there.
# WHERE THE LEDGER LIVES. Outside the repository, so nothing can stage it, and beside it rather than in the system temp
# directory, because the point of the ledger is to outlive the window that wrote it and a scratch /tmp does not outlive an
# environment. If the parent directory is not writable the system temp directory is the fallback: a ledger that only lasts
# one session is still better than none, it just cannot carry a walk across two.
WALK_LEDGER_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(QA))), '.qa-walk-ledger')
try:
    os.makedirs(WALK_LEDGER_DIR, exist_ok=True)
except OSError:
    WALK_LEDGER_DIR = os.path.join(tempfile.gettempdir(), 'qa-walk-ledger')


def _ledger_key(path, src, tag=''):
    sha = subprocess.run(['git', '-C', QA, 'rev-parse', 'HEAD'],
                         capture_output=True, text=True).stdout.strip()
    import hashlib
    h = hashlib.sha256()
    h.update((sha + '\0' + tag + '\0' + os.path.basename(path) + '\0').encode())
    h.update(src.encode('utf-8', 'replace'))
    return h.hexdigest()[:24]


def ledger_load(path, src, total, tag=''):
    """{candidate index: record} for this exact tree and subject, or {} when there is nothing to resume."""
    try:
        with open(os.path.join(WALK_LEDGER_DIR, _ledger_key(path, src, tag) + '.json')) as f:
            led = json.load(f)
    except (OSError, ValueError):
        return {}
    if not isinstance(led, dict) or led.get('total') != total:
        return {}
    done = led.get('done') or {}
    return {int(k): v for k, v in done.items() if isinstance(v, dict)}


def ledger_put(path, src, total, done, tag=''):
    """Record what has been decided so far. Written whole each time, so a kill leaves a readable ledger, not half a line."""
    try:
        os.makedirs(WALK_LEDGER_DIR, exist_ok=True)
        tmp = os.path.join(WALK_LEDGER_DIR, _ledger_key(path, src, tag) + '.json.tmp')
        with open(tmp, 'w') as f:
            json.dump({'total': total, 'done': done}, f)
        os.replace(tmp, os.path.join(WALK_LEDGER_DIR, _ledger_key(path, src, tag) + '.json'))
    except OSError:
        pass


def ledger_done(path, src, tag=''):
    """Drop the ledger once every candidate is decided: it exists to be resumed, not to be kept."""
    try:
        os.remove(os.path.join(WALK_LEDGER_DIR, _ledger_key(path, src, tag) + '.json'))
    except OSError:
        pass


def check_python(path, name_silent=False):
    """Every case the subject declares must be able to fail ON ITS OWN, and a flip that changes nothing is not a case.

    Flipping one case and requiring a non-zero exit is satisfiable by a subject with one live counter and seven dead ones:
    row_population_check.py appended each (ok, label) to a list, incremented `failed` only for its last check, printed
    "27 passed, 0 failed" over two lines reading FAIL and exited 0. One flip in that file did red it, so the old rule
    passed it while seven of its cases were dead.

    So each candidate comparison inside self_test is flipped ALONE and the subject must red for every one of them. Three
    outcomes, and they are not the same finding:

      red                  the case reaches the exit. Good.
      silent               the flipped copy's output is identical to the baseline's: nothing consumed the comparison, so
                           this is an equivalent mutation and not a case at all.
      SUSPECT              the flipped copy prints a failure the baseline did not print and still exits 0. That is either a
                           case whose verdict is not counted (row_population_check) or a comparison inside a printed
                           label whose result nothing reads (manual_guard). A suspect blocks until it is fixed or read and
                           recorded in mutation_cosmetics.txt with its reason.
    """
    rc, out = run(py_command(path))
    if rc != 0:
        why_not = abstention_reason(out)
        if why_not:
            return False, ABSTAIN + why_not, None
        return False, 'baseline: the subject exits %d before any flip\n%s' % (rc, out.strip()[-600:]), None
    src = open(path, errors='replace').read()
    cands = flip_candidates(src)
    if not cands:
        return False, 'no comparison inside self_test to flip: this self-test cannot be made to fail', None
    base_lines = set(out.splitlines())
    # THE BASE SEGMENTS ARE A FUNCTION OF THE SUBJECT, SO THEY ARE COMPUTED ONCE. They used to be recomputed inside the loop
    # beside the mutated ones, which meant a per-candidate cost that did not depend on the candidate at all - the shape the
    # subject bound's rate line exposed.
    bsegs = compare_segments(src)
    stem = os.path.basename(path)[:-3]
    mut = operator_copy(stem, '_mut_')
    suspects, silent, insensitive, red, unmeasured = [], 0, 0, [], []
    # WHAT HAS ALREADY BEEN DECIDED FOR THIS EXACT TREE AND SUBJECT, so a walk cut by the wall is resumed rather than
    # restarted. The replay below feeds a recorded outcome back into the same accumulator the live branch feeds, so a
    # resumed walk ends with the verdict the uninterrupted one would have reached.
    done = ledger_load(path, src, len(cands))
    if done:
        print('  resumed  %-33s %d of %d candidate(s) from the ledger'
              % (os.path.basename(path), len(done), len(cands)))

    def record(ci, kind, detail=''):
        done[ci] = {'kind': kind, 'detail': detail}
        ledger_put(path, src, len(cands), done)

    # WHAT THIS PASS ACTUALLY DID, so the bound's line can state a rate instead of only a stop.
    t_pass = time.time()
    flipped_pass = 0

    try:
        for ci, (line, seg, mutated) in enumerate(cands, 1):
            rec = done.get(ci)
            if rec is not None:
                k = rec.get('kind')
                if k == 'red':
                    red.append(rec.get('detail', ''))
                elif k == 'suspect':
                    suspects.append((line, seg, rec.get('detail', '')))
                elif k == 'silent':
                    silent += 1
                elif k == 'insensitive':
                    insensitive += 1
                elif k == 'unmeasured':
                    unmeasured.append((line, rec.get('detail', '')))
                continue
            # THE BUDGET IS CHECKED BEFORE EACH CANDIDATE, NOT AROUND THE SUBJECT. A wall-clock kill leaves the mutated copy
            # on disk and no record of how far the walk got; this leaves both the count of candidates actually flipped and
            # the reason, so the next reader knows whether the subject is unproven or merely unfinished.
            if SUBJECT_DEADLINE and time.time() > SUBJECT_DEADLINE:
                # THE LINE CARRIES THE RATE, NOT ONLY THE STOP. "stopped after 37 of 110" says nothing about whether the
                # debt is being paid or merely deferred: 37 at 0.1s each is a subject nearly done, 37 at 40s each is a
                # four-hour job wearing a polite sentence. The rate is measured on THIS pass, so the two can be told apart
                # without a stopwatch - and it was this line that found the defect it now guards against: on 2026-12-25 it
                # reported 4.56s a candidate for a subject whose flip costs 0.08s, and the difference was the attribution
                # below re-splitting the whole file twice per candidate. A rate that is mostly harness is a harness finding.
                _elapsed = time.time() - t_pass
                _rate = (_elapsed / flipped_pass) if flipped_pass else 0.0
                return False, ('ran out of its %ds budget after %d of %d candidate(s), %d flipped this pass at %.2fs each '
                               '(%.1fs of work): this subject was not finished, so it is not proven either way'
                               % (int(SUBJECT_BUDGET_SECONDS), ci - 1, len(cands), flipped_pass, _rate, _elapsed)), None
            flipped_pass += 1
            with open(mut, 'w') as f:
                f.write(mutated)
            # THE OPERATOR PROVES ITS OWN WORK. A flip that did not land on disk is a finding against this harness, not a
            # green subject: a harness flip and a hand flip of the same line disagreed on ledger_collect, and the reason
            # was a stale copy. The exact mutated line goes into the record so a reader can check the mutation, and the
            # file is re-read to confirm the substitution is what is about to run.
            landed = open(mut, errors='replace').read()
            if landed != mutated:
                return False, ('line %d: the mutated copy on disk is not what was written, so this subject was not '
                               'measured: %s' % (line, seg)), None
            # THE FLIP IS CONFIRMED BY THE NODE'S OWN SEGMENT, not by the line it starts on. A comparison whose operator
            # sits on a later line leaves the start line untouched; the old guard read that line, saw no change, and voided
            # the whole subject - twenty good cases going dark because one spans a line break. Comparing the whole source
            # would be the other extreme: it stops proving the flip landed on the node it names rather than on an earlier
            # identical operator elsewhere in the file.
            # ONE TEXTUAL FLIP CAN TOUCH TWO SEGMENTS when the flipped comparison is nested inside another one, so the
            # requirement is that the comparison COUNT is unchanged and that at least one segment changed - not that
            # exactly one did. The attribution itself is not in doubt: the mutated text is built at the node's own absolute
            # offset, and `landed != mutated` above already proves the file on disk is that text and not a stale copy.
            asegs = compare_segments(landed)
            changed = [i for i, (a, b) in enumerate(zip(bsegs, asegs)) if a != b]
            if len(bsegs) != len(asegs) or not changed:
                _why = ('the mutated copy differs in %d comparison(s) of %d, so the flip cannot be '
                        'attributed to the node it names' % (len(changed), len(bsegs)))
                unmeasured.append((line, _why))
                record(ci, 'unmeasured', _why)
                continue
            before, after = first_changed_line(bsegs[changed[0]], asegs[changed[0]])
            if before == after:
                _why = 'the comparison at this node is unchanged in the mutated copy, so the flip is a no-op'
                unmeasured.append((line, _why))
                record(ci, 'unmeasured', _why)
                continue
            rc2, out2 = run(py_command(mut, real=path))
            if rc2 != 0:
                red.append('line %d: %s -> %s' % (line, before[:60], after[:60]))
                record(ci, 'red', 'line %d: %s -> %s' % (line, before[:60], after[:60]))
                continue
            new_lines = [l for l in out2.splitlines() if l not in base_lines
                         and re.search(r'\bFAIL\b|\bWRONG\b|MISMATCH|\bnot ok\b', l)]
            if new_lines:
                suspects.append((line, seg, new_lines[0].strip()[:70]))
                record(ci, 'suspect', new_lines[0].strip()[:70])
            else:
                # TWO REASONS A FLIP CANNOT MOVE A VERDICT, AND THEY ARE NOT THE SAME FINDING.
                #   insensitive by form  the assertion is real, but its form absorbs the inversion. The shape is
                #                        any(PHRASE in l for l in lines): flipping `in` to `not in` gives
                #                        any(PHRASE not in l ...), which is ALSO true whenever the output has several
                #                        lines and only some carry the phrase. Rewritten as PHRASE in '\n'.join(lines)
                #                        the same assertion becomes reachable - one string, so the inversion moves the
                #                        value. Named here rather than counted silent, because the next pass would
                #                        otherwise re-derive this from the same number.
                #   silent               nothing consumed the comparison at all: an equivalent mutation, not a case.
                _line_text = src.split('\n')[line - 1] if 0 < line <= len(src.split('\n')) else ''
                if 'any(' in _line_text and re.search(r'\bin\b.*\bfor\b.*\bin\b', _line_text):
                    insensitive += 1
                    record(ci, 'insensitive')
                    if name_silent:
                        print('  INSENSITIVE-BY-FORM line %d: %s' % (line, seg.strip()[:110]))
                else:
                    silent += 1
                    record(ci, 'silent')
                    # A COUNT YOU CANNOT NAME IS HOW A LIST OF FORTY-FOUR BECOMES COSMETIC BY DEFAULT. The todo that sends
                    # a reader here asks, for each silent flip, whether the case asserts something observable or is not an
                    # assertion at all - and it cannot be worked from a number. Named only when asked, because the walk's
                    # normal output is read by a prepush pass and by a gate and stays as it was.
                    if name_silent:
                        print('  SILENT line %d: %s' % (line, seg.strip()[:110]))
    # A SUBJECT COUNT IS A NUMBER ABOUT THE OPERATOR AS MUCH AS ABOUT THE SUBJECTS. When thirty-two comparisons in
    # control_assert went from unreachable to reachable without a case being added - every one of them an
    # any(PHRASE in l for l in lines) rewritten to PHRASE in '\n'.join(lines) - its reachable count went from 27 to 60
    # and its case count did not move at all. So "N subjects, N flipped" measures what the walk can reach, not how much
    # the subjects assert, and a figure that doubles overnight says the operator was under-reporting yesterday.
    finally:
        if os.path.exists(mut):
            os.remove(mut)
    if len(done) >= len(cands):
        ledger_done(path, src)
    # A CASE THAT COULD NOT BE ATTRIBUTED IS REPORTED, AND IT DOES NOT VOID THE OTHERS. The subject is unmeasured if any
    # case was, because a partial walk is not a proof - but the cases that did run are reported above, so a reader can see
    # what was and was not proved instead of a single line that says nothing ran.
    if unmeasured:
        return False, ('%d of %d comparison(s) flipped inside self_test were not measured: %s'
                       % (len(unmeasured), len(cands),
                          '; '.join('line %d: %s' % u for u in unmeasured[:4]))), None
    reviewed, reviewed_fp = reviewed_cosmetics(path)
    # A FINGERPRINT-KEYED ENTRY MUST POINT AT ONE COMPARISON. Two comparisons with the same text mean the entry cannot
    # say which one it reviewed, and matching the first would excuse a flip nobody read - the wrong direction to fail in.
    # THE POPULATION FOR A FINGERPRINT IS THE FILE'S COMPARISONS, not only the ones whose flip was observable: a
    # reviewed comparison is one of the file's comparisons either way, and asking the narrower set made an entry read as
    # "the comparison is gone" whenever its flip happened to be a silent one.
    fp_problems = fingerprint_keyed_problems(reviewed_fp, cands)
    if fp_problems:
        return False, ('%s: %s' % (COSMETICS, '; '.join(fp_problems))), None
    open_suspects = [(l, s, o) for (l, s, o) in suspects if l not in reviewed and _fp(s) not in reviewed_fp]
    # THE LIST ONLY SHRINKS: an entry that is no longer a suspect is a stale exemption, and a stale exemption is how a
    # cosmetic list quietly becomes a place to put real findings.
    mism = cosmetic_mismatches(reviewed, suspects)
    if mism:
        return False, ('%s: %s' % (COSMETICS, '; '.join(
            'line %d records fp=%s but the comparison there now is fp=%s: the entry excuses a flip that is no longer in '
            'the file while a different one goes unread - re-key the entry to the comparison it is about'
            % (l, rec, act) for l, rec, act in mism))), None
    stale = {l: reviewed[l] for l in reviewed if l not in {s[0] for s in suspects}}
    if stale:
        verdicts = stale_verdicts(stale, suspects)
        return False, ('%s: %s' % (COSMETICS, '; '.join(v[2] for v in verdicts))), None
    # THE POPULATION, NOT JUST THE COUNT. This line said "case(s)", and a reader compared it with the subject's own
    # "27 passed, 0 failed" and concluded the harness had run a different file. It had not: the number is how many
    # comparisons inside self_test were flipped, which is a property of the operator - delete two comparisons from the
    # subject and the figure drops while the case count does not move. A count that names the wrong population costs a
    # night of suspicion, so the line says what it counted.
    if open_suspects:
        return False, ('%d of %d comparison(s) flipped inside self_test print a failure the baseline did not and still '
                       'exit 0: %s'
                       % (len(open_suspects), len(cands),
                          '; '.join('line %d: %s' % (l, o) for l, s, o in open_suspects[:6]))), None
    note = 'all %d comparison(s) flipped inside self_test red the subject' % len(red)
    if red:
        note += ' (%s)' % red[0]
    if silent:
        note += ', %d flipped with no observable change' % silent
    if insensitive:
        note += (", %d insensitive by form (any(PHRASE in l for l in lines): rewrite as PHRASE in '\\n'.join(lines))"
                 % insensitive)
    if suspects:
        note += ', %d read and recorded as cosmetic' % len(suspects)
    return True, '', note



COSMETICS = 'mutation_cosmetics.txt'
HELPER_BASELINE = 'helper_targets_baseline.txt'


# THE HARNESS DOES NOT WALK ITSELF, AND IT SAYS SO RATHER THAN JUST NOT APPEARING. Its default mode flips a case by
# running the subject with SABOTAGE=1 and never edits a byte, so mutating its own source would prove nothing about what
# it checks. It also declares a target in helper_targets.py ('run'), and a declaration naming a subject the walk never
# visits cannot be acted on for a reason no path check would catch - so the exclusion is stated here, and any OTHER
# declaration naming a subject outside subjects() reds.
HARNESS_SELF = 'mutation_harness.py'


def declarations_outside_the_walk():
    """Declarations whose subject the walk never visits, other than the harness itself."""
    import helper_targets
    walked = {os.path.basename(p) for _k, p in subjects()}
    return sorted(n for n in helper_targets.TARGETS if n not in walked and n != HARNESS_SELF)


def baseline_unactionable(debt=None, subs=None):
    """Baseline lines whose declaration names a path that is not on the tree, with the reason.

    THE BASELINE EXCUSES A SUBJECT THAT HAS NOT DECLARED YET. It must not excuse a subject that HAS declared - and named
    a file that does not exist, so its flip has nowhere to land and the leg can never fire. Those two look the same in a
    count of lines, which is how f19_dumpfail_selftest.sh sat inside a green run declaring lib/consume.inc.sh. This
    returns them by name so the harness can red on them whatever the baseline says.
    """
    import helper_targets
    debt = helper_debt() if debt is None else debt
    subs = dict(subs) if subs is not None else {os.path.basename(p): k for k, p in subjects()}
    out = []
    for name in sorted(debt):
        if name not in subs:
            out.append((name, 'is in the baseline and is not a subject on the tree'))
            continue
        decl = helper_targets.TARGETS.get(name)
        if not decl or subs[name] != 'shell':
            continue
        if not os.path.exists(os.path.join(QA, decl[0])):
            out.append((name, 'is in the baseline and declares %s, which is not on the tree' % decl[0]))
    return out


# THE WALK DOES NOT RUN ITSELF, AND IT SAYS SO. Its default mode flips a case by running the subject with SABOTAGE=1 and
# never edits a byte, so mutating its own source would prove nothing about what it checks; it is covered by its own
# --self-test. Named here so the enumeration below can account for the one file it excludes.
HARNESS_SELF_EXCLUSION = {HARNESS_SELF: 'the walk does not run itself; it is covered by its own --self-test'}


def tree_harnesses(qa=None):
    """Every harness the tree holds, by name, read from the tree rather than from subjects().

    INDEPENDENT BY CONSTRUCTION, ON PURPOSE. subjects() is what the walk visits; this is what the tree contains. If both
    read the same list, a harness the walk misses is a harness this cannot see either, and the check would be green over
    exactly the gap it exists to find - the shape that let a self-test which could not fail sit in the tree for weeks.
    """
    qa = qa or QA
    out = {}
    for p in sorted(glob.glob(os.path.join(qa, '*.py'))):
        name = os.path.basename(p)
        if name == HARNESS_SELF or is_operator_copy(name):
            continue
        try:
            src = open(p, errors='replace').read()
        except OSError:
            continue
        if re.search(r'^def self_test\s*\(', src, re.M):
            out[name] = 'python'
    for p in sorted(glob.glob(os.path.join(qa, '*_selftest.sh'))):
        name = os.path.basename(p)
        if is_operator_copy(name):
            continue
        out[name] = 'shell'
    return out


def exclusion_gaps(qa=None, exclusions=None):
    """(name, why) for every name the walk excludes that is not a harness on the tree.

    AN EXCLUSION THAT HAS ROTTED IS AN EXEMPTION. Keeping the walk's own exclusion in code rather than in the baseline is
    right - not running itself is not debt and can never be paid off - but a constant in code can go on naming a file that
    was renamed or deleted, and then the enumeration is not excluding anything at all and nothing says so. This is the one
    assertion that keeps the exclusion honest, and it is driven on fixtures in the self-test.
    """
    qa = qa or QA
    exclusions = HARNESS_SELF_EXCLUSION if exclusions is None else exclusions
    out = []
    for name in sorted(exclusions):
        p = os.path.join(qa, name)
        if not os.path.exists(p):
            out.append((name, 'is excluded from the walk and is not on the tree, so the exclusion excludes nothing'))
            continue
        try:
            src = open(p, errors='replace').read()
        except OSError:
            out.append((name, 'is excluded from the walk and cannot be read, so the exclusion was not checked'))
            continue
        if not re.search(r'^def self_test\s*\(', src, re.M):
            out.append((name, 'is excluded from the walk and holds no self_test, so it is not a harness the walk needs '
                              'protecting from'))
    return out


def enumeration_gaps(harnesses, walked):
    """(kind, name, why) for every harness with no subject and every subject with no harness.

    Pure over its two arguments so the self-test can drive it on fixtures instead of on the tree.
    """
    out = []
    for name in sorted(harnesses):
        if name not in walked:
            out.append(('unwalked', name, 'is a harness on the tree and the walk never visits it, so nothing ever asks '
                                          'it to fail'))
    for name in sorted(walked):
        if name not in harnesses:
            out.append(('no-harness', name, 'is walked as a subject and the tree holds no harness by that name, so the '
                                            'walk is measuring something that is not there'))
    return out


def head_source(rel):
    """The named file's bytes at HEAD, or (None, why it could not be read).

    The declaration table is a claim about the committed tree, so it is checked there rather than against whatever the
    worktree happens to hold: a local edit that renames a helper would otherwise validate a declaration the commit does
    not support, and the walk would then measure a subject that is not the one the branch ships.
    """
    root = os.path.dirname(os.path.dirname(QA))
    try:
        p = subprocess.run(['git', '-C', root, 'show', 'HEAD:%s' % os.path.relpath(os.path.join(QA, rel), root)],
                           capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, 'git could not be run (%s)' % e
    if p.returncode != 0:
        msg = (p.stderr or p.stdout or '').strip().splitlines()
        return None, (msg[-1] if msg else 'git show exited %d' % p.returncode)
    return p.stdout, ''


def decl_mismatches(decls, kinds, read):
    """(subject, why) for every declaration that does not match the subject it names.

    decls is {subject: declaration}, kinds is {subject: 'python'|'shell'}, and read(name) returns (text, why) with text
    None when the name cannot be read. Pure over its arguments so the self-test can drive it on fixtures rather than on
    this tree, and so an unreadable subject is a finding instead of a pass.
    """
    out = []
    for name in sorted(decls):
        if name not in kinds:
            continue                  # not walked here; declarations_outside_the_walk() owns that finding
        decl = decls[name]
        if not isinstance(decl, (tuple, list)) or not decl:
            out.append((name, 'declares nothing, so there is no target to break'))
            continue
        target = decl[0]
        src, why = read(name)
        if src is None:
            out.append((name, 'cannot be read at HEAD (%s), so its declaration was not checked' % why))
            continue
        if kinds[name] == 'python':
            if not re.search(r'^def %s\s*\(' % re.escape(target), src, re.M):
                out.append((name, 'declares %s(), which is not a function in the subject at HEAD' % target))
        else:
            tsrc, twhy = read(target)
            if tsrc is None:
                out.append((name, 'declares %s, which cannot be read at HEAD (%s)' % (target, twhy)))
    return out


def declarations_vs_head():
    """Every declaration, checked against the subject at HEAD, before the walk starts."""
    import helper_targets
    kinds = {os.path.basename(p): k for k, p in subjects()}
    return decl_mismatches(helper_targets.TARGETS, kinds, head_source)


def helper_debt():
    """The helpers the harness knows it cannot break yet, by name, each one a subject that has not said what it looks at.

    A NAME HERE IS A DEBT, NOT A PASS. The list may only shrink: an entry that starts flipping is a stale line and reds,
    and a subject that cannot be broken and is not named here still reds. That is the difference between a known gap
    with an owner and a silent one.
    """
    p = os.path.join(QA, HELPER_BASELINE)
    if not os.path.exists(p):
        return set()
    out = set()
    for line in open(p, errors='replace'):
        line = line.split('#')[0].strip()
        if line:
            out.add(line.split()[0])
    return out


# A SUBJECT THAT CANNOT MEASURE HERE IS NOT A SUBJECT THAT FAILED TO FAIL. THE THREE STATES ARE NOT TWO.
# On 40c050b9 the full gate redded at this walk with "1 could not be made to fail: bracket_selftest.sh (baseline: the
# subject exits 2 before any flip)", and the subject's own output said why: "device: REFUSED - no single device: adb
# reports 0 (none)". It had not measured anything and found nothing; it could not run on that box at all. Reporting that
# as "could not be made to fail" says a case is blind when the case never got a chance to speak, which is the same
# collapse the row tables spend their nights separating: a row that could not be measured is not a row that passed and
# not a row that failed. The subject says so itself, in one line it prints before exiting:
#
#     SUBJECT-ABSTAINED: <the tool or device it needs, and what was therefore not measured>
#
# and this walk reports it as ABSTAINED, named, with its reason, in the summary. The marker is the subject's own
# statement; nothing else can put a subject in this state, and a non-zero exit without the marker is still a NO FLIP.
#
# THE LIST IS A RATCHET, THE SAME SHAPE AS prepush.UNMEASURABLE_HERE AND mutation_helper_baseline.txt. A subject that
# abstains has to be declared here WITH the tool it needs, so an abstention cannot arrive silently; and a declared one
# that now flips is stale and reds, so a box that gains the device cannot keep excusing the subject it no longer needs to.
ABSTAIN_MARKER = 'SUBJECT-ABSTAINED:'
ABSTAIN = 'ABSTAIN: '
ABSTENTIONS = {
    # name: the tool it needs and where the case is measured instead. A line here is debt, not a category: the subject
    # is not measured on a host runner, and the line says where it is measured instead.
    #
    # PTY_VLINE DRIVES A DEVICE, AND THE FIRST RUN WITH THE MARKER SAID SO. Run 51894428011's self-tests-can-fail job
    # redded on it: the marker worked, the ratchet had no line for it, so an honest "not measured here" read as a red.
    # Its cases press keys through a pty on an emulator, so a host runner can never measure them; the pty rows job runs
    # the same script on a device, and that is where its verdict comes from.
    'pty_vline_selftest.sh': 'needs one device for the pty it drives (it abstains with "device: REFUSED - no single '
                             'device" on a host runner); the pty rows job measures it on an emulator',
}


def abstention_reason(out):
    """The reason a subject gave for not measuring, or '' when it gave none."""
    for line in (out or '').splitlines():
        line = line.strip()
        if line.startswith(ABSTAIN_MARKER):
            return line[len(ABSTAIN_MARKER):].strip() or 'the subject gave no reason'
    return ''


def is_abstention(why):
    return (why or '').startswith(ABSTAIN)


def abstention_split(names, declared):
    """Split the abstaining subjects into declared, stale declarations, and undeclared findings."""
    named = [n for n in names if n in declared]
    stale = sorted(set(declared) - set(names))
    new = [n for n in names if n not in declared]
    return named, stale, new


def debt_split(names, baseline):
    """Split the subjects that could not be broken into named debt, stale baseline lines, and new findings."""
    named = [n for n in names if n in baseline]
    stale = sorted(set(baseline) - set(names))
    new = [n for n in names if n not in baseline]
    return named, stale, new


def _fp(seg):
    """A short fingerprint of a comparison's own text, stable when its line moves.

    THE LINE IS NOT THE FLIP. dev B moved one comparison two lines down in manual_guard.py and the harness said "line 241 is
    no longer a suspect: take the entry out" - twice, because the reader did the reasonable thing with the wrong sentence
    and the entry was then keyed to the new line while the next move put it back. Three line-keyed records cost a cycle
    each on 2026-12-21. The comparison's text does not move when its line does, so the entry carries a fingerprint of it and
    the message can say which of the two things happened.
    """
    import hashlib
    return hashlib.sha1(' '.join((seg or '').split()).encode('utf-8')).hexdigest()[:8]


def cosmetic_mismatches(reviewed, suspects):
    """[(line, recorded_fp, actual_fp)] for an entry whose line IS a suspect but a different comparison than recorded.

    A LINE NUMBER IS NOT AN IDENTITY. If the flip at a recorded line has been replaced by a different one, the entry is
    excusing a comparison nobody read: the old one is gone and the new one is a suspect being silently accepted. An entry
    with no fingerprint cannot be checked this way and is left to apply by line, which is what it always meant.
    """
    out = []
    for line, seg, _o in suspects:
        fp = reviewed.get(line)
        if fp and fp != _fp(seg):
            out.append((line, fp, _fp(seg)))
    return out


def stale_verdicts(stale, suspects):
    """[(kind, line, sentence)] for each recorded line that is no longer a suspect.

    kind is one of:
      moved    the same comparison is in the file at another line - move the entry, do NOT take it out;
      gone     the comparison is not in the file any more - the entry has genuinely stopped applying;
      unknown  the entry carries no fp= fingerprint, so this run cannot tell moved from gone, and says so with the
               lines that ARE suspects so the reader can decide in one look.
    A sentence that says "take the entry out" when the truth is "a different line is now the suspect" destroys the record,
    and it is the message rather than the reader that has to get this right.
    """
    by_fp = {}
    for l, seg, _o in suspects:
        by_fp.setdefault(_fp(seg), []).append(l)
    out = []
    for line, fp in sorted(stale.items()):
        if fp and fp in by_fp and all(x == line for x in by_fp[fp]):
            out.append(('same', line, 'the entry records a flip at line %d and that line is a suspect again, so nothing is '
                                      'stale here' % line))
        elif fp and fp in by_fp:
            where = by_fp[fp]
            out.append(('moved', line,
                        'the entry records a flip at line %d, which is no longer a suspect, but the SAME comparison is at '
                        'line %s now: move the entry to %s and keep the reason - do not take it out'
                        % (line, ' and '.join(str(x) for x in where), ' and '.join(str(x) for x in where))))
        elif fp:
            out.append(('gone', line,
                        'the entry records a flip at line %d, and this file no longer carries that comparison anywhere: '
                        'the flip has genuinely gone, so take the entry out' % line))
        else:
            here = '; '.join('line %d fp=%s: %s' % (l, _fp(seg), (seg or '')[:60]) for l, seg, _o in suspects[:4]) or 'none'
            out.append(('unknown', line,
                        'the entry records a flip at line %d with no fp= fingerprint, so this run cannot tell a flip that '
                        'moved from one that was deleted; the suspects now are %s. Add fp=<fingerprint> to the entry to '
                        'make it decidable' % (line, here)))
    return out


def fingerprint_keyed_problems(reviewed_fp, suspects):
    """[sentence] for each fingerprint-keyed cosmetics entry that cannot be applied honestly.

    TWO WAYS AN ENTRY KEYED BY FINGERPRINT CAN BE WRONG, and both are said out loud rather than matched optimistically:
      ambiguous  the file holds two comparisons with the same text, so the entry cannot say which one it reviewed -
                 matching the first would excuse a flip nobody read, which is the wrong direction to fail in;
      gone       the file holds no comparison with that text any more, so the entry has stopped applying and should be
                 taken out - the same sentence a line-keyed entry gets when its comparison is deleted.
    A unique fingerprint is not a problem and is not reported.
    """
    out = []
    for fp_key in sorted(reviewed_fp):
        at = [l for l, seg, _o in suspects if _fp(seg) == fp_key]
        if len(at) > 1:
            out.append('an entry keys fp=%s and this file has %d comparisons with that text (lines %s): a fingerprint '
                       'must be unique within the file, so the entry cannot say which one it reviewed - key it by line '
                       'instead' % (fp_key, len(at), ', '.join(str(x) for x in at)))
        elif not at:
            out.append('an entry keys fp=%s and this file carries no comparison with that text any more: the flip has '
                       'genuinely gone, so take the entry out' % fp_key)
    return out


def reviewed_cosmetics(path):
    """Two ways of naming the same reviewed flip: by line, and by fingerprint.

    RETURNS (by_line, by_fp). A line-keyed entry is "file.py:123 fp=abcdef12  reason". A fingerprint-keyed entry is
    "file.py fp=abcdef12  reason" - no line at all - and it is the form that stops the repair cycle this list was in:
    manual_guard.py's entry was moved 248 -> 255 -> 292 in two days because it was keyed to a position in a file that
    people edit, and a line number is a fact with a shelf life. The fingerprint is the comparison's own text, which does
    not move when its line does.

    THE LINE FORM STAYS VALID for every entry that has one, and it is still the more precise record where the file has
    two comparisons with the same text. A fingerprint-keyed entry is only accepted when that fingerprint is unique in the
    file, which check_python decides - a fingerprint that matches two comparisons would be an ambiguous pointer, and an
    ambiguous pointer fails in the wrong direction: it excuses a comparison nobody read.
    """
    root = os.path.dirname(QA)
    p = os.path.join(QA, COSMETICS)
    if not os.path.exists(p):
        return {}, {}
    want = os.path.basename(path)
    by_line, by_fp = {}, {}
    for line in open(p, errors='replace'):
        line = line.split('#')[0].strip()
        m = re.match(r'^(\S+):(\d+)\b\s*(?:fp=([0-9a-f]{8}))?', line)   # "file.py:123 fp=abcdef12   the reason"
        if m:
            if os.path.basename(m.group(1)) == want:
                by_line[int(m.group(2))] = m.group(3)
            continue
        m = re.match(r'^(\S+)\s+fp=([0-9a-f]{8})\b', line)                # "file.py fp=abcdef12   the reason"
        if m and os.path.basename(m.group(1)) == want:
            by_fp[m.group(2)] = line
    return by_line, by_fp


def check_shell(path):
    rc, out = run(['bash', path])
    if rc != 0:
        why_not = abstention_reason(out)
        if why_not:
            return False, ABSTAIN + why_not, None
        return False, 'baseline: the subject exits %d before any flip\n%s' % (rc, out.strip()[-600:]), None
    text = open(path, errors='replace').read()
    # A NEW SELF-TEST NEEDS ITS SABOTAGE SWITCH IN THE SAME COMMIT THAT ADDS IT, exactly as a new subject needs
    # its declaration. Nobody remembers that rule: this return is what enforces it, by naming the file on the next
    # run instead of letting a green stand for a case that cannot fail. Both arrivals on 2026-12-12 were caught
    # this way, hours apart, each on the first run after it landed.
    switches = [v for v in ('SABOTAGE', 'VIOLATION') if v in text]
    if not switches:
        return False, 'no sabotage switch: this self-test has no case that can be flipped', None
    green = []
    # singles first, then all of them together: logcount_selftest's switch is blind on its own and only reds the case it
    # is meant to when its violation case is also on, so the pair is a real candidate rather than a special case.
    envs = [{sw: '1'} for sw in switches]
    if len(switches) > 1:
        envs.append({sw: '1' for sw in switches})
    for env in envs:
        rc2, out2 = run(['bash', path], env)
        if rc2 != 0:
            return True, '', ' '.join('%s=%s' % (k, v) for k, v in sorted(env.items()))
        green.append(' '.join('%s=%s' % (k, v) for k, v in sorted(env.items())))
    return False, '%s left it green: the switch does not red the case it is meant to' % ' and '.join(green), None


def self_test():
    """A subject that cannot fail must be reported, and one that can must be flipped - on fixtures, not the tree."""
    tmp = tempfile.mkdtemp()
    cases = []
    # A STALE COPY FROM A KILLED PASS IS REMOVED, AND A SUBJECT IS NOT. Both directions on a fixture directory: the
    # leftover goes, the real file beside it stays, so the cleanup cannot become a deleter.
    os.makedirs(os.path.join(tmp, 'cleanqa'))
    open(os.path.join(tmp, 'cleanqa', '_mut_real_rows.py'), 'w').write('x = 1\n')
    open(os.path.join(tmp, 'cleanqa', 'real_rows.py'), 'w').write('x = 1\n')
    gone = clean_leftovers(os.path.join(tmp, 'cleanqa'))
    cases.append((gone == ['_mut_real_rows.py'] and os.path.exists(os.path.join(tmp, 'cleanqa', 'real_rows.py'))
                  and not os.path.exists(os.path.join(tmp, 'cleanqa', '_mut_real_rows.py')),
                  'a stale _mut_ copy is removed at entry and a subject beside it is not'))

    def subject(name, body, shell=False):
        p = os.path.join(tmp, name)
        with open(p, 'w') as f:
            f.write(body)
        return p

    good = subject('good.py', '''import sys
def self_test():
    ok = (1 + 1 == 2)
    print('ok' if ok else 'WRONG')
    return 0 if ok else 1
if __name__ == '__main__':
    sys.exit(self_test())
''')
    rc, out = run(py_command(good))
    cases.append((rc == 0, 'the fixture subject passes before any flip (rc %d)' % rc))

    src = open(good).read()
    cands = flip_candidates(src)
    cases.append((len(cands) == 1, 'one comparison found in self_test to flip (%d)' % len(cands)))
    if cands:
        with open(os.path.join(tmp, 'mut.py'), 'w') as f:
            f.write(cands[0][2])
        rc2, _ = run([PY, os.path.join(tmp, 'mut.py')])
        cases.append((rc2 != 0, 'the flipped copy exits non-zero (rc %d)' % rc2))

    # The debt list is a ratchet. Three facts, and each one can go red on its own: a named subject is carried, a
    # baseline line that no longer matches is stale, and an unnamed subject that cannot be broken is a new finding.
    named, stale, new = debt_split(['a.sh', 'b.sh'], {'a.sh', 'c.sh'})
    cases.append((named == ['a.sh'], 'a named subject is carried, not silently dropped (%r)' % (named,)))
    cases.append((stale == ['c.sh'], 'a baseline line with no subject is stale (%r)' % (stale,)))
    cases.append((new == ['b.sh'], 'an unnamed subject that cannot be broken is still a finding (%r)' % (new,)))
    cases.append((debt_split([], {'a.sh'})[1] == ['a.sh'],
                  'an empty tree leaves every baseline line stale, so the list cannot outlive its subjects'))

    dead = subject('dead.py', '''import sys
def self_test():
    print('45 of 45 cases as expected')
    return 0
if __name__ == '__main__':
    sys.exit(self_test())
''')
    cands = flip_candidates(open(dead).read())
    cases.append((cands == [], 'a self-test with nothing to flip has no candidates (%d)' % len(cands)))

    sab = subject('sab_selftest.sh', '''set -u
[ "${SABOTAGE:-0}" = 1 ] && { echo "case red under sabotage"; exit 1; }
echo "all cases pass"
exit 0
''', shell=True)
    ok, why, name = check_shell(sab)
    cases.append((ok and name == 'SABOTAGE=1', 'a shell subject with a switch is flipped by it (%r)' % (why or name)))

    dead_sh = subject('dead_selftest.sh', 'echo "all cases pass"\nexit 0\n', shell=True)
    ok, why, _ = check_shell(dead_sh)
    cases.append((not ok and 'no sabotage switch' in why, 'a shell subject with no switch is a finding (%r)' % why))

    # THE ENUMERATION MUST BE ABLE TO SEE BOTH DIRECTIONS, or it is the same silence one level up: a harness the walk
    # never visits, and a subject with no harness behind it. Driven on fixtures, and on a fixture DIRECTORY for
    # tree_harnesses so the tree reading is proved too rather than assumed.
    os.makedirs(os.path.join(tmp, 'enumqa'))
    open(os.path.join(tmp, 'enumqa', 'harness_a.py'), 'w').write('def self_test():\n    return 0\n')
    open(os.path.join(tmp, 'enumqa', 'plain.py'), 'w').write('x = 1\n')
    open(os.path.join(tmp, 'enumqa', 'a_selftest.sh'), 'w').write('echo hi\n')
    open(os.path.join(tmp, 'enumqa', HARNESS_SELF), 'w').write('def self_test():\n    return 0\n')
    read = tree_harnesses(os.path.join(tmp, 'enumqa'))
    cases.append((sorted(read) == ['a_selftest.sh', 'harness_a.py'],
                  'the tree reading finds a python harness and a shell harness and excludes the walk itself (%r)'
                  % (sorted(read),)))
    # THE EXCLUSION IS CHECKED TOO: an exclusion naming a file that is gone, or a file with no self_test in it, is an
    # exemption nobody is reviewing. Driven on the same fixture directory, which holds the walk's own name.
    cases.append((exclusion_gaps(os.path.join(tmp, 'enumqa'), {HARNESS_SELF: 'fixture'}) == [],
                  'an exclusion naming a harness that is on the tree is not a gap'))
    g3 = exclusion_gaps(os.path.join(tmp, 'enumqa'), {'no_such_harness.py': 'fixture'})
    cases.append((len(g3) == 1 and 'excludes nothing' in g3[0][1],
                  'an exclusion naming a file that is not on the tree is a gap naming it (%r)' % (g3,)))
    open(os.path.join(tmp, 'enumqa', 'not_a_harness.py'), 'w').write('x = 1\n')
    g4 = exclusion_gaps(os.path.join(tmp, 'enumqa'), {'not_a_harness.py': 'fixture'})
    cases.append((len(g4) == 1 and 'holds no self_test' in g4[0][1],
                  'an exclusion naming a file with no self_test is a gap naming it (%r)' % (g4,)))

    cases.append((enumeration_gaps({'a.py': 'python'}, {'a.py'}) == [],
                  'a harness with a subject and a subject with a harness is not a gap'))
    g1 = enumeration_gaps({'a.py': 'python'}, set())
    cases.append((len(g1) == 1 and g1[0][0] == 'unwalked' and 'ever asks it to fail' in g1[0][2],
                  'a harness the walk never visits is a gap naming it (%r)' % (g1,)))
    g2 = enumeration_gaps(set(), {'a.py'})
    cases.append((len(g2) == 1 and g2[0][0] == 'no-harness' and 'not there' in g2[0][2],
                  'a subject with no harness behind it is a gap naming it (%r)' % (g2,)))

    # A COMPARISON WHOSE OPERATOR IS ON A LATER LINE IS STILL A FLIP THAT LANDED. The guard read the compare node's start
    # line and compared that line's text, so this subject came back unmeasured while its case was perfectly flippable.
    multiline = subject('multiline.py', '''import sys
def self_test():
    ok = (1 + 1
          == 2)
    print('ok' if ok else 'WRONG')
    return 0 if ok else 1
if __name__ == '__main__':
    sys.exit(self_test())
''')
    ok_ml, why_ml, _n = check_python(multiline)
    # The assertion reads the population word too: a message that says "case(s)" and counts comparisons is the confusion
    # this line exists to stop, so the case fails if the wording goes back to naming the wrong population.
    cases.append((ok_ml and 'all 1 comparison(s) flipped inside self_test red' in _n,
                  'a comparison whose operator is on a later line is measured rather than voiding the subject (%r %r)'
                  % (why_ml, _n)))

    # A SILENT FLIP IS NAMED WHEN ASKED AND NOT OTHERWISE. The todo that sends a reader to the forty-four asks, for each
    # silent flip, whether the case asserts something observable - a question that cannot be answered from a count. Both
    # directions are asserted: the flag names the line, and the walk's ordinary output is unchanged, because a prepush
    # pass reads that output and a new line in it would be a change nobody asked for.
    import contextlib as _cl2
    import io as _io2
    silent_subject = subject('silent.py', '''import sys
def self_test():
    unused = (1 == 1)
    print('ok')
    return 0
if __name__ == '__main__':
    sys.exit(self_test())
''')
    _b = _io2.StringIO()
    with _cl2.redirect_stdout(_b):
        ok_s, why_s, note_s = check_python(silent_subject, True)
    named = [l for l in _b.getvalue().splitlines() if 'SILENT line' in l]
    cases.append((ok_s and len(named) == 1 and '1 flipped with no observable change' in note_s,
                  '--name-silent names the flip that changed nothing, with its line (%r %r)' % (why_s, note_s)))
    _b2 = _io2.StringIO()
    with _cl2.redirect_stdout(_b2):
        ok_s2, why_s2, note_s2 = check_python(silent_subject)
    cases.append((ok_s2 and 'SILENT line' not in _b2.getvalue()
                  and '1 flipped with no observable change' in note_s2,
                  'without the flag the walk prints no SILENT line and still counts the flip (%r)' % (note_s2,)))

    # THE FORM THAT ABSORBS AN INVERSION IS NAMED, NOT COUNTED SILENT. any(PHRASE in l for l in lines) inverts to
    # any(PHRASE not in l ...), which is equally true on a multi-line list: the assertion is real and the operator cannot
    # reach it. Reported apart so the next pass rewrites the assertion instead of re-deriving the analysis from a count.
    form_subject = subject('form.py', '''import sys
def self_test():
    lines = ['no match here', 'PASS rows=1']
    ok = any('PASS rows=1' in l for l in lines)
    print('ok' if ok else 'WRONG')
    return 0 if ok else 1
if __name__ == '__main__':
    sys.exit(self_test())
''')
    _b3 = _io2.StringIO()
    with _cl2.redirect_stdout(_b3):
        ok_f, why_f, note_f = check_python(form_subject, True)
    cases.append((ok_f and 'insensitive by form' in note_f and 'INSENSITIVE-BY-FORM line' in _b3.getvalue()
                  and 'flipped with no observable change' not in note_f,
                  'an any()-over-a-list assertion is named insensitive by form, not counted silent (%r)' % (note_f,)))

    # THE HELPER OPERATOR'S COPY IS THE SAME HAZARD AS THE CASE OPERATOR'S. Both prefixes are cleaned and both are
    # skipped as subjects; the shared list is what makes one edit cover both, so it is asserted on both sides.
    os.makedirs(os.path.join(tmp, 'cleanqa2'))
    for n in ('_mut_real_rows.py', '_hmut_real_rows.py', 'real_rows.py'):
        open(os.path.join(tmp, 'cleanqa2', n), 'w').write('x = 1\n')
    gone2 = clean_leftovers(os.path.join(tmp, 'cleanqa2'))
    cases.append((gone2 == ['_hmut_real_rows.py', '_mut_real_rows.py']
                  and os.path.exists(os.path.join(tmp, 'cleanqa2', 'real_rows.py')),
                  'both operator prefixes are removed at entry and the subject beside them is not (%r)' % (gone2,)))
    cases.append((is_operator_copy('_hmut_rows.py') and is_operator_copy('_mut_rows.py')
                  and not is_operator_copy('rows.py') and not is_operator_copy('rows_hmut_.py'),
                  'a helper copy is an operator copy, and a subject whose name merely contains the prefix is not'))

    # A SUBJECT THAT DRIVES ITSELF AS A SUBPROCESS MUST RUN THE MUTATED COPY. anr_window.py's cases re-execute
    # os.path.abspath(__file__) and read the key=value line the child prints, so a wrapper that hands the child the real
    # file makes every flip invisible: the child re-runs the original, agrees with the baseline, and the walk reports
    # "cannot be made to fail" about a fixture that is reading exactly what it claims. That happened for real on
    # 2026-12-25, and the symptom was twenty confident NO FLIPs rather than an error. This case is the guard.
    with tempfile.TemporaryDirectory() as _td:
        _child = os.path.join(_td, 'selfdriving.py')
        open(_child, 'w').write(
            'import os, subprocess, sys\n'
            'if len(sys.argv) > 1:\n'
            '    print("VALUE=1")\n'
            'else:\n'
            '    print(subprocess.run([sys.executable, os.path.abspath(__file__), "child"],\n'
            '                         capture_output=True, text=True).stdout.strip())\n')
        _mut = os.path.join(_td, '_mut_selfdriving.py')
        open(_mut, 'w').write(open(_child).read().replace('VALUE=1', 'VALUE=2'))
        _wr = os.path.join(_td, '_run_copy.py')
        open(_wr, 'w').write(WRAPPER_SOURCE)
        _rc, _out = run([PY, _wr, _mut, _child])
        cases.append((_rc == 0 and 'VALUE=2' in _out,
                      'a copy of a subject that drives itself as a subprocess runs the MUTATED copy, so its flips land '
                      'instead of reporting NO FLIP'))
    cases.append((operator_copy('x', '_mut_').startswith(operator_copy_dir())
                  and os.path.isdir(os.path.join(operator_copy_dir(), 'tools', 'qa'))
                  and os.path.isdir(os.path.join(operator_copy_dir(), 'tools')),
                  'the operator writes its copies into a mirror of the tree, so dirname(__file__) resolves the siblings '
                  'and the directory above it holds the repository entries'))

    # A TARGET THAT IS DATA IS PROVABLE TOO, AND THAT IS THE POINT OF THE DATA MODE. A keycode map has no comparison for
    # the flip to break, and before this the operator answered "not established", which reads as the fixture's fault. Four
    # cases: the three perturbations exist and differ from the original, a one-entry table gets only the value change, a
    # subject that READS the table reds with the perturbation named, and a subject that ignores it does not - which is the
    # honest negative, since a fixture that never looks at the table must not be reported as reading it.
    table = 'declare -A K=([a]=29 [b]=30 [c]=31)\n'
    dm = data_mutations(table)
    cases.append((len(dm) == 3 and all(m != table for _l, m in dm)
                  and any('one value changed' in l for l, _m in dm)
                  and any('one entry removed' in l for l, _m in dm)
                  and any('one key duplicated' in l for l, _m in dm),
                  'a table target yields three data mutations, each different from it (%r)' % ([l for l, _m in dm],)))
    one = data_mutations('X=([a]=29)\n')
    cases.append((len(one) == 1 and 'one value changed' in one[0][0],
                  'a table with one entry yields the value change and no removal or duplicate (%r)' % ([l for l, _m in one],)))
    ddt = tempfile.mkdtemp(prefix='mh-data-')
    os.makedirs(os.path.join(ddt, 'lib'), exist_ok=True)
    tpath = os.path.join(ddt, 'lib', 'inc.sh')
    open(tpath, 'w').write(table)
    reads = os.path.join(ddt, 'reads.sh')
    open(reads, 'w').write('#!/usr/bin/env bash\n. %s\n[ "${K[a]}" = 29 ] || { echo "FAIL K[a] is ${K[a]:-empty}"; exit 1; }\n'
                           'echo ok\n' % tpath)
    label, first = break_data(tpath, table, reads)
    open(tpath, 'w').write(table)
    cases.append((label is not None and 'one value changed' in label and 'FAIL K[a]' in (first or ''),
                  'a subject that reads the table reds on a perturbed value and names the assertion (%r, %r)' % (label, first)))
    ignores = os.path.join(ddt, 'ignores.sh')
    open(ignores, 'w').write('#!/usr/bin/env bash\necho ok\nexit 0\n')
    label2, _f2 = break_data(tpath, table, ignores)
    open(tpath, 'w').write(table)
    cases.append((label2 is None, 'a subject that never reads the table is not reported as reading it (%r)' % (label2,)))

    # A DECLARATION IS CHECKED AGAINST HEAD BEFORE THE WALK, AND THAT CHECK MUST BE ABLE TO FAIL. Five cases on fixtures:
    # a matching declaration, a python target the subject no longer has, a shell path that is not there, a subject that
    # cannot be read at all, and a declaration for a subject this walk never visits (the outside-the-walk finding owns
    # that one, so it must not be reported twice).
    fkinds = {'a.py': 'python', 'b_selftest.sh': 'shell'}
    fsrc = {'a.py': 'def helper():\n    return 1\n', 'b_selftest.sh': 'source lib/inc.sh\n', 'lib/inc.sh': 'x=1\n'}

    def fread(name):
        return (fsrc[name], '') if name in fsrc else (None, 'no such path at HEAD')
    cases.append((decl_mismatches({'a.py': ('helper', 2), 'b_selftest.sh': ('lib/inc.sh', 'the predicate')},
                                  fkinds, fread) == [],
                  'a declaration that matches the subject at HEAD is not a finding'))
    m1 = decl_mismatches({'a.py': ('helper_v2', 2)}, fkinds, fread)
    cases.append((len(m1) == 1 and 'helper_v2()' in m1[0][1],
                  'a declared function the subject does not have at HEAD is a finding naming it (%r)' % (m1,)))
    m2 = decl_mismatches({'b_selftest.sh': ('lib/gone.inc.sh', 'why')}, fkinds, fread)
    cases.append((len(m2) == 1 and 'lib/gone.inc.sh' in m2[0][1],
                  'a declared shell target that is not at HEAD is a finding naming it (%r)' % (m2,)))
    m3 = decl_mismatches({'a.py': ('helper', 2)}, {'a.py': 'python'}, lambda n: (None, 'not at HEAD'))
    cases.append((len(m3) == 1 and 'cannot be read' in m3[0][1],
                  'a subject that cannot be read at HEAD is a finding, never a pass (%r)' % (m3,)))
    cases.append((decl_mismatches({'z.py': ('h', 1)}, {'a.py': 'python'}, fread) == [],
                  'a declaration for a subject this walk never visits is left to the outside-the-walk finding'))

    # A DECLARATION THAT CANNOT ACT IS A FINDING, AND THE BASELINE IS NOT AN EXCUSE FOR IT. f19_dumpfail_selftest.sh sat
    # inside a green run declaring lib/consume.inc.sh, which is not on the tree, because the baseline carried it as debt
    # beside subjects that simply have not declared yet - two different facts sharing one number, so the number could
    # only shrink and never red. Three unit cases for the two findings and the walk's own exclusion, then the whole path
    # through the real entry point on a copy of this directory.
    import helper_targets
    keep = dict(helper_targets.TARGETS)
    try:
        helper_targets.TARGETS['ghost_rows.sh'] = ('lib/ready.inc.sh', 'fixture: a subject the walk never visits')
        cases.append(([n for n, _w in baseline_unactionable({'ghost_rows.sh': 'not yet'}, {'other_rows.sh': 'shell'})]
                      == ['ghost_rows.sh'],
                      'a baseline line whose subject the walk never visits is reported'))
        helper_targets.TARGETS['absent_rows.sh'] = ('lib/nope_does_not_exist.inc.sh', 'fixture: a path not on the tree')
        got = baseline_unactionable({'absent_rows.sh': 'not yet'}, {'absent_rows.sh': 'shell'})
        cases.append((len(got) == 1 and 'not on the tree' in got[0][1],
                      'a declaration naming a path absent from the tree is reported while the baseline names it (%r)'
                      % (got,)))
        cases.append(('absent_rows.sh' in declarations_outside_the_walk(),
                      'a declaration naming a subject the walk never visits is reported'))
    finally:
        helper_targets.TARGETS.clear()
        helper_targets.TARGETS.update(keep)

    # END TO END THROUGH THE REAL ENTRY POINT, on a copy of this directory: the injected declaration is in
    # helper_targets.py AND in the baseline, and the run must still exit non-zero with UNACTIONABLE in its output. The
    # unit cases prove the two functions report it; this proves the entry point cannot be talked out of it by a line
    # that exists to excuse subjects.
    copyqa = os.path.join(tmp, 'qa_copy')
    shutil.copytree(QA, copyqa)
    with open(os.path.join(copyqa, 'helper_targets.py'), 'a') as f:
        f.write("\nTARGETS['env_precondition_selftest.sh'] = ('lib/nope_does_not_exist.inc.sh', 'injected by the self-test')\n")
    with open(os.path.join(copyqa, 'helper_targets_baseline.txt'), 'a') as f:
        f.write('env_precondition_selftest.sh\n')
    p = subprocess.run([sys.executable, os.path.join(copyqa, 'mutation_harness.py'),
                        '--helper', '--only', 'env_precondition_selftest'],
                       capture_output=True, text=True, timeout=300)
    out = (p.stdout or '') + (p.stderr or '')
    cases.append((p.returncode != 0 and 'UNACTIONABLE' in out,
                  'a declaration naming a path absent from the tree reds through the baseline (rc %d: %s)'
                  % (p.returncode, out.strip().splitlines()[-1][:120] if out.strip() else '')))

    shutil.rmtree(tmp)
    bad = 0
    # A KILLED RUN'S LEFTOVER IS RESTORED BY NAME FROM THE JOURNAL, AND A FILE IT DID NOT TOUCH IS LEFT ALONE. Both
    # directions on a fixture directory: the journal names one file whose body differs from the original and one whose
    # body already matches, so the recovery has to restore the first, leave the second, and report exactly one.
    jqa = os.path.join(tmp, 'jqa')
    os.makedirs(jqa)
    open(os.path.join(jqa, 'lib_x.inc.sh'), 'w').write('a -ge b\n')
    open(os.path.join(jqa, 'lib_y.inc.sh'), 'w').write('c -lt d\n')
    saved_journal = JOURNAL
    real_journal = JOURNAL
    globals()['JOURNAL'] = os.path.join(tmp, 'journal.json')
    try:
        with open(JOURNAL, 'w') as f:
            json.dump({'lib_x.inc.sh': {'original': 'a -lt b\n', 'subject': 'x_selftest.sh', 'pid': 1},
                       'lib_y.inc.sh': {'original': 'c -lt d\n', 'subject': 'y_selftest.sh', 'pid': 1}}, f)
        got = journal_recover(qa=jqa)
        cases.append((got == ['lib_x.inc.sh (x_selftest.sh, pid 1)']
                      and open(os.path.join(jqa, 'lib_x.inc.sh')).read() == 'a -lt b\n'
                      and open(os.path.join(jqa, 'lib_y.inc.sh')).read() == 'c -lt d\n'
                      and not os.path.exists(JOURNAL),
                      'a journal left by a killed run restores the file it mutated, leaves the untouched one, names it, '
                      'and is cleared'))
        # AND IT SAYS NOTHING WHEN THERE IS NOTHING TO SAY: no journal, no line.
        cases.append((journal_recover(qa=jqa) == [], 'no journal means no recovery and no noise'))
        cases.append((not real_journal.startswith(tempfile.gettempdir() + os.sep)
                      and os.path.dirname(real_journal) == os.path.join(os.path.expanduser('~'), '.cache'),
                      'the journal lives in ~/.cache beside the pre-push record, not in a temporary directory that a '
                      'reboot or a different TMPDIR empties'))
        # THE PATH IS RELATIVE TO THE QA DIRECTORY, so a journal cannot reach into another tree.
        with open(JOURNAL, 'w') as f:
            json.dump({os.path.join('..', 'elsewhere.inc.sh'): {'original': 'x\n', 'subject': 'z', 'pid': 1}}, f)
        cases.append((journal_recover(qa=jqa) == [], 'a journal naming a path outside the QA directory restores nothing'))
        # A JOURNAL ENTRY WHOSE FILE IS NOT WHAT IT HOLDS IS NAMED, so the pass that follows refuses instead of measuring
        # a tree a killed run was editing. The case above proves the restore happens; this one proves the run is told,
        # and told which subject was holding the pen.
        open(os.path.join(jqa, 'lib_x.inc.sh'), 'w').write('a -ge b\n')
        with open(JOURNAL, 'w') as f:
            json.dump({'lib_x.inc.sh': {'original': 'a -lt b\n', 'subject': 'x_selftest.sh', 'pid': 1}}, f)
        named = journal_recover(qa=jqa)
        cases.append((len(named) == 1 and 'lib_x.inc.sh' in named[0] and 'x_selftest.sh' in named[0]
                      and open(os.path.join(jqa, 'lib_x.inc.sh')).read() == 'a -lt b\n',
                      'a journal entry whose file is not what it holds is named with its subject and put back, so the '
                      'next pass refuses rather than measuring a tree a killed run was editing'))
    finally:
        globals()['JOURNAL'] = saved_journal

    # THE THREE STALE-ENTRY VERDICTS. The sentence is the whole value: "take the entry out" is right when the flip has
    # gone and destroys the record when the comparison merely moved two lines down, which is what happened twice to dev B
    # on 2026-12-21. Each case asserts the KIND and the words a reader acts on.
    _sus = [(10, "'a' in b", 'FAIL x'), (20, "'c' in d", 'FAIL y')]
    _v = stale_verdicts({99: _fp("'c' in d")}, _sus)
    cases.append((len(_v) == 1 and _v[0][0] == 'moved' and 'line 20' in _v[0][2]
                  and 'do not take it out' in _v[0][2],
                  'a recorded line whose comparison moved says where it went, and says not to delete the entry'))
    _v = stale_verdicts({99: 'deadbeef'}, _sus)
    cases.append((len(_v) == 1 and _v[0][0] == 'gone' and 'take the entry out' in _v[0][2],
                  'a recorded line whose comparison is gone says to take the entry out'))
    _v = stale_verdicts({99: None}, _sus)
    cases.append((len(_v) == 1 and _v[0][0] == 'unknown' and 'cannot tell' in _v[0][2] and 'fp=' in _v[0][2],
                  'an entry with no fingerprint says it cannot tell, and offers the fingerprint to paste'))
    _v = stale_verdicts({10: _fp("'a' in b")}, _sus)
    cases.append((len(_v) == 1 and _v[0][0] == 'same' and 'nothing is stale' in _v[0][2],
                  'a line that is still a suspect is not reported as a stale entry'))
    _m = cosmetic_mismatches({10: _fp("'other' in b")}, _sus)
    cases.append((len(_m) == 1 and _m[0][0] == 10 and _m[0][1] != _m[0][2],
                  'an entry whose line now holds a DIFFERENT comparison is reported, not silently accepted'))
    # A FINGERPRINT-KEYED ENTRY IS AN IDENTITY, SO IT MUST BE UNIQUE AND IT MUST STILL EXIST. Both directions are tested
    # here because both fail quietly: an ambiguous fingerprint would excuse a comparison nobody read, and a vanished one
    # would keep excusing a flip that is gone.
    _two = [(10, "'a' in b", 'FAIL a'), (20, "'a' in b", 'FAIL a')]
    _prob = fingerprint_keyed_problems({_fp("'a' in b"): 'x'}, _two)
    cases.append((len(_prob) == 1 and 'must be unique' in _prob[0],
                  'a fingerprint matching two comparisons is refused, and the sentence says why'))
    cases.append((fingerprint_keyed_problems({_fp("'a' in b"): 'x'}, [(10, "'a' in b", 'FAIL a')]) == [],
                  'a fingerprint matching exactly one comparison is applied'))
    _gone = fingerprint_keyed_problems({'deadbeef': 'x'}, [(10, "'a' in b", 'FAIL a')])
    cases.append((len(_gone) == 1 and 'take the entry out' in _gone[0],
                  'a fingerprint the file no longer carries says the entry has genuinely gone'))
    cases.append((cosmetic_mismatches({10: None}, _sus) == [],
                  'an entry with no fingerprint still applies by line'))
    _v = stale_verdicts({99: _fp("'z' in q")}, [(30, "'z' in q", 'FAIL z')])
    cases.append((len(_v) == 1 and _v[0][0] == 'moved' and 'line 30' in _v[0][2],
                  'a flip that moved to a different line in the same file is found by its fingerprint'))

    # A CHECKER WITH NO TARGET IS A CHECKER NOTHING HAS SHOWN CAN FAIL, AND THIS IS WHERE THAT HAS TO BITE. prepush
    # catches it a shard later, as "cannot be made to fail" about a file its author has moved on from; four checkers
    # arrived undeclared on 21 Dec and each cost a cycle to discover. The rule is checked here, against the tree the
    # harness is standing on, so adding a checker without its declaration fails the suite that runs the self-test.
    undeclared = [os.path.basename(path) for _kind, path in subjects()
                  if os.path.basename(path) not in helper_targets.TARGETS
                  and os.path.basename(path) not in helper_debt()]
    cases.append((not undeclared,
                  'every subject on this tree declares a target or is named debt (%s)'
                  % (', '.join(sorted(undeclared)) if undeclared else 'all declared')))

    # THREE STATES, NOT TWO: A SUBJECT THAT CANNOT MEASURE ON THIS BOX. Run 40c050b9 redded the full gate with
    # "1 could not be made to fail: bracket_selftest.sh (baseline: the subject exits 2 before any flip)" while the
    # subject's own last line said it had no device to measure with. The two cases below are the difference: the marker
    # is what turns "exits non-zero" into "did not measure", and its absence keeps the old reading, so nothing can
    # abstain by failing.
    ab_sub = subject('ab_selftest.sh', '''set -u
echo "SUBJECT-ABSTAINED: no single device: adb reports 0 (none); nothing in this leg was measured" >&2
exit 2
''', shell=True)
    ok_ab, why_ab, _c = check_shell(ab_sub)
    cases.append((ok_ab is False and is_abstention(why_ab)
                  and 'no single device' in why_ab and 'exits 2 before any flip' not in why_ab,
                  'a subject that says it cannot measure abstains instead of "could not be made to fail" (%r)' % (why_ab,)))
    plain_sub = subject('plain_red_selftest.sh', '''set -u
echo "FATAL: a lib was not sourced" >&2
exit 2
''', shell=True)
    ok_pl, why_pl, _c = check_shell(plain_sub)
    cases.append((ok_pl is False and not is_abstention(why_pl) and 'exits 2 before any flip' in why_pl,
                  'a subject that exits 2 without the marker is still a NO FLIP, so abstention is not a way to fail (%r)'
                  % (why_pl,)))
    ab_py = subject('ab_py.py', '''import sys
print("SUBJECT-ABSTAINED: needs adb, and this box has none")
sys.exit(2)
''')
    ok_abp, why_abp, _c = check_python(ab_py, True)
    cases.append((ok_abp is False and is_abstention(why_abp) and 'needs adb' in why_abp,
                  'a python subject abstains the same way, before its candidates are read (%r)' % (why_abp,)))
    # THE DECLARATION IS A RATCHET: undeclared abstentions are findings, and a declaration that no longer abstains is stale.
    _named, _stale, _new = abstention_split(['a.sh', 'b.sh'], {'a.sh', 'c.sh'})
    cases.append((_named == ['a.sh'] and _stale == ['c.sh'] and _new == ['b.sh'],
                  'an abstention is declared, stale or new, and the three are told apart (%r %r %r)'
                  % (_named, _stale, _new)))
    cases.append((abstention_reason('line\n  SUBJECT-ABSTAINED: no adb\n') == 'no adb'
                  and abstention_reason('all cases pass') == '',
                  'the reason is read from the marker line alone, and a subject with no marker has none'))

    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    # THE DIRTY TARGET IS REFUSED, BOTH ARMS. A clean file answers nothing, an edited one answers with git's own line -
    # which is the difference between "this fixture cannot be acted on" and "you have not committed the file the operator
    # reads", and the operator used to report the first when the second was true.
    gdir = tempfile.mkdtemp()
    open(os.path.join(gdir, 'x.sh'), 'w').write('a=1\n')
    for a in (['init', '-q'], ['config', 'user.email', 't@example.com'], ['config', 'user.name', 't'],
              ['add', 'x.sh'], ['commit', '-qm', 'one']):
        subprocess.run(['git', '-C', gdir] + a, capture_output=True, text=True)
    clean = _dirty_in(gdir, os.path.join(gdir, 'x.sh'))
    open(os.path.join(gdir, 'x.sh'), 'w').write('a=2\n')
    edited = _dirty_in(gdir, os.path.join(gdir, 'x.sh'))
    cases.append((clean == '' and 'x.sh' in edited,
                  'a target that differs from the commit is named, and a clean one is not (%r / %r)' % (clean, edited)))

    print('mutation_harness self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0




def flips_in(src, fname):
    """Every invertible single comparison inside one named function of a module."""
    import ast as _ast
    try:
        tree = _ast.parse(src)
    except SyntaxError:
        return []
    fn = next((n for n in tree.body if isinstance(n, _ast.FunctionDef) and n.name == fname), None)
    if fn is None:
        return []
    out = []
    inv = {'Eq': '!=', 'NotEq': '==', 'Lt': '>=', 'Gt': '<=', 'LtE': '>', 'GtE': '<', 'Is': 'is not', 'IsNot': 'is'}
    cur = {'Eq': '==', 'NotEq': '!=', 'Lt': '<', 'Gt': '>', 'LtE': '<=', 'GtE': '>=', 'Is': 'is', 'IsNot': 'is not'}
    for node in _ast.walk(fn):
        if not isinstance(node, _ast.Compare) or len(node.ops) != 1:
            continue
        kind = type(node.ops[0]).__name__
        if kind not in inv:
            continue
        seg = _ast.get_source_segment(src, node)
        if not seg or 'SABOTAGE' in seg or 'VIOLATION' in seg:
            continue
        pat = re.compile(r'(?<![\w=!<>])%s(?![\w=])' % re.escape(cur[kind])) if cur[kind].isalpha() \
            else re.compile(re.escape(cur[kind]))
        m = pat.search(seg)
        if not m:
            continue
        lines = src.splitlines(keepends=True)
        start = sum(len(l) for l in lines[:node.lineno - 1]) + node.col_offset
        out.append((node.lineno, seg.strip()[:70],
                    src[:start] + seg[:m.start()] + inv[kind] + seg[m.end():] + src[start + len(seg):]))
    out.extend(membership_mutations(src, fn))
    return out


def membership_mutations(src, fn):
    """Mutations for a decision made by SET MEMBERSHIP rather than by a comparison.

    A fixture whose subject decides with `any(...)` over a set of patterns has nothing for the comparison flip to break, and
    the walk reported that as "no invertible comparison inside the declared helper" - which reads as the fixture's fault
    and gets the fixture rewritten to please the instrument. Two mutations are the real failures of such a decision: the
    quantifier inverted (any -> all, so a set that matched on one element now requires every element), and one element of
    the set dropped (so a pattern that used to count no longer does). Both change what the decision accepts, which is
    exactly what a self-test over a set is meant to notice.
    """
    import ast as _ast
    out = []
    lines = src.splitlines(keepends=True)

    def offset(node):
        return sum(len(l) for l in lines[:node.lineno - 1]) + node.col_offset

    for node in _ast.walk(fn):
        if isinstance(node, _ast.Call) and isinstance(node.func, _ast.Name) and node.func.id in ('any', 'all'):
            other = 'all' if node.func.id == 'any' else 'any'
            start = offset(node.func)
            seg = _ast.get_source_segment(src, node) or ''
            if 'SABOTAGE' in seg or 'VIOLATION' in seg:
                continue
            out.append((node.lineno, 'membership quantifier %s -> %s' % (node.func.id, other),
                        src[:start] + other + src[start + len(node.func.id):]))
        if isinstance(node, (_ast.List, _ast.Tuple, _ast.Set)) and len(node.elts) >= 2:
            seg = _ast.get_source_segment(src, node) or ''
            if 'SABOTAGE' in seg or 'VIOLATION' in seg:
                continue
            last = node.elts[-1]
            end = offset(last) + len(_ast.get_source_segment(src, last) or '')
            start = offset(last)
            # drop the last element and the separator before it
            cut = start
            while cut > 0 and src[cut - 1] in ' ,':
                cut -= 1
            out.append((node.lineno, 'one set member dropped', src[:cut] + src[end:]))
    return out


DATA_PAIR = re.compile(r'\[([A-Za-z0-9_]+)\]=(\d+)')


def data_mutations(text):
    """(label, mutated) for a target that is DATA rather than logic: one value changed, one entry removed, one key duplicated.

    A keycode map, a syntax table, an allowance list - a self-test whose subject is a table has nothing for the comparison
    flip to break. The operator used to report that as "not established", which reads as the fixture's fault and gets the
    fixture rewritten to please the instrument. These three are the failures a table actually has: a wrong value, a
    missing entry, and a key that shadows another.
    """
    out = []
    pairs = list(DATA_PAIR.finditer(text))
    if pairs:
        m = pairs[0]
        nxt = int(m.group(2)) + 1
        out.append(('one value changed: [%s]=%s -> %s' % (m.group(1), m.group(2), nxt),
                    text[:m.start(2)] + str(nxt) + text[m.end(2):]))
        if len(pairs) > 1:
            last = pairs[-1]
            out.append(('one entry removed: [%s]=%s' % (last.group(1), last.group(2)),
                        text[:last.start()] + text[last.end():]))
            out.append(('one key duplicated: [%s]=%s' % (m.group(1), m.group(2)),
                        text[:m.start()] + m.group(0) + ' ' + text[m.start():]))
        return out
    lines = [l for l in text.splitlines(keepends=True) if l.strip() and not l.lstrip().startswith('#')]
    if len(lines) >= 2:
        victim = lines[len(lines) // 2]
        out.append(('one line removed: %s' % victim.strip()[:60], text.replace(victim, '', 1)))
    return out


QA_ROOT = os.path.dirname(os.path.dirname(QA))


def _dirty_in(root, path):
    """git's own line for this path when it differs from the commit, or '' when it does not.

    THE QUESTION IS "WOULD THE OPERATOR READ THE FILE I AM LOOKING AT", and the only source for that is git. The path is
    resolved relative to the repository, so the porcelain line names the tree-relative path rather than the worktree's
    copy of it.
    """
    rel = os.path.relpath(os.path.abspath(path), root)
    if rel.startswith('..'):
        return ''
    try:
        p = subprocess.run(['git', '-C', root, 'status', '--porcelain', '--', rel],
                           capture_output=True, text=True)
    except OSError:
        return ''
    return (p.stdout or '').strip() if p.returncode == 0 else ''


def break_data(target_path, original, subject_path):
    """(label, the subject's first FAIL line) for the first data mutation that reds it, or (None, None).

    THE CALLER OWNS THE RESTORE: this writes the target in place, the way the comparison flip does, and check_helper's
    finally puts the original back and clears the journal.
    """
    # A TARGET WHOSE SUBJECT IS AN EXIT TRAP HAS A MUTATION TOO, AND IT IS THE ONE THE FIXTURE EXISTS TO PROVE: do not
    # register the trap. download_fixture_selftest.sh drives fixture_push through a fake adb log and asserts the pushed
    # fixture is removed on exit - so with the registration gone its "an early exit removes the fixture too" case must red.
    # Without this the walk reported "no comparison inside the declared target", which reads as the fixture's fault.
    trap = re.search(r'^[^\n]*\btrap\b[^\n]*\bEXIT\b[^\n]*$', original, re.M)
    if trap:
        mutated = original[:trap.start()] + original[trap.end() + 1:]
        if mutated != original:
            with open(target_path, 'w') as f:
                f.write(mutated)
            if open(target_path, errors='replace').read() != mutated:
                return 'the mutation did not land on disk', None
            rc2, out2 = run(['bash', subject_path])
            if rc2 != 0:
                first = next((l.strip() for l in (out2 or '').splitlines() if 'FAIL' in l), '')
                return 'the EXIT trap is never registered', first
    for label, mutated in data_mutations(original):
        if mutated == original:
            continue
        with open(target_path, 'w') as f:
            f.write(mutated)
        if open(target_path, errors='replace').read() != mutated:
            return 'the mutation did not land on disk', None
        rc2, out2 = run(['bash', subject_path])
        if rc2 != 0:
            first = next((l.strip() for l in (out2 or '').splitlines() if 'FAIL' in l), '')
            return label, first
    return None, None


def check_helper(kind, path):
    """Break the subject's DECLARED helper and require the subject to red.

    The per-case rule proves a case can fail; this proves the fixture is looking at the thing it claims. The target comes
    from helper_targets.py and is never inferred: a guess mutates the wrong function and the operator becomes ceremony. A
    subject with no declaration is a finding.
    """
    import helper_targets
    name = os.path.basename(path)
    decl = helper_targets.TARGETS.get(name)
    if not decl:
        return False, 'declares no target in helper_targets.py: this fixture has not said what it is looking at', None
    target = decl[0]
    if kind == 'python':
        src = open(path, errors='replace').read()
        cands = [c for c in flips_in(src, target)]
        if not cands:
            return False, 'no invertible comparison inside the declared helper %s()' % target, None
        stem = os.path.basename(path)[:-3]
        mut = operator_copy(stem, '_hmut_')
        # A HELPER WALK THAT CANNOT FIT ONE WINDOW RESUMES LIKE THE CASE WALK DOES. A target with twenty-four comparisons
        # and a five-second fixture is two minutes before the first red, and the red is what proves the fixture reads the
        # thing it declares - so the candidates already tried green are recorded and the next window starts at the first
        # one with no record. Keyed by the commit, the subject's bytes and the target's name, so a record can never be
        # carried into a target or a tree that has moved on.
        _tag = 'helper:' + target
        _done = ledger_load(path, src, len(cands), _tag)
        if _done:
            print('  resumed  %-33s %d of %d helper candidate(s) from the ledger'
                  % (os.path.basename(path), len(_done), len(cands)))
        try:
            for _ci, (line, seg, mutated) in enumerate(cands, 1):
                if _ci in _done:
                    continue
                # THE BUDGET IS THE SUBJECT'S, NOT THE WALL'S, HERE TOO. A helper walk cut by the wall leaves no reason
                # behind; cut by its own budget it says how far it got, and the ledger it has already written is what the
                # next window resumes from.
                if SUBJECT_DEADLINE and time.time() > SUBJECT_DEADLINE:
                    return False, ('ran out of its %ds budget after %d of %d helper candidate(s): this subject was not '
                                   'finished' % (int(SUBJECT_BUDGET_SECONDS), _ci - 1, len(cands))), None
                with open(mut, 'w') as f:
                    f.write(mutated)
                landed = open(mut, errors='replace').read()
                if landed != mutated:
                    return False, 'the mutated copy on disk is not what was written (line %d)' % line, None
                rc2, _ = run(py_command(mut, real=path))
                if rc2 != 0:
                    before = src.splitlines()[line - 1].strip()
                    after = landed.splitlines()[line - 1].strip()
                    ledger_done(path, src, _tag)
                    return True, '', '%s(): line %d %s -> %s' % (target, line, before[:60], after[:60])
                _done[_ci] = {'kind': 'green'}
                ledger_put(path, src, len(cands), _done, _tag)
            ledger_done(path, src, _tag)
            return False, ('breaking %s() at any of %d site(s) left the subject green: the fixture is not reading what it '
                           'claims' % (target, len(cands))), None
        finally:
            if os.path.exists(mut):
                os.remove(mut)
    # shell: mutate the sourced file, run the subject, restore
    wt = shell_worktree()
    base = os.path.join(wt, 'tools', 'qa') if wt else QA
    subject_path = os.path.join(base, os.path.basename(path))
    target_path = os.path.join(base, target)
    if not os.path.exists(target_path):
        return False, 'declares %s, which is not on the tree' % target, None
    # A MUTATION VERDICT ON A FILE WHOSE WORKING COPY DIFFERS FROM THE COMMIT IS A VERDICT ABOUT A DIFFERENT FILE. This
    # operator mutates a worktree made at HEAD, so an edit that is not committed is INVISIBLE to it: it reads the committed
    # file, finds no comparison, and answers "no comparison inside the declared target", which reads as the fixture's
    # fault. That cost three runs and two wrong verdicts on 2026-12-29 - f06b_grid_why_selftest.sh's reshaped caller was
    # in the working tree and not in the commit, and two extraction fixtures were about to be called unactionable on the
    # same blindness. Refused by name instead, with the paths git says are dirty.
    if wt:
        # THE PATHS ARE THE REPOSITORY'S, NOT THE WORKTREE'S. target_path lives under the worktree the operator is about to
        # make, so asking git about it answers "outside the repository" and the guard silently never fires - measured on
        # the first end-to-end run, where a dirty target flipped instead of being refused.
        dirty = [d for d in (_dirty_in(QA_ROOT, os.path.join(QA, target)), _dirty_in(QA_ROOT, path)) if d]
        if dirty:
            return False, ('REFUSED: %s has uncommitted changes and this operator mutates a worktree at HEAD, so it would '
                           'judge the committed file rather than the one being edited. Commit or stash it first: %s'
                           % (target, ' | '.join(dirty))), None
    original = open(target_path, errors='replace').read()
    if not wt:
        # NO WORKTREE, SO THE WRITE IS IN THE TREE AND HAS TO BE JOURNALLED. This is the older path, kept for the case
        # where git cannot make a worktree at all; the worktree path needs neither, because nothing in the tree changes.
        _INFLIGHT[target_path] = original
        journal_write(target_path, original, os.path.basename(target_path))
    try:
        # SHELL COMPARES WITH `=`, `-lt` AND `-gt` FAR MORE THAN WITH `==`. The flip set used to be ==/!=/-eq/-ne only,
        # so a helper written in the ordinary form could not be broken by this harness at all and its subject was reported
        # as "not reading what it claims" when the truth was that the operator was invisible. Space-delimited so an
        # assignment (X=$Y) and a pattern (case ... in a=b) are not mistaken for a comparison.
        # THE SAME LEDGER FOR THE SHELL SIDE. Its candidates are the comparisons in the declared target, and a fixture
        # whose red lands late pays for every one before it at the fixture's own cost - the case that made QA's helper
        # shard unreachable. What has been tried green is recorded, so the next window starts where this one stopped.
        _cands = list(re.finditer(r'(==|!=| = | != | -eq | -ne | -lt | -gt | -le | -ge )', original))
        _tag = 'helper:' + target
        _done = ledger_load(path, original, len(_cands), _tag)
        if _done:
            print('  resumed  %-33s %d of %d helper candidate(s) from the ledger'
                  % (os.path.basename(path), len(_done), len(_cands)))
        for _ci, m in enumerate(_cands, 1):
            if _ci in _done:
                continue
            if SUBJECT_DEADLINE and time.time() > SUBJECT_DEADLINE:
                return False, ('ran out of its %ds budget after %d of %d helper candidate(s): this subject was not '
                               'finished' % (int(SUBJECT_BUDGET_SECONDS), _ci - 1, len(_cands))), None
            new = {'==': '!=', '!=': '==', ' = ': ' != ', ' != ': ' = ', ' -eq ': ' -ne ', ' -ne ': ' -eq ',
                   ' -lt ': ' -ge ', ' -gt ': ' -le ', ' -le ': ' -gt ', ' -ge ': ' -lt '}[m.group(1)]
            mutated = original[:m.start()] + new + original[m.end():]
            with open(target_path, 'w') as f:
                f.write(mutated)
            if open(target_path, errors='replace').read() != mutated:
                return False, 'the mutation did not land on disk in %s' % target, None
            rc2, _ = run(['bash', subject_path], cwd=wt or None)
            if rc2 != 0:
                line = original[:m.start()].count('\n') + 1
                ledger_done(path, original, _tag)
                return True, '', '%s: line %d %s -> %s' % (target, line, m.group(1).strip(), new.strip())
            _done[_ci] = {'kind': 'green'}
            ledger_put(path, original, len(_cands), _done, _tag)
        # WHAT THIS MESSAGE MAY AND MAY NOT SAY. It reports what the operator did: it found nothing to flip in the declared
        # target, so it never ran the subject against a semantic break. "The fixture is not reading what it claims" is a
        # conclusion it cannot reach - on 2026-12-14 a subject reported this way turned out to read its target correctly
        # when the target was broken by hand (dropping the "NO-SIGNAL: " prefix redded 6 of its 16 cases). Naming the
        # operator's blindness as the fixture's defect is how a sound fixture gets rewritten to satisfy a check.
        # A TARGET THAT IS DATA HAS NO COMPARISON TO FLIP. Perturb the table itself - a value, an entry, a key - and
        # require the subject to red, which is the same proof the flip gives for logic: the fixture is looking at the
        # thing it declares. The label names the perturbation and the subject's own FAIL line says which assertion caught it.
        label, first = break_data(target_path, original, subject_path)
        if label:
            if first is None and label.startswith('the mutation did not land'):
                return False, label + ' in ' + target, None
            return True, '', '%s: %s; the subject redded%s' % (
                target, label, (': %s' % first[:80]) if first else '')
        return False, ('no comparison inside the declared target %s for this operator to flip, and none of the three data '
                       'mutations redded the subject (a value, an entry, a key), so whether the fixture reads the target is '
                       'not established here' % target), None
    finally:
        # THE HAPPY-PATH RESTORE CLEARS THE JOURNAL TOO. It did not, so every ordinary run left its entries behind and the
        # file grew to 63KB of subjects that had already been put back - a journal that never empties cannot tell a killed
        # run from a completed one, which is the only question it exists to answer.
        if not wt:
            with open(target_path, 'w') as f:
                f.write(original)
            journal_clear(target_path)
            _INFLIGHT.pop(target_path, None)

def main(argv):
    # UNBUFFERED BY DEFAULT, because this walk's normal end is not an end: it is a kill at the wall. See the progress line
    # below for what that cost three PR runs.
    try:
        sys.stdout.reconfigure(line_buffering=True)
    except (AttributeError, ValueError):
        pass
    install_traps()
    # AN INTENT WITH NO COMPLETION IS NOT A NOTICE, IT IS A REFUSAL. The journal already put the file back, but a pass
    # that starts on a tree a killed run was in the middle of editing cannot vouch for what it measures: the file may
    # have been mutated in ways the journal's one saved copy does not describe, and the run that follows would report a
    # green or a red about a tree nobody chose. So it stops here, names every file and the subject that was editing it,
    # and the next invocation measures the restored tree. Found the hard way on 2026-12-25: a killed walk left
    # tools/qa/bigfile_rows.sh with one operator flipped, prepush refused the pass, and the only thing that had noticed
    # was a check whose own message said it had found it by luck. A mechanism whose silence proves nothing is the shape
    # this harness exists to remove, so the silence is gone: this refuses out loud.
    recovered = journal_recover()
    if recovered:
        bad = [r for r in recovered if r.startswith('UNRESTORED ')]
        print('mutation harness: REFUSED - a killed run left %d file(s) it was editing in the tree: %s'
              % (len(recovered), ', '.join(recovered)))
        if bad:
            print('mutation harness: %d of them could NOT be put back from the journal and need a hand: %s'
                  % (len(bad), ', '.join(b[11:] for b in bad)))
        print('mutation harness: the tree has been put back as far as the journal can; run again to measure it. '
              'This pass measured nothing.')
        return 2
    left = clean_leftovers()
    if left:
        # SAID OUT LOUD, because a run that silently deletes files is the shape that hides a mistake. It is only ever the
        # operator's own prefix, and naming them means a reader can tell a killed pass from a subject that vanished.
        print('mutation harness: removed %d stale copy(ies) left by an interrupted pass: %s'
              % (len(left), ', '.join(left)))
    if '--self-test' in argv:
        return self_test()
    subs = subjects()
    if '--switches' in argv:
        # THE CHEAP HALF OF THE SABOTAGE WALK, FOR THE PRE-PUSH PASS. The walk takes about five minutes and cannot run inside a
        # push; what it found twice in one day (row_guard_selftest.sh, and the 2026-12-12 arrivals) was a shell self-test with no
        # sabotage switch at all, which is a fact a grep can read in a second. It does not run the subjects and does not prove
        # a switch works; it only refuses a self-test that has none.
        missing = [os.path.basename(path) for kind, path in ((x[0], x[1]) for x in subs)
                   if kind == 'shell' and not any(v in open(path, errors='replace').read() for v in ('SABOTAGE', 'VIOLATION'))]
        for m in missing:
            print('no sabotage switch: %s has no case that can be flipped' % m)
        print('sabotage switches: %d shell self-test(s) checked, %d without a switch'
              % (len([1 for x in subs if x[0] == 'shell']), len(missing)))
        return 1 if missing else 0
    helper_mode = '--helper' in argv
    name_silent = '--name-silent' in argv
    # A SHARD IS A SLICE OF THE WALK, SO NO SUBJECT SITS NEAR THE WALL BY DESIGN. The helper walk costs 99s over 89
    # subjects, which is the whole wall the pre-push pass runs in: a subject that costs the wall can never be RECORDED, so
    # the pass skipped it, died inside it, and repeated - six chunks on 16 December. Split into four, each slice is about
    # 25s and each is its own prepush subject. The ENUMERATION above is never sharded: it asks whether the walk reaches
    # every harness on the tree, which is a question about the whole set, not about this slice of it.
    shard = None
    shard_slow = False
    if '--shard' in argv:
        spec = argv[argv.index('--shard') + 1] if argv.index('--shard') + 1 < len(argv) else ''
        if spec == 'slow':
            shard_slow = True
        else:
            try:
                k, n = [int(x) for x in spec.split('/')]
            except (ValueError, IndexError):
                print('mutation harness: --shard wants K/N or the word slow, e.g. 0/4', file=sys.stderr)
                return 2
            if not (0 <= k < n):
                print('mutation harness: shard %d of %d is not a slice' % (k, n), file=sys.stderr)
                return 2
            shard = (k, n)
    global SUBJECT_BUDGET_SECONDS
    if '--subject-budget' in argv:
        SUBJECT_BUDGET_SECONDS = float(argv[argv.index('--subject-budget') + 1])
    if '--kind' in argv:
        want_kind = argv[argv.index('--kind') + 1]
        subs = [s for s in subs if s[0] == want_kind]
    if '--only' in argv:
        want = argv[argv.index('--only') + 1]
        subs = [s for s in subs if os.path.basename(s[1]).split('.')[0] == want.split('.')[0]]
        if not subs:
            print('no subject named %r' % want, file=sys.stderr)
            return 2
    filtered = ('--only' in argv) or ('--kind' in argv)
    bad = 0
    why_of = {}
    debt = helper_debt() if helper_mode else set()
    if helper_mode:
        # CHECKED AT START, AGAINST HEAD, BEFORE ANY SUBJECT IS WALKED. A declaration that has drifted from the subject
        # it names - a helper renamed, a sourced path moved - otherwise surfaces minutes later as "no invertible
        # comparison inside the declared helper", which reads as a fact about the subject when it is a fact about this
        # table. Reported once, by name, and counted whatever the filter says, for the same reason the baseline check
        # covers the full subject set: --only narrows what is walked, never what a declaration may claim.
        for n, why in declarations_vs_head():
            bad += 1
            print('  HEAD     %-34s %s' % (n, why))
    # THE ENUMERATION, BEFORE THE WALK AND WHATEVER THE FILTER SAYS. The sweep proves that every subject it reaches can
    # fail; this proves it reaches every harness there is. Without it a new self-test can join the tree unvisited and
    # nothing notices - which is how the file this harness exists for rotted in place. --only narrows what is walked,
    # never what the enumeration may claim.
    harnesses = tree_harnesses()
    walked = {os.path.basename(p) for _k, p in subjects()}
    gaps = enumeration_gaps(harnesses, walked)
    for kind, name, why in gaps:
        bad += 1
        print('  %-9s %-33s %s' % ('UNWALKED' if kind == 'unwalked' else 'NO-HARNESS', name, why))
    for name, why in exclusion_gaps():
        bad += 1
        print('  EXCLUSION %-33s %s' % (name, why))
    print('enumeration: %d harness(es) on the tree, %d subject(s) walked, %d gap(s), %d exclusion(s) checked'
          % (len(harnesses), len(walked), len(gaps), len(HARNESS_SELF_EXCLUSION)))
    unbroken = []
    flipped_names = []
    walk = subs
    if shard_slow:
        walk = [x for x in subs if os.path.basename(x[1]) in SLOW_SUBJECTS]
        print('mutation harness: the slow subject(s) - %d of %d, named with their measured cost in SLOW_SUBJECTS'
              % (len(walk), len(subs)))
        filtered = True
    elif shard:
        rest = [x for x in subs if os.path.basename(x[1]) not in SLOW_SUBJECTS]
        walk = [x for i, x in enumerate(rest) if i % shard[1] == shard[0]]
        print('mutation harness: shard %d of %d - walking %d of %d subject(s); the enumeration above is not sharded'
              % (shard[0], shard[1], len(walk), len(subs)))
        # A PARTIAL WALK MUST NOT SPEAK FOR THE WHOLE BASELINE: a baselined subject outside this slice was not looked at,
        # and calling it new debt would red a shard for the work of another one.
        filtered = True
    # THE RESUME IS FOR A PLAIN WALK ONLY. A shard or an --only is a slice somebody asked for, and skipping part of it
    # because another pass measured it elsewhere would answer a question nobody asked.
    carried = 0
    already = set()
    sha = tree_sha()
    if not filtered and sha:
        prior = load_walked()
        if prior.get('subjects') and prior.get('sha') == sha:
            already = set(prior['subjects'])
            kept = [x for x in walk if os.path.basename(x[1]) not in already]
            carried = len(walk) - len(kept)
            if carried:
                print('mutation harness: resuming on %s - %d subject(s) already walked on this tree, %d to go'
                      % (sha[:8], carried, len(kept)))
            walk = kept
        elif prior.get('subjects'):
            print('mutation harness: the walked set was recorded on %s and this tree is %s, so it is void and this run '
                  'starts over rather than skipping subjects nobody measured here' % (str(prior.get('sha'))[:8], sha[:8]))
    global SUBJECT_DEADLINE, WALK_STATE
    WALK_STATE = {'total': len(walk) + carried, 'idx': 0, 'carried': carried,
                  'names': [os.path.basename(p) for _k, p in walk], 'done': False}
    walked_now = []
    abstained = []
    for idx, (kind, path) in enumerate(walk, 1):
        name = os.path.basename(path)
        WALK_STATE['idx'] = idx - 1
        # THE PROGRESS LINE IS THE POINT OF THE FLUSH. A walk killed at the wall used to leave a log that named no subject
        # at all, which is why three PR runs redded this check with no case in the log: every finding goes through print()
        # into a pipe, where Python block-buffers, and a killed process writes nothing it has not flushed. Line buffering
        # plus a line before each subject means the log always names the subject it died on.
        print('  walking  %-34s %d/%d' % (name, idx, len(walk)), flush=True)
        SUBJECT_DEADLINE = (time.time() + SUBJECT_BUDGET_SECONDS) if SUBJECT_BUDGET_SECONDS else None
        # PER-SUBJECT SECONDS, FOR THE SAME REASON THE PRE-PUSH PASS PRINTS THEM: a shard is only a fix for the wall if the
        # cost is spread, and index-modulo sharding put one subject costing most of the walk into a slice of its own. The
        # number is what tells a reader which slice is the wedge instead of leaving it to be inferred from a total.
        t0 = time.time()
        if helper_mode:
            ok, why, case = check_helper(kind, path)
        else:
            ok, why, case = check_python(path, name_silent) if kind == 'python' else check_shell(path)
        took = time.time() - t0
        if took >= SLOW_SUBJECT_SECONDS:
            print('  slow     %-34s %.1fs' % (name, took), flush=True)
        walked_now.append(name)
        save_walked(sha, already | set(walked_now))
        if ok:
            flipped_names.append(name)
            print('  flipped  %-34s %s' % (name, case), flush=True)
        elif is_abstention(why):
            # NOT A FINDING AND NOT A PASS. The subject said, in its own words, that it could not measure on this box.
            abstained.append((name, why[len(ABSTAIN):]))
            print('  abstain  %-34s %s' % (name, why[len(ABSTAIN):]), flush=True)
        else:
            unbroken.append(name)
            why_of[name] = why
            if not helper_mode:
                bad += 1
            print('  NO FLIP  %-34s %s' % (name, why), flush=True)
    if helper_mode:
        # A baseline entry that now flips, or one that names nothing on the tree, is a stale line and reds. The debt
        # list is a ratchet: it can shrink and never grow, so a new helper that declares no target still reds here.
        stale_flip = sorted(set(flipped_names) & debt)
        if not filtered:
            named, stale_gone, _new = debt_split(unbroken, debt)
            stale = sorted(set(stale_flip) | set(stale_gone))
        else:
            named = [n for n in unbroken if n in debt]
            stale = stale_flip
        for n in stale:
            bad += 1
            print('  STALE    %-34s named in %s but it %s; delete the entry'
                  % (n, HELPER_BASELINE, 'flips now' if n in flipped_names else 'is not on the tree'))
        # A DECLARATION THAT CANNOT BE ACTED ON IS NOT DEBT. The baseline carries subjects that declare no target yet,
        # and it may only shrink. It must not carry a subject whose declared path is not on the tree at all: that
        # declaration names a file that does not exist, so its flip has nowhere to land and the leg can never fire -
        # a "named" line that looks like progress while proving nothing. Those red regardless of the baseline, and they
        # are printed with the path they name so the fix is a one-line change rather than an investigation.
        unactionable = [n for n in unbroken if 'not on the tree' in why_of.get(n, '')]
        # AND THE BASELINE ITSELF IS CHECKED, not only the subjects this run walked: a line that excuses a declaration
        # naming a path absent from the tree is the same finding whether or not the filter happened to include it.
        # THE FULL SUBJECT SET, NOT THIS RUN'S FILTER: --only narrows what is walked, never what the baseline is
        # allowed to excuse.
        for n in declarations_outside_the_walk():
            print('  UNACTIONABLE %-30s declares a subject this walk never visits' % n)
            bad += 1
        for n, why in baseline_unactionable(debt):
            if n not in unactionable:
                print('  BASELINE   %-30s %s' % (n, why))
                bad += 1
        named = [n for n in named if n not in unactionable]
        for n in unactionable:
            bad += 1
            print('  UNACTIONABLE %-30s %s' % (n, why_of[n]))
        new = [n for n in unbroken if n not in debt and n not in unactionable]
        # A COUNT WITHOUT ITS POPULATION IS THE DEFECT THIS SUITE SPENDS ITS NIGHTS ON. "1 new" named nothing, so a reader
        # could not tell which subject had gone blind without re-running the walk by hand - and the walk takes minutes.
        for n in new:
            print('  NEW      %-30s cannot be made to fail, and is in no baseline: %s'
                  % (n, why_of.get(n, 'no reason recorded')))
        bad += len(new) + len(stale)
        if named:
            print('  named    %d subject(s) carried in %s as admitted debt (the header says which kinds may grow)' % (len(named), HELPER_BASELINE))
        WALK_STATE['done'] = True
        print('mutation harness: %d subject(s), %d flipped, %d named in %s as admitted debt, %d new, %d stale'
              % (len(subs), len(flipped_names), len(named), HELPER_BASELINE, len(new), len(stale)))
        return 1 if bad else 0
    # THE COUNT TRAVELS WITH ITS POPULATION. This sentence said only "1 could not be made to fail" while the NO FLIP
    # line that named it sat seventy-five lines above it, so a reader on the run page - and a supervisor reading the run
    # page - had a number and no subject, which is unactionable by construction: the fix is to read the whole log and
    # guess. The names and the file that explains each one belong in the sentence that reports the count (run
    # 51252988619, 2026-12-23).
    # THE ABSTENTION RATCHET. A subject that abstains is a fact about the box, and a fact about the box is not a verdict
    # about the tree - but an abstention nobody declared is how a subject goes blind on every box forever, so it reds and
    # says which line to write. A declaration whose subject now flips is the other half: the box gained the tool and the
    # debt is paid, so the line has to go.
    # A DECLARATION IS JUDGED AGAINST THE POPULATION THIS PASS WALKED, NEVER AGAINST A FILTER. `--only` and `--kind`
    # narrow what is measured; they do not make every other declaration stale, and reading it that way redded
    # pty_vline_selftest.sh the first time this ratchet was asked to walk one subject on its own. A declaration whose
    # subject has left the tree is caught by the enumeration above, which counts the harnesses and reports the gap, so
    # nothing here is lost by scoping to the population.
    # AND A SLICE CANNOT SAY A DECLARATION IS STALE. Run 51912273548's host-checks job redded with
    # "STALE-ABSTENTION pty_vline_selftest.sh ... it is not on the tree" while the file was on the tree and still
    # abstaining - the walk there was one SHARD of eight, so every declaration whose subject sat in another slice
    # looked stale. The same shape as the --only bug, one layer out: a pass may only judge the declarations it walked,
    # and "did not abstain" is a fact about a subject only when the subject was walked at all.
    population = {os.path.basename(p) for _k, p in walk}
    whole = len(walk) == len(subs) and not filtered
    abs_named, abs_stale, abs_new = abstention_split([n for n, _w in abstained],
                                                    {n for n in ABSTENTIONS if n in population})
    if not whole:
        # A SLICE IS NOT THE TREE. It judges the abstentions it saw and says nothing about the rest.
        abs_stale = []
    for n, w in abstained:
        if n in abs_named:
            print('  declared %-34s abstained, declared here: %s' % (n, w))
    for n, w in abstained:
        if n in abs_new:
            bad += 1
            print('  NEW-ABSTENTION %-28s could not measure here (%s) and is in no declaration; add it to ABSTENTIONS '
                  'with the tool it needs, or make the subject run without it' % (n, w))
    for n in abs_stale:
        bad += 1
        print('  STALE-ABSTENTION %-28s is declared in ABSTENTIONS and did not abstain; it %s - delete the entry'
              % (n, 'flipped' if n in flipped_names else 'is not on the tree'))
    WALK_STATE['done'] = True
    if unbroken:
        print('mutation harness: %d subject(s), %d flipped, %d could not be made to fail: %s'
              % (len(subs), len(flipped_names), len(unbroken),
                 '; '.join('%s (%s)' % (n, (why_of.get(n) or 'no reason recorded').split(':')[0])
                           for n in unbroken)))
    else:
        print('mutation harness: %d subject(s), %d flipped, %d could not be made to fail'
              % (len(subs), len(flipped_names), len(unbroken)))
    if abstained:
        # A COUNT WITHOUT ITS POPULATION IS THE DEFECT THIS SUITE KEEPS FINDING, so the names and the reason each one
        # gave travel with the number. These are not passes: nothing about the tree was measured for them on this box.
        print('mutation harness: %d NOT MEASURED HERE (abstained, named): %s'
              % (len(abstained), '; '.join('%s (%s)' % (n, w) for n, w in abstained)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
