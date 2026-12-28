#!/usr/bin/env python3
"""Every needle a row reads must be witnessed by an artifact we hold, and every row must have passed since it changed.

WHY THIS EXISTS
  A precondition needle that cannot match hides a row forever. subfolder_restart_dirty.sh asked the folder dump for
  'sub/' from 2026-12-13, and the app renders a tree row as `text = row.name`, so the slash was never in a dump: the row
  read NO-SIGNAL "not run" on every run for three days while RD-RESTART and RD-DIRTY measured nothing behind it. The
  needle looked like a harness that could not read; it was a question nothing could ever answer yes to. The same shape
  one level up is a row that has not passed since the commit that changed it - a row reading MANUAL or NO-SIGNAL while
  its own text kept moving.

WHAT IT CHECKS, IN TWO TIERS
  A needle whose dump we hold an artifact of, that matches NONE of them        RED, naming the artifact it judged
  A needle whose dump we hold no artifact of at all                            DEBT, printed every run, never red
  A row whose ledgers at-or-after the commit that touched its script hold no PASS   RED, naming the ledgers
  A row with no ledger at-or-after that commit                                 DEBT

  Newest artifact only: an old dump that carried the text would otherwise excuse a needle that stopped matching. Debt is
  printed in every colour rather than kept out of the file, and the list can only shrink - a needle that becomes
  witnessable leaves it, and a needle that appears in no artifact reds.

WHAT IT CANNOT SEE
  It cannot tell a precondition from an assertion, which is why the red asks "matches nowhere" and not "matches in the
  wrong place": a needle that matches somewhere is a question the dump can answer, and whether the row asks it at the
  right moment is the row's own business.
  It only knows the artifacts under --artifacts, so a red is only as good as the run they came from - every red names
  the file it judged against, so it is reproducible by reading that file.
  Ledgers carry a harness sha and no timestamp, and a ledger written from a dirty tree is not evidence of any commit;
  such a ledger is refused by name rather than counted.

USAGE
  python3 tools/qa/needle_witness_check.py --needles [--artifacts DIR ...] [--scripts DIR]
  python3 tools/qa/needle_witness_check.py --since   [--ledgers DIR] [--scripts DIR]
  python3 tools/qa/needle_witness_check.py --self-test
"""
import datetime
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
# THE ALLOWANCE RULES ARE NOT REWRITTEN HERE. allowance_check.declarations is the reader the gate's aggregate uses and
# control_assert.allowance_until is the date rule the leg reader uses; a second copy of either is a rule the gate never
# runs, which is how two readers came to disagree about the same declaration.
from allowance_check import declarations  # noqa: E402
from control_assert import allowance_until  # noqa: E402
NEEDLE_RE = re.compile(r"\b(xml_has|node_bounds)\s+([A-Za-z0-9_.-]+)\s+'([^']*)'")
DYNAMIC_RE = re.compile(r"\b(xml_has|node_bounds)\s+([A-Za-z0-9_.-]+)\s+(\"|')\$")


def use_kind(line):
    """required, conditional or unknown - how the script uses this needle on this line.

    A NEEDLE THE SCRIPT REQUIRES IS THE ONE THAT HIDES A ROW. `xml_has X 'y' || { blocked ...; return 1; }` stops the
    row dead when it cannot match, which is the sub/ failure. `if xml_has X 'y'; then control_tap ...; fi` guards a step
    that may not be needed - bigfile_rows' three needles that match nothing are all of this kind, and the row passed
    because the tap it guards is optional. Judging both the same way would either red on every optional step or excuse
    the required one.
    """
    s = line.strip()
    if s.startswith('if ') or s.startswith('if!') or s.startswith('while ') or s.startswith('elif '):
        return 'conditional'
    m = NEEDLE_RE.search(line)
    tail = line[m.end():] if m else line
    # ONLY || IS A REQUIREMENT. `xml_has X 'y' && control_tap ...` runs the tap when the needle matches and carries on
    # when it does not, so the needle is a condition, not a gate; `... || { blocked ...; return 1; }` is the gate.
    # AND ONLY WHEN THE RIGHT SIDE FAILS THE ROW. `xml_has af 'Allow all files access' || return 0` is skipaf(): the
    # needle's absence means the dialog is not up and the helper returns success, so the needle is a condition. The gate
    # is `|| { blocked ... }` or `|| return 1` - the row stops and says why.
    if re.search(r"\|\|\s*\{?\s*(blocked|res\b|return 1|exit 1)", tail):
        return 'required'
    return 'unknown'


def read_needles(scripts_dir):
    """Every literal needle in the scripts, and every call site whose needle is not a literal."""
    needles, dynamic = [], []
    for name in sorted(os.listdir(scripts_dir)):
        if not name.endswith('.sh'):
            continue
        path = os.path.join(scripts_dir, name)
        try:
            lines = open(path, encoding='utf-8', errors='ignore').read().splitlines()
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            s = line.strip()
            if s.startswith('#'):
                continue
            for m in NEEDLE_RE.finditer(line):
                needles.append((name, n, m.group(2), m.group(3), use_kind(line)))
            if DYNAMIC_RE.search(line):
                dynamic.append((name, n, line.strip()[:90]))
    return needles, dynamic


def artifacts_for(dump, roots, script):
    """The newest <dump>.xml that came from a run of THIS script, by mtime. None when we hold none.

    THE SCRIPT HAS TO BE IN THE PATH. Dump names collide across scripts - af.xml is written by a dozen rows, and the
    first version of this judged term_pane_facts' 'Allow all files access' against bracket_rows' af.xml and called it a
    red. A witness is an artifact of the run that asked the question, so the artifact's path must name the script.
    """
    best = None
    for root in roots:
        for dirpath, _dirnames, filenames in os.walk(root):
            if dump + '.xml' not in filenames:
                continue
            p = os.path.join(dirpath, dump + '.xml')
            if script not in p:
                continue
            try:
                mt = os.path.getmtime(p)
            except OSError:
                continue
            if best is None or mt > best[0]:
                best = (mt, p)
    return best[1] if best else None


def newest_any_origin(dump, roots):
    """The newest <dump>.xml anywhere, whatever script it came from - used only to WITNESS, never to red."""
    best = None
    for root in roots:
        for dirpath, _dirnames, filenames in os.walk(root):
            if dump + '.xml' not in filenames:
                continue
            p = os.path.join(dirpath, dump + '.xml')
            try:
                mt = os.path.getmtime(p)
            except OSError:
                continue
            if best is None or mt > best[0]:
                best = (mt, p)
    return best[1] if best else None


def unowned_artifacts(roots, scripts_dir):
    """How many dump files we hold that name no script - the pool this check cannot judge a needle against."""
    names = set(n for n in os.listdir(scripts_dir) if n.endswith('.sh'))
    n = 0
    for root in roots:
        for dirpath, _dirnames, filenames in os.walk(root):
            for f in filenames:
                if f.endswith('.xml') and not any(s in os.path.join(dirpath, f) for s in names):
                    n += 1
    return n


def check_needles(scripts_dir, roots):
    needles, dynamic = read_needles(scripts_dir)
    reds, debt, judged = [], [], 0
    cache = {}
    for script, n, dump, needle, kind in needles:
        key = (dump, script)
        if key not in cache:
            cache[key] = artifacts_for(dump, roots, script)
        art = cache[key]
        if art is None:
            debt.append('%s:%d  no artifact of this script named %s.xml under %s  needle %r'
                        % (script, n, dump, ','.join(roots), needle))
            continue
        judged += 1
        try:
            body = open(art, encoding='utf-8', errors='ignore').read()
        except OSError as e:
            debt.append('%s:%d  artifact %s could not be read (%s)' % (script, n, art, e))
            continue
        if needle not in body:
            # A WITNESS FROM AN ARTIFACT WE CANNOT TIE TO A SCRIPT STILL WITNESSES. Extracted artifacts lose the script
            # name (an unzip into bf/ does), so the newest dump of a name can sit somewhere the path does not name the
            # script. That artifact can say yes - the needle does match a dump of this name - but it cannot say no, so it
            # excuses the red and is printed, never used to red.
            other = newest_any_origin(dump, roots)
            if other and other != art:
                try:
                    if needle in open(other, encoding='utf-8', errors='ignore').read():
                        debt.append('%s:%d  needle %r witnessed only by an artifact whose path names no script: %s'
                                    % (script, n, needle, other))
                        continue
                except OSError:
                    pass
            msg = '%s:%d  needle %r matches nothing in %s' % (script, n, needle, art)
            if kind == 'required':
                reds.append(msg)
            else:
                debt.append(msg + '  (%s use: the leg it guards has never run)' % kind)
    return reds, debt, dynamic, len(needles), judged


def rows_to_scripts(scripts_dir):
    """row id -> the scripts that emit it, by a literal first argument to res/resn."""
    out = {}
    emit = re.compile(r"\b(res|resn)\s+([A-Z0-9][A-Z0-9_-]*)")
    for name in sorted(os.listdir(scripts_dir)):
        if not name.endswith('.sh'):
            continue
        path = os.path.join(scripts_dir, name)
        try:
            lines = open(path, encoding='utf-8', errors='ignore').read().splitlines()
        except OSError:
            continue
        for line in lines:
            if line.strip().startswith('#'):
                continue
            for m in emit.finditer(line):
                out.setdefault(m.group(2), set()).add(name)
    return out


def git(args, cwd=None):
    # THE ROOT IS READ AT CALL TIME. A default of ROOT is bound once at import, so the self-test's scratch repo would
    # have been measured against this tree's history - which is exactly the class of bug this file exists to catch.
    p = subprocess.run(['git'] + args, cwd=cwd or ROOT, capture_output=True, text=True)
    return p.returncode, p.stdout.strip(), p.stderr.strip()


_NEWEST = {}


def newest_commit(paths):
    # MEMOISED BY THE SCRIPT SET: 682 rows are emitted by 130 scripts, so the same question is asked a dozen times over.
    key = tuple(sorted(paths))
    if key not in _NEWEST:
        rc, out, _ = git(['log', '-1', '--format=%H', '--'] + list(key))
        _NEWEST[key] = out if rc == 0 and out else None
    return _NEWEST[key]


def commit_time(sha):
    """The commit's own timestamp, cached - a cheap filter before the ancestry question is asked."""
    if sha not in _TIME:
        rc, out, _ = git(['show', '-s', '--format=%ct', sha])
        _TIME[sha] = int(out) if rc == 0 and out.strip().isdigit() else 0
    return _TIME[sha]


def read_ledger(path):
    """(harness sha or None, {row: verdict}) from a ledger's own header and rows."""
    sha, rows = None, {}
    try:
        lines = open(path, encoding='utf-8', errors='ignore').read().splitlines()
    except OSError:
        return None, rows
    for line in lines:
        if line.startswith('#'):
            m = re.search(r'harness ([0-9a-f]{40})', line)
            if m:
                sha = m.group(1)
            continue
        parts = line.split('\t')
        if len(parts) >= 2 and parts[0]:
            rows[parts[0]] = parts[1]
    return sha, rows


NODE_RE = re.compile(r"<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>")


def packages_matching(body, needle):
    """Every package whose nodes carry this needle - which window the needle actually names."""
    out = set()
    for m in NODE_RE.finditer(body):
        n = m.group(0)
        if needle not in n:
            continue
        pk = re.search(r'package="([^"]*)"', n)
        out.add(pk.group(1) if pk else '?')
    return out


def root_package(body):
    """The package of the window this dump IS, from its outermost node.

    THE ARTIFACT CAN PROVE ITS OWN WINDOW. A dump whose root node belongs to the system picker is a picture of the picker's
    window, so a bare word found inside it cannot be this app's UI - the same fact a script's package needle states, read
    from the evidence instead of from the script. That matters because the scripts that redded in run 49780024602 never
    asserted the picker's package at all: subfolder_switch.sh:217 'USE THIS FOLDER', :224 'ALLOW' and
    subfolder_back_to_root.sh:212 'ALLOW' are bare words on dumps whose own root is com.google.android.documentsui.
    """
    m = NODE_RE.search(body or '')
    if not m:
        return None
    pk = re.search(r'package="([^"]*)"', m.group(0))
    return pk.group(1) if pk else None


def dump_qualifications(needles):
    """(script, dump) -> the first line in that script that names that dump's own window.

    PER DUMP AND PER SCRIPT, NEVER GLOBAL: a script asserting the package of picker-confirm.xml says nothing about
    picker-open.xml, and one script's assertion says nothing about another's. That is the whole point of the key - the
    claim is "this dump is the picker's window", and it only covers the dump it was made on.
    """
    out = {}
    for script, n, dump, needle, kind in needles:
        if ('package="' in needle or 'resource-id="' in needle) and (script, dump) not in out:
            out[(script, dump)] = (n, needle)
    return out


def check_external(scripts_dir, roots):
    """A needle that names another app's window has to name that app.

    THE RULE, AND WHERE IT COMES FROM. Three guards in one night matched the wrong node: a folder dump asked for 'sub/'
    where the app renders `text = row.name`; the palette matched its own echo of what had been typed; and a picker guard
    asked for text="Files" when "Files" is the app's own explorer label. The first is caught by the needle check, the
    other two are the same shape - a bare word that also appears somewhere else. What is enforceable is not what a guard
    MEANT: it is that a needle naming a window outside this app must carry package="..." or resource-id="...". A bare
    word is not the name of anything.

    THE EVIDENCE DECIDES WHICH NEEDLES ARE EXTERNAL, not a list of words: the artifacts we hold are parsed for the nodes
    that carry each needle, and a needle that matches a node in a package that is not this app is external. A needle that
    also matches our own UI is ours and is left alone - 'flow.py' and 'Close palette' are this app's own words, and a
    rule that redded them would be the fourth guard matching the wrong thing.

    THE RULE IS SATISFIED BY THE DUMP, NOT ONLY BY THE NEEDLE. A bare needle on a dump whose own window the same script
    already names - `xml_has picker-open 'package="com.google.android.documentsui"'` three lines above `xml_has
    picker-open 'KpFlow'` - cannot be our app's UI, because the dump is proven to be the picker's. Redding it asks the
    same question twice and makes the class a per-needle edit: run 49780024602 redded on three bare picker words that
    predated the run (subfolder_switch.sh:217 'USE THIS FOLDER', :224 'ALLOW', subfolder_back_to_root.sh:212 'ALLOW'),
    which only surfaced once one job carried all four scripts' picker dumps. So a qualified dump accepts the bare needle
    and the acceptance is printed as a note, never silently: the reader sees which line proved the window. A bare needle
    on a dump the script does NOT name still reds - that is the self-test's other half, and without it this change would
    trade a red gate for a greener one that means less.
    """
    needles, _dynamic = read_needles(scripts_dir)
    qualified = dump_qualifications(needles)
    reds, judged, noted = [], set(), []
    cache = {}
    for script, n, dump, needle, kind in needles:
        if 'package="' in needle or 'resource-id="' in needle:
            continue
        key = (dump, script)
        if key not in cache:
            cache[key] = artifacts_for(dump, roots, script)
        art = cache[key]
        if art is None:
            continue
        try:
            body = open(art, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        pkgs = packages_matching(body, needle)
        if not pkgs:
            continue
        judged.add((script, needle))
        external = sorted(p for p in pkgs if p not in ('app.keyport.ide', '?'))
        if external and 'app.keyport.ide' not in pkgs:
            q = qualified.get((script, dump))
            if q:
                noted.append('%s:%d  needle %r names %s, and the same script names that dump\'s own window at :%d (%s), '
                             'so the dump is proven to be the picker\'s and the bare word cannot be this app\'s UI'
                             % (script, n, needle, ', '.join(external), q[0], q[1]))
                continue
            root = root_package(body)
            if root in external:
                noted.append('%s:%d  needle %r names %s, and %s is that dump\'s own root window, so the bare word cannot '
                             'be this app\'s UI' % (script, n, needle, ', '.join(external), root))
                continue
            reds.append('%s:%d  needle %r names %s, not this app, and carries no package= or resource-id= (judged '
                        'against %s)' % (script, n, needle, ', '.join(external), art))
    return reds, len(judged), noted


def live_allowances(scripts_dir):
    """{row id: the allowance's last day} for every declaration this tree carries that is still in date."""
    out = {}
    today = datetime.date.today()
    for name in sorted(os.listdir(scripts_dir)):
        if not name.endswith('.sh'):
            continue
        try:
            decls, _unexplained = declarations(os.path.join(scripts_dir, name))
        except Exception:
            continue
        for rid, block in decls:
            until = allowance_until(block)
            if until is None:
                continue
            try:
                d = datetime.date(*[int(x) for x in until.split('-')])
            except (ValueError, TypeError):
                continue
            if d >= today:
                out[rid] = until
    return out


_TIME = {}


def check_since(scripts_dir, ledgers_dir):
    reds, debt, refused = [], [], []
    live = live_allowances(scripts_dir)
    mapping = rows_to_scripts(scripts_dir)
    ledgers = []
    for name in sorted(os.listdir(ledgers_dir)):
        if not name.endswith('.tsv'):
            continue
        sha, rows = read_ledger(os.path.join(ledgers_dir, name))
        if not sha:
            refused.append(name)
            continue
        ledgers.append((name, sha, rows))
    for row in sorted(mapping):
        paths = [os.path.join('tools/qa', s) for s in sorted(mapping[row])]
        commit = newest_commit(paths)
        if not commit:
            debt.append('%s  no commit touches %s' % (row, ', '.join(sorted(mapping[row]))))
            continue
        # A CHEAP FILTER BEFORE THE ANCESTRY QUESTION. merge-base per (row, ledger) is 15,000 git calls on this tree and
        # took 44s; a ledger recorded before the row's commit cannot be at-or-after it, so its own timestamp settles most
        # pairs without git, and only the survivors ask the real question.
        ct = commit_time(commit)
        after = []
        for name, sha, rows in ledgers:
            if commit_time(sha) < ct:
                continue
            rc, _, _ = git(['merge-base', '--is-ancestor', commit, sha])
            if rc == 0:
                after.append((name, rows.get(row)))
        if not after:
            debt.append('%s  no ledger at-or-after %s (%s)' % (row, commit[:8], ', '.join(sorted(mapping[row]))))
            continue
        if any(v == 'PASS' for _n, v in after):
            continue
        # MANUAL IS NOT A RED, AND A DECLARED NO-SIGNAL IS DEBT. The matrix already distinguishes a row that could not be
        # measured from one that failed, and a row carrying a live no-signal declaration with its own date is a gap
        # somebody wrote down and allowance_check keeps in date. Neither is a row that has stopped passing since it
        # changed; both are rows we hold no verdict about. FAIL is a verdict, and an undeclared NO-SIGNAL is a row that
        # measured nothing and told nobody - those two are the reds.
        if any(v == 'FAIL' for _n, v in after):
            reds.append('%s  FAIL in a ledger at-or-after %s (%s): %s'
                        % (row, commit[:8], ', '.join(sorted(mapping[row])),
                           ', '.join('%s=%s' % (n, v) for n, v in after if v == 'FAIL')))
            continue
        if any(v == 'NO-SIGNAL' for _n, v in after):
            if row in live:
                debt.append('%s  NO-SIGNAL, declared with an allowance until %s' % (row, live[row]))
            else:
                reds.append('%s  NO-SIGNAL in a ledger at-or-after %s and no live declaration for it: %s'
                            % (row, commit[:8], ', '.join('%s=%s' % (n, v) for n, v in after if v == 'NO-SIGNAL')))
            continue
        # ABSENT IS NOT A VERDICT. A row that no ledger at-or-after its change mentions at all is a row we hold no
        # evidence about, which is debt for the same reason an unheld artifact is: the check cannot say yes or no, and
        # calling that a red would make every script nobody dispatched red on the day it was written.
        if all(v is None for _n, v in after):
            debt.append('%s  in none of %d ledger(s) at-or-after %s (%s) - no evidence either way'
                        % (row, len(after), commit[:8], ', '.join(sorted(mapping[row]))))
            continue
        # WHAT IS LEFT IS MANUAL, OR ABSENT FROM SOME LEDGERS AND MANUAL IN THE REST: the matrix's own word for a row
        # nobody could measure, which is debt with the ledgers named rather than a red.
        debt.append('%s  MANUAL in the ledger(s) at-or-after %s (%s): %s'
                    % (row, commit[:8], ', '.join(sorted(mapping[row])),
                       ', '.join('%s=%s' % (n, v or 'absent') for n, v in after)))
    return reds, debt, refused


# ---------------------------------------------------------------- self-test
def _mk(d, rel, text):
    p = os.path.join(d, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, 'w', encoding='utf-8') as f:
        f.write(text)
    return p


def self_test():
    import shutil
    import tempfile
    cases = []

    def case(name, want, got):
        cases.append((name, want, got))

    d = tempfile.mkdtemp(prefix='needle-witness-')
    try:
        s = os.path.join(d, 'qa')
        _mk(s, 'a_rows.sh',
            "xml_has list-root 'text=\"sub\"' || { blocked x 'y'; return 1; }\n"
            "xml_has list-root 'sub/' || { blocked x 'y'; return 1; }\n"
            "xml_has never-dumped 'anything'\n"
            "xml_has list-root \"$NEEDLE\"\n"
            "res ROW-ONE 1 'x'\n"
            "resn ROW-TWO 'why'\n")
        # THE FIXTURE ARTIFACT'S PATH NAMES THE SCRIPT, as a real one does (run/<script>-0/<out>/<dump>.xml): the check
        # refuses an artifact it cannot tie to the script that asked, so a fixture without the name would measure debt.
        art = os.path.join(d, 'art', 'a_rows.sh-0', 'out')
        _mk(art, 'list-root.xml', '<node text="sub" />')
        reds, debt, dynamic, total, judged = check_needles(s, [os.path.join(d, 'art')])
        case('a needle the artifact carries is not a red', [], [r for r in reds if "'text=\"sub\"'" in r])
        case('a needle the artifact does not carry reds and names the file',
             ['a_rows.sh:2  needle \'sub/\' matches nothing in %s' % os.path.join(art, 'list-root.xml')],
             [r for r in reds if "'sub/'" in r])
        case('a dump we hold no artifact of is debt, not a red', 1, len([x for x in debt if 'never-dumped' in x]))
        case('a non-literal needle is named as dynamic', 1, len(dynamic))
        case('every literal needle is counted', 3, total)

        # the row side, in a scratch repo so a sha means something
        r = os.path.join(d, 'repo')
        os.makedirs(os.path.join(r, 'tools', 'qa'))
        git(['init', '-q'], cwd=r)
        git(['config', 'user.email', 'a@b.c'], cwd=r)
        git(['config', 'user.name', 't'], cwd=r)
        _mk(r, 'tools/qa/rows.sh', "res ROW-ONE 1 'x'\nres ROW-TWO 1 'y'\n")
        git(['add', '-A'], cwd=r)
        git(['commit', '-qm', 'one'], cwd=r)
        _rc, first, _ = git(['rev-parse', 'HEAD'], cwd=r)
        _mk(r, 'tools/qa/rows.sh', "res ROW-ONE 1 'x'\nres ROW-TWO 1 'y'\n# edited\n")
        git(['add', '-A'], cwd=r)
        git(['commit', '-qm', 'two'], cwd=r)
        _rc, second, _ = git(['rev-parse', 'HEAD'], cwd=r)
        led = os.path.join(r, 'led')
        _mk(led, 'old.tsv', '# harness %s\nROW-ONE\tPASS\nROW-TWO\tPASS\n' % first)
        _mk(led, 'new.tsv', '# harness %s\nROW-ONE\tPASS\nROW-TWO\tMANUAL\n' % second)
        old_root = globals()['ROOT']
        globals()['ROOT'] = r
        try:
            reds2, debt2, refused = check_since(os.path.join(r, 'tools', 'qa'), led)
        finally:
            globals()['ROOT'] = old_root
        case('a row that passed after its change is not a red', [], [x for x in reds2 if x.startswith('ROW-ONE')])
        # MANUAL IS NOT A RED. ROW-TWO is MANUAL in the one ledger recorded after its script changed - the matrix's own
        # word for a row nobody could measure - so it is debt naming the ledger, and the red cases are FAIL and an
        # undeclared NO-SIGNAL. ONE LEDGER, NOT TWO: old.tsv was recorded at the commit BEFORE the change, and a ledger
        # from before the change says nothing about the text that changed.
        case('a row that is MANUAL after its change is not a red', [], [x for x in reds2 if x.startswith('ROW-TWO')])
        case('the same row is debt, naming the ledger and its verdict',
             ['ROW-TWO  MANUAL in the ledger(s) at-or-after %s (rows.sh): new.tsv=MANUAL' % second[:8]],
             [x for x in debt2 if x.startswith('ROW-TWO')])
        case('a ledger with no harness sha is refused by name', [], refused)

        # THE CHECK MUST BE BREAKABLE IN THE DIRECTION IT EXISTS FOR: with the matcher inverted, the same fixtures red.
        real = globals()['NEEDLE_RE']
        globals()['NEEDLE_RE'] = re.compile(r"\b(xml_has|node_bounds)\s+([A-Za-z0-9_]+)\s+'([^']*)'")
        try:
            class _M:
                def __init__(self, m):
                    self.m = m

                def group(self, i):
                    return {1: 'xml_has', 2: self.m.group(2), 3: self.m.group(3) + '\x00'}[i]

            class Inverted:
                def __init__(self, inner):
                    self.inner = inner

                def finditer(self, line):
                    for m in self.inner.finditer(line):
                        yield _M(m)

                def search(self, line):
                    return self.inner.search(line)
            globals()['NEEDLE_RE'] = Inverted(real)
            reds3, _d, _dy, _t, _j = check_needles(s, [os.path.join(d, 'art')])
        finally:
            globals()['NEEDLE_RE'] = real
        # WHICH RED NAMES THE WITNESSED NEEDLE, NOT HOW MANY. Written as a count of the reds that mention it, the flip
        # landed on "the reds that do not", which is also 1 here - the sabotage reds the second needle too, and the case
        # could not fail. The position says both things the count did: exactly one red names text="sub", and it is the
        # first one.
        case('a sabotaged matcher makes the witnessed needle red, so the case above can fail',
             [0], [i for i, x in enumerate(reds3) if 'text="sub"' in x])

        # A NEEDLE THAT NAMES ANOTHER APP HAS TO NAME IT. The bare word appears only in DocumentsUI's dialog, and this
        # script names a DIFFERENT dump's package, so nothing here proves picker-confirm.xml is the picker's window and
        # the bare needle reds. That is the half of the rule that keeps this from being a greener gate.
        ext_art = os.path.join(d, 'art2', 'b_rows.sh-0', 'out')
        _mk(ext_art, 'picker-confirm.xml',
            '<node text="" package="app.keyport.ide"><node text="ALLOW" '
            'package="com.google.android.documentsui" class="android.widget.Button" />'
            '<node text="inner.py" package="app.keyport.ide" class="android.widget.TextView" /></node>')
        _mk(ext_art, 'picker-open.xml',
            '<node text="KpFlow" package="com.google.android.documentsui" class="android.widget.TextView" />')
        _mk(s, 'b_rows.sh', "xml_has picker-open 'package=\"com.google.android.documentsui\"'\n"
                            "xml_has picker-confirm 'ALLOW'\n"
                            "xml_has picker-confirm 'inner.py'\n")
        ext_reds, ext_judged, ext_notes = check_external(s, [os.path.join(d, 'art2')])
        case('a bare word on a dump whose window the script does NOT name still reds',
             ["b_rows.sh:2  needle 'ALLOW' names com.google.android.documentsui, not this app, and carries no package= "
              "or resource-id= (judged against %s)" % os.path.join(ext_art, 'picker-confirm.xml')],
             [x for x in ext_reds if "'ALLOW'" in x])
        # the slice is already empty when there is nothing to skip: the guard was a comparison nothing could flip
        case('a qualified needle and one that is our own UI are not reds', [], ext_reds[1:])

        # AND THE OTHER HALF: THE SAME SCRIPT NAMING THAT DUMP'S OWN WINDOW ACCEPTS THE BARE WORD, as a printed note.
        # Run 49780024602 redded three bare picker words that predated it, only because one job finally carried all four
        # scripts' picker dumps; per-dump proof is what the row had already supplied.
        _mk(s, 'c_rows.sh', "xml_has picker-open 'package=\"com.google.android.documentsui\"'\n"
                            "xml_has picker-open 'KpFlow'\n")
        ext_art3 = os.path.join(d, 'art3', 'c_rows.sh-0', 'out')
        _mk(ext_art3, 'picker-open.xml',
            '<node text="KpFlow" package="com.google.android.documentsui" class="android.widget.TextView" />')
        ext_reds2, _j2, ext_notes2 = check_external(s, [os.path.join(d, 'art2'), os.path.join(d, 'art3')])
        case('a bare word on a dump whose window the same script names is accepted, not red',
             [], [x for x in ext_reds2 if "'KpFlow'" in x])
        case('and the acceptance is printed as a note naming the line that proved the window',
             1, len([x for x in ext_notes2 if "'KpFlow'" in x and ':1 (' in x]))

        # AND THE ARTIFACT CAN PROVE ITS OWN WINDOW, which is the case that actually broke run 49780024602: three bare picker
        # words in scripts that never asserted the picker's package at all. A dump whose root node belongs to the system
        # picker is a picture of the picker's window, so a bare word inside it cannot be this app's UI.
        _mk(s, 'd_rows.sh', "xml_has picker-open 'USE THIS FOLDER'\n")
        ext_art4 = os.path.join(d, 'art4', 'd_rows.sh-0', 'out')
        _mk(ext_art4, 'picker-open.xml',
            '<node text="" package="com.google.android.documentsui"><node text="USE THIS FOLDER" '
            'package="com.google.android.documentsui" class="android.widget.Button" /></node>')
        ext_reds4, _j4, ext_notes4 = check_external(s, [os.path.join(d, 'art4')])
        case('a bare word inside a dump whose own root is the picker is accepted, not red',
             [], ext_reds4)
        case('and that acceptance names the dump\'s own root as what proved it',
             1, len([x for x in ext_notes4 if 'USE THIS FOLDER' in x and 'own root window' in x]))

        # THE SUMMARY HAS TO COUNT THAT RED. Run 49772918185 printed the RED line above and closed with "0 red" and a
        # non-zero exit, because the count was taken from the literal-needle list alone. The whole --needles path is run
        # over the same fixture here, so a count that leaves the naming-another-app class out reads as a failure.
        p = subprocess.run([sys.executable, os.path.abspath(__file__), '--needles',
                            '--artifacts', os.path.join(d, 'art2'), '--scripts', s],
                           capture_output=True, text=True)
        last = (p.stdout.strip().splitlines() or [''])[-1]
        case('the summary counts a naming-another-app red rather than reading 0 red',
             True, (' 1 red ' in last and '1 naming another app' in last and p.returncode == 1))

        # AND A RUN THAT JUDGED NOTHING SAYS SO. Run 49789853360's landscape run judged 0 needles and the merge job wrote
        # that as a PASS; the row keys on this marker, so a summary that drops it turns a no-subject run green again.
        empty = os.path.join(d, 'art-empty')
        os.makedirs(empty, exist_ok=True)
        p0 = subprocess.run([sys.executable, os.path.abspath(__file__), '--needles',
                             '--artifacts', empty, '--scripts', s], capture_output=True, text=True)
        last0 = (p0.stdout.strip().splitlines() or [''])[-1]
        case('a run whose artifacts carry no needle says NOTHING JUDGED instead of reading like coverage',
             True, (' 0 judged against' in last0 and 'NOTHING JUDGED' in last0))
        case('and judging nothing is not a failure exit - the row reports it, the step does not red', 0, p0.returncode)
    finally:
        shutil.rmtree(d, ignore_errors=True)

    bad = 0
    for name, want, got in cases:
        ok = want == got
        print('  %-72s %s' % (name, 'ok' if ok else 'WRONG'))
        if not ok:
            bad += 1
            print('      want %r' % (want,))
            print('      got  %r' % (got,))
    print('needle witness self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def summary_line(total, scripts, judged, dump_names, reds, ext_reds, debt, dynamic, ext_judged):
    """The one line a reader believes. IT COUNTS BOTH KINDS OF RED.

    Run 49772918185: the step printed a RED line for a needle that names another app and then closed with "0 red", because
    this count was taken from the literal-needle list alone while check_external's reds were printed beside it and left out
    of the number. A summary that reads clean over a failing step is the defect every row in this tree is written against, so
    the count is the sum, the split is printed with it, and the self-test asserts the line over a fixture that has exactly
    one naming-another-app red.

    AND IT SAYS WHEN IT JUDGED NOTHING. Run 49789853360's landscape run closed with "0 judged against 20 dump name(s), 0 red"
    and the merge job wrote that as a PASS: the needles name the dumps the four R18 scripts write and a landscape run writes
    L*.xml, so every needle was debt and the witness had no subject. Green and empty is not green and covering, and this is
    the aggregate - the place a reader would least expect it. The marker below is what the workflow's row keys on to say
    NO-SIGNAL instead of PASS, and the self-test runs the whole --needles path over an empty artifact directory to hold it.
    """
    line = ('needle witness: %d literal needle(s) in %s, %d judged against %d dump name(s), %d red '
            '(%d literal needle(s), %d naming another app), %d debt, %d dynamic; %d needle(s) name another app and '
            '%d of those name it' %
            (total, os.path.basename(scripts), judged, dump_names, len(reds) + len(ext_reds), len(reds), len(ext_reds),
             len(debt), len(dynamic), ext_judged, ext_judged - len(ext_reds)))
    if judged == 0:
        line += ('; NOTHING JUDGED: none of this run\'s artifacts carry any of the %d literal needle(s), so no needle was '
                 'looked at and this line is not coverage of anything' % total)
    return line


def main(argv):
    mode = None
    roots, scripts, ledgers = [], os.path.join(ROOT, 'tools', 'qa'), os.path.join(ROOT, 'tools', 'qa', 'ledgers')
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ('--needles', '--since', '--self-test'):
            mode = a
        elif a == '--artifacts':
            i += 1
            roots.append(argv[i])
        elif a == '--scripts':
            i += 1
            scripts = argv[i]
        elif a == '--ledgers':
            i += 1
            ledgers = argv[i]
        i += 1
    if mode == '--self-test':
        return self_test()
    if mode == '--needles':
        if not roots:
            print('needle witness: --needles needs at least one --artifacts DIR to judge against', file=sys.stderr)
            return 2
        reds, debt, dynamic, total, judged = check_needles(scripts, roots)
        ext_reds, ext_judged, ext_notes = check_external(scripts, roots)
        for x in debt:
            print('  debt ' + x)
        for x in dynamic:
            print('  note %s:%d: a needle that is not a literal, not checkable: %s' % x)
        for x in ext_notes:
            print('  note ' + x)
        for x in reds:
            print('  RED ' + x)
        for x in ext_reds:
            print('  RED ' + x)
        print(summary_line(total, scripts, judged, len(set(n[2] for n in read_needles(scripts)[0])),
                           reds, ext_reds, debt, dynamic, ext_judged))
        return 1 if (reds or ext_reds) else 0
    if mode == '--since':
        reds, debt, refused = check_since(scripts, ledgers)
        for name in refused:
            print('  refused ledger %s: no harness sha in its header, so it is evidence of no commit' % name)
        for x in debt:
            print('  debt ' + x)
        for x in reds:
            print('  RED ' + x)
        print('needle witness: %d row(s) in %s, %d red, %d debt, %d refused ledger(s)'
              % (len(rows_to_scripts(scripts)), os.path.basename(scripts), len(reds), len(debt), len(refused)))
        return 1 if reds else 0
    print('needle witness: pass --needles, --since or --self-test', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
