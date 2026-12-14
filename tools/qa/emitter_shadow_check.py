#!/usr/bin/env python3
"""A script that sources the library which PROVIDES an emitter, and then defines its own, has replaced the gate silently.

WHY THIS EXISTS
  lib/row_cells.inc.sh's res/resm and lib/rows.inc.sh's resn are the emitters that check a row's evidence. Many scripts
  carry their own copy, and a copy does not merely drift: the local definition is later, so it wins, and the script still
  looks gated to anyone auditing the suite. That is the crashed() defect one layer out. For the reader there was a baseline
  enumerating every copy; for the emitter there was no check at all, which is why the copies accumulated in silence.

WHY THE PROVIDER MATTERS, AND WHY THIS CHECK USED TO BE WRONG
  The first version of this check reddened any script that sourced ANY gated lib and then defined its own res, resn or resm.
  It counted 29 such pairs across 24 files, and 25 of them shadowed nothing: neither library provides what the other does.
  lib/row_cells.inc.sh defines row_evidence_missing, row_flatten, res and resm and sources only row_window; lib/rows.inc.sh
  defines only resn and sources only row_window. Their mentions of each other are comments, not source lines. So a script
  that sources row_cells and defines its own resn replaces nothing - nothing in that file ever provided resn - and calling
  it shadowed was the check being wrong about the file.

  The rule is therefore per emitter, and the map is explicit: PROVIDERS names the one file that provides each emitter. A
  pair is a SHADOW when the file sources that file. Everything else is a PLAIN copy: a local definition of an emitter whose
  provider this file never sources, which is a real thing to know about (delete it and the emitter is undefined, the
  fling_probe finding) but is not a shadow and must not be counted as one. An emitter defined anywhere that the map does not
  name is its own finding: the map is stale, and a silent default would hide the next emitter the same way.

WHAT IT COUNTS, and the distinction is the one the batch runs on
  A COPY is an UNCONDITIONAL TOP-LEVEL definition of res, resn or resm - the line starts at column 0. Shadow and plain are
  both copies; the source line decides which.
  A REDIRECT is a CONDITIONAL override, indented inside an `if`, that routes rows to the shared emitter - fold_rows.sh:221
  is the only one: `if [ "$FIXOK" != 1 ]; then res() { resn "$1" "$2" "$FIXWHY"; }; fi`. It is live in both branches and
  deleting it would turn "nothing was measured" back into a verdict about a screen that was never on screen. Never a
  finding.
  A FIXTURE EMITTER is a definition inside a quoted heredoc body in a named self-test - host_gate_selftest.sh,
  table_selftest.sh, row_window_selftest.sh. A list rather than a heuristic: a heuristic that guesses which heredoc is open
  flags the wrong files when one file carries several.

  A SOURCE LINE IS CODE, NOT A MENTION. The libs are named in comments all over the suite - row_cells' own header tells a
  script keeping its body to call row_flatten, and this file's subject is mentioned by name in a dozen places - so the
  source set is read from lines that begin with `.` or `source` after the comment is stripped. A substring search over the
  whole file would have counted the comments, which is the defect the check exists to find, one layer in.

THE SHADOW LIST ONLY SHRINKS. A shadowed pair that is not on the baseline reds; a baselined pair that is no longer a shadow
reds too, so the list cannot outlive the work. Plain copies are counted and printed, not baselined: they are the deletion
batch's business, not a defect of this check.

USAGE
  python3 tools/qa/emitter_shadow_check.py [--scripts tools/qa] [--baseline PATH] [--list] [--self-test]
"""
import glob
import os
import re
import shutil
import sys
import tempfile

EMITTERS = ('res', 'resn', 'resm')
PROVIDERS = {'res': 'lib/row_cells.inc.sh', 'resm': 'lib/row_cells.inc.sh', 'resn': 'lib/rows.inc.sh'}
FIXTURES = ('host_gate_selftest.sh', 'table_selftest.sh', 'row_window_selftest.sh')
DEFAULT_BASELINE = 'emitter_shadow_baseline.txt'
TOP_LEVEL = re.compile(r'^(res|resn|resm)\(\)\s*\{')
SOURCE = re.compile(r'^\s*(?:\.|source)\s+.*?([A-Za-z0-9_]+\.inc\.sh)')


def heredoc_lines(lines):
    inside, tag, out = False, None, set()
    for n, line in enumerate(lines, 1):
        if inside:
            if line.strip() == tag:
                inside, tag = False, None
            else:
                out.add(n)
            continue
        m = re.search(r"<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?", line)
        if m:
            inside, tag = True, m.group(1)
    return out


def sourced_libs(text):
    """The lib/*.inc.sh files this script actually sources, from source lines only - a mention in a comment is not one."""
    out = set()
    for line in text.split('\n'):
        code = line.split(' #', 1)[0]
        if code.lstrip().startswith('#'):
            continue
        m = SOURCE.match(code)
        if m:
            out.add('lib/' + m.group(1))    # every include in this tree lives in lib/, so the basename is its identity
    return out


def lib_graph(qa):
    """{lib: {libs it sources}} for every lib/*.inc.sh - so a lib that sources a provider hands it on to its importers."""
    graph = {}
    for path in sorted(glob.glob(os.path.join(qa, 'lib', '*.inc.sh'))):
        rel = os.path.relpath(path, qa)
        graph[rel] = sourced_libs(open(path, errors='replace').read())
    return graph


def closure(libs, graph):
    """Every lib this set reaches through the libs themselves, not only the ones named in the script."""
    out, todo = set(libs), list(libs)
    while todo:
        for nxt in graph.get(todo.pop(), ()):
            if nxt not in out:
                out.add(nxt)
                todo.append(nxt)
    return out


def scan(qa):
    """({(file, emitter): line} for every copy, {file: {libs it reaches}}) - copies in libs and named fixtures excluded."""
    found, sources = {}, {}
    graph = lib_graph(qa)
    for path in sorted(glob.glob(os.path.join(qa, '**', '*.sh'), recursive=True)):
        rel = os.path.relpath(path, qa)
        if rel.startswith('lib' + os.sep) or os.path.basename(rel) in FIXTURES:
            continue
        text = open(path, errors='replace').read()
        sources[rel] = closure(sourced_libs(text), graph)
        lines = text.split('\n')
        body = heredoc_lines(lines)
        for n, line in enumerate(lines, 1):
            m = TOP_LEVEL.match(line)
            if m and n not in body:
                found[(rel, m.group(1))] = n
    return found, sources


def classify(found, sources):
    """(shadowed, plain, unknown) - shadowed only where the file sources the lib that provides THAT emitter."""
    shadowed, plain, unknown = {}, {}, {}
    for (rel, emitter), n in found.items():
        provider = PROVIDERS.get(emitter)
        if provider is None:
            unknown[(rel, emitter)] = n
        elif provider in sources.get(rel, set()):
            shadowed[(rel, emitter)] = n
        else:
            plain[(rel, emitter)] = n
    return shadowed, plain, unknown


def load_baseline(path):
    out = {}
    if not os.path.isfile(path):
        return out
    for line in open(path, errors='replace'):
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 2:
            raise SystemExit('%s: an entry is "<file> <emitter> [what moves it]"' % path)
        out[(parts[0], parts[1])] = ' '.join(parts[2:])
    return out


def run(qa, baseline_path, list_only=False):
    found, sources = scan(qa)
    shadowed, plain, unknown = classify(found, sources)
    base = load_baseline(baseline_path)
    new = sorted(k for k in shadowed if k not in base)
    stale = sorted(k for k in base if k not in shadowed)
    if list_only:
        for (f, e), n in sorted(found.items()):
            cls = 'SHADOW' if (f, e) in shadowed else ('PLAIN ' if (f, e) in plain else 'UNKNOWN')
            print('%-34s %-5s :%-4d %s%s' % (f, e, n, cls, '   NEW' if (f, e) in new else ''))
        print('%d shadowed pair(s) in %d file(s), %d baselined; %d plain pair(s); %d pair(s) in all'
              % (len(shadowed), len({f for f, _ in shadowed}), len(base), len(plain), len(found)))
        return 0
    for f, e in new:
        print('::error file=tools/qa/%s,line=%d::sources %s, which provides %s(), and then defines its own - the local '
              'definition wins and the evidence gate never runs in this script'
              % (f, shadowed[(f, e)], PROVIDERS[e], e))
    for f, e in stale:
        print('::error file=tools/qa/%s::is on the shadow baseline for %s() and there is no such shadow any more - either '
              'the definition is gone, or the file no longer sources %s, which is what provides %s(). Take the line out, '
              'the list only shrinks' % (f, e, PROVIDERS.get(e, 'the lib'), e))
    for f, e in sorted(unknown):
        print('::error file=tools/qa/%s,line=%d::defines %s(), which the provider map does not name - add the file that '
              'provides it to PROVIDERS, so this check can tell a shadow from a plain copy' % (f, unknown[(f, e)], e))
    if new or stale or unknown:
        print('emitter shadow: %d shadowed pair(s) in %d file(s), %d new, %d baseline entr(ies) that no longer match, '
              '%d emitter(s) the provider map does not name'
              % (len(shadowed), len({f for f, _ in shadowed}), len(new), len(stale), len(unknown)))
        return 1
    print('emitter shadow: %d shadowed pair(s) in %d file(s), every one a named entry in the baseline; %d plain pair(s) '
          'whose provider the file does not source; %d pair(s) in %d file(s) in all; no new one'
          % (len(shadowed), len({f for f, _ in shadowed}), len(plain), len(found), len({f for f, _ in found})))
    return 0


def self_test():
    root = tempfile.mkdtemp()
    cases = []

    def build(files, baseline=''):
        shutil.rmtree(root, ignore_errors=True)
        qa = os.path.join(root, 'tools', 'qa')
        os.makedirs(os.path.join(qa, 'lib'))
        for name, body in files.items():
            target = os.path.join(qa, name)
            os.makedirs(os.path.dirname(target) or qa, exist_ok=True)
            with open(target, 'w') as f:
                f.write(body)
        b = os.path.join(qa, DEFAULT_BASELINE)
        with open(b, 'w') as f:
            f.write(baseline)
        return b, qa

    row_cells = '. "$(dirname "$0")/lib/row_cells.inc.sh"\n'
    rows = '. "$(dirname "$0")/lib/rows.inc.sh"\n'
    shadow = row_cells + 'res() { echo hi; }\n'
    redirect = row_cells + 'if [ "$FIXOK" != 1 ]; then\n  res() { resn "$1"; }\nfi\n'
    plain = 'res() { echo hi; }\n'

    b, q = build({'a_rows.sh': shadow})
    cases.append((run(q, b) == 1, 'a file that sources the provider and redefines its emitter reds'))
    b, q = build({'a_rows.sh': shadow}, 'a_rows.sh res  # rides the batch\n')
    cases.append((run(q, b) == 0, 'the same copy, baselined, is clean'))
    b, q = build({'a_rows.sh': redirect})
    cases.append((run(q, b) == 0, 'a conditional redirect is not a finding'))
    b, q = build({'a_rows.sh': plain})
    cases.append((run(q, b) == 0, 'a copy in a script that sources no lib is not this check\'s finding'))
    b, q = build({'a_rows.sh': row_cells + 'resn() { echo hi; }\n'})
    cases.append((run(q, b) == 0, 'a file that sources row_cells and defines its own resn shadows NOTHING - resn\'s '
                                 'provider is rows.inc.sh, and this is the 21-file case that must not red'))
    b, q = build({'a_rows.sh': rows + 'resn() { echo hi; }\n'})
    cases.append((run(q, b) == 1, 'the same definition, in a file that sources rows.inc.sh, does red'))
    b, q = build({'a_rows.sh': rows + 'res() { echo hi; }\n'})
    cases.append((run(q, b) == 0, 'and sourcing rows.inc.sh does not make a res() copy a shadow - row_cells provides res'))
    b, q = build({'a_rows.sh': '# this file used to source lib/row_cells.inc.sh and call res()\nres() { echo hi; }\n'})
    cases.append((run(q, b) == 0, 'a lib named in a COMMENT is not a source line (the substring defect, one layer in)'))
    b, q = build({'a_rows.sh': row_cells + 'resq() { echo hi; }\n'})
    cases.append((run(q, b) == 0, 'a definition the map does not name is not silently classified'))
    b, q = build({'a_rows.sh': '. "$(dirname "$0")/lib/base.inc.sh"\nresn() { echo hi; }\n',
                  'lib/base.inc.sh': '. "$(dirname "${BASH_SOURCE[0]}")/rows.inc.sh"\n'})
    cases.append((run(q, b) == 1, "a lib that sources the provider hands it on: the importer's resn() is a shadow too"))
    b, q = build({'a_rows.sh': plain_copy()}, 'a_rows.sh res  # gone now\n')
    cases.append((run(q, b) == 1, 'a baselined pair that no longer shadows reds, so the list only shrinks'))
    b, q = build({'row_window_selftest.sh': shadow})
    cases.append((run(q, b) == 0, 'a named fixture self-test is exempt'))
    shutil.rmtree(root, ignore_errors=True)
    bad = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    print('emitter shadow self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def plain_copy():
    """A file whose copy the baseline names but which no longer shadows anything: it sources no provider at all."""
    return 'res() { echo hi; }\n'


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = 'tools/qa'
    if '--scripts' in argv:
        root = argv[argv.index('--scripts') + 1]
    baseline = os.path.join(root, DEFAULT_BASELINE)
    if '--baseline' in argv:
        baseline = argv[argv.index('--baseline') + 1]
    return run(root, baseline, '--list' in argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
