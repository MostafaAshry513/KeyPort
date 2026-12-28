#!/usr/bin/env python3
"""Count emitter calls whose evidence/reason slot is a BARE artifact filename, per script.

WHY THE NUMBER NEEDS THIS FILE. "35 cells" travelled through four reports today before anyone could re-derive it, and the
"111 local writer definitions" before it lived for a week for the same reason: a count with no command beside it is a
claim. This is the command. Run it from the repository root:

    python3 tools/qa/bare_evidence.py

The number it prints is a CALL-SITE census, so it does not fall when a writer starts asking whether the file exists - the
call sites are the same. What falls is the count of cells whose WRITER does not ask, which is a different measurement and
needs the writer's body read.

The defect is not the bare name - row_evidence_missing resolves a bare name in $OUT on purpose.
It is a writer that never asks whether that name was written. So this counts the call sites, per
writer, and says which of the two populations each script's writer sits in.
"""
import re, glob, collections
BARE = re.compile(r'^["\']?([A-Za-z0-9_][A-Za-z0-9_.-]*\.(?:png|xml|txt|json|log))["\']?$')
CALL = re.compile(r'(?m)^\s*(resn|res|resm|precondition_row|resnc)\s+(.*)$')
def split_args(s):
    out, cur, q = [], '', None
    for ch in s:
        if q:
            cur += ch
            if ch == q: q = None
        elif ch in '"\'':
            q = ch; cur += ch
        elif ch == ' ':
            if cur: out.append(cur); cur = ''
        else: cur += ch
    if cur: out.append(cur)
    return out
per = collections.Counter(); tot = collections.Counter()
for f in sorted(glob.glob('tools/qa/*.sh')):
    s = open(f, encoding='utf-8', errors='ignore').read()
    for m in CALL.finditer(s):
        fn, rest = m.group(1), m.group(2).rstrip()
        a = split_args(rest)
        idx = {'resn': 2, 'res': 3, 'resm': 3, 'resnc': 2, 'precondition_row': 2}[fn]
        if len(a) <= idx: continue
        tot[f.split('/')[-1]] += 1
        if BARE.match(a[idx]): per[f.split('/')[-1]] += 1
print('bare-filename evidence/reason cells: %d in %d scripts' % (sum(per.values()), len(per)))
for k, v in per.most_common(): print('  %-28s %d of %d emitter calls' % (k, v, tot[k]))
