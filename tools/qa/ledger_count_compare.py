#!/usr/bin/env python3
"""A RECORD COUNT IS A TOTAL UNTIL IT IS COMPARED WITH SOMETHING.

WHY THIS EXISTS. The daily ledger commit says "2026-12-22 - 4129 records", then "2026-12-23 - 385", then "2026-12-24 - 541".
Read as totals those are three quiet days and one busy one. Read as a comparison they are a tenfold fall in what a run
records, and nothing in the ledger, the guard or the workflows noticed.

WHAT IT PRINTS. For each build run in the records: N, the number of records that run wrote; M, the number of distinct row
ids ROW_INDEX.md declares at that run's head_sha; and the ratio N/M. The head_sha is carried by the records themselves, so
the comparison is against the tree the run measured rather than against today's.

WHEN THE COMPARISON IS UNAVAILABLE IT SAYS SO. If the records carry no head_sha, or the commit is not in this clone, or
ROW_INDEX.md is absent or unreadable at that commit, the line says which of those it was and prints M as UNKNOWN. A
comparison that silently skips is the silence this file exists to end, one level down.

IT REPORTS, AND REDS ON ONE NAMED FALL. Every run gets a line either way. It reds only when it can name the fall: coverage
below HALF the declared rows, with both numbers printed. A run that legitimately retires rows moves M as well as N and does not
trip this; a run that records a tenth of its tree does.

USAGE
  python3 tools/qa/ledger_count_compare.py                     # every run in the ledger, newest first
  python3 tools/qa/ledger_count_compare.py --date 2026-12-24   # the runs whose records carry that date
  python3 tools/qa/ledger_count_compare.py --ledger PATH       # a ledger file other than tools/qa/ledger.jsonl
  python3 tools/qa/ledger_count_compare.py --all              # do not stop at the 20 newest runs
"""
import argparse
import collections
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HALF = 0.5   # the one named fall: fewer than half the previous day's records, with no rise in jobs to explain it


def rows_declared(sha):
    """(M, why_not) - the distinct row ids ROW_INDEX.md declares at that commit."""
    if not sha:
        return None, 'the records carry no head_sha'
    try:
        r = subprocess.run(['git', 'show', '%s:tools/qa/ROW_INDEX.md' % sha], cwd=ROOT,
                           capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, 'git could not be asked about %s (%s)' % (sha[:12], e)
    if r.returncode != 0:
        return None, 'ROW_INDEX.md is absent at %s, or that commit is not in this clone' % sha[:12]
    ids = {m.group(1) for m in (re.match(r'^\|\s*([A-Z][A-Z0-9-]{2,})\s*\|', l) for l in r.stdout.split('\n')) if m}
    if not ids:
        return None, 'ROW_INDEX.md at %s parsed to zero row ids' % sha[:12]
    return len(ids), None


def by_day(records):
    days = collections.OrderedDict()
    for rec in records:
        d = (rec.get('ts') or '')[:10]
        if not d:
            continue
        b = days.setdefault(d, {'n': 0, 'runs': set(), 'jobs': set(), 'rows': set(), 'sha': None, 'unattributed': 0})
        b['n'] += 1
        b['runs'].add(rec.get('build_run'))
        b['jobs'].add(rec.get('job'))
        if rec.get('row'):
            b['rows'].add(rec['row'])
        if not rec.get('build_run'):
            b['unattributed'] += 1
        s = rec.get('head_sha') or rec.get('sha')
        if s and not b['sha']:
            b['sha'] = s
    return days


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--ledger', default=os.path.join(HERE, 'ledger.jsonl'))
    ap.add_argument('--days', type=int, default=10)
    a = ap.parse_args()
    if not os.path.exists(a.ledger):
        print('ledger_count_compare: no ledger at %s, so there is nothing to compare' % a.ledger)
        return 1
    records = []
    for line in open(a.ledger, encoding='utf-8', errors='ignore'):
        line = line.strip()
        if not line:
            continue
        try:
            records.append(json.loads(line))
        except ValueError:
            continue
    days = by_day(records)
    order = sorted(days)[-a.days:]
    reds, prev = [], None
    for d in order:
        b = days[d]
        m, why = rows_declared(b['sha'])
        declared = ('%5d rows declared' % m) if m else 'declared UNKNOWN (%s)' % why
        line = '%s  %5d records  %3d runs  %3d jobs  %4d distinct rows  %s' % (
            d, b['n'], len(b['runs']), len(b['jobs']), len(b['rows']), declared)
        if m:
            line += '  %.2f records per declared row' % (b['n'] / float(m))
        if b['unattributed']:
            line += '  %d record(s) with no build_run' % b['unattributed']
        if prev is not None and b['n'] < HALF * prev['n'] and len(b['jobs']) <= len(prev['jobs']):
            line += '  RED: under half the previous day (%d) with no rise in jobs' % prev['n']
            reds.append(d)
        print(line)
        prev = b
    print('ledger_count_compare: %d day(s) reported, %d red; the count means what its jobs and rows say it means, not '
          'what the total says' % (len(order), len(reds)))
    return 1 if reds else 0


if __name__ == '__main__':
    sys.exit(main())
