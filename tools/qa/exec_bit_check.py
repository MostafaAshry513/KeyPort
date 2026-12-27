#!/usr/bin/env python3
"""A shell script in tools/qa is committed executable, or the check says which one is not.

WHY IT IS A CHECK AND NOT A ONE-OFF CHMOD. On 2026-12-27, 123 files under tools/qa and tools/qa/lib were committed
100644 while their siblings were 100755, and the device box found it the only way it can be found: it ran
term_band_rows.sh directly and got exit 126, with the row never started. Under CI nothing happened, because every
workflow step calls `bash <script>` (33 of them, counted) and bash does not need the bit - which is exactly why the
defect could sit in the tree: the shape that breaks is not the shape that runs.

So the rule is the one a person reading the file would assume: the mode says whether the script can be run, and a
script that says it can be run is executable. It is read from the INDEX (`git ls-files -s`), not from a checkout,
because core.fileMode makes a checkout's answer a fact about the machine that cloned it.

USAGE
  exec_bit_check.py              the tree: every tracked *.sh under tools/qa, reds each one that is not 100755
  exec_bit_check.py --self-test  a temp repo built to break it, in both directions
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
PREFIX = 'tools/qa/'


def tracked(root=None):
    """[(path, mode)] for every tracked *.sh under tools/qa, from the index."""
    root = root or ROOT
    out = subprocess.run(['git', 'ls-files', '-s', PREFIX], cwd=root,
                         capture_output=True, text=True)
    if out.returncode != 0:
        return None
    rows = []
    for line in out.stdout.splitlines():
        parts = line.split()
        if len(parts) < 4:
            continue
        mode, path = parts[0], parts[3]
        if path.endswith('.sh'):
            rows.append((path, mode))
    return rows


def findings(root=None):
    rows = tracked(root)
    if rows is None:
        return None
    return [(p, m) for p, m in rows if m != '100755']


def main(argv):
    global ROOT
    if '--root' in argv:
        ROOT = argv[argv.index('--root') + 1]
    if '--self-test' in argv:
        return self_test()
    bad = findings()
    if bad is None:
        print('exec bit: not a git tree, so the index could not be read - nothing measured')
        return 2
    rows = tracked()
    sabotage = os.environ.get('SABOTAGE') == '1'
    if sabotage:
        # the switch the selftest pulls: a check that cannot see a non-executable script is a check that cannot fail
        bad = []
    for path, mode in bad:
        print('RED %-56s is %s, not 100755: a runner that calls it directly gets 126 and the row never starts'
              % (path, mode))
    print('exec bit: %d shell script(s) under tools/qa, %d not executable' % (len(rows), len(bad)))
    return 1 if bad else 0


def self_test():
    fails = 0

    def run(root, sabotage=False):
        env = dict(os.environ)
        if sabotage:
            env['SABOTAGE'] = '1'
        return subprocess.run([sys.executable, os.path.abspath(__file__), '--root', root],
                              capture_output=True, text=True, env=env)

    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(['git', 'init', '-q'], cwd=tmp)
        subprocess.run(['git', 'config', 'core.fileMode', 'true'], cwd=tmp)
        os.makedirs(os.path.join(tmp, 'tools', 'qa', 'lib'))
        good = os.path.join(tmp, 'tools', 'qa', 'good_rows.sh')
        bad = os.path.join(tmp, 'tools', 'qa', 'bad_rows.sh')
        for p in (good, bad):
            open(p, 'w').write('#!/bin/sh\nexit 0\n')
        os.chmod(good, 0o755)
        os.chmod(bad, 0o644)
        subprocess.run(['git', 'add', '-A'], cwd=tmp)
        subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'x'], cwd=tmp)

        r = run(tmp)
        if r.returncode == 1 and 'bad_rows.sh' in r.stdout and 'good_rows.sh' not in r.stdout:
            print('  PASS  a committed 100644 script reds and the 100755 beside it does not')
        else:
            print('  FAIL  the 644 script was not the only one red\n' + r.stdout + r.stderr)
            fails += 1

        os.chmod(bad, 0o755)
        subprocess.run(['git', 'add', '-A'], cwd=tmp)
        subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'y'], cwd=tmp)
        r = run(tmp)
        if r.returncode == 0:
            print('  PASS  with every script executable the check is clean')
        else:
            print('  FAIL  the check still red after the chmod\n' + r.stdout)
            fails += 1

        # SABOTAGE=1 IS MEASURED BY RE-RUNNING THE FIRST CASE WITH THE SWITCH ON: a check that goes blind has to make
        # the case above red, and this line is what says so. There is no third case because the switch changes the
        # check, not the tree, so the only thing to assert is that the case it protects stops passing.
        os.chmod(bad, 0o644)
        subprocess.run(['git', 'add', '-A'], cwd=tmp)
        subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'z'], cwd=tmp)
        r = run(tmp, sabotage=True)
        if r.returncode == 0 and 'not executable' in r.stdout:
            print('  PASS  SABOTAGE=1 makes the check blind, so the refusing case above is what catches a 644 script')
        else:
            print('  FAIL  SABOTAGE=1 did not go blind\n' + r.stdout)
            fails += 1

    print('exec_bit_check self-test: %d case(s) wrong' % fails)
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
