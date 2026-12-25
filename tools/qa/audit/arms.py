#!/usr/bin/env python3
"""The key arms of dispatchKeyEvent that say nothing when they run.

WHY THIS EXISTS. KEYMAP.md's rule is that a key a person can trigger has to be observable from logcat. witness.py
checks that rule for the chords the binding table carries, by comparing command ids against keyRan calls. It cannot
see a chord that has no id, and that is where the defects were: Alt+P, Alt+E and Alt+G were advertised in the palette,
answered by an arm, and produced no logcat line anywhere - the same reading a dead chord gives. This walks the arms
instead of the table, so a chord with no id is covered.

WHAT AN ARM IS HERE: a `KeyEvent.KEYCODE_*` arm of a `when (event.keyCode)`, or an `if (... == KeyEvent.KEYCODE_* ...)`
test, inside dispatchKeyEvent, with the text that answers it.

WHAT IT REPORTS: the arms whose own text calls nothing that logs - no keyRan, keyEaten, say, lspSay, panelLog or
android.util.Log. Those are candidates, not verdicts: an arm that calls a function which logs deeper is fine, and
that is how the three real ones were separated from the noise when this was done by hand. Read the arm, then the
callee.

WHAT IT CANNOT SEE: a callee that logs (this is one level deep by design), an arm reached by a helper the walker does
not parse (panelKey, treeKey, barKey and the pane handlers are not walked), and an arm that logs the wrong id.

USAGE
  python3 tools/qa/audit/arms.py [ROOT]     always exits 0: this is a list to read, not a gate
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
PATH = os.path.join(ROOT, 'app/src/main/kotlin/app/keyport/ide/MainActivity.kt')

LOGS = re.compile(r'\bkeyRan\(|\bkeyEaten\(|\bsay\(|\blspSay\(|\bpanelLog\(|\bLog\.[a-z]')
ARM = re.compile(r'KeyEvent\.KEYCODE_[A-Z0-9_]+')


def block_end(lines, start):
    """Index after the brace that closes the one opened at or before `start`."""
    depth = 0
    opened = False
    for i in range(start, len(lines)):
        depth += lines[i].count('{') - lines[i].count('}')
        if '{' in lines[i]:
            opened = True
        if opened and depth <= 0:
            return i + 1
    return len(lines)


lines = open(PATH, encoding='utf-8').read().split('\n')
start = next((i for i, l in enumerate(lines) if 'override fun dispatchKeyEvent' in l), None)
if start is None:
    sys.exit('arms: dispatchKeyEvent not found - the parser is out of date')
end = block_end(lines, start)

def callee_logs(text):
    """One level down: does the first plain function the arm calls have a log line in its body?"""
    for name in re.findall(r'\b([a-z][A-Za-z0-9_]*)\(', text):
        for i, l in enumerate(lines):
            if re.search(r'\bfun %s\(' % re.escape(name), l):
                body = lines[i:block_end(lines, i)]
                if LOGS.search('\n'.join(body)):
                    return name
    return None


arms, i = [], start
while i < end:
    line = lines[i]
    if ARM.search(line) and ('->' in line or 'KEYCODE_' in line):
        stop = block_end(lines, i) if line.count('{') > line.count('}') or line.rstrip().endswith('->') else i + 1
        text = lines[i:stop]
        if LOGS.search('\n'.join(text)):
            i = stop
            continue
        deep = callee_logs('\n'.join(text))
        arms.append((i + 1, line.strip()[:110], deep))
        i = max(stop, i + 1)
    else:
        i += 1

silent = [a for a in arms if not a[2]]
print('dispatchKeyEvent arms read: %d | log nothing themselves: %d | of those, the first callee logs too: %d'
      % (end - start, len(arms), len(arms) - len(silent)))
print('\nARMS THAT LOG NOTHING, HERE OR ONE CALL DOWN (%d) - read each before believing it:' % len(silent))
for ln, text, _ in silent:
    print('  :%-5d %s' % (ln, text))
print('\nnot silent one level down (%d): %s' % (len(arms) - len(silent),
      ', '.join(':%d->%s' % (a[0], a[2]) for a in arms if a[2])))
