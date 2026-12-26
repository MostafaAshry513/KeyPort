#!/usr/bin/env python3
"""The key map and the call sites have to agree, in both directions, and only one map may exist.

WHY THIS EXISTS. Three separate faults in one day had the same shape: a name that used to resolve stopped
resolving, and nothing said so.

  - 979baa7b gave keycode_of the names home, left and right. Commit a0bd6f6a, the refs series, rewrote the same
    function to add shift and ctrl and dropped those three arms in the same edit. Every check stayed green; the
    loss was silent until a row pressed Right and adb got an empty word, exited 255, and the leg refused before
    any cell ran. A map that loses a name reds nothing on its own.
  - A row script that declares its own `declare -A K` cannot drift visibly either: the library gains a name, the
    copy does not, and the copy wins inside that file.
  - term_band_rows.sh carries [f9]=138 and [f11]=140 against the library's 139 and 141, so its F9 presses F8.

So this check compares three sets and refuses when they disagree:
  1. every name a call site passes that the map does not answer,
  2. every name the map answers that no call site passes,
  3. every file carrying a private map, except the ones declared in keymap_set_exemptions.txt with a reason - and
     every exempt map is compared with the library, because an exemption says a map may exist here, not that it may
     answer a name with a code the library does not.

It reads the map as a SET - literal case arms plus the K table plus the pattern arms ([0-9], f[1-9], f1[0-2]) -
never as a window of lines, so reordering the arms changes nothing.

SET 2 WAS A NOTE AND NOT A FINDING until 2026-12-26: the unused names were printed and the check stayed green, so its
zero was the allow-list's zero - "nothing outside the list" rather than "nothing" - and a map could grow an arm nobody
presses without a single red. The allow-list is still there, and its own header says why the names on it are declared
rather than assumed harmless; what changed is that a name OUTSIDE it now fails the check, which is what makes the
fixture for it able to prove anything.

Usage: keymap_set_check.py [--quiet] [--json]
Exit: 0 when the three sets agree, 1 otherwise. A red names every file and line it found.
"""
import json
import os
import re
import sys

QA = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(QA))
LIB = os.environ.get('KP_KEYMAP_LIB') or os.path.join(QA, 'lib', 'keycodes.inc.sh')
EXEMPT = os.environ.get('KP_KEYMAP_EXEMPT') or os.path.join(QA, 'keymap_set_exemptions.txt')

# A CALL IS A COMMAND, NOT A WORD. The first version matched any "key <word>", so English prose in a message
# ("the key and the code") read as a call site and the check redded 81 names that were sentences. A call starts a
# command: at the beginning of a line, or after ; | & ( { or then/do/else.
CALL = re.compile(r'(?:^|[;|&({]|\b(?:then|do|else)\s)\s*(?:keycode_of|keycode_checked|ctrl|cshift|key)\s+([A-Za-z0-9_+`/-]+)')
NOCALL = re.compile(r'^\s*(?:echo|printf|res|resn)\b')
KUSE = re.compile(r'\$\{K\[([^\]]+)\]\}')
PRIVATE = re.compile(r'^\s*declare\s+-A\s+K\b')
ARM = re.compile(r'^\s*([A-Za-z0-9_|+`/-]+)\)\s*printf\b')
PATTERN_ARM = re.compile(r'^\s*(\[[^\]]+\]|f\[[^\]]+\]|f1\[[^\]]+\])\s*\)')


def strip_comment(line):
    out, quote = [], None
    for i, ch in enumerate(line):
        if quote:
            out.append(ch)
            if ch == quote:
                quote = None
            continue
        if ch in '"\'':
            quote = ch
            out.append(ch)
            continue
        if ch == '#' and (i == 0 or line[i - 1] in ' \t'):
            break
        out.append(ch)
    return ''.join(out)


def quote_state(line, in_string):
    i, single = 0, False
    while i < len(line):
        ch = line[i]
        if ch == '\\':
            i += 2
            continue
        if in_string:
            if ch == '"':
                in_string = False
        elif single:
            if ch == "'":
                single = False
        elif ch == "'":
            single = True
        elif ch == '"':
            in_string = True
        i += 1
    return in_string


def read_list(name):
    path = os.path.join(QA, name)
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        if line.lstrip().startswith('#') or not line.strip():
            continue
        key = line.split('#', 1)[0].strip()
        if key:
            out[key] = True
    return out


EXEMPT_MAP = re.compile(r'^\s*declare\s+-A\s+K=\(([^)]*)\)', re.M)


def exempt_maps():
    """path -> {name: code} for every map the exemptions file allows, and the paths it allows that are not there.

    AN EXEMPTION SAYS A MAP MAY EXIST HERE, NOT THAT IT MAY BE WRONG. These nine carry names lib/keycodes.inc.sh also
    answers, so a code that disagrees with the library is the same drift this check exists to catch, and nothing
    compared the two until 2026-12-26: the exemption list was read only to silence SET 3, which made it a blind spot
    with a reason written beside it. The comparison asks the library for each name rather than carrying a second copy
    of it, for the same reason probe() does.
    """
    maps, absent = {}, []
    for rel in exemptions():
        path = rel if os.path.isabs(rel) else os.path.join(ROOT, rel)
        if not os.path.exists(path):
            absent.append(rel)
            continue
        entries = {}
        text = open(path, encoding='utf-8', errors='replace').read()
        for m in EXEMPT_MAP.finditer(text):
            for n, c in re.findall(r'\[([A-Za-z0-9_]+)\]=(\d+)', m.group(1)):
                entries[n] = c
        maps[rel] = entries
    return maps, absent


def read_baseline():
    """The private maps that existed when this check landed: path -> the note on its line.

    A RATCHET, NOT A PERMANENT EXCUSE. A baseline line for a file that no longer declares a private map is a finding
    of its own, because a ratchet whose count keeps printing the old number while the tree improves is a lie that
    nobody hears. Each conversion deletes its own line, so the number only ever falls.
    """
    path = os.path.join(QA, 'keymap_set_baseline.txt')
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        if line.lstrip().startswith('#') or not line.strip():
            continue
        head = line.split('#', 1)[0].strip()
        if not head:
            continue
        out[head.split()[0].split(':')[0]] = head
    return out


def read_map():
    names, patterns = set(), []
    for line in open(LIB, encoding='utf-8'):
        m = PATTERN_ARM.match(line)
        if m:
            patterns.append(m.group(1))
            continue
        m = ARM.match(line)
        if m:
            for n in m.group(1).split('|'):
                if n:
                    names.add(n)
    for m in re.finditer(r'\[([A-Za-z0-9_]+)\]=', open(LIB, encoding='utf-8').read()):
        names.add(m.group(1))
    return names, patterns


def answered(names_by_probe, name):
    # THE LIBRARY IS ASKED, NOT IMITATED. The first version re-implemented the pattern arms in Python and got
    # them wrong; asking keycode_of itself costs one shell loop and cannot disagree with the thing it measures.
    return names_by_probe.get(name, 'NONE') != 'NONE'


def probe(names):
    import subprocess
    script = '. "$1"; shift; for n in "$@"; do c=$(keycode_of "$n" 2>/dev/null) || c=NONE; printf "%s=%s\\n" "$n" "${c:-NONE}"; done'
    out = subprocess.run(['bash', '-c', script, 'bash', LIB] + sorted(names),
                         capture_output=True, text=True, timeout=300)
    res = {}
    for line in out.stdout.splitlines():
        if '=' in line:
            k, v = line.split('=', 1)
            res[k] = v
    return res


def exemptions():
    out = {}
    if not os.path.exists(EXEMPT):
        return out
    for line in open(EXEMPT, encoding='utf-8'):
        line = line.split('#', 1)[0].strip() if not line.lstrip().startswith('#') else ''
        if not line:
            continue
        out[line.strip()] = True
    return out


def scripts():
    for dirpath, _, files in os.walk(QA):
        for f in sorted(files):
            if f.endswith('.sh'):
                yield os.path.join(dirpath, f)


def selftest():
    """ONE CASE PER RULE, because a rule with no fixture is a sentence and not a check.

    Each case breaks one set and requires the checker to red AND to name what it broke - a check that fails without
    saying why sends a reader to the wrong file - and each reads only the RED lines under its own SET header, because a
    red in another set is not this case's answer.

    SET 2's case could not exist until the count became a finding: the checker printed the unused names and exited 0,
    so its zero was the allow-list's zero and there was nothing for a fixture to observe. The case adds a name to a
    copy of the map that no call site passes and requires the check to fail on it.
    """
    import subprocess
    import tempfile

    def run(env=None):
        e = dict(os.environ)
        if env:
            e.update(env)
        return subprocess.run([sys.executable, os.path.abspath(__file__)], capture_output=True, text=True, env=e)

    def reds_under(out, set_name, needle):
        """The RED lines under one SET header that name `needle`."""
        found, inside = [], False
        for line in out.splitlines():
            if line.startswith('SET '):
                inside = line.startswith(set_name)
                continue
            if inside and line.strip().startswith('RED') and needle in line:
                found.append(line.strip())
        return found

    def write_map(text):
        fh = tempfile.NamedTemporaryFile('w', suffix='.sh', delete=False, encoding='utf-8')
        fh.write(text)
        fh.close()
        return fh.name

    results = []
    src = open(os.path.join(QA, 'lib', 'keycodes.inc.sh'), encoding='utf-8').read()

    # CASE 1 - SET 1, a name a call site passes that the map cannot answer: the a0bd6f6a fault.
    # SABOTAGE THE THING THAT DECIDES THE ANSWER, NOT THE THING NEAREST TO IT. This case used to remove only keycode_of's
    # `right` arm, and that was the whole answer until the array learned the name too: with [right]=22 in K, a map missing
    # the arm still answers right through the fallback, so the checker stayed green and this case reported FAILED on a
    # correct tree. The map carries the name in two places, so the case removes both.
    if '    right) printf' not in src or '[right]=22' not in src:
        print('selftest: FAILED - the map does not answer right in both places this case sabotages, so the case cannot run')
        return 1
    path = write_map(src.replace('    right) printf', '    # right) printf').replace('[right]=22 ', ''))
    try:
        out = run({'KP_KEYMAP_LIB': path})
    finally:
        os.unlink(path)
    results.append(('SET 1: a name a call site passes that the map cannot answer',
                    out.returncode == 1 and bool(reds_under(out.stdout, 'SET 1', 'right')), out))

    # CASE 2 - SET 2, a name the map answers that no call site passes: the same fault with the sign flipped, and the one
    # the allow-list used to hide. The name goes into both places the map answers from, so the case cannot pass by
    # breaking only the half this check happens to read first.
    if 'declare -A K=(' not in src:
        print('selftest: FAILED - the map has no K table for this case to grow an unused name in')
        return 1
    path = write_map(src.replace('declare -A K=(', 'declare -A K=([zzz]=99 ').replace(
        '    right) printf', "    zzz) printf '99' ;;\n    right) printf"))
    try:
        out = run({'KP_KEYMAP_LIB': path})
    finally:
        os.unlink(path)
    results.append(('SET 2: an arm no call site presses',
                    out.returncode == 1 and bool(reds_under(out.stdout, 'SET 2', 'zzz')), out))

    # CASE 3 - SET 3, a private map in the tree with no exemption and no baseline line. The fixture is written inside
    # tools/qa because that is the population the check walks, and it is removed in a finally: a check that leaves a
    # file behind in the tree it just judged would red the next run with its own fixture.
    fd, fixture = tempfile.mkstemp(prefix='zz_selftest_private_map_', suffix='.sh', dir=QA)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as f:
            f.write('# written by keymap_set_check.py --selftest, and deleted by it: a private map with no exemption\n'
                    'declare -A K=([zz]=54)\n')
        out = run()
    finally:
        os.unlink(fixture)
    rel = os.path.relpath(fixture, ROOT)
    results.append(('SET 3: a private map with no exemption',
                    out.returncode == 1 and bool(reds_under(out.stdout, 'SET 3', rel)), out))

    # CASE 4 - THE EXEMPT MAPS ARE COMPARED WITH THE LIBRARY, and the case runs BOTH ways: the stub answering a name
    # with the library's own code must stay green, and the same stub one code off must red and be named. A case that ran
    # only the second half would pass on a check that reds every exempt map it reads, which is the failure mode this
    # rule cannot afford - it would turn nine working probes red at once and be deleted the same day.
    fd, stub = tempfile.mkstemp(prefix='zz_selftest_exempt_', suffix='.sh')
    os.close(fd)
    fd, stub_list = tempfile.mkstemp(prefix='zz_selftest_exempt_', suffix='.txt')
    os.close(fd)
    try:
        # THE REAL LIST PLUS ONE. Pointing the check at a list that held only the stub would un-exempt the nine maps
        # the tree actually carries, and the control run would red on them instead of on the thing it is controlling.
        with open(stub_list, 'w', encoding='utf-8') as f:
            f.write(open(os.path.join(QA, 'keymap_set_exemptions.txt'), encoding='utf-8').read())
            f.write('\n# added by --selftest: one stub map, named by absolute path so this case writes nothing into\n'
                    '# the tree it judges\n%s\n' % stub)
        def stub_with(code):
            with open(stub, 'w', encoding='utf-8') as f:
                f.write('# a stub: one name the library also answers, carrying the code below\n'
                        'declare -A K=([right]=%s)\n' % code)
        stub_with('22')      # what lib/keycodes.inc.sh answers for right
        agree = run({'KP_KEYMAP_EXEMPT': stub_list})
        stub_with('23')      # one off: the same map disagreeing with the library
        disagree = run({'KP_KEYMAP_EXEMPT': stub_list})
    finally:
        os.unlink(stub)
        os.unlink(stub_list)
    results.append(('an exempt map whose codes agree with the library stays green',
                    agree.returncode == 0, agree))
    results.append(('an exempt map that disagrees with the library reds and is named',
                    disagree.returncode == 1
                    and bool(reds_under(disagree.stdout, 'SET 3', os.path.basename(stub))), disagree))

    for label, ok, _ in results:
        print('selftest: %s - %s' % ('passed' if ok else 'FAILED', label))
    failed = [(label, o) for label, ok, o in results if not ok]
    if not failed:
        print('selftest: passed - each rule reds the check and names what it broke, and an exempt map is compared with '
              'the library instead of being excused from it')
        return 0
    for label, o in failed:
        print('selftest: %s stayed green (exit %d) on the fault it exists for' % (label, o.returncode))
        print(o.stdout[-800:])
    return 1


def main():
    if '--selftest' in sys.argv:
        return selftest()
    names, patterns = read_map()
    exempt = exemptions()
    allowed_names = read_list('keymap_set_allowed_names.txt')
    allowed_unused = read_list('keymap_set_allowed_unused.txt')
    used, used_at = set(), {}
    private = []
    for path in scripts():
        rel = os.path.relpath(path, ROOT)
        in_string = False
        for i, raw in enumerate(open(path, encoding='utf-8', errors='replace'), 1):
            # A LINE THAT BEGINS INSIDE A STRING IS PROSE. env_precondition.inc.sh:177 starts with `key login as qa`
            # in the middle of a multi-line message, and the first version read it as a call site.
            started_in_string, in_string = in_string, quote_state(raw, in_string)
            line = strip_comment(raw)
            # PRIVATE-MAP DETECTION RUNS ON EVERY LINE; CALL DETECTION SKIPS STRING FRAGMENTS. A line that begins
            # inside a string, or that carries an odd number of quotes, is a piece of a message, not a command:
            # env_precondition.inc.sh:177 is `key login as qa ...` in the middle of a multi-line sentence.
            prose = started_in_string or (line.count('"') % 2 == 1)
            if NOCALL.match(line):
                continue
            if PRIVATE.match(line) and not rel.endswith('lib/keycodes.inc.sh'):
                private.append('%s:%d' % (rel, i))
            for m in ([] if prose else CALL.finditer(line)):
                n = m.group(1)
                # A CALL PASSES EXACTLY ONE WORD. If another word follows the name, the line is a sentence that
                # happens to start with `key` - env_precondition.inc.sh:177 is `key login as qa ...` inside a
                # multi-line message. What follows a real call is a separator or the end of the line.
                tail = line[m.end():].lstrip()
                if tail and tail[0] not in ';&|)}#>':
                    continue
                if n.startswith('$') or n.startswith('-') or n.isdigit() and len(n) > 1:
                    continue
                used.add(n)
                used_at.setdefault(n, '%s:%d' % (rel, i))
            for m in ([] if prose else KUSE.finditer(line)):
                n = m.group(1).strip()
                if n.startswith('$') or not n:
                    continue
                used.add(n)
                used_at.setdefault(n, '%s:%d' % (rel, i))

    by_probe = probe(used)
    missing = sorted(n for n in used if not answered(by_probe, n) and n not in allowed_names)
    unused = sorted(n for n in names if n not in used and n not in allowed_unused)
    baseline = read_baseline()
    private_files = {p.split(':')[0] for p in private}
    private_red = [p for p in private
                   if p.split(':')[0] not in exempt and p.split(':')[0] not in baseline]
    stale = sorted(f for f in baseline if f not in private_files)
    exempt_codes, exempt_absent = exempt_maps()
    by_name = probe({n for entries in exempt_codes.values() for n in entries})
    drifted = [(rel, n, c, by_name.get(n, 'NONE'))
               for rel, entries in sorted(exempt_codes.items())
               for n, c in sorted(entries.items()) if by_name.get(n, 'NONE') != c]

    quiet = '--quiet' in sys.argv
    if not quiet:
        print('map: %d names, %d pattern arms; call sites pass %d distinct names; %d private maps (%d declared exempt)'
              % (len(names), len(patterns), len(used), len(private), len(private) - len(private_red)))
        print('SET 1  names a call site passes that the map does not answer: %d' % len(missing))
        for n in missing:
            print('  RED  %-12s first at %s' % (n, used_at[n]))
        print('SET 2  names the map answers that no call site passes: %d' % len(unused))
        for n in unused:
            print('  RED  %-12s no call site passes it - delete the arm, or declare it in keymap_set_allowed_unused.txt '
                  'with the reason it is answered but never pressed' % n)
        print('SET 3  private maps: %d baseline, %d new, %d exempt, %d stale baseline line(s); exempt maps that '
              'disagree with the library: %d'
              % (len(baseline), len(private_red), len(private) - len(private_red) - len(baseline), len(stale),
                 len(drifted) + len(exempt_absent)))
        for p in private_red:
            print('  RED  %s declares its own declare -A K - source lib/keycodes.inc.sh instead' % p)
        for f in stale:
            print('  RED  %s is in keymap_set_baseline.txt but no longer declares a private map - delete its line' % f)
        for rel, n, c, lib in drifted:
            print('  RED  %s answers %s=%s and lib/keycodes.inc.sh answers %s - an exemption says this map may exist '
                  'here, not that it may disagree with the library' % (rel, n, c, lib))
        for rel in exempt_absent:
            print('  RED  %s is in keymap_set_exemptions.txt and the file is not there - delete its line' % rel)

    if '--json' in sys.argv:
        print(json.dumps({'missing': missing, 'unused': unused, 'private': private_red,
                          'exempt_drift': ['%s %s=%s library=%s' % d for d in drifted],
                          'exempt_absent': exempt_absent}, indent=2))

    if missing or unused or private_red or stale or drifted or exempt_absent:
        print('keymap set check: FAILED - the map and the call sites disagree (sets 1, 2 and 3 above)')
        return 1
    print('keymap set check: passed - every name a call site passes is answered, every name the map answers is pressed, '
          'and no undeclared private map exists')
    return 0


if __name__ == '__main__':
    sys.exit(main())
