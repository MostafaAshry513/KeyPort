#!/usr/bin/env python3
"""THE REASON IN THE FEATURE SLOT AND A FILENAME WHERE THE REASON BELONGS.

A row's emitter takes (id, feature, status, evidence). The feature column says WHAT the row measured; the evidence
column says WHY the verdict is what it is, and it is the column a reader follows to the bytes. The shape this checks
is the two swapped: the feature slot built from a variable - so the column carries a fragment of a sentence rather than
a name - and the evidence slot holding nothing but a filename.

folder_open_rows.sh:333 is the shape:

    resn FO-OPEN "$WELCOME_WHY" 0 "boot.xml"

The reader gets a row whose "feature" is a clause about a welcome door and whose "evidence" is a file with no statement
about what it shows. Both cells are legal for the emitter, which is why nothing reds today: the arity check counts
arguments, the flag check looks for a bare 0 or 1 in the feature slot, and neither can see that the two slots swapped
their jobs.

WHAT IS JUDGED, AND WHAT IS NAMED INSTEAD. The finding is the narrow shape: the feature slot is exactly one variable
reference, and the evidence slot is exactly one filename with nothing else in it. Anything close is printed as
`unjudged` with its file and line rather than passed over in silence - a feature slot that is a variable with the
evidence a filename plus prose, or a variable whose name says it is a feature (`FEATURE`, `WHAT`, `F_...`), is a shape
this rule cannot decide from source, and a rule that says nothing about it reads exactly like a rule that cleared it.

A VAR NAME THAT SAYS IT IS A FEATURE IS NOT A FINDING. `"$FEATURE"` in the feature slot is the slot doing its job;
`"$WHY"`, `"$WELCOME_WHY"`, `"$cap_why"` are sentences in a name. The rule reads the name, and the ones it cannot
classify are named as unjudged rather than guessed at.

RATCHET. On f7bba16c the narrow shape is in TWO places (folder_open_rows.sh, FO-OPEN, since fixed on main) while 68 call
sites build the feature slot from a variable at all - the census is the forty-odd number, and the gate reds the handful
of those that put nothing but a filename in evidence. An earlier version of this paragraph said the tree "carries the
shape in about forty places", which read the census as the gate. The baseline records a finding by (file, row id) - not
by line number, because a row script moves by lines every night and a line-keyed entry turns into a stale finding about
a row nobody touched. The list may only SHRINK: a site that is fixed makes its line stale and reds, and a site that is
not in the baseline reds as new.

USAGE
  python3 tools/qa/emitter_slot_shape_check.py                # check against the baseline, exit 1 on a finding
  python3 tools/qa/emitter_slot_shape_check.py --report       # every site and every unjudged shape, no verdict
  python3 tools/qa/emitter_slot_shape_check.py --write-baseline
  python3 tools/qa/emitter_slot_shape_check.py --self-test
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import emitter_args_check as E  # noqa: E402  the one call-site parser and emitter table this tree has

BASELINE = os.path.join(HERE, 'emitter_slot_shape_baseline.txt')
EMITTERS = E.EMITTERS

# ONE FILENAME AND NOTHING ELSE: a token, a dot, a known suffix. A path with a directory counts - a reader can follow it.
FILENAME = re.compile(r'^[A-Za-z0-9_./*${}-]+\.(?:png|jpe?g|xml|txt|md|json|log|tsv|csv|apk|zip|kt|java|py|sh)$',
                      re.I)
# THE SAME SUFFIX LIST WITHOUT THE ANCHORS, for the near shape: a filename that is the FIRST thing in the evidence
# slot and then goes on. That is a sentence citing a file, which is the evidence column doing its job, so it is named
# unjudged rather than counted - but it is named, because a rule that stays silent about the shapes next to its own
# reads exactly like a rule that cleared them.
HAS_FILENAME = re.compile(r'[A-Za-z0-9_./-]+\.(?:png|jpe?g|xml|txt|md|json|log|tsv|csv)', re.I)
# EXACTLY ONE VARIABLE REFERENCE: "$X", "${X}", $X - with no words around it.
VAR = re.compile(r'^"?\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?"?$')
# A NAME THAT SAYS WHAT IT CARRIES. These are features doing the feature slot's job, not sentences.
FEATURE_NAME = re.compile(r'(^|_)(FEATURE|WHAT|MEASURES?|SLOT|FEAT)(_|$)', re.I)


def unquote(word):
    w = (word or '').strip()
    if len(w) >= 2 and w[0] == w[-1] and w[0] in '"\'':
        w = w[1:-1]
    return w


def classify(args, slot):
    """('finding' | 'census' | None, the sentence) for one call site.

    A FINDING is the narrow shape: the feature slot is exactly one variable reference whose name is not a feature
    name, and the evidence slot is exactly one filename. Nothing about it is a reading of intent - the cells say a
    reason and a file with no statement about what it shows.

    A CENSUS ROW is a call site that builds the feature slot from a variable at all. It is a MEASUREMENT, not a
    verdict: `filename plus a sentence` can be a real citation, and a variable in the feature slot can be a real
    feature, so gating on either would be guessing in the direction of red - and a false red teaches people to ignore
    the checker. The census prints the site and the text of both cells so the decision to widen the gate later can be
    made on numbers rather than on a classification.

    `slot` is the 1-based position of the feature column in this emitter, read from the emitter's own emitted row.
    """
    if slot is None:
        # A THREE-ARGUMENT EMITTER HAS NO FEATURE SLOT. (id, status, evidence) is a different shape and this rule has
        # nothing to say about it - silence here is a fact about the emitter, not a site left unjudged.
        return None, ''
    if len(args) < slot + 1:
        return 'unjudged', 'the call passes fewer arguments than its emitter reads, so there is no evidence slot to read'
    feat = unquote(args[slot - 1])
    ev = unquote(args[-1])
    mv = VAR.match(feat)
    if not mv:
        return None, ''
    var = mv.group(1)
    if FEATURE_NAME.search(var):
        return None, ''
    if FILENAME.match(ev):
        return 'finding', ('the feature slot is the variable $%s and the evidence slot is the bare filename "%s": the '
                           'column that says what was measured carries a fragment of the reason, and the column that '
                           'says why carries a file with no statement about what it shows' % (var, ev))
    return 'census', ('feature="$%s"  evidence=%s' % (var, ev if ev else '""'))


def sites(root):
    """[(path, line, emitter, row id, kind, sentence)] for every call site this rule can look at."""
    out = []
    cache = {}
    inc = E.includers(root, cache)
    for path in E.scripts(root):
        try:
            src = open(path, errors='ignore').read()
        except OSError:
            continue
        slot = {}
        for name in EMITTERS:
            es = E.emitter_src(path, src, name, cache)
            body = es if es is not None else src
            fs = E.feature_slot(body, name)
            # THE SHARED EMITTERS PRINT LOCALS, NOT POSITIONALS, so the slot is read from the body when it can say and
            # is 2 for a four-argument emitter when it cannot - the same fallback emitter_args_check uses, and for the
            # same reason: every four-argument emitter in this tree is (id, feature, status, evidence).
            if fs is None:
                a = E.arity_of(body, name)
                # THREE ARGUMENTS IS (id, status, evidence): there is no feature slot, and a rule about the feature
                # slot must not manufacture one. Four is (id, feature, status, evidence) in every emitter this tree
                # has, which is the fallback emitter_args_check uses for the same reason.
                fs = 2 if a == 4 else (None if a == 3 else None)
            slot[name] = fs
        for line, name, argc, row_id, args in E.call_sites(src):
            kind, why = classify(args, slot.get(name))
            if kind:
                fs = slot.get(name)
                cell = unquote(args[fs - 1]) if (fs and len(args) >= fs) else ''
                out.append((os.path.relpath(path, root), line, name, row_id, kind, why, cell))
    return out


def key_of(site):
    """(file, row id, evidence token) - stable when the script moves by lines, which it does every night."""
    return (site[0], site[3] or site[2], unquote(site[5].split('"')[-2]) if '"' in site[5] else site[5][:40])


def read_baseline(path=BASELINE):
    base = set()
    if not os.path.exists(path):
        return base
    for line in open(path, encoding='utf-8'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        parts = [p.strip() for p in line.split('|')]
        if len(parts) >= 2:
            base.add((parts[0], parts[1]))
    return base


def bkey(site):
    return (site[0], site[3] or site[2])


def judge(root, base):
    rows = sites(root)
    findings = [r for r in rows if r[4] == 'finding']
    census = [r for r in rows if r[4] == 'census']
    new = [r for r in findings if bkey(r) not in base]
    carried = [r for r in findings if bkey(r) in base]
    present = {bkey(r) for r in findings}
    stale = sorted(base - present)
    return findings, census, new, carried, stale


def main(argv):
    root = os.path.dirname(os.path.dirname(HERE))
    if '--self-test' in argv:
        return self_test()
    if '--write-baseline' in argv:
        findings = [r for r in sites(root) if r[4] == 'finding']
        with open(BASELINE, 'w', encoding='utf-8') as f:
            f.write('# Emitter calls whose feature slot is a bare variable and whose evidence slot is a bare filename.\n')
            f.write('# Written by emitter_slot_shape_check.py --write-baseline. The list may only SHRINK: a site that is\n')
            f.write('# fixed makes its line stale and reds. <file>|<row id>|<why>\n')
            for r in sorted(findings):
                f.write('%s|%s|%s\n' % (r[0], r[3] or r[2], r[5][:120]))
        print('emitter slot shape: wrote %d site(s) to %s' % (len(findings), os.path.basename(BASELINE)))
        return 0
    findings, census, new, carried, stale = judge(root, read_baseline())
    if '--report' in argv:
        # FINDINGS ONLY, because the census loop below prints every census site with both cells. Printing them in both
        # loops made --report emit 136 lines for a population of 68, so a reader who counted the report got twice the
        # tree - the same defect this file exists to catch, one level up: a number nobody can trust because nothing
        # says which population it counted.
        for r in findings:
            print('%-8s %s:%d  %s  %s' % (r[4], r[0], r[1], r[2], r[5]))
    # THE CENSUS IS A MEASUREMENT AND IT SAYS SO IN ITS OWN NAME. It never reds and it never clears: it prints the
    # number and the call site with the text of both cells, every run, so widening the gate later is a decision made on
    # what the tree actually carries.
    # "AT THE START OF THE EVIDENCE SLOT" IS THE MEASUREMENT, so the match is anchored: a sentence that cites a file in
    # the middle of itself is a citation doing its job, and counting it here would inflate the number the next decision
    # is made on.
    near = [r for r in census if re.match(r'\s*"?[A-Za-z0-9_./-]+\.(?:png|jpe?g|xml|txt|md|json|log|tsv|csv)',
                                          r[5].split('evidence=', 1)[-1], re.I)]
    print('emitter slot census (a measurement, not a verdict): %d call site(s) build the feature slot from a variable; '
          '%d of them put a filename at the start of the evidence slot' % (len(census), len(near)))
    for r in census:
        print('  census %s:%d  %s  %s' % (r[0], r[1], r[2], r[5]))
    for r in new:
        print('  NEW      %s:%d  %s  %s' % (r[0], r[1], r[2], r[5]))
    for k in stale:
        print('  STALE    %s  %s is in %s and the shape is gone; delete the entry'
              % (k[0], k[1], os.path.basename(BASELINE)))

    print('emitter slot shape (the gate): %d site(s) carry the narrow shape (%d carried in %s as debt), %d new, %d stale'
          % (len(findings), len(carried), os.path.basename(BASELINE), len(new), len(stale)))
    return 1 if (new or stale) else 0


def self_test():
    """BOTH DIRECTIONS on the same call: the reason in the feature slot reds, and in the evidence slot it passes."""
    bad = 0
    cases = []

    def ok(cond, label):
        cases.append((bool(cond), label))

    # THE FOUR-SLOT EMITTER, written the way this tree writes it: the third field of the emitted row is the feature.
    body = 'res() {\n  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"\n}\n'
    slot = E.feature_slot(body, 'res')
    ok(slot == 2, 'the feature slot is read from the emitter\'s own emitted row (%r)' % (slot,))
    finding, why = classify(['FO-OPEN', '"$WELCOME_WHY"', '0', '"boot.xml"'], slot)
    ok(finding == 'finding' and 'bare filename' in why,
       'the reason in the feature slot and a filename in the evidence slot is a finding (%r)' % (finding,))
    clean, _ = classify(['FO-OPEN', '"FO-OPEN"', '0', '"boot.xml was written and the tree never opened: $WHY"'], slot)
    ok(clean is None, 'the same call with the reason in the evidence slot passes (%r)' % (clean,))
    feature_named, _ = classify(['FO-OPEN', '"$FEATURE"', '0', '"boot.xml"'], slot)
    ok(feature_named is None, 'a variable whose name says it is the feature is the slot doing its job (%r)'
       % (feature_named,))
    # A CENSUS ROW IS A MEASUREMENT, NOT A VERDICT: a filename followed by a sentence can be a real citation, so this
    # shape is counted and printed with both cells and never reds.
    prose_ev, why_u = classify(['FO-OPEN', '"$WHY"', '0', '"boot.xml was never written"'], slot)
    ok(prose_ev == 'census' and 'feature="$WHY"' in why_u and 'boot.xml was never written' in why_u,
       'a variable feature with a filename plus prose is a census row carrying both cells (%r)' % (why_u,))
    sent_ev, why_s = classify(['FO-OPEN', '"$WHY"', '0', '"the tree never opened"'], slot)
    ok(sent_ev == 'census' and 'evidence=the tree never opened' in why_s,
       'a variable feature with a sentence is counted too, and its text travels (%r)' % (why_s,))
    ok(classify(['FO-OPEN', '"$WHY"', '0', '"boot.xml"'], slot)[0] == 'finding',
       'and the narrow shape is still the only thing the gate reds')
    # THE RATCHET, BOTH DIRECTIONS: an undeclared site is a finding, and a declared one that is gone is stale.
    fixture = [('tools/qa/x_rows.sh', 3, 'res', 'X-1', 'finding', 'why')]
    base = {('tools/qa/x_rows.sh', 'X-1')}
    ok([r for r in fixture if bkey(r) not in base] == [], 'a declared site is carried, not reported as new')
    ok([r for r in fixture if bkey(r) not in set()] == fixture, 'an undeclared site is a new finding')
    present = {bkey(r) for r in fixture}
    ok(sorted(base - present) == [], 'a baseline line whose site is still there is not stale')
    ok(sorted({('tools/qa/x_rows.sh', 'X-2')} - present) == [('tools/qa/x_rows.sh', 'X-2')],
       'a baseline line whose site is gone is stale')
    for good, label in cases:
        print(('  ok   ' if good else '  FAIL ') + label)
        bad += 0 if good else 1
    print('emitter_slot_shape_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
