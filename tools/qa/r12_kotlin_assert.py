#!/usr/bin/env python3
"""Strict result checks shared by the live/absent Kotlin device arms."""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def diagnostic(xml):
    # The Problems row must be an error at fixture line 2, not an unrelated stdlib error,
    # an install toast, a plain source line or an old row from another file.
    root = ET.fromstring(xml)
    return any(re.search(r'^E 2:\d+\s+.*Type mismatch', node.get('text', ''), re.I)
               for node in root.iter('node'))


def arm(mode, results, before, after):
    rows = {}
    for line in results.splitlines():
        parts = [p.strip() for p in line.split('|')]
        if len(parts) >= 6:
            rows[parts[1]] = (parts[3], parts[4])
    assert rows.get('R12-KT-PRE', ('', ''))[0] == 'PASS', 'prerequisite failure is not control evidence'
    definition = rows.get('R12-KT-DEF', ('', ''))
    diag = rows.get('R12-KT-DIAG', ('', ''))
    if mode == 'live':
        assert definition[0] == diag[0] == 'PASS', 'live server must pass both feature assertions'
        assert after > before, 'live arm never launched a Kotlin server'
        return 'GREEN: live definition and diagnostic returned'
    assert mode in ('absent-before', 'absent-after'), 'unknown arm'
    assert before == after, 'absent arm unexpectedly launched a Kotlin server'
    assert definition[0] == diag[0] == 'FAIL', 'absent arm passed, stale-result false green'
    assert 'No definition returned:' in definition[1], 'wrong definition failure'
    assert 'No Kotlin diagnostic returned:' in diag[1], 'wrong diagnostic failure'
    assert not any(x in definition[1] + diag[1] for x in ('app not running', 'crash in logcat')), 'crash is not the intended red'
    return 'EXPECTED RED: No definition returned; No Kotlin diagnostic returned (prerequisites passed, no server launch)'


if __name__ == '__main__':
    if sys.argv[1] == 'diagnostic':
        sys.exit(0 if diagnostic(Path(sys.argv[2]).read_text()) else 1)
    try:
        print(arm(sys.argv[2], Path(sys.argv[3]).read_text(), int(sys.argv[4]), int(sys.argv[5])))
    except AssertionError as exc:
        print('CONTROL FAILURE:', exc)
        sys.exit(1)
