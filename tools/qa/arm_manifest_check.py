#!/usr/bin/env python3
"""Every preamble element an extracted arm needs is present, referenced, and still in the monolith.

WHY THIS EXISTS. On 2026-12-13 a caret extraction silently dropped F01-WELCOME-CLOSE and the key table, and nothing
noticed for a night. Both were repaired; the class was not covered. Measured on 2026-12-23 with a three-case tree: drop a
constant's assignment and keep its read and unassigned_reads_check reds; drop a guard AND the call that used it and
nothing on this tree reds - not unassigned_reads_check (no read is left to report), not lib_closure_check (it walks calls
to definitions, and a dropped guard is a definition with no call), not helper_defs_check (its universe is names defined
anywhere, and a dropped definition is nobody's call), not plain_copies_check (it counts copies against a budget and never
compares one to its source).

WHAT THIS IS NOT. Not an instrument that infers what an arm "needs". It is a template a person fills in at cut time - one
line per element - and a check that the filled template matches the tree. The manifest is the claim; this proves it.

THE TWO RULES DO DIFFERENT JOBS, AND THE CHECK NEEDS BOTH. Reachability (below) is what keeps this honest on correct
code: a name read only inside a function the arm never runs is not a name the arm needs, and counting it reds a manifest
that is right. But reachability SHRINKS when a call is dropped - an extraction that loses a guard together with its use
leaves the guard unreachable - so a manifest built from what the arm reaches would mark it `unused` and go green. Case C
would come back through the front door. What catches that is the completeness rule: every definition in the monolith must
have a line, decided by a person, with a reason. Reachability keeps the check honest; completeness is the part that catches
a drop.

SO THERE IS NO GENERATOR, ON PURPOSE, AND THERE MUST NOT BE ONE. A --generate mode that filled the unused lines from
reachability would turn this from a check into a description of the status quo: it would agree with the arm on the day the
arm lost an element, and the class this exists for would be uncovered again while the line stayed green. If someone wants
the next manifest, they copy this one and decide every line. A patch that adds a generator to this file should be refused
on this paragraph.

MANIFEST, tools/qa/arms/<arm>.manifest:
    # arm: tools/qa/anr_stall_cell.sh
    # monolith: tools/qa/run_f01_f22.sh
    need   const ADB    lib/dump.inc.sh     | the adb binary every device call goes through
    need   func  tapt   tools/qa/anr_stall_cell.sh | the tap that waits for its own effect
    unused const CTRL   -                  | the cell drives the load through monkey, not through chords
One line per definition in the monolith: verdict (need|unused), kind (const|func), name, where the definition must be
found (relative to the arm's directory, or a path under tools/qa; '-' for unused), and the reason, after the pipe. The
reason is required: an element nobody can say why the arm needs, or why it does not, is an element nobody can check.

EVERY DEFINITION GETS A LINE. That is the difference between a manifest and an extraction: a list built from what the arm
references cannot contain the guard that was dropped together with its use, because the drop leaves no reference behind.
So the checker also reads the monolith and refuses any definition in it that this file does not decide - and refuses a
"need" that is missing or unreferenced, and an "unused" that the arm does reference, because then the decision is wrong.

OUTPUT VOLUME IS NOT A MEASUREMENT
  One finding per assignment line is a bug in a checker, not a detail of its report. run_f01_f22.sh assigns ANRROW on six
  lines, so a single missing decision printed six times and the four real findings beside it read as noise: a checker
  whose output scales with the source's repetition rather than with its defects will hide the defects behind its own
  volume. Every finding here names one name once, and a manifest that decides it once satisfies it.

WHAT IT REFUSES
  1. An element with no definition in the arm's closure. The closure follows all three source forms this tree uses
     (`$(dirname "$0")`, `$(dirname "${BASH_SOURCE[0]}")`, and `$(cd "$(dirname "$0")" && pwd)`),
     `$(dirname "$0")/lib/x` and `$(dirname "${BASH_SOURCE[0]}")/lib/x`, because reading only one of them reports
     elements missing that are there - and a check that reds on correct code gets deleted.
  2. An element the arm never references. A definition carried along and never used is not the same as an element the arm
     needs; it hides the next drop behind a green line.
  3. An element the monolith no longer defines. A manifest is a claim about a cut that happened once; when the monolith
     renames or drops the element, the claim is stale and reds here rather than being copied into the next arm.
  4. A manifest with no reason on a line, or an element whose kind is neither const nor func.

USAGE
  arm_manifest_check.py [--arms tools/qa/arms] [--monolith-root .]
  arm_manifest_check.py --self-test
"""
import argparse
import glob
import os
import re
import shutil
import sys
import tempfile

# THE THREE SOURCE FORMS. The path always follows the last `)/` of the word, so one pattern reads all of them:
#   . "$(dirname "$0")/lib/x.inc.sh"
#   . "$(dirname "${BASH_SOURCE[0]}")/lib/x.inc.sh"
#   . "$(cd "$(dirname "$0")" && pwd)/lib/x.inc.sh"
SRC = re.compile(r'(?m)^\s*\.\s+"?(?:[^\n]*?\)/|\./)([^"\s]+)"?')


def closure(start):
    """The arm plus every file it sources, transitively, in all three source forms this tree uses.

    THE THIRD FORM IS THE ONE THAT MATTERED. `"$(dirname "$0")/lib/x.sh"` and `"$(dirname "${BASH_SOURCE[0]}")/lib/x.sh"`
    were read; `. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"` was not. caret_rows.sh sources its emitters that
    way, so its closure came back without row_cells.inc.sh and resm read as a name the arm references and no file
    defines - unrepresentable in a manifest, which is how this was found: by trying to write one for that arm.
    """
    seen, order = set(), []

    def visit(p):
        p = os.path.normpath(p)
        if p in seen or not os.path.exists(p):
            return
        seen.add(p)
        order.append(p)
        for m in SRC.finditer(open(p, encoding='utf-8', errors='replace').read()):
            visit(os.path.join(os.path.dirname(p), m.group(1)))

    visit(start)
    return order


def defined(path, kind, name):
    text = open(path, encoding='utf-8', errors='replace').read()
    if kind == 'const':
        # A MID-LINE ASSIGNMENT IS A DEFINITION. `adb logcat ... & LCPID=$!` and `if ...; then SAF12=...; fi` define the
        # name the row then reads, and requiring column 0 made three constants of a real arm undecidable: they could not
        # be `need` (not defined) and could not be `unused` (they are referenced), so a truthful manifest redded.
        return re.search(r'(?m)(?:^|[;&|]\s*|then\s+)' + re.escape(name) + r'=', text) is not None
    return re.search(r'(?m)^\s*(?:function\s+)?' + re.escape(name) + r'\(\)\s*\{', text) is not None


def _no_comments(text):
    """The file without comment-only lines and without trailing comments.

    A WORD IN A COMMENT IS NOT A REFERENCE. The first draft matched `status` and `ctrl` in prose - a sentence beginning
    "status ..." reads as a call in command position - and reported four elements as referenced that no line of code
    references at all. Comments are stripped before the reference search, the same rule wf_lint's judging pass uses.
    """
    out = []
    for line in text.split('\n'):
        s = line.lstrip()
        if s.startswith('#'):
            out.append('')
            continue
        i = line.find(' #')
        out.append(line[:i] if i >= 0 else line)
    return '\n'.join(out)


def referenced(path, kind, name, reach=None, allow_default=True):
    text = _no_comments(open(path, encoding='utf-8', errors='replace').read())
    if reach is not None:
        # keep only the arm's top-level lines and the bodies of functions it actually runs - for constants too: a
        # name read inside a function this arm never calls is not a name this arm needs
        fns = _functions(text)
        lines = text.split('\n')
        keep = [l for i, l in enumerate(lines)
                if (not any(a <= i <= b for a, b in fns.values()))
                or any(a <= i <= b and fn in reach for fn, (a, b) in fns.items())]
        text = '\n'.join(keep)
    if kind == 'const':
        if allow_default:
            return re.search(r'\$\{?' + re.escape(name) + r'\b', text) is not None
        # A READ THAT CARRIES ITS OWN FALLBACK IS NOT A USE. `${SAF12:-}` and `${ANRROW:-0}` are the arm working with the
        # name unset, which is the rule unassigned_reads_check already applies to reads with a default. Without this,
        # such a name is unrepresentable in a manifest: referenced, so it cannot be `unused`, and defined nowhere, so it
        # cannot be `need`. With it, `unused` is the honest verdict and the reason says which default carries it.
        for m in re.finditer(r'\$\{?' + re.escape(name) + r'\b', text):
            tail = text[m.end():m.end() + 2]
            if not (tail.startswith(':-') or tail.startswith(':=') or tail.startswith(':+') or tail.startswith(':}')):
                return True
        return False
    # A DEFINITION LINE IS NOT A CALL. Without this the name matches its own `name() {` line, every defined helper reads as
    # referenced, and the dropped-call case passes - which is the case this check exists for, so the arm would be green
    # with its guard gone. The definition lines are removed before the call search.
    # A CAPABILITY PROBE IS NOT A REFERENCE. `[ "$(type -t NAME)" = function ] && NAME ...` asks whether the helper is
    # there and handles both answers, so the arm is correct without it and the line must not read as a call. The probe
    # itself is removed before the call search, and the self-test proves the rule on a case that would otherwise red.
    body = '\n'.join(l for l in text.split('\n')
                     if not re.match(r'^\s*(?:function\s+)?' + re.escape(name) + r'\(\)\s*\{', l)
                     and 'type -t ' + name not in l)
    return re.search(r'(?m)(?:^|[;|&{]\s*|\bthen\s+|\belse\s+|\bdo\s+)' + re.escape(name) + r'\b', body) is not None


def _functions(text):
    """{name: (first_line_index, last_line_index)} for `name() {` at the start of a line, brace-balanced to the closing
    `}` at column 0 - the shape every lib in this tree uses."""
    lines = text.split('\n')
    out = {}
    for i, l in enumerate(lines):
        m = re.match(r'^\s*(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\(\)\s*\{', l)
        if not m:
            continue
        for j in range(i + 1, len(lines)):
            if re.match(r'^\}', lines[j]):
                out[m.group(1)] = (i, j)
                break
    return out


def reachable(files):
    """The functions the arm actually runs, from its top level down.

    A REFERENCE INSIDE A FUNCTION THE ARM NEVER CALLS IS NOT A REFERENCE. lib/ready.inc.sh defines edready(), which calls
    ctrl and status; the ANR cell sources that lib for fresh() and never calls edready(), so those two names are neither
    needed nor missing on this arm's path. Counting them made the checker refuse a correct manifest, which is the failure
    that gets a check baselined and then decorative - so reachability is computed rather than assumed: the arm's own
    top-level lines, then every function they call, transitively.
    """
    bodies = {}
    for f in files:
        text = _no_comments(open(f, encoding='utf-8', errors='replace').read())
        fns = _functions(text)
        lines = text.split('\n')
        top = [l for i, l in enumerate(lines)
               if not any(a <= i <= b for a, b in fns.values())]
        bodies[f] = (fns, lines, top)
    # the whole closure's function bodies are addressable by name, wherever they are defined
    known = {}
    for f, (fns, lines, top) in bodies.items():
        for name, (a, b) in fns.items():
            known.setdefault(name, []).append('\n'.join(lines[a:b + 1]))
    seen, work = set(), []
    for f, (fns, lines, top) in bodies.items():
        work.extend(top)
    while work:
        chunk = work.pop()
        for name in re.findall(r'(?m)(?:^|[;|&{]\s*|\bthen\s+|\belse\s+|\bdo\s+)([A-Za-z_][A-Za-z0-9_]*)', chunk):
            if name in known and name not in seen:
                seen.add(name)
                work.extend(known[name])
    return seen, known


def read_manifest(path):
    """({arm, monolith}, [(kind, name, where, why, lineno)])"""
    head, elems = {}, []
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        s = line.strip()
        if not s:
            continue
        if s.startswith('#'):
            m = re.match(r'#\s*(arm|monolith):\s*(\S+)', s)
            if m:
                head[m.group(1)] = m.group(2)
            continue
        body, _, why = s.partition('|')
        parts = body.split()
        if len(parts) != 4:
            elems.append(('?', '?', s, '', '', n))
            continue
        elems.append((parts[0], parts[1], parts[2], parts[3], why.strip(), n))
    return head, elems


def check(arms_dir='tools/qa/arms', root='.'):
    bad = []
    for path in sorted(glob.glob(os.path.join(root, arms_dir, '*.manifest'))):
        head, elems = read_manifest(path)
        rel = os.path.relpath(path, root)
        if 'arm' not in head or 'monolith' not in head:
            bad.append('%s: needs a "# arm:" line and a "# monolith:" line' % rel)
            continue
        arm = os.path.join(root, head['arm'])
        mono = os.path.join(root, head['monolith'])
        if not os.path.exists(arm):
            bad.append('%s: the arm %s does not exist' % (rel, head['arm']))
            continue
        if not os.path.exists(mono):
            bad.append('%s: the monolith %s does not exist' % (rel, head['monolith']))
            continue
        files = closure(arm)
        reach, _known = reachable(files)
        if not elems:
            bad.append('%s: no elements, so this manifest proves nothing' % rel)
        for verdict, kind, name, where, why, n in elems:
            at = '%s:%d' % (rel, n)
            if not why:
                bad.append('%s: %s has no reason after the pipe - an element nobody can say why the arm needs, or why it '
                           'does not, cannot be checked' % (at, name))
            if kind not in ('const', 'func'):
                bad.append('%s: kind must be const or func, got %r' % (at, kind))
                continue
            if verdict not in ('need', 'unused'):
                bad.append('%s: verdict must be need or unused, got %r' % (at, verdict))
                continue
            used_somewhere = any(referenced(f, kind, name, reach) for f in files)
            if verdict == 'unused':
                # A DEFAULTED READ DOES NOT MAKE `unused` WRONG. It is the arm handling the name being absent, so the
                # element is genuinely not needed - and saying so is what keeps the name representable at all.
                if any(referenced(f, kind, name, reach, allow_default=False) for f in files):
                    bad.append('%s: %s is marked unused and the arm\'s closure references it, so the decision is wrong'
                               % (at, name))
                continue
            # WHERE IS READ FROM THE ARM'S OWN DIRECTORY, whether it carries a path or is a bare file name: the manifest
            # describes the arm beside it, not the repo root, and a bare name resolved from the root reads as missing.
            spot = os.path.normpath(os.path.join(os.path.dirname(arm), where))
            if spot not in [os.path.normpath(f) for f in files]:
                bad.append('%s: %s says it is defined in %s, which is not in the arm\'s closure (%s)'
                           % (at, name, where, ', '.join(os.path.basename(f) for f in files)))
                continue
            if not defined(spot, kind, name):
                bad.append('%s: %s is not defined in %s - the element was dropped from the extraction'
                           % (at, name, os.path.basename(spot)))
            elif not used_somewhere:
                bad.append('%s: %s is defined in %s but nothing in the arm\'s closure references it - carried along, '
                           'not needed' % (at, name, os.path.basename(spot)))
            if not defined(mono, kind, name):
                bad.append('%s: the monolith no longer defines %s, so this line is a claim about a cut that no longer '
                           'matches its source' % (at, name))
        # EVERY DEFINITION DECIDED, BOTH WAYS.
        seen = {(k, n) for _, k, n, _, _, _ in elems if k in ('const', 'func')}
        for kind in ('const', 'func'):
            pat = r'(?m)^([A-Z][A-Z0-9_]{2,})=' if kind == 'const' else r'(?m)^([a-z_][a-z0-9_]*)\(\)\s*\{'
            # ONE FINDING PER NAME, NOT PER ASSIGNMENT LINE. run_f01_f22.sh assigns ANRROW on six lines (one per row
            # that sets it), so a missing decision reported itself six times - the same finding, repeated, which reads
            # as six holes and buries the five real ones beside it.
            for nm in dict.fromkeys(re.findall(pat, open(mono, encoding='utf-8', errors='replace').read())):
                if (kind, nm) not in seen:
                    bad.append('%s: the monolith defines %s %s and this manifest does not decide it - a definition with '
                               'no line is how a dropped element hides' % (rel, kind, nm))
    return bad


def self_test():
    d = tempfile.mkdtemp()
    try:
        qa = os.path.join(d, 'tools', 'qa')
        os.makedirs(os.path.join(qa, 'lib'))
        os.makedirs(os.path.join(qa, 'arms'))
        mono = os.path.join(qa, 'mono.sh')
        open(mono, 'w').write('ADB=adb\nKEYTABLE="a b"\nguard_ready() { [ -n "$KEYTABLE" ]; }\n')
        # TWO LIBS REACHED BY THE TWO DIFFERENT SOURCE FORMS THIS TREE USES. If the walker reads only one form, the element
        # defined in the other reads as missing and the check reds on correct code - the failure that gets a check
        # baselined and then decorative, so the resolution is proven here rather than assumed.
        open(os.path.join(qa, 'lib', 'by0.inc.sh'), 'w').write('ADB=${ADB:-adb}\n')
        open(os.path.join(qa, 'lib', 'bybs.inc.sh'), 'w').write('guard_ready() { [ -n "$ADB" ]; }\n')
        arm = os.path.join(qa, 'arm.sh')
        open(arm, 'w').write('#!/usr/bin/env bash\n'
                             '. "$(dirname "$0")/lib/by0.inc.sh"\n'
                             '. "$(dirname "${BASH_SOURCE[0]}")/lib/bybs.inc.sh"\n'
                             'guard_ready || exit 1\necho "$ADB"\n')
        man = os.path.join(qa, 'arms', 'arm.manifest')
        good = ('# arm: tools/qa/arm.sh\n# monolith: tools/qa/mono.sh\n'
                'need   const ADB          lib/by0.inc.sh    | the device binary every call goes through\n'
                'need   func  guard_ready  lib/bybs.inc.sh   | refuses to run when the precondition is not met\n'
                'unused const KEYTABLE     -                 | the monolith\'s own key table: this arm chords nothing\n')
        open(man, 'w').write(good)
        ok = True

        def expect(label, needle, want_needle=True):
            nonlocal ok
            bad = check('tools/qa/arms', d)
            hit = any(needle in b for b in bad)
            if hit != want_needle:
                print('  self-test: %s -> %s' % (label, bad or 'no findings'))
                ok = False

        expect('a complete manifest is green', 'no such text', want_needle=False)
        if check('tools/qa/arms', d):
            print('  self-test: the complete manifest is not green: %s' % check('tools/qa/arms', d))
            ok = False
        # THE CASE THE CLASS IS ABOUT: the guard and the call that used it, both gone.
        open(arm, 'w').write('#!/usr/bin/env bash\n. "$(dirname "$0")/lib/by0.inc.sh"\n'
                             '. "$(dirname "${BASH_SOURCE[0]}")/lib/bybs.inc.sh"\necho "$ADB"\n')
        expect('a dropped call is reported', 'nothing in the arm')
        # and the definition dropped while the call stays
        open(arm, 'w').write('#!/usr/bin/env bash\n. "$(dirname "$0")/lib/by0.inc.sh"\n'
                             '. "$(dirname "${BASH_SOURCE[0]}")/lib/bybs.inc.sh"\nguard_ready || exit 1\necho "$ADB"\n')
        open(os.path.join(qa, 'lib', 'bybs.inc.sh'), 'w').write('# the guard was dropped\n')
        expect('a dropped definition is reported', 'dropped from the extraction')
        open(os.path.join(qa, 'lib', 'bybs.inc.sh'), 'w').write('guard_ready() { [ -n "$ADB" ]; }\n')
        # A CAPABILITY PROBE IS NOT A REFERENCE: the arm asks whether the helper exists and is right either way.
        open(os.path.join(qa, 'lib', 'bybs.inc.sh'), 'w').write('guard_ready() { [ -n "$ADB" ]; }\n')
        open(arm, 'w').write('#!/usr/bin/env bash\n. "$(dirname "$0")/lib/by0.inc.sh"\n'
                             '. "$(dirname "${BASH_SOURCE[0]}")/lib/bybs.inc.sh"\nguard_ready || exit 1\necho "$ADB"\n'
                             'if [ "$(type -t optional_helper)" = function ]; then optional_helper; fi\n')
        open(man, 'w').write(good.replace('unused const KEYTABLE', 'unused func  optional_helper     -                 | '
                                          'optional by design: the arm asks whether it exists\nunused const KEYTABLE'))
        expect('a type -t probe is not a reference', 'the decision is wrong', want_needle=False)
        # a decision that is wrong: an element marked unused that the arm does reference
        open(man, 'w').write(good.replace('unused const KEYTABLE     -                 | the monolith\'s own key table: '
                                          'this arm chords nothing',
                                          'unused const ADB          -                 | wrong on purpose'))
        expect('an unused element the arm references is reported', 'the decision is wrong')
        # a definition with no line at all
        open(man, 'w').write(good.replace('unused const KEYTABLE     -                 | the monolith\'s own key table: '
                                          'this arm chords nothing\n', ''))
        expect('a monolith definition with no line is reported', 'does not decide it')
        # and a stale manifest: the monolith renames what the line names
        open(man, 'w').write(good)
        open(mono, 'w').write('ADB=adb\nKEYTABLE="a b"\nguard_now() { [ -n "$KEYTABLE" ]; }\n')
        expect('a stale manifest is reported', 'no longer defines')
        print('arm manifest self-test: %s' % ('passed' if ok else 'FAILED'))
        return 0 if ok else 1
    finally:
        shutil.rmtree(d, ignore_errors=True)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--arms', default='tools/qa/arms')
    ap.add_argument('--root', default='.')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    bad = check(a.arms, a.root)
    for b in bad:
        print(b)
    print('arm manifests: %d finding(s)' % len(bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
