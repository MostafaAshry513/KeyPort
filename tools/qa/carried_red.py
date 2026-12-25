#!/usr/bin/env python3
"""A red that is already carried, said by the check that decides it rather than by a list beside it.

WHY THIS IS NOT AN ALLOW-LIST. host_all's header says there is no list of checks that are allowed to fail here, and a
list beside the checks is exactly that list: it lets a subject red while the gate prints green, and the next person to
need one grows it. This is the other arrangement - the check reads the same carried file prepush reads, finds its own
overrun in it BY NUMBER AND BY REASON, says so in its own output, and exits 0. The gate stays true to its header because
the subject that decided the verdict is the subject that reported the debt.

THE CARRY IS STRICT IN THREE DIRECTIONS, and each one is a way it could otherwise hide a real failure:
  - every finding this run produced must be explained by a carried reason token, so a NEW failure in the same check
    cannot ride behind an old one;
  - every carried token must be present in a finding, so a token cannot be carried by an unrelated message;
  - the numbers must be the carried numbers. A bigger overrun is a new red wearing an old name: 64 against a budget of 59
    is carried, 70 against 59 is not.

FORMAT in tools/qa/prepush_carried.txt, tab separated, one line per (subject, numbers, reason):
    <subject>\t<have> against <want>\t<reason token the output must contain>
A two-field line is the older form prepush still accepts; it carries by reason only, and this module treats it as "no
numbers recorded", which means it cannot carry a numeric overrun at all.
"""
import os
import re

CARRIED = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'prepush_carried.txt')


def load(path=CARRIED):
    """{subject: [(numbers, token)]} - numbers is '' for the older two-field form."""
    out = {}
    try:
        with open(path, errors='ignore') as fh:
            for line in fh:
                if line.startswith('#') or not line.strip():
                    continue
                parts = line.rstrip('\n').split('\t')
                if len(parts) == 2 and parts[0].strip() and parts[1].strip():
                    out.setdefault(parts[0].strip(), []).append(('', parts[1].strip()))
                elif len(parts) >= 3 and parts[0].strip() and parts[2].strip():
                    out.setdefault(parts[0].strip(), []).append((parts[1].strip(), parts[2].strip()))
    except OSError:
        pass
    return out


def decision(subject, findings, numbers='', path=CARRIED):
    """(carried, sentence). carried is True only when the three strictness rules above all hold."""
    rows = load(path).get(subject) or []
    if not rows or not findings:
        return False, ''
    tokens = [t for _n, t in rows]
    for f in findings:
        if not any(t in f for t in tokens):
            return False, ''
    for t in tokens:
        if not any(t in f for f in findings):
            return False, ''
    wanted = [n for n, _t in rows if n]
    if not wanted:
        return False, ''
    # THE CARRY IS A CEILING, NOT AN EQUALITY. It records the overrun the tree was carried at; work that converts a copy
    # takes the count DOWN, and a carry that demanded the exact figure would red the gate for progress - the same mistake
    # as a baseline that only ratchets upward, pointed the other way. What must not pass is a BIGGER overrun, or one
    # measured against a different budget: those are new reds wearing an old name.
    def _pair(text):
        m = re.match(r'\s*(-?\d+)\s+against\s+(-?\d+)\s*$', text or '')
        return (int(m.group(1)), int(m.group(2))) if m else None
    now = _pair(numbers)
    if now is None:
        return False, ''
    for want_text in wanted:
        held = _pair(want_text)
        if held is None:
            return False, ''
        if now[1] != held[1]:
            return False, ('%s is carried against a budget of %d and this run measures against %d: a different budget '
                           'is a different finding' % (subject, held[1], now[1]))
        if now[0] > held[0]:
            return False, ('%s is carried at %s and this run is at %s: a bigger overrun is a new red wearing an old name'
                           % (subject, want_text, numbers))
    return True, 'carried: %s, reason %s' % (numbers, '; '.join(tokens))
    return True, 'carried: %s, reason %s' % (numbers, '; '.join(tokens))


def numbers_from(findings):
    """'<have> against <want>' read out of a ratchet finding, or '' when the finding states no numbers.

    Both ratchet checks say the same sentence - "the list must be at <want> or below and it holds <have>" - so one reader
    serves both, and the number the carry is compared against is the one the check itself just printed rather than a
    second opinion kept somewhere else.
    """
    have = want = None
    for f in findings:
        m = re.search(r'holds (-?\d+)', f)
        if m and have is None:
            have = m.group(1)
        m = re.search(r'must be at (-?\d+) or below', f)
        if m and want is None:
            want = m.group(1)
    return '%s against %s' % (have, want) if have is not None and want is not None else ''


def overrun(findings, pattern):
    """The '<have> against <want>' a finding states, read from the finding itself, or ''."""
    for f in findings:
        m = re.search(pattern, f)
        if m:
            return '%s against %s' % (m.group(1), m.group(2))
    return ''
