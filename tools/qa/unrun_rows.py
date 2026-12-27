#!/usr/bin/env python3
"""The ids a script declares and its ledger does not hold, with each one's feature text, for a stop to write.

WHY THIS EXISTS. A script that stops early - a failed fixture, a device that is not there, a document that is
not open - writes NO-SIGNAL rows for a hand-kept list of ids and exits. Every id the list forgot is a row that
never appears in the ledger at all, which the population check reports as "declared, never emitted" and which
reads to anyone scanning results.md as if that row did not exist. On run 51894428011 the four stops left 82
declared ids unwritten, and completion_ime_rows.sh's own list of eighteen was six short: ACCEPT-DOTENV-SCOPE,
ACCEPT-PALETTE-RANK, ACCEPT-PALETTE-RANK-CTRL, ACCEPT-PY-SIG-CTRL, ACCEPT-PY-SIG-PATH, ACCEPT-PY-SIG-ROOT.

WHAT IT READS, AND WHY IT IS THE SAME READER. The declarations are the emitter call sites, parsed by
row_population_check's own parser - the one that decides "declared, never emitted" in the first place. A second
reader would be a second opinion about the same word, and the two would drift. The feature text comes from the
call site too, so a stop writes the row its author declared instead of a placeholder sentence.

OUTPUT  one line per missing id:  <id><TAB><feature text, flattened>
EXIT    0 when it could read both files, 2 when it could not (so a caller can say it did not know, rather than
        reporting "no rows missing" for a read that failed).
"""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import row_population_check as rpc  # noqa: E402


def call_site_features(script):
    """id -> feature text, from the emitter call sites that declare it."""
    text = open(script, encoding='utf-8', errors='ignore').read()
    lines = rpc.strip_comments(text)
    emitters = rpc.emitter_names(lines, script)
    pos = rpc.emitter_positions(lines, script)
    # A ROW THE SCRIPT ITSELF DECLARES CONDITIONAL IS NOT ONE THIS RUN OWED. r11a_hunk_rows.sh marks
    # R11A-CTL-PANEL and R11A-CTL-PALETTE `# conditional row: ... written only on the control build`, and
    # row_population_check honours that marker - so a fix build is not required to write them. This reader did not, so
    # the EXIT trap invented both on every fix build and said the script had "stopped before this row ran" when it had
    # done nothing of the kind. Two readers of one declaration, disagreeing: the population check's rule is the one the
    # script wrote, and this reader now reads it too.
    feats = {}
    cond, _reasons, _defects = rpc.conditional_rows(text)
    for line in lines:
        spans = rpc._quoted_spans(line)
        for name in emitters:
            k = pos.get(name, 1)
            for m in re.finditer(r'(?<![\w.])' + re.escape(name) + r'\s+(.*)$', line):
                if any(a <= m.start() < b for a, b in spans):
                    continue
                args = rpc._call_args(m.group(1))
                if not args or len(args) < k:
                    continue
                arg = args[k - 1]
                lit = re.match(r'(' + rpc.ROW_ID + r')\b', arg)
                if not lit:
                    continue
                rid = lit.group(1)
                feat = ''
                if len(args) > k:
                    f = args[k]
                    if f[:1] in ('"', "'"):
                        feat = f[1:-1] if f[-1:] == f[0] else f[1:]
                        # A FEATURE BUILT AT RUN TIME IS NOT A FEATURE THIS READER CAN WRITE. `"$DOT_SUBJ"` is a
                        # variable's worth of prose, and putting the four characters $DOT_SUBJ in a ledger cell would
                        # be a claim nobody made - so the caller passes its own sentence for that id instead.
                        if '$' in feat or '`' in feat:
                            feat = ''
                # THE FIRST CALL SITE WINS: a row's feature is declared once, and a later conditional site that
                # repeats the id does not get to rewrite the sentence the ledger will carry.
                feats.setdefault(rid, feat)
    for rid in cond:
        feats.pop(rid, None)
    return feats


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--script', required=True)
    ap.add_argument('--results', required=True)
    a = ap.parse_args(argv)
    for p in (a.script, a.results):
        if not os.path.isfile(p):
            print('unrun_rows: %s is not there, so which ids are missing is unknown' % p, file=sys.stderr)
            return 2
    feats = call_site_features(a.script)
    if not feats:
        print('unrun_rows: no emitter call site with a literal id was found in %s, so this reader saw nothing '
              'and cannot say the ledger is complete' % a.script, file=sys.stderr)
        return 2
    written = rpc.ledger_ids(a.results)
    for rid in rpc.unsatisfied(list(feats), written):
        print('%s\t%s' % (rid, feats.get(rid, '')))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
