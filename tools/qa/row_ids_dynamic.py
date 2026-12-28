#!/usr/bin/env python3
"""Dynamic row ids: the sites that build an id from a variable, and what they can be shown to emit.

WHY THIS EXISTS
    `res "RFILE-FOCUS-$1"` wrote one id for four arms and one for two more, and the duplicate counter could not see any
    of them: an id built from a variable is not a literal, so the readers that compare ids by name never meet it. The
    collision lived for months behind a green gate.

WHAT THIS DOES, AND WHAT IT REFUSES TO DO
    It does not read bash. It reads the two shapes that carry almost every dynamic id in this tree: a function that
    emits a row with `$N` in its first argument, and call sites that pass a literal word in position N. For each such
    site it prints the id it can be shown to emit, and for every site it cannot, it prints UNRESOLVED with the reason.
    UNRESOLVED is the number that matters: it is the size of the population nothing here can speak for.
"""
import glob
import os
import re
import sys

EMIT = re.compile(r'(?<![A-Za-z0-9_.$-])(res|resn|resm|resnc|row)\s+(?:"([^"]*)"|([^\s;]+))')
DEF = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')
PARAM = re.compile(r'\$\{?([1-9])\}?')


def bodies(text):
    """(name, start_line, body_text) for every `name() {` ... `}` in the file, one-liners included."""
    out = []
    lines = text.split('\n')
    i = 0
    while i < len(lines):
        m = DEF.match(lines[i])
        if not m:
            i += 1
            continue
        name = m.group(1)
        # brace depth from the definition line, so `f() { ...; }` and a 200-line body are the same shape
        depth = 0
        chunk = []
        j = i
        while j < len(lines):
            chunk.append(lines[j])
            depth += lines[j].count('{') - lines[j].count('}')
            if depth <= 0 and j >= i and '{' in ''.join(chunk):
                break
            j += 1
        out.append((name, i + 1, '\n'.join(chunk)))
        i = j + 1
    return out


def arg_of(m):
    return m.group(2) if m.group(2) is not None else m.group(3)


def scan_file(path):
    text = open(path, encoding='utf-8', errors='ignore').read()
    lines = text.split('\n')
    sites = []          # (line, template, param, funcname)
    for name, start, body in bodies(text):
        for k, bl in enumerate(body.split('\n')):
            if bl.lstrip().startswith('#'):
                continue
            for m in EMIT.finditer(bl):
                a = arg_of(m)
                if a is None or '$' not in a:
                    continue
                pm = PARAM.search(a)
                if not pm:
                    sites.append((start + k, a, None, name, m.group(1)))
                    continue
                sites.append((start + k, a, int(pm.group(1)), name, m.group(1)))
    # call sites: `name <literal>` anywhere in the file
    calls = {}
    for name, _, _ in bodies(text):
        # A CALL, NOT A WORD IN A SENTENCE. `echo '| FIXTURE | ... no row below could ...'` put the word `row` in the id
        # position and the reader took it for a call, which is the same shape that made `; tapt found and tapped a node=`
        # look like a tap. The rule here is the one tapt_effect_check already uses: the name in command position - start
        # of line, or after ; | ( { && || then do else.
        pat = re.compile(r'(?:^[ \t]*|[;&|({]\s*|\bthen\s+|\bdo\s+|\belse\s+|\|\|\s*|&&\s*)'
                         + re.escape(name) + r'\s+([^\s;)|&]+)')
        vals = []
        for no, ln in enumerate(lines, 1):
            if ln.lstrip().startswith('#'):
                continue
            for m in pat.finditer(ln):
                a = m.group(1).strip('"\'')
                vals.append((no, a))
        if vals:
            calls[name] = vals
    return sites, calls


def baseline(path):
    """dup=<N> ... unresolved=<M> - the two ceilings this run may not exceed."""
    vals = {}
    for line in open(path, encoding='utf-8'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        for k in ('dup', 'unresolved'):
            m = re.search(r'\b%s=(\d+)' % k, line)
            if m:
                vals[k] = int(m.group(1))
    return vals


def main(root, base=None):
    resolved, unresolved, dups = [], [], {}
    n = 0
    for f in sorted(glob.glob(os.path.join(root, '*_rows.sh'))):
        sites, calls = scan_file(f)
        for line, tmpl, param, fname, kind in sites:
            n += 1
            if param is None:
                unresolved.append((os.path.basename(f), line, tmpl, 'no $N in the id argument'))
                continue
            vals = calls.get(fname)
            if not vals:
                unresolved.append((os.path.basename(f), line, tmpl, 'no call site for %s()' % fname))
                continue
            bad = [v for _, v in vals if '$' in v]
            good = [v for _, v in vals if '$' not in v]
            if not good:
                unresolved.append((os.path.basename(f), line, tmpl, 'every call to %s() passes a variable' % fname))
                continue
            for no, v in vals:
                if '$' in v:
                    continue
                rid = PARAM.sub(lambda m: v if int(m.group(1)) == param else m.group(0), tmpl)
                resolved.append((os.path.basename(f), line, rid))
                dups.setdefault(rid, {}).setdefault((os.path.basename(f), no), (kind, fname, tmpl))
    print('dynamic row-id sites: %d' % n)
    print('resolved: %d ids from %d sites' % (len(set(r[2] for r in resolved)), len(resolved)))
    print('UNRESOLVED: %d sites' % len(unresolved))
    for f, line, tmpl, why in unresolved:
        print('  UNRESOLVED %s:%d %s  (%s)' % (f, line, tmpl[:50], why))
    # A DUP IS ONLY A COLLISION WHEN THE SAME KIND WRITES IT TWICE. resn and res under one id are the abstain and the
    # verdict of one row - mutually exclusive branches, and the tree writes them on purpose. Two `res` under one id in
    # different arms is what hid RFILE-FOCUS for months.
    # A PAIR OR A COLLISION IS DECIDED BY DISTANCE, AND THE DISTANCE IS PRINTED. Two calls to one emitter with the same
    # id a few lines apart are the pass and the fail of one row - `res_guarded X ... 1` then `... 0` in an if/else.
    # RFILE-FOCUS was six arms apart. The threshold is a heuristic and says so; what it must not do is hide the sites,
    # so every id is printed with the lines that wrote it.
    same, mixed, pairs = {}, {}, {}
    for k, v in dups.items():
        if len(v) < 2:
            continue
        # A CHAIN OF BRANCHES IS EVERY CALL WITHIN TEN LINES OF THE NEXT. Read on this tree: rotate_rows writes
        # F20-ROTATE-RESUME four times, every other line, in an if/elif/else; restore_enc writes R-ENC-16LE-FILE-GONE as
        # three resn guards under one dump_row. RFILE-FOCUS was arms 9, 41 and 47 lines apart, so the first gap passes and the chain breaks on the second. The gap, not the span, is
        # what separates them.
        nos = sorted(no for _, no in v)
        if all(b - a <= 10 for a, b in zip(nos, nos[1:])):
            pairs[k] = v
            continue
        # A COLLISION IS ONE ID COMPUTED FROM TWO CALL SITES. That is the RFILE-FOCUS shape: four arms passed the same
        # file name to one emitter and the id collided four ways while every reader stayed green. One emitter's guard
        # branches - res_guarded() writing resn three times with its own $1 - are keyed on the call site, so they cannot
        # produce a second entry and cannot be mistaken for a collision.
        kinds = set(x[0] for x in v.values())
        (same if len(kinds) == 1 else mixed)[k] = v
    # AN ID THAT IS NOT A NAME IS ITS OWN CATEGORY. `row below ...` puts an English word where an id belongs, so the
    # ledger holds a row nobody can name, group or find - it is not a collision (nothing is lost twice) and not a pair.
    # The rule is the tree's own id shape: uppercase, digits, dashes.
    NAME = re.compile(r'^[A-Z][A-Z0-9]*(?:[-_][A-Za-z0-9]+)*$')
    notname = sorted(set(r[2] for r in resolved if not NAME.match(r[2])))
    print('ids that are not names (an English word in the id position): %d' % len(notname))
    if notname:
        print('  NOT-A-NAME ' + ', '.join(notname[:12]))
    print('duplicate ids among resolved: %d same-kind (collision candidates), %d mixed-kind, %d in one '
          'row branch chain)' % (len(same), len(mixed), len(pairs)))
    rc = 0
    if base:
        b = baseline(base)
        print('dynamic ids: %d same-kind duplicate(s) against baseline %s, %d UNRESOLVED site(s) against baseline %s'
              % (len(same), b.get('dup', '?'), len(unresolved), b.get('unresolved', '?')))
        if b.get('dup') is None or b.get('unresolved') is None:
            print('  the baseline needs dup= and unresolved=')
            rc = 2
        elif len(same) > b['dup'] or len(unresolved) > b['unresolved']:
            print('  RED over the baseline - a ceiling here may only fall')
            rc = 1
    for k, v in sorted(same.items())[:15]:
        print('  DUP %-40s %s' % (k[:40], sorted(set((x[1], x[2][:28]) for x in v.values()))[:3]))
    for k, v in sorted(mixed.items())[:4]:
        print('  PAIR %-39s %s' % (k[:39], sorted(set(x[0] for x in v.values()))))
    return rc


if __name__ == '__main__':
    args = sys.argv[1:]
    root = '.'
    base = None
    if '--baseline' in args:
        i = args.index('--baseline')
        base = args[i + 1]
        args = args[:i] + args[i + 2:]
    if args:
        root = args[0]
    sys.exit(main(root, base))
