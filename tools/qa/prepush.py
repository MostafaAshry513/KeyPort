#!/usr/bin/env python3
"""Run the host's own check set locally, before a push - derived from host_all, never listed by hand.

WHY THIS EXISTS
  On 2026-12-12 a push went out with a pre-push pass that I had assembled by hand, and the host found two reds it did
  not contain: doc_citations and the helper operator. Nothing was wrong with either check. The set I ran was simply
  smaller than the set the host runs, and it was smaller because I had named its members myself and had not noticed two
  had been added since. The next time a check is added on a busy night the same thing happens, so the fix is not a
  longer list - it is no list at all.

WHAT IT DOES
  It imports host_all and runs ITS registry, in ITS order, by calling ITS main. There is no second copy of the checks to
  drift, and a check added to host_all is in the pre-push pass the moment it is added.
  Before running, it refuses if the set it is about to run is smaller than the registry: a subject missing from the
  derived list is named and reds, because a pre-push pass that silently skips a check is the defect this file exists to
  prevent, one level up.

RESUMABLE IN EVERY MODE, AND THAT IS A CLAIM ABOUT THE RECORD, NOT ABOUT THE HANDLER
  A pass killed at the wall prints INCOMPLETE and leaves a record of the subjects it already proved green; the next call
  skips those and continues. That is true of a plain `prepush.py`, of `--summary`, of `--push` and of `--from`: they are
  one pass with one record (in ~/.cache, outside the tree, keyed to this exact tree and this exact pass), and a plain run
  is not a second, unrecorded way to measure the same set. The record is written after each green subject, not by the
  handler - the handler's job is to stop the subject that was running so its own traps can put back anything a mutation
  changed, and to say INCOMPLETE rather than exit like a verdict. A SIGKILL still loses the subject that was running and
  nothing else, which is what "resumes where it stopped" means here.

PROVED
  --self-test asserts the derived set equals the registry, that nothing is reported missing when nothing is dropped, and
  that a dropped subject is named rather than skipped. The third case is the one that can go red on the bug: it drops a
  real subject and requires the guard to name it.
"""
import glob
import os
import socket
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import host_all

PY = sys.executable or 'python3'


BASE_REF = os.environ.get('KP_PREPUSH_BASE', 'main')
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def _git_run(*args):
    """(rc, out, err) for one git command in this tree. Named apart from _git below, which is a text helper: the second
    definition of a name wins at import, so a helper that shadows it is a crash at the first call rather than a red."""
    p = subprocess.run(['git', '-C', ROOT] + list(args), capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def fetch_base():
    """Fetch the base ref this pass judges against and say which sha that is - or refuse to report a verdict at all.

    A PASS THAT JUDGES A BASE OLDER THAN THE BRANCH APPROVES A TREE IT NEVER LOOKED AT, and it looks exactly like a
    correct pass: same subjects, same green, same silence. On 2026-12-22 this pass printed 140 subjects and 0 red for a
    branch based on a commit main had already moved past, because the range checks read origin/main..HEAD and a push by
    URL never updates origin/main. git rejected the push as non-fast-forward; the gate had approved a tree it had not
    judged, and nothing in its output said which base it had used.

    SO IT ASKS THE REMOTE, EVERY TIME, AND NAMES THE ANSWER. The ref is fetched before any range is computed, and the
    base sha and the range are printed, so a reader of a green run can see which tree was compared to which.

    A FETCH THAT FAILS IS A REFUSAL, NOT A FALLBACK. Without the remote's answer the base is unknown, and an unknown base
    is the same defect in a different coat: a verdict about a tree nobody identified.
    """
    frc, fout, ferr = _git_run('fetch', '--quiet', '--no-tags', 'origin',
                               '+refs/heads/%s:refs/remotes/origin/%s' % (BASE_REF, BASE_REF))
    if frc != 0:
        why = (ferr or fout).strip().splitlines()
        print('prepush: REFUSED - the base ref origin/%s could not be fetched from origin: %s'
              % (BASE_REF, why[0] if why else 'git said nothing'))
        print('prepush: no verdict is reported here: a pass against a base it could not read is a pass that approved a '
              'tree it never looked at')
        return 1
    brc, bout, _berr = _git_run('rev-parse', 'refs/remotes/origin/%s' % BASE_REF)
    if brc != 0:
        print('prepush: REFUSED - origin/%s could not be resolved after the fetch' % BASE_REF)
        return 1
    sha = bout.strip()
    crc, cout, _cerr = _git_run('rev-list', '--count', '%s..HEAD' % sha)
    _hrc, hout, _herr = _git_run('rev-parse', '--short', 'HEAD')
    print('prepush: base origin/%s at %s (fetched), range %s..%s = %s commit(s)'
          % (BASE_REF, sha, sha[:8], hout.strip(), cout.strip() if crc == 0 else '?'))
    return 0


def registry():
    return [c[0] for c in host_all.CHECKS]


def derived(drop=None):
    """The subjects this run would execute: the registry, minus an explicit drop that only the self-test uses."""
    names = registry()
    if drop:
        names = [n for n in names if n != drop]
    return names


def missing(drop=None):
    """Subjects in the registry that this run would not execute. Empty is the only acceptable answer.

    THE SIZE COMPARISON IS THE GUARD, not a shortcut: the derived list is always a subset of the registry, so equal
    sizes mean the two sets are the same set and nothing was skipped. It is written as a comparison on purpose - it is
    the branch a mutation can invert, and inverting it makes this function answer "nothing missing" for a run that
    dropped a subject, which is the exact failure the guard exists to catch.
    """
    reg = registry()
    d = derived(drop)
    if len(reg) == len(d):
        return []
    return [n for n in reg if n not in d]


# THREE OUTCOMES, BECAUSE TWO CANNOT BE TOLD APART. A pass that ends because a subject failed and a pass that ends
# because the wall killed it both used to exit non-zero, so "push refused" said nothing about the tree. The outcomes are
# PASS (0), RED (1) and INCOMPLETE (3): RED names the subject and is a verdict about the tree, INCOMPLETE says how many
# subjects were recorded and that the next attempt resumes, and it never reads like a failure.
STATE = {'tree': '', 'total': 0, 'done': 0, 'red': [], 'current': '', 'index': 0, 'started': 0.0}


def _incomplete(signum, frame):
    """The wall arrived before the pass finished. Say which, and say it is not a verdict.

    THE SUBJECT IS TOLD, NOT LEFT RUNNING. This handler used to unwind straight to SystemExit, which left the check it
    was waiting on running with no handle on it; the sandbox then killed the whole tree with SIGKILL and no trap in that
    child ran, so a mutation the harness had applied stayed in the real file and the next pass refused the tree. Telling
    the child first gives mutation_harness the SIGTERM its own restore is written for.
    """
    # THE SENTENCE GOES TO THE REAL STDOUT, NOT THE SUBJECT'S BUFFER. summary() wraps each subject in a redirect_stdout, so
    # a wall that lands while one is running used to write INCOMPLETE into that buffer - which is then thrown away - and the
    # killed pass said nothing at all, which is the same defect as having no handler. Measured on 2026-12-21: a plain pass
    # killed at 35s recorded 36 subjects and printed no INCOMPLETE line, because the kill landed inside a subject.
    out = sys.__stdout__ or sys.stdout
    try:
        import host_all
        stopped = host_all.terminate_live_child()
    except Exception:
        stopped = False
    if stopped:
        print('\nprepush: the subject that was running was told to stop before this pass ended, so anything it had '
              'changed in the tree could be put back by its own traps rather than killed with the pass', flush=True, file=out)
    done, total = STATE['done'], STATE['total']
    print('\nprepush: INCOMPLETE - the pass did not finish: %d of %d subject(s) recorded at tree %s, %d remaining. '
          'This is NOT a verdict about the tree: no subject has failed, the pass simply ran out of wall. Run it again '
          'and it resumes where this one stopped.' % (done, total, STATE['tree'], max(0, total - done)), flush=True, file=out)
    if STATE.get('current'):
        print('prepush: stopped inside subject %d of %d, "%s", which had been running %ds when the call ended - a slow subject, '
              'not a wedge, if that number is under its known wall; run it again and it is recorded once it finishes inside a call.'
              % (STATE['index'], total, STATE['current'], int(time.time() - STATE['started'])), flush=True, file=out)
    raise SystemExit(3)


# A RESUMED PASS IS A RECORDED PASS, AND THE RECORD IS THE TREE'S. The pass is four to five minutes and a single command
# in the sandbox that runs it is capped at about two, so without this the refusal can never be satisfied and nothing can be
# pushed at all. The terms that make a cache here safe rather than a way past a red:
#
#  - KEYED TO THE WHOLE TREE AND INVALIDATED WHOLESALE. The key is the tree hash of the working tree (git stash create,
#    which writes a tree object without touching the working tree, or HEAD when the tree is clean) plus a hash of this
#    pass's own identity: the registry's labels and this file's bytes. One file changed, or one check added, and the whole
#    record is void - partial invalidation is how a cache starts lying.
#  - STORED OUTSIDE THE TREE. A record inside the repo would change the tree hash it is keyed to and invalidate itself
#    every run, which looks like it works and does nothing.
#  - A SKIP NEVER READS AS A PASS. The summary always prints how many ran and how many were skipped, and at which tree.
#  - ONLY GREEN SUBJECTS ARE RECORDED, and a record naming a subject the registry no longer holds is ignored.
RECORD = os.path.join(os.path.expanduser('~'), '.cache', 'keyport-prepush-record.json')
# THE CARRIED REDS LIVE IN THE TREE, NOT IN A CACHE, because they are a claim about this tree that a reader has to be able
# to see and diff. See the file's own header for the rule.
CARRIED = os.path.join('tools', 'qa', 'prepush_carried.txt')


def load_carried():
    """subject -> [reason tokens]. ONE LINE PER (SUBJECT, TOKEN) PAIR.

    A subject that fails on two independent messages gets two lines and must show BOTH reasons before it is carried: a
    single token standing for two defects would carry it while hiding half the reason, which is the shape this list
    exists to prevent. A missing file carries nothing, which is the safe direction: no carries, no leniency.
    """
    out = {}
    try:
        with open(CARRIED, errors='ignore') as fh:
            for line in fh:
                if line.startswith('#') or not line.strip():
                    continue
                parts = line.rstrip('\n').split('\t')
                # TWO FORMS: "subject<TAB>token" (the original) and "subject<TAB>numbers<TAB>token". The token is the
                # last field either way, because the token is what this reader is for; the numbers are read by the
                # check itself, which is the only place that knows what it counted.
                if len(parts) >= 2 and parts[0].strip() and parts[-1].strip():
                    out.setdefault(parts[0].strip(), []).append(parts[-1].strip())
    except OSError:
        pass
    return out


def head_message():
    r = subprocess.run(['git', 'log', '-1', '--format=%B'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       universal_newlines=True)
    return r.stdout


def commit_message(rev):
    r = subprocess.run(['git', 'log', '-1', '--format=%B', rev], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       universal_newlines=True)
    return r.stdout


def carried_file_in_range():
    """The commit in the range being pushed that touches the carried list, or ''. Its own commit, or nothing."""
    rng = os.environ.get('KP_PUSHED_RANGE', '')
    if not rng:
        return ''
    r = subprocess.run(['git', 'log', '--format=%h', rng, '--', CARRIED], stdout=subprocess.PIPE,
                       stderr=subprocess.DEVNULL, universal_newlines=True)
    return r.stdout.strip().splitlines()[0] if r.stdout.strip() else ''



def _git(root, *args):
    import subprocess
    try:
        return subprocess.check_output(['git', '-C', root] + list(args), text=True,
                                       stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ''


# ONE SUBJECT CANNOT BE MEASURED HERE, AND IT IS NAMED RATHER THAN DROPPED. The sabotage walk runs every self-test in
# sabotage mode and takes about five minutes - longer than the command wall that runs this pass - so it can never finish
# here, and while it is in the set the pass can never complete either, which means no push can ever be satisfied. It is not
# dropped: it is excluded by name with the reason, it is counted in the summary as NOT MEASURED HERE, and the gate's
# self-tests-can-fail job runs it. A stale entry - a name the registry no longer holds - is a red, so this list cannot
# outlive its subjects.
# THE SWEEP'S DECISION IS A FUNCTION SO IT CAN BE A CASE. It removes directories, so a wrong answer deletes a live
# pass's temp dir and the next mktemp in that pass fails - which is how this defect reached a real prepush. A decision
# that deletes files and cannot be tested is a decision nobody can be wrong about in public.
STALE_AFTER_SECONDS = 1800


def tmp_dir_is_live(d, live_pids=None):
    """True when the pass that owns this prepush-* directory is still running.

    A directory names its owner in a `pid` file. No pid file, an unreadable one, or a pid that is gone all mean the pass
    is not alive. `live_pids` is injectable so the self-test can drive the answer without a second process.
    """
    try:
        with open(os.path.join(d, 'pid'), encoding='utf-8') as fh:
            pid = int(fh.read().strip())
    except (OSError, ValueError):
        return False
    if live_pids is not None:
        return pid in live_pids
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def should_remove_tmp_dir(d, now, live_pids=None, age_floor=STALE_AFTER_SECONDS):
    """True only when the directory is old enough AND its owning pass is not alive.

    Two conditions because they answer different questions: the age floor says no pass can still be using it, the
    liveness check says its pass is not running right now. Removing on age alone deletes a concurrent pass's directory;
    removing on liveness alone deletes a directory whose pid file was never written.
    """
    try:
        age = now - os.path.getmtime(d)
    except OSError:
        return False
    return age > age_floor and not tmp_dir_is_live(d, live_pids)


UNMEASURABLE_HERE = {
    # MEASURED ON 2026-12-20, AND IT IS THE SAME FIXED POINT AS THE ONE BELOW: host_all's "row self-tests that need no
    # device" took 92.6s in the pass that pushed 11609436, which is the whole wall this pass runs in. With it in the set,
    # every attempt ended INCOMPLETE at it and the pass could not finish at any wall - a subject that costs the wall can
    # never be RECORDED, so it is re-run and re-killed forever. The gate's host job runs it, in full, with no wall.
    'row self-tests that need no device': 'measured at 92.6s in the pass that pushed 11609436 - longer than the command wall '
                                          'that runs this pass; the gate host job runs it',
    # ONE ENTRY FOR THE WHOLE FAMILY: host_all cuts this walk into CASE_SHARDS subjects and the skip below matches the
    # '(shard k of n)' suffix, so the count can change without this line going stale.
    'every self-test can fail': 'the sabotage walk takes about five minutes, longer than the command wall that runs this '
                                'pass; the gate host job runs it in slices',
    # THE SUBJECT THAT USED TO SIT HERE IS GONE, and its absence is the improvement: 'every gate member has passed once
    # on its own' needed GITHUB_REPOSITORY and a token because it read each entry's cited run over the network, so it was
    # named here as unmeasurable on a push box. The entry check now reads a committed cache bound to run ids and fetch
    # shas, so it runs here as 'entry check cached' in about two seconds - measured, not excluded. The name is gone from
    # this list rather than kept as a harmless leftover: an exclusion that excludes nothing is a stale allowance, and this
    # pass reds on exactly that.
    # MEASURED, NOT GUESSED, AND THE SECOND MEMBER OF THE SAME CLASS. host_all runs this subject as mutation_harness.py
    # --self-test and then --helper over 89 subjects, and it took 99s at ee370860 on 2026-12-16 - the whole wall that runs
    # this pass. A subject that costs the wall can never be RECORDED, and that is a fixed point rather than a slow run: the
    # pass skips the greens, starts this one with whatever window is left, the wall lands inside it, and the next attempt
    # does the same thing. That is what stopped every push on 16 December, and the resume record was blamed for it. It is
    # named here rather than dropped, it is counted in the summary as NOT MEASURED HERE, and the gate's host job runs it.
    # THE WALK ITSELF IS SHARDED NOW and measured here in four slices of 13s, 7s, 2s and 11s; what stays out is the two
    # subjects that cost more than a slice may, measured at 57.4s and 10.1s on 0a5c5a47. One 68s subject has the same
    # shape as the 99s walk had - it can start with less window than it needs - so it is named, counted, and run by the
    # gate's host job, and the other 88 subjects are measured on every push.
    'the slow helpers can be broken': 'pty_vline_selftest.sh and fresh_certified_selftest.sh cost 57.4s and 10.1s of the '
                                      'walk, 68s together against the wall that runs this pass; the other 88 subjects run '
                                      'here in four shards, and the gate host job runs these two',
}

# A SUBJECT NEAR THE WALL IS A FUTURE WEDGE, so the pass measures each one and says which are close. This is the number
# the wall that runs the pass is documented at, minus headroom: a subject at or above it can still pass here, and it can
# also be the one that never gets recorded on a slower machine.
#
# MEASURED, NOT GUESSED, ON 2026-12-22, because "baseline writes" was reported at 68.7s against this figure and the
# first instinct was to raise it to 90. The subject's own cost was measured instead:
#   five trees, idle - 7a66b040 13.7s, 081ca787 12.5s, 064c799e 12.3s, 82e7028d 11.9s, and the slowest of the four
#     re-measured on its own tree three times: 12.29s, 12.06s, 12.16s. Spread across trees 1.8s, run to run 0.2s.
#   the same subject under contention - two copies at once: 24.5s and 24.7s, so the wall cost roughly doubles per
#     competing copy, and 68.7s is about what four or five of them make it.
# So 60 is 4.4x the slowest idle measurement and it is NOT too low: a NEAR THE WALL line at 68.7s is a report about the
# box's load, not about the subject, and raising this figure to silence one would hide the contention that produced it
# and need raising again at the next busy afternoon. If a subject is near this wall in an idle pass, that is the case
# this number exists for.
NEAR_WALL_SECONDS = 60.0

# THE WALL IS THE RUNNER'S, NOT THIS FILE'S, AND A PASS THAT CANNOT FINISH RECORDS NOTHING. Growing the wall does not
# remove the fixed point - any subject at or over whatever the wall is can never be recorded, and the next slow subject
# takes its place - so the pass resumes PAST the subject it cannot record instead: a subject whose measured cost cannot
# fit in the wall that is left is named, counted, and skipped, and everything after it is still measured and recorded.
#
# THE WALL IS READ FROM THE ENVIRONMENT AND NEVER GUESSED. With no KP_PREPUSH_WALL set the guard is off and the pass
# behaves exactly as before, because skipping a subject on a guessed budget is the permissive direction: it would report a
# pass over a subject it never tried. The runner that knows its own timeout exports it.
WALL_SECONDS = float(os.environ.get('KP_PREPUSH_WALL', '0') or 0)


# TWO PASSES ON ONE BOX INVALIDATE EACH OTHER'S TIMING SUBJECTS, AND THAT IS A RED ABOUT THE MACHINE, NOT THE TREE. On
# 2026-12-17 a push redded "emit cost ratchet" (index emission 4.65s against an accepted 1.43s) and "debug row selftest" (a
# route-on MISMATCH) because a second pass was running in the background; both passed in isolation on the same tree minutes
# later, at 2.20s and with all three states correct. The mirror of a false green is a false red, and nobody should have to
# remember the lesson, so a second pass refuses to start while one is live and names the live one.
#
# THE LOCK LIVES HERE AND NOT IN push.sh, because the collision that caused it was a direct `prepush.py --summary` run in a
# second shell: a guard in the wrapper would have watched the wrong door. Every path into the pass comes through main().
LOCK_EXIT = 4


def _lock_path():
    r = subprocess.run(['git', 'rev-parse', '--git-dir'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       universal_newlines=True)
    d = r.stdout.strip() or '.git'
    return os.path.join(d, 'prepush.lock')


def _process_alive(pid):
    """True when the pid is a LIVE process - a zombie answers os.kill(pid, 0) with success, which is not the question.

    THE DEFECT THIS EXISTS FOR: a pass killed mid-run left .git/prepush.lock naming a pid that had died but not been
    reaped. os.kill(pid, 0) succeeds for a zombie - the process still exists until its parent collects it - so the check
    read "another offline pass is live" and refused every later push, for ever, until someone deleted the file by hand
    (four times tonight). The state is what decides, not the existence: /proc/<pid>/stat field 3, where Z is a zombie and
    X a dead task. Where there is no procfs the existence test is all there is, and it says so by being the fallback.
    """
    try:
        with open('/proc/%d/stat' % pid, errors='replace') as fh:
            data = fh.read()
    except OSError:
        try:
            os.kill(pid, 0)
            return True
        except OSError:
            return False
    # the comm field can hold spaces and parentheses, so the state is read after the LAST ')'
    try:
        state = data[data.rindex(')') + 2]
    except (ValueError, IndexError):
        return True
    return state not in ('Z', 'X')


def _age_of(started):
    """How long ago the record's start stamp was, in words, or None when the stamp cannot be read.

    WHY THE AGE AND NOT JUST THE STAMP. A refusal that says "pid 146297 started 12:02" makes the reader subtract two
    timestamps to decide whether to wait or to go kill something; "47 minutes" answers that in the sentence. It is a
    description of the state, not a decision: nothing here clears or refuses on age, because two passes in one clone is
    worse than a stall and the human reading the number can tell the difference.
    """
    try:
        when = time.mktime(time.strptime(started, '%Y-%m-%dT%H:%M:%S%z'))
    except (ValueError, OverflowError, TypeError):
        return None
    secs = time.time() - when
    if secs < 0:
        return None
    mins = int(secs // 60)
    if mins < 1:
        return 'less than a minute'
    if mins < 90:
        return '%d minute%s' % (mins, '' if mins == 1 else 's')
    hours = mins // 60
    return '%d hour%s %d minute%s' % (hours, '' if hours == 1 else 's', mins % 60, '' if mins % 60 == 1 else 's')


def acquire_pass_lock():
    """Take the pass lock, or refuse naming the live pass. Returns the path held, or None when it could not be taken."""
    path = _lock_path()
    if os.path.exists(path):
        pid = started = host = ''
        try:
            with open(path) as fh:
                parts = fh.read().split()
            pid = parts[0] if parts else ''
            started = parts[1] if len(parts) > 1 else ''
            host = parts[2] if len(parts) > 2 else ''
        except OSError:
            pass
        alive = False
        if pid.isdigit():
            alive = _process_alive(int(pid))
        age = _age_of(started)
        if alive:
            print('prepush: REFUSED - another offline pass is live in this clone: pid %s started %s%s on %s.'
                  % (pid, started or 'unknown', ' (%s ago)' % age if age else '', host or 'unknown'),
                  file=sys.stderr)
            if host and host != socket.gethostname():
                # SAID, NOT ACTED ON. A record from another machine is one nobody on this box can account for, and that
                # is worth saying; refusing or clearing on it would be a decision with a failure mode this host cannot
                # test, so the message carries the fact and the behaviour does not change.
                print('prepush: that record names host %s, which is not this machine (%s), so nobody here can account '
                      'for it.' % (host, socket.gethostname()), file=sys.stderr)
            print('prepush: a second pass would measure this box under load and red subjects that are green in isolation, '
                  'so it does not start. Wait for pid %s, or stop it if it is yours (kill %s), then run again. Nothing was '
                  'measured and nothing failed.' % (pid, pid), file=sys.stderr)
            return None
        print('prepush: clearing a stale pass record left by pid %s (that process is not running; it started %s%s)'
              % (pid or '?', started or 'at an unknown time', ', %s ago' % age if age else ''),
              file=sys.stderr)
    with open(path, 'w') as fh:
        fh.write('%d %s %s\n' % (os.getpid(), time.strftime('%Y-%m-%dT%H:%M:%S%z'), socket.gethostname()))
    return path


def release_pass_lock(path):
    try:
        if path and os.path.exists(path):
            os.unlink(path)
    except OSError:
        pass
# A subject that ends one second before the wall is a subject whose output was never printed, so the last seconds of the
# wall are not spent on it.
WALL_RESERVE_SECONDS = 5.0


def estimate_cost(name, recorded, measured):
    """What this subject is likely to cost: its own recorded seconds, else the median measured in this run, else the
    near-wall figure. The estimate only decides whether there is room to START it, and a subject that is started with
    room and then overruns is the runner's wall, not this guess."""
    if name in recorded:
        return recorded[name]
    if measured:
        vals = sorted(measured.values())
        return vals[len(vals) // 2]
    return NEAR_WALL_SECONDS


def wall_skip(remaining, cost, reserve=WALL_RESERVE_SECONDS):
    """True when a subject that costs `cost` seconds cannot be recorded inside `remaining` seconds of wall.

    No wall known -> never skip. A pass that skipped on a guess would say less than it claims, which is the defect this
    file exists to prevent one level up.
    """
    if not remaining or remaining <= 0:
        return False
    return cost + reserve > remaining


def clear_harness_debris(root=None):
    """Remove the operator copies an interrupted mutation run left behind, BEFORE the tree id is computed.

    THE WEDGE THIS AVOIDS. The harness cleans its own copies at entry, which is inside the pass; the tree id is computed
    before the pass; so a killed pass left debris that the NEXT pass keyed on, and every pass after that started at
    subject 1 against a tree id nothing would ever reproduce. A refusal alone would have made that permanent, because the
    thing that clears the debris lives behind the pass the refusal stops. So prepush clears what it can PROVE is debris -
    a file named exactly as the operator generates them - and prints every path it removed rather than doing it quietly.
    A file that merely carries the prefix somewhere in its name is not provable and is not touched: it is reported with
    the command that would clear it.
    """
    import mutation_harness
    root = root or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    gone = mutation_harness.clean_leftovers(os.path.join(root, 'tools', 'qa'))
    unprovable = []
    for line in _git(root, 'status', '--porcelain', '-uall').splitlines():
        if not line.startswith('?? '):
            continue
        parts = line.split(maxsplit=1)
        rel = parts[1].strip() if len(parts) > 1 else ''
        base = os.path.basename(rel)
        if (not base.startswith(mutation_harness.OPERATOR_COPY_PREFIXES)
                and any(pre in base for pre in mutation_harness.OPERATOR_COPY_PREFIXES)):
            unprovable.append(rel)
    return gone, unprovable


def mutated_harness_targets(root=None):
    """Files the mutation harness mutates IN PLACE that differ from HEAD - what a killed pass leaves behind.

    THE TRAP CANNOT COVER A KILL. mutation_harness installs traps that restore every in-flight target, and a SIGTERM lets
    them run; the wall that kills a pass here sends SIGKILL, and no handler runs for that. So a killed pass leaves the REAL
    file carrying a deliberate mutation - not an extra copy, the file itself - and the next pass keys on it, which is why
    the record could never resume: measured at 16:19, `M tools/qa/lib/anr_stall_cell.inc.sh` and tree
    27c84854...-b730570464ef after a pass killed at 100 seconds.

    It is NOT restored here. The same path is a file a person may be editing on purpose, and a tool that silently reverts
    someone's work is worse than the mess it cleans. The declaration in helper_targets.py is what makes the finding
    provable, and the command in the refusal is what makes it actionable.
    """
    import helper_targets
    root = root or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    targets = {'tools/qa/' + v[0] for v in helper_targets.TARGETS.values()}
    out = []
    for line in _git(root, 'status', '--porcelain', '-uall').splitlines():
        if line.startswith('?? '):
            continue
        # A PORCELAIN LINE IS "XY path", and X is not always a space: ` M path` and `M  path` both mean the worktree copy
        # differs. Slicing at a fixed offset read " M path" as " path", so the match against the declared targets silently
        # missed the very case this exists for - measured: the refusal did not fire on a mutated lib/anr_stall_cell.inc.sh.
        parts = line.split(maxsplit=1)
        rel = parts[1].strip() if len(parts) > 1 else ''
        if rel in targets:
            out.append(rel)
    return sorted(set(out))


def tree_id(root=None):
    """The whole working tree as one id: tracked changes AND untracked files, nothing written.

    `git stash create` SEES TRACKED MODIFICATIONS ONLY. An untracked file is not in the tree it writes, and today's work
    has produced untracked fixtures - a new check is untracked until it is added - so keying on the stash alone would let
    the record skip a subject whose script arrived as an untracked file. That is the hole that turns this cache into a way
    past a red tree. So the id is the stash tree (or HEAD when nothing tracked changed) plus a hash of the porcelain
    listing and the bytes of every untracked file: an untracked file appearing, changing or vanishing changes the id.
    The result is checkable by a person - the first 40 characters are a real object in this repo, either HEAD or the tree
    `git stash create` writes - which is why the skip line prints it whole rather than truncated.
    """
    import hashlib
    root = root or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    # THE TREE OBJECT, NOT THE STASH COMMIT. `git stash create` writes a COMMIT, and a commit carries the time it was
    # made - so two calls on identical content return two different ids and this function answered "the tree changed"
    # about a tree that had not moved. That is the check failing in the direction that matters: it reds a pass that ran
    # on one tree, and it does so exactly when the working tree has an uncommitted tracked change, which is the state a
    # push is in before it lands. Resolving the commit to its tree makes the id content-addressed, which is what the
    # docstring already promised ("a real object in this repo"): same bytes, same id, whatever the clock says.
    stash = _git(root, 'stash', 'create')
    base = (_git(root, 'rev-parse', stash + '^{tree}') if stash else '') or _git(root, 'rev-parse', 'HEAD^{tree}')
    listing = _git(root, 'status', '--porcelain', '-uall')
    h = hashlib.sha256()
    h.update(listing.encode('utf-8'))
    for line in listing.splitlines():
        if line.startswith('?? '):
            rel = line[3:].strip()
            try:
                h.update(open(os.path.join(root, rel), 'rb').read())
            except OSError:
                h.update(b'<unreadable>')
    return '%s-%s' % (base, h.hexdigest()[:12])


def pass_id():
    """This pass's own identity: the registry it will run and the bytes that run it."""
    import hashlib
    h = hashlib.sha256()
    for label in registry():
        h.update(label.encode('utf-8') + b'\n')
    h.update(open(os.path.abspath(__file__), 'rb').read())
    return h.hexdigest()


def load_record(path=None, tree=None, pid=None):
    """The subjects recorded green at exactly this tree and this pass, or {} when the record does not apply."""
    import json
    path = path or RECORD
    tree = tree if tree is not None else tree_id()
    pid = pid if pid is not None else pass_id()
    try:
        rec = json.load(open(path, encoding='utf-8'))
    except Exception:
        return {}
    if rec.get('tree') != tree or rec.get('pass') != pid:
        return {}
    known = set(registry())
    return {k: v for k, v in (rec.get('green') or {}).items() if k in known}


def load_elapsed(path=None, tree=None, pid=None):
    """Seconds each recorded subject took, under the same tree and pass as the green set, or {}. Same keys as
    load_record, because a duration that does not belong to this tree and this pass is not a measurement of it."""
    import json
    path = path or RECORD
    tree = tree if tree is not None else tree_id()
    pid = pid if pid is not None else pass_id()
    try:
        rec = json.load(open(path, encoding='utf-8'))
    except Exception:
        return {}
    if rec.get('tree') != tree or rec.get('pass') != pid:
        return {}
    known = set(registry())
    out = {}
    for k, v in (rec.get('elapsed') or {}).items():
        if k in known:
            try:
                out[k] = float(v)
            except (TypeError, ValueError):
                continue
    return out


def load_reds(path=None, tree=None, pid=None):
    """The subjects recorded RED at exactly this tree and this pass, name -> the line the pass saw, or {}. Same two keys
    as the green set and the durations: a red that does not belong to this tree and this pass describes another tree."""
    import json
    path = path or RECORD
    tree = tree if tree is not None else tree_id()
    pid = pid if pid is not None else pass_id()
    try:
        rec = json.load(open(path, encoding='utf-8'))
    except Exception:
        return {}
    if rec.get('tree') != tree or rec.get('pass') != pid:
        return {}
    known = set(registry())
    return {k: str(v) for k, v in (rec.get('red') or {}).items() if k in known}


def first_reason(text):
    """The one line of a red subject's output a record keeps, or 'no output' when it printed nothing.

    A RECORDED RED IS A NOTE, NOT A VERDICT. The pass re-runs it; the line is here so a reader of the record - and the
    line that says what was carried - does not have to run 240 subjects to learn which one was failing and why.
    """
    for line in (text or '').splitlines():
        line = line.strip()
        if line:
            return line[:200]
    return 'no output'


SABOTAGE = os.environ.get('KP_PREPUSH_SABOTAGE') == '1'


def tree_moved_policy():
    """'keep' or 'discard' - what a pass does with its record when the tree it measured moved under it.

    KEEP IS THE ANSWER AND DISCARD WAS THE OLD ONE. The record is keyed to the tree the pass STARTED on, so a record
    written at tree A can never be carried at tree B: the next pass compares against the tree it starts on and refuses it
    by name. Discarding added nothing but the loss - and it fired on every red, because a subject that leaves a fixture or
    touches a library changes the tree id. That is the loop this function ends: ONE RED MEASURED ALL 240 SUBJECTS AGAIN.
    KP_PREPUSH_SABOTAGE=1 returns the old answer so the self-test can show its case going red.
    """
    return 'discard' if SABOTAGE else 'keep'


def save_record(green, path=None, tree=None, pid=None, elapsed=None, reds=None):
    """Write the green set for this tree and pass. Never called with a subject that did not run green here.

    `reds` IS THE SUBJECTS THAT RAN AND FAILED HERE, name -> the one line of their output a record keeps. It is written
    because a record that holds only greens throws away the one fact the next pass needs: which subject was failing. The
    red is NOT carried - the next pass re-runs it, because a red is the thing that has to be seen again - so this is a
    note beside the greens, and the pass says how many of each it carried.

    `elapsed` is how long each of those subjects took, when the caller measured it. It is recorded because the pass's own
    failure mode is a subject whose cost approaches the wall, and a number that is never written down cannot show the next
    one approaching.
    """
    import json
    path = path or RECORD
    unknown = [k for k in green if k not in registry()]
    if unknown:
        raise ValueError('refusing to record a subject the registry does not hold: %s' % ', '.join(sorted(unknown)))
    unknown_red = [k for k in (reds or {}) if k not in registry()]
    if unknown_red:
        raise ValueError('refusing to record a red subject the registry does not hold: %s'
                         % ', '.join(sorted(unknown_red)))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    rec = {'tree': tree if tree is not None else tree_id(),
           'pass': pid if pid is not None else pass_id(),
           'green': dict(green)}
    if elapsed:
        rec['elapsed'] = {k: round(float(v), 1) for k, v in elapsed.items() if k in green}
    if reds:
        rec['red'] = {k: str(v)[:200] for k, v in reds.items() if k not in green}
    tmp = path + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(rec, f, indent=1, sort_keys=True)
    os.replace(tmp, path)
    return path


def near_wall(elapsed):
    """The NEAR THE WALL sentence for a pass's measured subjects, or '' when none is at or over the figure.

    IT NAMES THE SUBJECT AND BOTH NUMBERS. "A subject is near its wall" without them is noise by construction: a reader
    cannot tell which subject, how close, or against what figure, and the one who can act on it has to re-run the pass to
    find out. And EVERY measured subject is checked, not only the three slowest printed above - a subject at the wall
    that happened to be fourth slowest is the same finding, and leaving it out would be the summary deciding what
    counted.
    """
    near = sorted(((v, k) for k, v in elapsed.items() if v >= NEAR_WALL_SECONDS), reverse=True)
    if not near:
        return ''
    return ('prepush: NEAR THE WALL - %s, measured here against the %.0fs near-wall figure (idle cost on this tree is '
            'about 12-14s; a figure this high says the box was busy, not that the subject is slow - if it recurs on an '
            'idle pass, the subject cannot be recorded inside the wall that runs this pass and belongs in '
            'UNMEASURABLE_HERE with its measurement).'
            % (', '.join('%s measured %.1fs' % (k, v) for v, k in near), NEAR_WALL_SECONDS))


def self_test():
    reg = registry()
    cases = [
        (len(derived()) == len(reg) and len(reg) > 0,
         'the derived set is the whole registry (%d subject(s))' % len(reg)),
        (missing() == [], 'nothing is reported missing when nothing is dropped'),
        (missing(reg[0]) == [reg[0]],
         'a dropped subject is named, not silently skipped (%r)' % (reg[0],)),
        (derived() == reg, 'the order is the registry order, so a red points where the host would point'),
    ]
    # THE PASS LOCK, IN BOTH DIRECTIONS: a live pass refuses a second one, and a dead one is cleared rather than wedging the
    # next push forever. A lock nobody can see go red is the same defect class as a check nobody can see go red.
    lock = _lock_path()
    was = os.path.exists(lock)
    saved = open(lock).read() if was else None
    # A LOCK THAT WAS ALREADY THERE HAS TO COME BACK, AND THE CASE READS IT AFTER THE BLOCK. The self-test ran with no
    # lock present, so `was` was false and the `saved is not None` half of the restore below was never taken: the
    # mutation operator inverted it and nothing changed, because both readings fell through to the same unlink. So the
    # fixture plants a lock of its own first and the case after the finally compares the file with what was planted.
    # The restore is a side effect that happens after the cases inside the block have finished, which is why the thing
    # to assert is the file rather than any case's own output.
    planted = 'a lock that was here before the self-test\n'
    was_before = was
    if not was:
        with open(lock, 'w') as fh:
            fh.write(planted)
        was, saved = True, planted
    try:
        with open(lock, 'w') as fh:
            fh.write('%d %s %s\n' % (os.getpid(), 'now', 'here'))
        cases.append((acquire_pass_lock() is None, 'a second pass refuses to start while one is live'))
        with open(lock, 'w') as fh:
            fh.write('999999 not-a-pid here\n')
        held = acquire_pass_lock()
        cases.append((held is not None, 'a stale record left by a dead pid is cleared, not obeyed'))
        release_pass_lock(held)
        # A ZOMBIE IS NOT A LIVE PASS. A killed pass leaves a lock naming a pid that has exited but not been reaped, and
        # os.kill(pid, 0) succeeds for a zombie - so the next attempt was refused as "another offline pass is live" until
        # someone deleted the file by hand.
        #
        # A SUBPROCESS, NOT A FORK, AND THE DIFFERENCE IS NOT STYLE. The first version of this case forked and branched on
        # `if zpid == 0`, and the mutation operator flips exactly that comparison: with it inverted the child stopped
        # being a child, ran the parent's half of the test too, and printed a FAIL line while the process that exited 0
        # was the child - so the harness read "prints a failure and still exits 0" and refused the subject. A case in a
        # self-test must not put a flippable comparison in charge of which process it is. A child that exits and is not
        # waited for is a zombie by definition, and Popen gives one with no branch at all.
        zproc = subprocess.Popen([sys.executable, '-c', 'pass'])
        try:
            time.sleep(0.3)                      # let it exit; nothing has reaped it yet, which is the whole point
            zombie_dead = not _process_alive(zproc.pid)
            live_self = _process_alive(os.getpid())
        finally:
            try:
                zproc.wait(timeout=10)           # reap it, so the test leaves no zombie behind
            except Exception:
                pass
        cases.append((zombie_dead, 'a zombie pid is not a live pass (os.kill(pid, 0) would say it is)'))
        cases.append((live_self, 'a running pid is still a live pass'))
    finally:
        if was and saved is not None:
            with open(lock, 'w') as fh:
                fh.write(saved)
        elif os.path.exists(lock):
            os.unlink(lock)
    # THE RESTORE, READ BACK. A missing file is not a crash here: it is the finding, and it is what an inverted
    # `saved is not None` produces.
    _after = open(lock).read() if os.path.exists(lock) else None
    cases.append((_after == saved,
                  'the lock that was already there is put back, not deleted (found %r)' % (_after,)))
    # AND THE PLANT IS NOT LEFT BEHIND. The lock was this test's own fixture, so a self-test run does not leave a file a
    # later pass has to notice and clear; one that was there before is restored and kept, which is the case above.
    if not was_before and os.path.exists(lock):
        os.unlink(lock)
    # THE SUMMARY IS THE THING THAT REPLACED READING A CHECK'S OUTPUT, so it is held to both directions here: a green
    # run exits 0, a single red exits non-zero and names the subject. A summary that cannot red is the defect it fixes.
    import io as _io
    import contextlib as _cl
    def _quiet(fn):
        b = _io.StringIO()
        with _cl.redirect_stdout(b):
            rc = fn()
        return rc, b.getvalue()
    rc, out = _quiet(lambda: summary(['a', 'b'], runner=lambda n: 0))
    cases.append((rc == 0 and 'PASS  a' in out and 'PASS  b' in out and out.count('PASS  ') == 2,
                  'every subject green prints one PASS line each and exits 0'))
    rc, out = _quiet(lambda: summary(['a', 'b'], runner=lambda n: 1 if n == 'b' else 0))
    cases.append((rc != 0 and 'FAIL  b' in out and '1 red' in out,
                  'one red subject exits non-zero and is named (the shape a tail -1 lost)'))
    cases.append((out.count('PASS  ') == 1 and out.count('FAIL  ') == 1,
                  'a red subject does not turn the others green or hide them'))
    # THE RUNNING COUNT IS WHAT THE INCOMPLETE SENTENCE READS, so it is held here. When the second subject starts, exactly
    # one subject is recorded; this read zero before the fix, because the count was taken before the green went into the
    # set. A count that lags is a resume that looks like it lost the work it had.
    seen = []
    rc, out = _quiet(lambda: summary(['a', 'b'], runner=lambda n: (seen.append(STATE['done']), 0)[1]))
    cases.append((seen == [0, 1],
                  'the running count is how many subjects are recorded when the next one starts (%r)' % (seen,)))
    # THE HANDLER IS INSTALLED FOR THE WHOLE RUN, NOT FOR ONE BRANCH. self_test() is reached through _main_locked, which is
    # the line every mode passes through; with the install inside the --summary branch, a plain pass had no handler at all
    # and a killed plain pass said nothing and left no record.
    import signal as _signal
    cases.append((_signal.getsignal(_signal.SIGTERM) is _incomplete,
                  'the wall handler is installed for the whole run, so a plain pass says INCOMPLETE too'))
    # AND IT MUST REACH THE TERMINAL. Every subject runs inside a redirect_stdout, so a wall that lands during one wrote its
    # sentence into a buffer that is thrown away: measured on 2026-12-21, a plain pass killed at 35s recorded 36 subjects
    # and printed nothing. The case holds both halves - the sentence is on the real stdout, and it is NOT in the buffer.
    _real, _cap, _buf = sys.__stdout__, _io.StringIO(), _io.StringIO()
    sys.__stdout__ = _cap
    try:
        with _cl.redirect_stdout(_buf):
            try:
                _incomplete(_signal.SIGTERM, None)
            except SystemExit:
                pass
    finally:
        sys.__stdout__ = _real
    cases.append(('INCOMPLETE' in _cap.getvalue() and 'INCOMPLETE' not in _buf.getvalue(),
                  'the wall sentence reaches the real stdout, not the buffer the running subject was captured in'))
    # THE WALL GUARD, BOTH DIRECTIONS. A subject that cannot fit in the wall that is left must be NAMED AND SKIPPED rather
    # than allowed to end the pass unrecorded, and a pass with no wall known must never skip anything - the second case is
    # the permissive direction, and it is the one a wrong default would take.
    cases.append((wall_skip(None, 60) is False and wall_skip(0, 60) is False,
                  'no wall known, no subject is skipped (a pass that skipped on a guess says less than it claims)'))
    cases.append((wall_skip(100.0, 60.0) is False, 'a subject that fits in the wall that is left is run'))
    cases.append((wall_skip(52.0, 60.0) is True,
                  'a subject that cannot fit before the wall is skipped, reserve included'))
    # THE NEAR-WALL SENTENCE, WHICH IS A FINDING AND NOT DECORATION. It must name the subject and both numbers, stay
    # silent under the figure, and speak for a subject that is at the wall but not among the three slowest.
    _one = near_wall({'baseline writes': 68.7})
    cases.append(('baseline writes' in _one and '68.7' in _one and '60' in _one,
                  'a near-wall subject is named with its own figure and the figure it is near'))
    cases.append((near_wall({'a': 59.9, 'b': 12.0}) == '', 'a subject under the near-wall figure is not reported'))
    cases.append(('fourth' in near_wall({'a': 70.0, 'b': 65.0, 'c': 62.0, 'fourth': 61.0}),
                  'a subject at the wall is named even when it is not among the three slowest printed above'))
    cases.append((estimate_cost('x', {'x': 12.0}, {}) == 12.0
                  and estimate_cost('y', {}, {'a': 2.0, 'b': 4.0, 'c': 40.0}) == 4.0
                  and estimate_cost('z', {}, {}) == NEAR_WALL_SECONDS,
                  'the cost estimate is the subject own record, else the median measured, else the near-wall figure'))
    # A WALL THAT LANDS BEFORE THE FIRST SUBJECT IS A RED, NOT A GREEN WITH A COUNT. This case used to assert the opposite
    # - "names every one and still exits 0" - and that is the defect push.sh carried: on a tree with no record every
    # subject estimates at the near-wall default, so the pass measured 0 of 115, printed 0 red, and the push would have
    # gone out over subjects nothing measured. The zero-measured pass is the case this test exists for.
    rc, out = _quiet(lambda: summary(['a', 'b'], runner=lambda n: 0, wall=6.0))
    cases.append((rc != 0 and out.count('WALL  ') == 2 and 'NOT measured because the wall' in out
                  and 'measured 0 of 2 subject(s)' in out,
                  'a wall too small for any subject names every one, counts the loss, and exits non-zero'))
    rc, out = _quiet(lambda: summary(['a', 'b'], runner=lambda n: 0))
    cases.append((rc == 0 and 'WALL  ' not in out and out.count('PASS  ') == 2,
                  'with no wall known every subject runs and none is named WALL'))
    # THE RESUME RECORD, FOUR WAYS IT MUST REFUSE TO BE TRUSTED - a cache in the refusal path earns its place only if the
    # ways it can lie are tested, not the way it works.
    import json as _json
    import tempfile as _tf
    rec = os.path.join(_tf.mkdtemp(prefix='prepush-record-'), 'record.json')
    save_record({reg[0]: 'then'}, rec, tree='TREE_A', pid='PASS_A')
    cases.append((load_record(rec, tree='TREE_A', pid='PASS_A') == {reg[0]: 'then'},
                  'a record written for this tree and this pass is read back'))
    # A DURATION IS A MEASUREMENT OF A TREE TOO, so it is read under the same two keys as the green set. Two directions:
    # it comes back with the greens it was written beside, and a changed tree voids it rather than carrying it over.
    save_record({reg[0]: 'then'}, rec, tree='TREE_A', pid='PASS_A', elapsed={reg[0]: 12.34})
    cases.append((load_elapsed(rec, tree='TREE_A', pid='PASS_A') == {reg[0]: 12.3},
                  "a subject's measured seconds are read back with the green set recorded beside them"))
    cases.append((load_elapsed(rec, tree='TREE_B', pid='PASS_A') == {},
                  'a changed tree voids the recorded durations too, so a duration never describes another tree'))
    save_record({reg[0]: 'then'}, rec, tree='TREE_A', pid='PASS_A')
    cases.append((load_record(rec, tree='TREE_B', pid='PASS_A') == {},
                  'a changed tree invalidates the whole record, not one subject'))
    cases.append((load_record(rec, tree='TREE_A', pid='PASS_B') == {},
                  'a changed pass invalidates the whole record, so a new check is never skipped by an older record'))
    _json.dump({'tree': 'TREE_A', 'pass': 'PASS_A', 'green': {reg[0]: 'then', 'no_such_subject.py': 'then'}},
               open(rec, 'w', encoding='utf-8'))
    cases.append((load_record(rec, tree='TREE_A', pid='PASS_A') == {reg[0]: 'then'},
                  'a record naming a subject the registry no longer holds is ignored, not trusted'))
    try:
        save_record({'no_such_subject.py': 'now'}, rec, tree='TREE_A', pid='PASS_A')
        refused = False
    except ValueError:
        refused = True
    cases.append((refused, 'a green record cannot be produced for a subject that never ran here'))
    # AN UNTRACKED FILE IS PART OF THE TREE, AND `git stash create` DOES NOT SEE IT. A new check is untracked until it is
    # added, so a record keyed on the stash alone would skip a subject whose fixture arrived untracked - the hole that turns
    # this cache into a way past a red tree. Proven on a real repository rather than by argument.
    repo = _tf.mkdtemp(prefix='prepush-untracked-')
    _git(repo, 'init', '-q')
    open(os.path.join(repo, 'a.txt'), 'w', encoding='utf-8').write('a')
    _git(repo, 'add', 'a.txt')
    _git(repo, '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'a')
    t_clean = tree_id(repo)
    open(os.path.join(repo, 'new_check.py'), 'w', encoding='utf-8').write('print(1)')
    t_untracked = tree_id(repo)
    open(os.path.join(repo, 'new_check.py'), 'w', encoding='utf-8').write('print(2)')
    t_changed = tree_id(repo)
    cases.append((t_untracked != t_clean and t_changed != t_untracked,
                  'an untracked file, and a change inside one, change the tree id (the stash sees neither)'))
    save_record({reg[0]: 'then'}, rec, tree=t_clean, pid='PASS_A')
    cases.append((load_record(rec, tree=t_untracked, pid='PASS_A') == {},
                  'a record made before an untracked fixture existed is not read after it appears'))
    cases.append((load_record(rec, tree=t_clean, pid='PASS_A') == {reg[0]: 'then'},
                  'the same record still reads when the tree is back to what it was measured at'))
    # THE TARGETED WALK'S POLICY, WITHOUT RUNNING ANYTHING: which touched files pull a subject in, and which are named as
    # covered by nothing. The walk itself is a subprocess per subject; the policy is what decides whether this pass can be
    # quiet about a file it changed, so the policy is what is held here.
    subs, unc = targeted_walk_subjects(['tools/qa/keycode_check.py'])
    cases.append((subs == ['keycode_check.py'] and unc == [],
                  'a touched self-test is walked, by its own name'))
    subs, unc = targeted_walk_subjects(['tools/qa/lib/keycodes.inc.sh'])
    cases.append(('keymap_keycodes_selftest.sh' in subs and unc == [],
                  'a touched library is walked through the self-tests that name it'))
    subs, unc = targeted_walk_subjects(['tools/qa/lib/keycodes.inc.sh', 'tools/qa/keycode_check.py'])
    cases.append((len(subs) == len(set(subs)), 'a subject named by two touched files is walked once, not twice'))
    cases.append((subs[0] == 'keycode_check.py',
                  'a touched self-test is walked before the subjects a library pulls in, so a short wall keeps the '
                  'first-hand ones'))
    # THE PROBE NAMES ARE ASSEMBLED, NOT WRITTEN OUT, AND THAT IS THE TEST BEING HONEST ABOUT ITS OWN MECHANISM. The
    # relation is "a subject's text names this path", and this file is itself a subject - so a probe written as one
    # literal would be found in this file and pull prepush.py into its own walk. Built from pieces, the joined path
    # exists nowhere in the tree, which is what makes "nothing names it" true rather than a claim about the probe.
    probe = 'tools/qa/lib/' + 'zz_uncovered_probe' + '.inc.sh'
    subs, unc = targeted_walk_subjects([probe])
    cases.append((subs == [] and unc == [probe],
                  'a touched file under tools/qa that no self-test names is reported, not passed over'))
    outside = 'app/src/main/kotlin/app/keyport/ide/' + 'Zz' + 'Nothing.kt'
    subs, unc = targeted_walk_subjects([outside])
    cases.append((subs == [] and unc == [],
                  'a touched file outside tools/qa is not reported as uncovered - no self-test is expected to name it'))
    # THE TWO GUARDS THAT CAME OUT OF ANOTHER BOX'S STALE ORIGIN. A range of 258 commits with every file touched is not a
    # big pass, it is a pass that cannot tell what it changed; and the uncovered report is a count with a sample, because
    # one line per file spent the wall printing and the walk recorded nothing.
    cases.append((not walk_range_plausible(258, ['f%d' % i for i in range(400)]),
                  'a range of 258 commits with every file touched is not treated as one pass'))
    cases.append((walk_range_plausible(3, ['a', 'b', 'c']), 'a normal range is walked'))
    cases.append((not walk_range_plausible(WALK_RANGE_MAX_COMMITS + 1, []),
                  'the commit bound alone can refuse a range'))
    cases.append((not walk_range_plausible(0, ['f'] * (WALK_RANGE_MAX_FILES + 1)),
                  'the file bound alone can refuse a range'))
    # THE BASE OVERRIDE, BOTH DIRECTIONS, ON THE REPOSITORY THIS SELF-TEST ALREADY BUILT. A box whose origin is a stale
    # mirror cannot move it, so the sha it actually left has to be nameable - and a base nobody could read has to say so
    # rather than read as a range of zero commits.
    head_sha = _git(repo, 'rev-parse', 'HEAD')
    os.environ[WALK_BASE_ENV] = head_sha
    try:
        base, commits, _files, note = range_facts(repo)
    finally:
        os.environ.pop(WALK_BASE_ENV, None)
    cases.append((base == head_sha and WALK_BASE_ENV in note,
                  'a base named by hand is used, and the run says it was named'))
    os.environ[WALK_BASE_ENV] = 'not-a-commit'
    try:
        base, commits, _files, note = range_facts(repo)
    finally:
        os.environ.pop(WALK_BASE_ENV, None)
    cases.append((base == '' and 'not a commit' in note,
                  'a base that cannot be read is refused and named, not read as a range of zero commits'))
    # THE WALK'S OWN WALL: a subject that outlives it is not waited out. Held by giving a walk with no wall at all to a
    # subject that cannot finish in it, and reading the lines it printed rather than its exit.
    rc, out = _quiet(lambda: targeted_walk(files=['tools/qa/lib/keycodes.inc.sh'], budget=0))
    cases.append((rc == 0 and 'ran 0 of' in out and 'NOT REACHED' in out,
                  'a walk with no wall left measures nothing, says so, and does not run a subject anyway'))
    many = ['tools/qa/zz%02d.sh' % i for i in range(UNCOVERED_PRINTED + 7)]
    rc, out = _quiet(lambda: (_print_uncovered(many), 0)[1])
    cases.append((out.count('prepush: no self-test covers') == UNCOVERED_PRINTED and 'and 7 more' in out,
                  'the uncovered report names a sample and counts the rest, never one line per file'))
    # A RECORDED RED DOES NOT STOP THE PASS, AND IT MUST NOT ERASE THE MEMORY OF WHAT CAME BEFORE IT. The old pass threw
    # its record away whenever the tree moved under it, and a red subject moves it - a fixture, a touched library - so one
    # red measured all 240 subjects again. Held end to end here, on registry names: a red is written where it happens, and
    # the next pass skips the green that shared the record and re-runs only the red.
    n0, n1 = derived()[0], derived()[1]
    # ONE RUNNER, SO THE IDENTITY IS ASSERTED ONCE. `lambda n: 1 if n == n1 else 0` was written twice - once for the
    # control run below and once inside the sabotage block - and the second copy was invisible to every case: with the
    # sabotage on the reds are dropped, so nothing in that world can say WHICH subject was red, and flipping its
    # `n == n1` changed nothing the test could see. The control case asserts the identity, so both runs share the runner
    # that proves it, and there is no second copy left to go quiet.
    runner_reds_n1 = lambda n: 1 if n == n1 else 0
    rec2 = os.path.join(_tf.mkdtemp(prefix='prepush-reds-'), 'record.json')
    rc1, out1 = _quiet(lambda: summary([n0, n1], runner=runner_reds_n1, path=rec2))
    held_reds = load_reds(rec2, tree='self-test', pid='self-test')
    cases.append((rc1 != 0 and held_reds == {n1: 'no output'},
                  'a red subject is recorded beside the greens at this tree (%r)' % (held_reds,)))
    seen2 = []
    rc2, out2 = _quiet(lambda: summary([n0, n1], runner=lambda n: (seen2.append(n), 0)[1], path=rec2))
    cases.append((seen2 == [n1] and 'SKIP  ' + n0 in out2,
                  'the next pass skips the green that shared the record and re-runs only the red (%r)' % (seen2,)))
    cases.append((tree_moved_policy() == 'keep',
                  'a pass whose tree moved under it keeps the record, keyed to the tree it started on'))
    # THE SWEEP DELETES DIRECTORIES, SO ITS DECISION IS A CASE AND NOT A READING. Three shapes, and the middle one is the
    # defect this replaced: a directory old enough to look stale whose pass is still running must be left alone.
    import tempfile as _tf
    with _tf.TemporaryDirectory() as _sweep:
        def _mk(name, age, pid=None):
            d = os.path.join(_sweep, name)
            os.makedirs(d)
            if pid is not None:
                with open(os.path.join(d, 'pid'), 'w', encoding='utf-8') as fh:
                    fh.write(str(pid))
            _t = time.time() - age
            os.utime(d, (_t, _t))
            return d
        _now = time.time()
        _dead = _mk('old-dead', STALE_AFTER_SECONDS + 600, pid=999999)
        _live = _mk('old-live', STALE_AFTER_SECONDS + 600, pid=4242)
        _young = _mk('young', 60, pid=999999)
        cases.append((should_remove_tmp_dir(_dead, _now, live_pids=set()) is True,
                      'an old directory whose pass is gone is removed'))
        cases.append((should_remove_tmp_dir(_live, _now, live_pids={4242}) is False,
                      'an old directory whose pass is still running is left alone'))
        cases.append((should_remove_tmp_dir(_young, _now, live_pids=set()) is False,
                      'a young directory is left alone even when its pass is gone'))
    # THE SWITCH, IN THE DIRECTION THAT MATTERS: with the old answer restored, the two cases above are the ones that
    # refuse it - no red in the record, and a tree move that takes the greens with it.
    globals()['SABOTAGE'] = True
    try:
        rec3 = os.path.join(_tf.mkdtemp(prefix='prepush-sab-'), 'record.json')
        _quiet(lambda: summary([n0, n1], runner=runner_reds_n1, path=rec3))
        sab_reds = load_reds(rec3, tree='self-test', pid='self-test')
        sab_policy = tree_moved_policy()
    finally:
        globals()['SABOTAGE'] = False
    cases.append((sab_reds == {} and sab_policy == 'discard',
                  'KP_PREPUSH_SABOTAGE=1 restores the old behaviour (reds dropped, record discarded), which is what the '
                  'two cases above are shown to refuse'))
    failed = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        if not ok:
            failed += 1
    print('prepush self-test: %d passed, %d failed' % (len(cases) - failed, failed))
    return 1 if failed else 0


def chunk(reg, start=None):
    """The subjects from `start` onwards, for a pass too long to finish in one window.

    A RESUMED PASS IS NOT A COMPLETE ONE, so it says where it started and how many it did not run: the caller is
    expected to have run the earlier chunk, and the count is printed so a reader can see the whole set was covered.
    """
    if not start:
        return reg, 0
    if start not in reg:
        return None, 0
    i = reg.index(start)
    return reg[i:], i


# ------------------------------------------------------------------ the self-test walk, for the files a pass touches
#
# PREPUSH COULD NOT SEE THE SELF-TESTS AT ALL, AND SAID SO IN A LINE NOBODY READ. "every self-test can fail" is excluded
# from this pass by name, because the full walk takes about five minutes and the pass has a wall. That is a fair
# exclusion; the defect is what came with it. A self-test case that had gone stale - keycode_check named `back` as a key
# the library does not carry, and `back` had since joined the map - reded every host run while every prepush here was
# green, and the green was true: prepush had not measured it and said so in one line among many. The gap is not that the
# pass is short. The gap is that the pass was quiet about being short.
#
# So the subjects whose own files a pass touches are walked here, one at a time. A subject no file of this pass touches is
# not walked, because nothing about it changed, and the full walk stays where it is and stays excluded.
#
# WHAT IT COSTS, MEASURED: 0.3s for a python subject, and seconds for a shell one - a pass touching MainActivity.kt,
# keycode_check.py and this file walked 7 subjects in 32s. The budget is 90s, and the line it prints says what it ran,
# what it skipped for time, and how long it took, so a shortened walk is never a silent one.
#
# IT RUNS THE TOOL, NOT A COPY OF ITS LOGIC. mutation_harness.py owns how a subject is flipped and what a flip means; this
# is a policy about which subjects this pass runs, so it is written here and calls the tool with --only.
# THE WALK GETS ITS OWN WALL, AND IT IS SHORTER THAN THE PASS'S. Measured on a 43-commit landing touching 56 files: the
# walk started the self-tests for all of them before any suite subject ran and the pass finished at "0 of 194 subject(s)
# recorded" - the feature that exists to stop a silent skip produced a different silent skip, at the end, with nothing
# measured at all. A walk that measures 4 of 56 and says which 52 it did not reach is worth more than a walk that
# measures 56 and leaves the suite no time to run.
TARGETED_WALK_BUDGET_SECONDS = 30
# A RANGE THAT IS TOO BIG TO BE ONE PASS IS NOT A RANGE, IT IS A STALE BASE. Measured in another box on 2026-12-25: its
# origin/main was a mirror 258 commits behind, so the merge base was ancient and every file in the repo counted as
# touched. The walk then printed one "no self-test covers" line per file, spent the whole wall printing, and recorded 0
# of 194 subjects - a pass that measured nothing because it could not work out what it had changed. These two bounds are
# the difference between "this pass touched a lot" and "this pass cannot tell", and the second is said out loud rather
# than worked out from a flood.
WALK_RANGE_MAX_COMMITS = 50
WALK_RANGE_MAX_FILES = 200
# A BOX THAT CANNOT MOVE ITS MIRROR IS NOT PERMANENTLY BLIND. The refusal above is honest but it used to be a dead end:
# the base comes from origin/<BASE_REF>, and a box whose origin is a stale mirror cannot fetch a better one (measured:
# `git remote set-url` refused as managed by setup, and a hand-written refs/remotes/origin/main overwritten by the next
# fetch). So the base can be named outright - the sha the branch actually left - and a run that did is distinguishable
# from one that did not, because the range line says which base it used and why.
WALK_BASE_ENV = 'KP_PREPUSH_WALK_BASE'
# ONE LINE PER UNTOUCHED FILE IS NOT A REPORT. The count is the finding; the names are the sample.
UNCOVERED_PRINTED = 5


def touched_files(root=None, base=None):
    """Every path this pass is about: its own commits since the merge base, the worktree, and untracked files.

    THE RANGE IS THE MERGE BASE, NOT THE BASE ITSELF. `git diff origin/main` also lists every file MAIN has changed since
    this branch left it, so a pass measured files nobody here touched and walked subjects for them - which is both slow
    and a claim about work this pass did not do. The merge base is where this branch actually left, and the worktree is
    read against HEAD so uncommitted work is still counted.
    """
    root = root or ROOT
    base = base or _git(root, 'merge-base', 'origin/%s' % BASE_REF, 'HEAD') or 'origin/%s' % BASE_REF
    out = set()
    for rng in ((base, 'HEAD'), ('HEAD',)):
        for line in _git(root, 'diff', '--name-only', *rng).splitlines():
            if line.strip():
                out.add(line.strip())
    for line in _git(root, 'status', '--porcelain', '-uall').splitlines():
        parts = line.split(maxsplit=1)
        if len(parts) == 2 and parts[1].strip():
            out.add(parts[1].strip())
    return sorted(out)


def range_facts(root=None):
    """(base, commits, files, note): where this branch left the base, the commits since, the paths touched, and why.

    The numbers are returned rather than printed so the walk can say them whatever else it decides, and so a range that
    is too big to be one pass is recognised before anything is walked. `note` is empty on an ordinary run and says so
    when the base was named by hand or could not be read - a run that overrode its base must not look like one that did
    not, and a base nobody could read must not look like a base of zero commits.
    """
    root = root or ROOT
    note = ''
    override = (os.environ.get(WALK_BASE_ENV) or '').strip()
    if override:
        sha = _git(root, 'rev-parse', '--verify', '--quiet', override + '^{commit}')
        if sha:
            base = sha.strip()
            note = 'base named by %s' % WALK_BASE_ENV
        else:
            return '', 0, [], '%s names %r, which is not a commit in this tree' % (WALK_BASE_ENV, override)
    else:
        base = _git(root, 'merge-base', 'origin/%s' % BASE_REF, 'HEAD') or 'origin/%s' % BASE_REF
    count = _git(root, 'rev-list', '--count', '%s..HEAD' % base)
    try:
        commits = int(count.strip() or 0)
    except ValueError:
        commits = 0
    return base, commits, touched_files(root, base), note


def walk_range_plausible(commits, files):
    """Whether this range can be one pass's work. Two bounds, and the answer is a decision, so it is testable on its own."""
    return commits <= WALK_RANGE_MAX_COMMITS and len(files) <= WALK_RANGE_MAX_FILES


def _print_uncovered(uncovered):
    """The files under tools/qa that nothing names, as a count with a sample - never one line per file."""
    for f in uncovered[:UNCOVERED_PRINTED]:
        print('prepush: no self-test covers %s, which this pass touches' % f, flush=True)
    if len(uncovered) > UNCOVERED_PRINTED:
        print('prepush: and %d more file(s) under tools/qa that no self-test covers'
              % (len(uncovered) - UNCOVERED_PRINTED), flush=True)


def _mentions(path, needle):
    try:
        return needle in open(path, encoding='utf-8', errors='ignore').read()
    except OSError:
        return False


def targeted_walk_subjects(files=None, root=None):
    """(subjects, uncovered): the self-tests this pass must walk, and the touched files no self-test covers.

    A file that IS a subject is walked. A file a subject names - a library a self-test sources, a script it drives - is
    walked through that subject. Anything else under tools/qa/ is reported as uncovered rather than passed over in
    silence, because "nothing tested this" is the finding, not the absence of one.
    """
    import mutation_harness
    files = touched_files(root) if files is None else files
    by_base = {os.path.basename(p): p for _k, p in mutation_harness.subjects()}
    direct, via, uncovered = [], [], []
    for f in files:
        base = os.path.basename(f)
        if base in by_base:
            direct.append(base)
            continue
        hits = sorted(b for b, p in by_base.items() if _mentions(p, base))
        if hits:
            via.extend(hits)
        elif f.startswith('tools/qa/'):
            uncovered.append(f)
    # THE SUBJECTS THE CHANGE IS MOST LIKELY TO HAVE BROKEN GO FIRST. A subject whose own file this pass touched is
    # first-hand evidence; one pulled in because a library it sources changed is a wider net. When the wall cuts the walk
    # short, the part that ran is the part that matters most.
    ordered, seen = [], set()
    for b in direct + via:
        if b not in seen:
            seen.add(b)
            ordered.append(b)
    return ordered, uncovered


def targeted_walk(files=None, budget=TARGETED_WALK_BUDGET_SECONDS, root=None):
    """Walk the self-tests whose own files this pass touches; say what ran, what was skipped for time, what nothing covers."""
    import time as _time
    if files is None:
        base, commits, touched, note = range_facts(root)
        print('prepush: self-test walk range: %s..HEAD, %d commit(s), %d file(s) touched%s'
              % (base[:8] if base else '(unread)', commits, len(touched), (' - ' + note) if note else ''), flush=True)
        if not base:
            print('prepush: self-test walk SKIPPED - the base could not be read (%s), so this pass cannot say what it '
                  'changed. Set %s to the sha this branch actually left.' % (note, WALK_BASE_ENV), flush=True)
            return 0
    else:
        # A CALLER THAT NAMED THE FILES IS NOT A RANGE, so there is no base to report and none is invented.
        commits, touched = 0, list(files)
    if not walk_range_plausible(commits, touched):
        print('prepush: self-test walk SKIPPED - that range cannot be one pass (%d commit(s), %d file(s); the bounds are '
              '%d and %d), which is what a stale origin/main looks like: every file reads as touched. This pass walks '
              'nothing rather than walking every subject, and it says so here rather than leaving it to be inferred '
              'from a flood of uncovered lines. If this box cannot move its mirror, set %s to the sha this branch '
              'actually left and the walk runs on the real range.'
              % (commits, len(touched), WALK_RANGE_MAX_COMMITS, WALK_RANGE_MAX_FILES, WALK_BASE_ENV), flush=True)
        return 0
    want, uncovered = targeted_walk_subjects(touched, root)
    _print_uncovered(uncovered)
    if not want:
        print('prepush: self-test walk: no file this pass touches is a self-test or named by one, so none is walked here',
              flush=True)
        return 0
    harness = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'mutation_harness.py')
    ran, skipped, red = [], [], []
    start = _time.time()
    for i, name in enumerate(want):
        left = budget - (_time.time() - start)
        if left <= 0:
            skipped.extend(want[i:])
            break
        # A SUBJECT THAT OUTLIVES THE WALL IS KILLED, NOT WAITED OUT. One slow subject is enough to spend a pass, and a
        # budget checked only BETWEEN subjects is a budget a single 90-second subject ignores.
        try:
            p = subprocess.run([PY, harness, '--only', name], capture_output=True, text=True, timeout=left)
        except subprocess.TimeoutExpired:
            skipped.append(name)
            skipped.extend(want[i + 1:])
            # A KILLED HARNESS CAN LEAVE A MUTATED COPY BEHIND - it restores on a trap and a kill sends none. The pass
            # already clears that debris at entry, and this clears it now so the rest of THIS pass does not run over it.
            try:
                clear_harness_debris()
            except Exception:
                pass
            break
        ran.append(name)
        if p.returncode != 0:
            red.append(name)
            tail = [l for l in ((p.stdout or '') + (p.stderr or '')).splitlines() if l.strip()][-6:]
            print('prepush: RED self-test walk %s - it cannot be shown to fail:' % name)
            for l in tail:
                print('    %s' % l)
    print('prepush: self-test walk ran %d of %d subject(s) in %ds of a %ds wall: %s'
          % (len(ran), len(want), int(_time.time() - start), budget, ', '.join(ran) if ran else 'none'), flush=True)
    if skipped:
        print('prepush: self-test walk NOT REACHED (%ds wall, %d of %d subject(s)), the suite runs next: %s'
              % (budget, len(skipped), len(want), ', '.join(skipped)), flush=True)
    if red:
        print('prepush: RED - %d self-test(s) whose files this pass touches cannot be shown to fail: %s'
              % (len(red), ', '.join(red)))
        return 1
    return 0


def summary(names=None, runner=None, path=None, wall=None):
    """Run each subject and print ONE LINE per subject with its verdict - nothing else to read or misread.

    WHY. On 2026-12-12 a red went out because a check's output was piped through `tail -1`: the last line of a failure
    report reads like a data line, and it was taken for a pass. The fix is not a more careful reader, it is a set that
    cannot be read wrongly: one line per subject, the verdict first, and a non-zero exit when any of them is red. A
    failing subject's own output follows its line, indented, because the reason has to be somewhere.

    `runner` exists for the self-test: it takes a subject name and returns its exit code, so a red can be produced
    without running the suite.
    """
    import io
    import contextlib
    names = names if names is not None else derived()
    run = runner or (lambda n: host_all.main(['--only', n]))
    # A RECORDED GREEN IS SKIPPED AND SAID SO. A fake runner is the self-test's and never reads or writes the record, so a
    # test can neither be satisfied by a real machine's record nor leave one behind.
    if runner is None:
        left_mutated = mutated_harness_targets()
        if left_mutated:
            # THE JOURNAL IS THE DESIGNED RECOVERY AND IT IS TRIED FIRST. mutation_harness writes the original beside the
            # path before it mutates it, so a kill that no trap could catch is still recoverable by the next run. The
            # alarm says which mechanism did the work: recovered from the journal, or found by luck with no journal entry
            # naming it - and only the second one is a red, because only the second one means the tree is still wrong.
            import mutation_harness
            recovered = mutation_harness.journal_recover()
            still = mutated_harness_targets()
            if recovered:
                print('prepush: ALARM - a killed pass left %d file(s) mutated in place and the mutation journal '
                      'restored them before this pass measured anything: %s'
                      % (len(recovered), ', '.join(recovered)), flush=True)
            if still:
                print('prepush: RED - %d file(s) a killed mutation run left mutated in place, so this tree is not the '
                      'tree its commit says it is: %s' % (len(still), ', '.join(still)))
                print('prepush: FOUND BY LUCK - the mutation journal names none of them, so the restore mechanism did not '
                      'cover this kill and nothing but this pass would have noticed.')
                print('prepush: restore them with: git checkout -- %s' % ' '.join(still))
                print('prepush: nothing was measured; a pass over a mutated helper measures the mutation.')
                return 1
        gone, unprovable = clear_harness_debris()
        if gone:
            print('prepush: removed %d file(s) an interrupted mutation run left behind, so the tree id describes the '
                  'tree rather than the debris: %s' % (len(gone), ', '.join('tools/qa/' + g for g in gone)), flush=True)
        if unprovable:
            print('prepush: RED - %s carr(ies) a harness prefix but is not a name the harness generates, so it is not '
                  'cleared here' % ', '.join(unprovable))
            print('prepush: clear it with: rm %s' % ' '.join(unprovable))
            return 1
    tree, pid = (tree_id(), pass_id()) if runner is None else ('self-test', 'self-test')
    STATE.update(tree=tree, total=len(names), done=0, red=[])
    if runner is None:
        # A FAMILY, NOT A NAME. The case walk is eight subjects now ('every self-test can fail (shard k of 8)'), and the
        # exclusion is one entry with a prefix: listing eight names would be eight places to forget when the count
        # changes, and the staleness check below would red on each of them the moment it did.
        reg = set(registry())
        stale = sorted(k for k in UNMEASURABLE_HERE
                       if k not in reg and not any(r.startswith(k + ' (shard ') for r in reg))
        if stale:
            print('prepush: RED - %s is excluded from this pass by name and the registry no longer holds it, so the '
                  'exclusion excludes nothing' % ', '.join(stale))
            return 1
        for label, why in sorted(UNMEASURABLE_HERE.items()):
            print('prepush: NOT MEASURED HERE - %s: %s' % (label, why), flush=True)
        # THE SUBJECTS THIS PASS'S OWN FILES TOUCH ARE WALKED, because the full walk cannot fit here and a self-test that
        # has stopped being able to fail is exactly what this pass could not see.
        walk_rc = targeted_walk()
        if walk_rc != 0:
            return walk_rc
    # A CALLER THAT NAMES A RECORD PATH GETS ONE WRITTEN, even with a fake runner: `path` is the whole statement that a
    # record is wanted here, and without this the self-test could not show a red being recorded at all.
    recordable = runner is None or path is not None
    done = load_record(path, tree, pid) if recordable else {}
    elapsed = load_elapsed(path, tree, pid) if recordable else {}
    recorded_reds = load_reds(path, tree, pid) if recordable else {}
    green = dict(done)
    reds_recorded = dict(recorded_reds)
    skipped = 0
    red = []
    outputs = {}
    if done:
        # THE SKIP LINE CANNOT SHOW A MISMATCH, SO THE LINE THAT CAN GOES HERE. load_record has already refused the record
        # unless its tree and pass are this tree and this pass, so printing a tree id beside every SKIP states something
        # that cannot fail - and on 16 December it was read as a record from a different tree, which sent a reader after a
        # bug that was not there. The record's identity is said once, here; each SKIP says only what it measured.
        print('prepush: the record holds %d green subject(s) for this exact tree (%s) and this exact pass (%s); they are '
              'skipped below and the rest run now' % (len(done), tree, pid[:12]), flush=True)
    if recorded_reds:
        # THE RED IS CARRIED AS A NOTE AND RE-RUN AS A SUBJECT. Saying both is the point: a pass that skipped a red would
        # be a pass that forgot the one thing it was measuring for.
        print('prepush: the same record holds %d red subject(s) at this tree, and they are RE-RUN rather than carried: %s'
              % (len(recorded_reds), ', '.join(sorted(recorded_reds))), flush=True)
    elif runner is None and os.path.exists(path or RECORD):
        # A RECORD THAT DOES NOT APPLY IS SAID OUT LOUD. load_record refuses a record whose tree or pass is not this one,
        # and until 2026-12-25 it refused in silence: a pass that had recorded 149 subjects reported "0 of 182", which
        # reads like a pass that had done nothing, when the truth was that the tree under it had changed - a killed
        # subject left a mutation in a library, and a mutated library changes a tree id. The reason is one line and it is
        # the difference between a resume that lost its work and a resume that was told why it could not carry it.
        import json as _json
        try:
            _rec = _json.load(open(path or RECORD, encoding='utf-8'))
        except Exception:
            _rec = {}
        _why = []
        if _rec.get('tree') != tree:
            _why.append('it was written for tree %s and this tree is %s' % (str(_rec.get('tree'))[:20], tree[:20]))
        if _rec.get('pass') != pid:
            _why.append("the runner's own bytes changed since it was written (%s here, %s then)"
                        % (pid[:12], str(_rec.get('pass'))[:12]))
        print('prepush: the record at %s does NOT apply to this pass, so it starts from the first subject: %s. The %d '
              'green subject(s) it holds are not being carried.'
              % (path or RECORD, '; '.join(_why) or 'it holds no green subject', len(_rec.get('green') or {})), flush=True)
    pass_start = time.time()
    wall_skipped = []
    recorded_cost = {}
    wall = WALL_SECONDS if wall is None else wall
    if runner is None and wall:
        try:
            recorded_cost = load_elapsed(path, tree=tree, pid=pid)
        except TypeError:
            recorded_cost = {}
        print('prepush: wall %ds (KP_PREPUSH_WALL); a subject that cannot fit in the wall that is left is named and '
              'skipped rather than allowed to end the pass unrecorded' % int(wall), flush=True)
    # ONE TEMP DIR PER PASS, AND IT GOES AWAY WITH THE PASS. The subjects make their own temp dirs with mktemp -d, which
    # honours TMPDIR, and nothing used to remove them: on 2026-12-19 the prepush box held 67,193 entries in /tmp with 5,035
    # stale /tmp/tmp.* dirs left by earlier passes, mktemp answered "Too many links", and ten to twelve subjects redded for
    # a reason that had nothing to do with the tree - three false passes in one afternoon. Every subject inherits this
    # directory, and it is removed when the pass ends, red or green; a pass killed outright leaves one directory, not five
    # thousand. Stale ones from earlier passes go first, so a box that is already full is cleaned rather than failed.
    tmpdir = None
    if runner is None:
        import atexit
        import shutil
        import tempfile
        # DIRECTORIES ONLY. The glob used to take files too - a person's /tmp/prepush-*.log was counted as debris,
        # named in the line and then not removed, because rmtree on a file does nothing. A count that includes what
        # it did not clear is the same shape as a check that passes on something it never ran.
        # AN AGE FLOOR AND A LIVENESS CHECK, BECAUSE THIS SWEEP WAS ITSELF THE DEFECT. Removing every prepush-* dir it
        # could see deleted a CONCURRENT pass's directory, and the next mktemp in that pass then failed against a TMPDIR
        # that no longer existed - so scripts with no guard judged their cases instead of reporting the environment. The
        # same family was already recorded once here: on 2026-12-19 five thousand directories made mktemp answer "Too many
        # links" and ten subjects redded for reasons unrelated to the tree.
        #
        # Two conditions, and they answer different questions: the age floor says "this dir is old enough that no pass
        # can still be using it", and the pid check says "and its pass is not alive right now". A dir is removed only
        # when BOTH hold.
        now = time.time()
        candidates = sorted(d for d in glob.glob(os.path.join(tempfile.gettempdir(), 'prepush-*'))
                            if os.path.isdir(d))
        stale_dirs = [d for d in candidates if should_remove_tmp_dir(d, now)]
        skipped_live = [d for d in candidates if tmp_dir_is_live(d)]
        for old_dir in stale_dirs:
            shutil.rmtree(old_dir, ignore_errors=True)
        if stale_dirs:
            # AN ALARM, NOT A HABIT. This line used to read "removed N temp dir(s)" and looked like housekeeping; it is
            # evidence that a pass was killed before its own atexit could run, and the number is how many kills happened.
            shown = ', '.join(stale_dirs[:5]) + ('' if len(stale_dirs) <= 5 else ', and %d more' % (len(stale_dirs) - 5))
            print('prepush: ALARM - %d temp dir(s) in %s were left by pass(es) that died before their own cleanup ran; '
                  'they were removed so this pass starts with the space it needs: %s'
                  % (len(stale_dirs), tempfile.gettempdir(), shown), flush=True)
        tmpdir = tempfile.mkdtemp(prefix='prepush-')
        os.environ['TMPDIR'] = tmpdir
        # THE OWNER IS NAMED IN THE DIRECTORY so the next pass can tell a live dir from a dead one instead of guessing
        # from its age alone.
        try:
            with open(os.path.join(tmpdir, 'pid'), 'w', encoding='utf-8') as fh:
                fh.write(str(os.getpid()))
        except OSError:
            pass
        if skipped_live:
            print('prepush: %d temp dir(s) belong to a pass that is still running and were left alone: %s'
                  % (len(skipped_live), ', '.join(skipped_live[:5])), flush=True)
        atexit.register(shutil.rmtree, tmpdir, ignore_errors=True)
    for n in names:
        # THE LAST GUARD: IF TMPDIR VANISHED, MAKE IT AGAIN BEFORE ANY SUBJECT RUNS. The two conditions above stop this
        # pass from being the one that deletes a live directory; this one stops any cause at all - a sweep from a future
        # version, a person, a cleanup daemon - from reaching a subject as "mktemp failed" and becoming a verdict.
        if runner is None and tmpdir and not os.path.isdir(tmpdir):
            try:
                os.makedirs(tmpdir, exist_ok=True)
                print('prepush: the pass temp dir %s had vanished and was recreated before %s ran' % (tmpdir, n),
                      flush=True)
            except OSError as exc:
                print('prepush: REFUSED - the pass temp dir %s had vanished and could not be recreated (%s), so a '
                      'subject run now would judge cases against an environment that is not there' % (tmpdir, exc),
                      flush=True)
                return 2
        if runner is None and (n in UNMEASURABLE_HERE
                               or any(n.startswith(k + ' (shard ') for k in UNMEASURABLE_HERE)):
            continue
        if n in done:
            print('SKIP  ' + n + '  (recorded green here at %s)' % done[n], flush=True)
            skipped += 1
            continue
        if wall:
            remaining = wall - (time.time() - pass_start)
            cost = estimate_cost(n, recorded_cost, elapsed)
            if wall_skip(remaining, cost):
                # NAMED, COUNTED, AND NOT SILENT. The subject is not dropped: the summary counts it with the reason and
                # the gate's host job runs it, exactly like a member of UNMEASURABLE_HERE - the difference is that this
                # one is decided by the wall that is actually left rather than by a list someone has to maintain.
                print('WALL  %s  (needs %.1fs, %.1fs of wall left)' % (n, cost, remaining), flush=True)
                wall_skipped.append(n)
                continue
        buf = io.StringIO()
        STATE['current'], STATE['index'], STATE['started'] = n, names.index(n) + 1, time.time()
        started = time.time()
        with contextlib.redirect_stdout(buf):
            rc = run(n)
        took = time.time() - started
        STATE['current'] = ''
        # FLUSHED PER LINE. A piped run buffers, so a pass that is interrupted - or one whose output is being read
        # while it runs - shows nothing at all until it exits, which is the same "no reading" shape as a silent check.
        print(('PASS  ' if rc == 0 else 'FAIL  ') + n + '  %.1fs' % took + ('' if rc == 0 else '  (exit %d)' % rc),
              flush=True)
        if rc != 0:
            red.append(n)
            outputs[n] = buf.getvalue()
            for line in buf.getvalue().rstrip().splitlines()[-40:]:
                print('      ' + line, flush=True)
            # A RED IS WRITTEN WHERE IT HAPPENS, not only at the end, so a pass killed after it keeps the fact too.
            if not SABOTAGE:
                reds_recorded[n] = first_reason(buf.getvalue())
                if recordable:
                    save_record(green, path, tree, pid, elapsed, reds_recorded)
        else:
            green[n] = time.strftime('%Y-%m-%dT%H:%M:%S')
            elapsed[n] = took
            reds_recorded.pop(n, None)
            # COUNTED AFTER THE SUBJECT IS IN THE SET, NOT BEFORE. This line ran first, so the INCOMPLETE sentence named
            # one fewer recorded subject than the record held and one more remaining than were left: a resume that
            # under-reports what it already proved reads as a pass that lost work, and the number is the only thing the
            # reader has. The self-test's running-count case holds this.
            STATE['done'] = len(green)
            if recordable:
                # WRITTEN AFTER EACH GREEN SUBJECT, because a pass that is killed by a wall keeps what it proved.
                save_record(green, path, tree, pid, elapsed, reds_recorded)
    # A PASS MUST NOT DESCRIBE A TREE THAT MOVED UNDER IT. The mutation harness copies files beside their subjects, so a
    # subject that leaves a copy behind changes the tree the record is keyed to - and a record whose tree id does not
    # describe the bytes it was written on is worse than no record, because it is a skip with a provenance line that lies.
    # The comparison is taken here, at the end, on the same id the pass started from, and the answer is to throw the record
    # away rather than to keep the greens: a green measured while the tree moved measured no single tree.
    if runner is None:
        after = tree_id()
        if after != tree:
            print('prepush: RED - the tree changed while the pass ran: started at %s, ended at %s' % (tree, after))
            if tree_moved_policy() == 'discard':
                print('prepush: the record this pass wrote is DISCARDED, because a green measured while the tree moved '
                      'describes no tree at all (KP_PREPUSH_SABOTAGE=1 keeps the old answer here)')
                try:
                    os.remove(path or RECORD)
                except OSError:
                    pass
            else:
                print('prepush: THE RECORD IS KEPT AND STAYS KEYED TO THE TREE THE PASS STARTED ON (%s). It cannot be '
                      'carried at %s: the next pass compares against the tree it starts on and refuses it by name, so a '
                      'record never describes bytes it was not written on. Discarding it would only lose the greens a '
                      'red had nothing to do with.' % (tree, after))
            return 1
    # CARRIED REDS. A subject that is red at the base as well, for the same reason, does not block a push - it is named
    # and carried. See tools/qa/prepush_carried.txt for the rule and for why a pass that refuses on ANY red is a deadlock:
    # four subjects were red at 035ebe10f on 2026-12-20, so "any red refuses" refused every batch, including the ones that
    # would fix them. The token is the reason: a failure whose output does not contain it is a NEW failure wearing an old
    # name, and it blocks.
    carried_now = []
    if red and runner is None:
        carried_map = load_carried()
        still_red = []
        for n in red:
            tokens = carried_map.get(n) or []
            out = outputs.get(n, '')
            if tokens and all(t in out for t in tokens):
                carried_now.append((n, tokens))
                print('CARRIED  %s  - red at the base for the same reason(s) (%s); not blocking'
                      % (n, ', '.join(repr(t) for t in tokens)), flush=True)
            elif tokens:
                print('RED      %s  - carried at the base for %r, but it fails differently now: this is a NEW failure '
                      'wearing an old name, and it blocks' % (n, ', '.join(repr(t) for t in tokens)), flush=True)
                still_red.append(n)
            else:
                still_red.append(n)
        for n in carried_map:
            # `skipped` is a COUNT here, not a list - the first use of this branch raised TypeError on it, which is the
            # RECOVERED path's own first proof that it runs at all. A subject that is in the registry and not red is green.
            if n not in red and n not in [c[0] for c in carried_now] and n in names:
                print('RECOVERED  %s  - carried as red at the base and green now; drop it from prepush_carried.txt' % n,
                      flush=True)
        red = still_red
        if carried_now:
            msg = head_message()
            unnamed = [n for n, toks in carried_now
                       if n not in msg or any(t not in msg for t in toks)]
            if unnamed:
                print('prepush: REFUSED - this push carries %d red(s) that are red at the base as well, and the commit '
                      'does not name them: %s. Add one line per subject to the message, with the reason, so a carried red '
                      'is a red somebody remembers rather than a number that moved.'
                      % (len(unnamed), ', '.join(unnamed)), file=sys.stderr)
                return 1
            touched = carried_file_in_range()
            if touched and 'carried reds:' not in commit_message(touched):
                print('prepush: REFUSED - %s changes in %s, and the list of carried reds is not something the person '
                      'pushing edits in the same breath. Land the change to that file as its own commit, with the line '
                      '"carried reds:" and the reason.' % (touched, CARRIED), file=sys.stderr)
                return 1
    STATE['done'] = len(green)
    STATE['red'] = list(red)
    unmeasured = len(UNMEASURABLE_HERE) if runner is None else 0
    print('prepush: %d subject(s): %d ran, %d skipped at tree %s, %d not measured here (%s), %d red%s'
          % (len(names), len(names) - skipped - len(red) - unmeasured - len(wall_skipped), skipped, tree, unmeasured,
             ', '.join(sorted(UNMEASURABLE_HERE)) if unmeasured else 'none', len(red),
             (': ' + ', '.join(red)) if red else '')
          + '  ' + build_verdict())
    if unmeasured:
        # A GREEN THAT DOES NOT COVER WHAT IT LOOKS LIKE IT COVERS. On 2026-12-21 this pass printed "139 subject(s), 0 red"
        # at 10de1fa77 and the host job redded the same tree minutes later on 'every self-test can fail', which is one of
        # the subjects this pass names above and cannot run. Naming it in a parenthetical was not enough: the verdict read
        # as the host job's green. So the pass says what it did NOT do in the same breath as what it did, and says who
        # judges the rest - the same rule as the wall line below, applied to the exclusions that are not about the wall.
        print('prepush: THIS PASS DID NOT RUN %d subject(s): %s - a green here is the other %d and is not their green; '
              'the gate host job judges them, and a push that reds there four minutes later is this line, not a surprise'
              % (unmeasured, ', '.join(sorted(UNMEASURABLE_HERE)), len(names) - unmeasured))
    if wall_skipped:
        # COVERAGE LOST IS SAID OUT LOUD, WITH THE NUMBER. A pass that skipped for the wall and said only "0 red" would be
        # the absent-input-read-as-a-pass shape at the top of the tool chain: the push would go out over subjects nothing
        # tried. The gate's host job runs every one of them.
        print('prepush: %d subject(s) NOT measured because the wall (%ds, KP_PREPUSH_WALL) would land inside them: %s - '
              'the gate host job runs them; this pass measured the rest'
              % (len(wall_skipped), int(wall), ', '.join(wall_skipped)))
    # THE BUDGET IS PART OF THE VERDICT, NOT A DETAIL OF THE SHELL THAT RAN IT. KP_PREPUSH_WALL was read from the
    # environment and printed only when it was set, so a pass that skipped subjects named them against a number nobody
    # recorded - the green could not be reproduced or audited afterwards, and a second machine replaying it got a different
    # count. Off is a state and it is now SAID: "guard off" and "guard satisfied" must not read the same in a green.
    # WHAT THIS PASS DID NOT MEASURE, SAID OUT LOUD. On 2026-12-20 this pass reported 132 subjects and 0 red on a tree that
    # cannot compile an Android app: every subject it knows how to run is static, and none of them is "does this build".
    # A green that does not say what it left out is the count-without-its-population defect one layer up, and the sentence
    # below is the one that would have stopped a push to main.
    print('prepush: NOT MEASURED - no build was checked. This pass cannot compile an Android app; a green here says every '
          'static subject ran, and says nothing about whether the tree builds. push.sh refuses to move refs/heads/main '
          'onto a sha whose build is not green for exactly this reason.')
    print('prepush: wall %ds (KP_PREPUSH_WALL)%s'
          % (int(wall), '' if wall else ' - GUARD OFF: no subject was skipped for the wall, and nothing in this pass is '
                                        'bounded by one; set KP_PREPUSH_WALL to make the budget a recorded fact'))
    if skipped:
        print('prepush: the %d skipped subject(s) were measured green at this exact tree and this exact pass; they were '
              'not measured in this run' % skipped)
    if runner is None and elapsed:
        # THE PASS'S OWN FAILURE MODE, MADE VISIBLE. A subject that costs the wall can never be recorded, so a pass that
        # keeps ending INCOMPLETE at the same subject has no way out and looks like a stuck cache. Printing the slowest
        # timed subjects puts the next one in view before it wedges a push.
        slow = sorted(((v, k) for k, v in elapsed.items()), reverse=True)[:3]
        print('prepush: slowest timed subject(s): %s' % ', '.join('%s %.1fs' % (k, v) for v, k in slow))
        # EVERY MEASURED SUBJECT IS CHECKED, NOT ONLY THE THREE PRINTED ABOVE: near_wall() owns that sentence, so the
        # warning has one shape, one test, and no way to be quietly narrowed to whatever the top of a list happened to be.
        _near = near_wall(elapsed)
        if _near:
            print(_near)
    # A PASS THAT MEASURED NOTHING IS NOT A PASS. With KP_PREPUSH_WALL set on a tree with no record, every subject's cost
    # estimate is the near-wall default, so every subject is skipped by the wall: the pass printed "0 red", exited 0, and
    # push.sh would have pushed with 0 of 115 subjects measured. Absent input read as a pass, inside the tool that guards
    # the push. Two rules, and the second is only the first one said in its own words: a pass that measured no subject is
    # a red, and a wall that lands before the first subject is that same red. A pass whose subjects were ALL proven green
    # by this tree's own record is not this case - it measured nothing now and has a record that says who did.
    measured = len(names) - skipped - unmeasured - len(wall_skipped)
    if not measured and not skipped:
        print('prepush: RED - this pass measured 0 of %d subject(s)%s: a pass that measured nothing is not a green'
              % (len(names), ' - the wall (%ds, KP_PREPUSH_WALL) landed before the first subject' % int(wall)
                 if wall else ''))
        return 1
    return 1 if red else 0


# THE DOCUMENTS THAT FOLLOW THE TREE, REGENERATED FROM IT. Twice on 2026-12-12 a push went out with QA_MATRIX.md,
# FEATURE_COVERAGE.md, ROW_INDEX.md or the generated citations stale against the scripts - both times the checks were
# right and both times the catch arrived at push time as a red somebody had to interpret. A red that a command could have
# fixed is a red that keeps arriving, so the regeneration is part of the pass rather than a thing to remember.
#
# DERIVED ONLY. Every entry here rewrites a generated block from the tree with the tool that owns that block; nothing
# here touches a hand-written sentence, because a tool that rewrites prose is how a document starts asserting things
# nobody wrote. And the pass still runs every check afterwards and still refuses on a red, so this mode can never become
# a way past one: it can only make the documents agree with the tree before the checks are asked.
EMITTERS = [
    ('matrix counts', [PY, 'tools/qa/matrix_counts.py', '--emit']),
    ('doc citations and coverage', [PY, 'tools/qa/doc_citations.py', '--emit']),
    ('row index', [PY, 'tools/qa/doc_rows_check.py', '--scripts', 'tools/qa', '--emit-index', 'tools/qa/ROW_INDEX.md']),
    # NOT `source paths`, AND IT WAS HERE. source_path_check.py is a CHECKER with no --emit, so it does not regenerate
    # anything; on 2026-12-27 it redded for its own reason (139 dynamic source paths against a baseline of 134) and
    # regeneration_drift() returned 'could not regenerate: source paths' before it ever measured the drift. The refusal
    # then said the wrong thing on every push of that tree - a pusher reads "could not regenerate" once, twice, and then
    # pushes by hand - which is how b6d04346 landed with QA_MATRIX.md and ROW_INDEX.md stale while the emitters had
    # already proved they were stale. It is a host subject (host_all.py:850) and runs in qa-gate.yml, so nothing is lost.
]


def regenerate():
    """Rewrite every generated document from the tree. Returns the emitters that failed, by name."""
    import subprocess
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    bad = []
    for name, cmd in EMITTERS:
        r = subprocess.run(cmd, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        tail = r.stdout.decode('utf-8', 'replace').strip().splitlines()
        print('prepush --regenerate: %s: %s' % (name, tail[-1] if tail else '(no output)'))
        if r.returncode != 0:
            bad.append(name)
    return bad


def regeneration_drift():
    """Regenerate the tree being pushed, then report what that changed. Empty means the pushed sha is self-consistent.

    A CHECK THAT RUNS PER COMMIT CANNOT CERTIFY A BATCH. On 2026-12-12 a six-commit batch went out where the first commit
    regenerated the documents correctly and the fifth grew pty_rows.sh, moving 34 line numbers in ROW_INDEX.md. Every
    commit was green when it was checked and the tip was never checked as a tree, so the batch shipped a red that a
    command could have fixed - the exact case the regeneration mode exists to stop. The test is QA's, made the program's
    rather than a habit: regenerate on the FINAL tree, and if that produces a different tree than the one about to be
    pushed, refuse and name the files.
    """
    import subprocess
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    bad = regenerate()
    # THE DRIFT IS MEASURED WHETHER OR NOT AN EMITTER FAILED. Returning early on a failed emitter made the drift
    # unmeasured and the message wrong at the same time: the caller printed "could not regenerate" for a tree whose
    # documents had in fact been regenerated and did disagree with it. Two different faults, two sentences.
    r = subprocess.run(['git', '-C', root, 'status', '--porcelain'], stdout=subprocess.PIPE)
    drift = [ln[3:] for ln in r.stdout.decode().splitlines() if ln.strip()]
    if bad:
        return ['could not regenerate: ' + ', '.join(bad)] + drift
    return drift


def build_verdict():
    """What this pass knows about the build, in words, on the verdict line itself.

    THE LINE USED TO SAY '[build NOT checked]' AND A READER READ '0 red'. On 2026-12-27 this pass measured 251 subjects
    and passed f559562e, a tree whose MainActivity.kt does not compile; CI answered with eight 'Unresolved reference'.
    The information was on the line and the meaning was not: '0 red' with '[build NOT checked]' is 0 red without a
    build. So the line carries a verdict from the same classifier the push gate uses, and it says which of three things
    is true: a build is needed, a build is not needed and why, or this box cannot tell - which is not a green.

    The build itself is not run here. There is no android.jar on this box, so the only compiler that sees this tree is
    CI's; tools/qa/build_gate.sh pushes the candidate sha to gate/<sha8> and reads that build before main moves.
    """
    try:
        done = subprocess.run(['bash', 'tools/qa/build_gate.sh', '--needed'],
                              capture_output=True, text=True, timeout=180)
    except Exception as exc:                                    # noqa: BLE001 - a verdict has to be produced anyway
        return '[build verdict unavailable: build_gate.sh could not run: %s]' % exc
    said = (done.stdout or '').strip().splitlines()
    said = said[-1] if said else ''
    if done.returncode == 0 and said.startswith('[build needed'):
        return said
    if done.returncode == 3 and said.startswith('[build not needed'):
        return said
    return '[build verdict unavailable: build_gate.sh exited %d]' % done.returncode


def main(argv):
    # A SELF-TEST IS NOT A PASS: host_all runs prepush.py --self-test as one of the pass's own subjects, so taking the lock
    # for it would have the pass refuse itself. Only an invocation that measures the tree holds the lock.
    if '--self-test' in argv or '--regenerate' in argv:
        return _main_locked(argv)
    lock = acquire_pass_lock()
    if lock is None:
        return LOCK_EXIT
    try:
        return _main_locked(argv)
    finally:
        release_pass_lock(lock)


def _main_locked(argv):
    # THE WALL DOES NOT KNOW WHICH FLAG STARTED THE PASS. This handler used to be installed inside the --summary branch
    # only, so a plain pass - the shape a person runs, and the shape that costs the most to lose - was killed with no
    # sentence and no record, and "run it again and it is recorded" was false for exactly the runs that needed it. Two
    # full passes were lost that way on 2026-12-21 before this line moved here. Every mode that runs subjects now passes
    # through this line first, so every mode that is killed says INCOMPLETE.
    import signal
    signal.signal(signal.SIGTERM, _incomplete)
    if '--self-test' in argv:
        return self_test()
    if '--regenerate' in argv:
        drift = regeneration_drift()
        if drift:
            print('prepush: RED - the generated documents did not agree with the tree and have been rewritten: %s'
                  % ', '.join(drift))
            print('prepush: commit them, then run this again - a second regeneration must be byte-identical')
            return 1
        print('prepush: regenerating the tree changed nothing, so it agrees with itself; running every check')
    if '--list-checks' not in argv:
        # THE BASE COMES FROM THE REMOTE BEFORE ANY RANGE IS COMPUTED. See fetch_base(): the gate judged a stale base on
        # 2026-12-22 and printed a green for a tree it had not looked at.
        rc = fetch_base()
        if rc != 0:
            return rc
    if '--summary' in argv:
        gone = missing()
        if gone:
            print('prepush: RED - %d subject(s) in host_all.CHECKS would not run here: %s'
                  % (len(gone), ', '.join(gone)))
            return 1
        return summary()
    if '--push' in argv:
        # A PUSH THAT CANNOT SKIP THE SET. The set runs here, and the push only happens if every subject is green: the
        # refusal is the tool's, not the caller's, because a caller that has to remember is the caller that got it wrong.
        i = argv.index('--push')
        rest = argv[i + 1:]
        if len(rest) != 3:
            print('prepush: --push needs <url> <branch> <sha>')
            return 2
        gone = missing()
        if gone:
            print('prepush: RED - %d subject(s) in host_all.CHECKS would not run here: %s'
                  % (len(gone), ', '.join(gone)))
            return 1
        drift = regeneration_drift()
        if drift:
            print('prepush: REFUSED to push - the tree at this sha would regenerate to something different: %s'
                  % ', '.join(drift))
            print('prepush: commit the regenerated files and push that sha instead')
            return 1
        rc = summary()
        if rc != 0:
            print('prepush: REFUSED to push - the set above is not green')
            return rc
        import subprocess
        return subprocess.call(['bash', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'push_sha.sh')] + rest)
    if '--list-checks' in argv:
        for n in derived():
            print(n)
        print('prepush: %d subject(s), derived from host_all.CHECKS' % len(derived()))
        return 0
    start = None
    if '--from' in argv:
        i = argv.index('--from')
        start = argv[i + 1] if i + 1 < len(argv) else ''
        names, skipped = chunk(registry(), start)
        if names is None:
            print('prepush: %r is not a subject in the registry' % start)
            return 2
        print('prepush: resuming at %s - %d subject(s) before it are NOT run here; the full set is %d'
              % (start, skipped, len(registry())))
    gone = missing()
    if gone:
        print('prepush: RED - %d subject(s) in host_all.CHECKS would not run here: %s'
              % (len(gone), ', '.join(gone)))
        return 1
    if start:
        # A CHUNK RUNS EXACTLY ITS CHUNK, AND IT RECORDS WHAT IT PROVES. host_all.main([]) runs the whole registry, so a
        # chunk that called it would print a start point and then quietly run everything - the same "smaller set than you
        # think" defect this file exists to stop, pointing the other way. The names are passed to summary() rather than
        # looped here, because a chunk that wrote no record was a resume with a blind spot: killed at the wall it left
        # nothing behind, so the next chunk started at the top of its own range and the pass could never be completed by
        # chunking either. Same wall, same record, same skip line as every other mode.
        print('prepush: chunk %s..end: %d subject(s), %d before it are not run here' % (start, len(names), skipped))
        return summary(names)
    # A PLAIN PASS IS THE RECORDED PASS. This branch used to hand the whole registry to host_all.main([]) in one call,
    # which has no per-subject result to write down and no place to skip a subject already proved green here - so a plain
    # pass could not resume at all, and a plain pass is what a person runs. The registry is still host_all's, in host_all's
    # order, and every subject is still host_all's own entry: summary() runs each one as host_all.main(['--only', n]),
    # which is the same call the chunk below makes.
    if '--resume' in argv:
        # AN EXPLICIT RESUME IS A CLAIM ABOUT THE RECORD, AND IT IS CHECKED BEFORE THE PASS RUNS. A plain pass carries the
        # record when it applies and says why when it does not; --resume says the record is supposed to be there, so a
        # pass that cannot carry it stops instead of quietly measuring the whole set from the first subject. The message
        # NAMES BOTH TREES: "mismatch" is the sentence that sent a reader after a bug that was not there.
        tree_now, pid_now = tree_id(), pass_id()
        if not load_record(None, tree_now, pid_now):
            import json as _j
            try:
                _rec = _j.load(open(RECORD, encoding='utf-8'))
            except Exception:
                _rec = None
            if not _rec:
                print('prepush: REFUSED - --resume was asked for and there is no record at %s, so this pass would start '
                      'at the first subject. Run without --resume to measure the whole set.' % RECORD)
            else:
                print('prepush: REFUSED - --resume was asked for and the record at %s was written for tree %s, and this '
                      'tree is %s. %sRun without --resume to measure the whole set.'
                      % (RECORD, str(_rec.get('tree')), tree_now,
                         '' if _rec.get('pass') == pid_now else
                         'The runner bytes changed too (%s then, %s here). '
                         % (str(_rec.get('pass'))[:12], pid_now[:12])))
            return 1
        print('prepush: --resume: the record applies to this exact tree (%s) and pass (%s); it is carried'
              % (tree_now, pid_now[:12]))
    print('prepush: running all %d subject(s) from host_all.CHECKS, in its order' % len(derived()))
    return summary()


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
