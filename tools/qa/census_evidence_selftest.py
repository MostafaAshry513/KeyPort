#!/usr/bin/env python3
"""The census must state its own population in a file that travels with the XMLs it judges.

WHY THIS EXISTS. The census step's stdout is redirected into $GITHUB_STEP_SUMMARY, so the numbers a reader needs -
"Population: N classes reported, M expected" - are on the run page and nowhere a script or an artifact can reach them.
The log archive of run 47715354826 contains a green census step with no population line in it at all, which is correct
behaviour for a redirect and useless as evidence: the verdict rested on the artifact plus the step's exit code, and a
green step does not say what it counted. The census now writes app/build/test-results/testDebugUnitTest/CENSUS.txt on
every exit path, and unit-test-reports uploads it next to the XMLs.

WHAT IT PROVES. That the file is written with the right verdict and the right numbers on the green path, that it is
written on a red path too (a census that only records its evidence when it is happy records nothing on the day it
matters), and - the control - that a census with the record() calls removed writes no file, so this check can fail on
the defect it guards rather than passing on any census at all.

Usage: census_evidence_selftest.py [--yml .github/workflows/build.yml]
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap

RECOVERED = [('app.keyport.ide.S7Test', 'tappingATabSelectsIt'),
             ('app.keyport.ide.S8Test', 'paletteRowsAreAtLeast30dpTall'),
             ('app.keyport.ide.S8Test', 'paletteCloseButtonCallsOnClose'),
             ('app.keyport.ide.S9Test', 'ctrlBacktickMovesFocusToTerminalAndTextFollows')]


# THE REPORTER'S REDIRECTION HAS BEEN WRITTEN TWO WAYS, AND THE EXTRACTION READS THE HEREDOC RATHER THAN THE REDIRECTION.
# It knew only `python3 - <<'PY' >> "$GITHUB_STEP_SUMMARY"`, and the census commits in the feat/open-subfolder merge turned
# that into a tee so the verdict also reaches the log. Run 49757279439 then reded on main 6c3ce185 with "census step not found"
# - a check that measures nothing, on the build the gate exists to judge. The step is found by its name, the script by the
# heredoc opener, and a redirection that is neither shape named here is a FAIL with the shape printed: a third rewrite must
# break this check loudly, not silently unhook it.
CENSUS_OPENER = re.compile(r"^python3 - <<'PY'(?P<tail>.*)$")
SUMMARY_TAILS = ('>> "$GITHUB_STEP_SUMMARY"',
                 '> >(tee -a "$GITHUB_STEP_SUMMARY")')


def census_script(yml_path):
    lines = open(yml_path, encoding='utf-8').read().splitlines()
    step = next((i for i, l in enumerate(lines)
                 if l.strip().startswith('- name:') and 'Unit test census' in l), None)
    if step is None:
        raise SystemExit('census step not found in %s: no step is named "Unit test census"' % yml_path)
    start = None
    for i in range(step, len(lines)):
        m = CENSUS_OPENER.match(lines[i].strip())
        if not m:
            continue
        tail = m.group('tail').strip()
        if tail not in SUMMARY_TAILS:
            raise SystemExit('census reporter in %s has an unrecognised shape at line %d: %r - it has to write '
                             '$GITHUB_STEP_SUMMARY, as %s or %s; add the new shape to SUMMARY_TAILS and to the tee '
                             'case in this file rather than reading a script that may not be the census'
                             % (yml_path, i + 1, lines[i].strip(), SUMMARY_TAILS[0], SUMMARY_TAILS[1]))
        start = i + 1
        break
    if start is None:
        raise SystemExit('census step found in %s but its heredoc opener "python3 - <<\'PY\'" is not' % yml_path)
    end = next(i for i in range(start, len(lines)) if lines[i].strip() == 'PY')
    return textwrap.dedent('\n'.join(lines[start:end]))


def fixture(root, classes, tests, drop_class=None):
    d = os.path.join(root, 'app/build/test-results/testDebugUnitTest')
    os.makedirs(d, exist_ok=True)
    rec = sorted({c for c, _ in RECOVERED})
    names = rec + ['app.keyport.ide.C%02dTest' % c for c in range(len(rec), classes)]
    assert len(names) == classes
    per, extra = divmod(tests, classes)
    for c, name in enumerate(names):
        if drop_class == name:
            continue
        n = per + (1 if c < extra else 0)
        methods = ['t%d' % k for k in range(n)]
        if name in rec:
            want = [m for cls, m in RECOVERED if cls == name]
            methods[:len(want)] = want
        cases = ''.join('<testcase name="%s" classname="%s" time="0.01"/>' % (m, name) for m in methods)
        open(os.path.join(d, 'TEST-%s.xml' % name), 'w').write(
            '<testsuite name="%s" tests="%d" failures="0" errors="0">%s</testsuite>' % (name, len(methods), cases))


def run(script, classes=75, tests=443, drop_class=None):
    root = tempfile.mkdtemp()
    try:
        fixture(root, classes, tests, drop_class)
        summary = os.path.join(root, 'summary.md')
        env = dict(os.environ, GITHUB_STEP_SUMMARY=summary, GITHUB_SHA='0' * 40, GITHUB_RUN_ID='0')
        p = subprocess.run([sys.executable, '-c', script], cwd=root, env=env, capture_output=True, text=True)
        path = os.path.join(root, 'app/build/test-results/testDebugUnitTest/CENSUS.txt')
        body = open(path).read() if os.path.exists(path) else None
        return p, body
    finally:
        shutil.rmtree(root)


def fields(body):
    return dict(l.split('=', 1) for l in (body or '').splitlines() if '=' in l)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--yml', default='.github/workflows/build.yml')
    a = ap.parse_args()
    script = census_script(a.yml)
    if 'CENSUS_FILE' not in script or 'def record(' not in script:
        raise SystemExit('FAIL: the census has no record(); the population is not written anywhere durable')
    # THE FIXTURE TAKES ITS POPULATION FROM THE SCRIPT IT IS TESTING. These were literals (75 classes, 443 tests), so
    # the bump to 78/468 in dev F's census commit left the fixture generating the old tree and the green census
    # correctly reporting "classes_reported=75, classes_expected=78, verdict=incomplete" - a red self-test that said
    # nothing about the census, four steps of it. A number here that does not follow the tree is the same defect as a
    # number in a comment that does not follow the code.
    try:
        classes = int(re.search(r'EXPECTED_CLASSES\s*=\s*(\d+)', script).group(1))
        tests = int(re.search(r'EXPECTED_TESTS\s*=\s*(\d+)', script).group(1))
    except AttributeError:
        raise SystemExit('FAIL: %s does not state EXPECTED_CLASSES and EXPECTED_TESTS' % a.yml)
    fails = []

    p, body = run(script, classes=classes, tests=tests)
    f = fields(body)
    if p.returncode != 0:
        fails.append('green census exited %d: %s' % (p.returncode, (p.stderr.strip().splitlines() or [''])[-1]))
    if body is None:
        fails.append('green census wrote no CENSUS.txt')
    else:
        want = {'verdict': 'ok', 'classes_reported': str(classes), 'classes_expected': str(classes),
                'tests_reported': str(tests), 'tests_expected': str(tests), 'failing_classes': '0'}
        for k, v in want.items():
            if f.get(k) != v:
                fails.append('green census: %s=%r, expected %r' % (k, f.get(k), v))

    p, body = run(script, classes=classes, tests=tests, drop_class='app.keyport.ide.C05Test')
    f = fields(body)
    if p.returncode == 0:
        fails.append('a census missing one class exited 0')
    if body is None:
        fails.append('red census wrote no CENSUS.txt - evidence exists only on the happy path')
    else:
        if f.get('verdict') != 'incomplete':
            fails.append('red census: verdict=%r, expected incomplete' % f.get('verdict'))
        if f.get('classes_reported') != str(classes - 1):
            fails.append('red census: classes_reported=%r, expected %d' % (f.get('classes_reported'), classes - 1))

    # THE DIRECTION DECIDES THE VERDICT, AND BOTH DIRECTIONS ARE TESTED HERE. A landing that adds tests without moving the
    # constant is a stale number, not a lost test: it must pass and say what to set. A tree that runs fewer tests than the
    # constant names is the failure the check exists for: it must be red. Without these two cases the split above is a
    # claim in a comment, and the drop_class case below would pass on a census that had stopped counting methods at all.
    p, body = run(script, classes=classes, tests=tests + 1)
    f = fields(body)
    if p.returncode != 0:
        fails.append('a census with a positive delta exited %d - a stale constant is not a lost test' % p.returncode)
    elif f.get('verdict') != 'stale':
        fails.append('positive delta: verdict=%r, expected stale' % f.get('verdict'))
    elif f.get('tests_reported') != str(tests + 1):
        fails.append('positive delta: tests_reported=%r, expected %d' % (f.get('tests_reported'), tests + 1))
    p, body = run(script, classes=classes, tests=tests - 1)
    f = fields(body)
    if p.returncode == 0:
        fails.append('a census with a negative delta exited 0 - tests stopped running and the build passed')
    elif f.get('verdict') != 'incomplete':
        fails.append('negative delta: verdict=%r, expected incomplete' % f.get('verdict'))

    # THE CONTROL. Strip the record() calls: the file must not appear, or this check passes on any census at all.
    stripped = re.sub(r'^[ \t]*record\(.*\)[ \t]*$', 'pass', script, flags=re.M)
    if re.search(r'^[ \t]*record\(', stripped, flags=re.M):
        fails.append('control could not be built: a record() call survived the strip')
    else:
        p, body = run(stripped, classes=classes, tests=tests)
        if body is not None:
            fails.append('CONTROL FAILED: a census with no record() still wrote CENSUS.txt')

    # THE TEE CASE, AND THE THIRD SHAPE. The same census behind the other redirection has to extract to the same script,
    # and a redirection neither shape names has to FAIL with the shape printed - run 49757279439 is the reason: the file
    # moved to a tee, the extraction kept looking for the redirect literal, and the check reded on a build it never read.
    tmp = tempfile.mkdtemp()
    tee_yml = os.path.join(tmp, 'build-tee.yml')
    with open(tee_yml, 'w') as fh:
        fh.write('      - name: Unit test census (decides the build)\n        run: |\n')
        fh.write('          python3 - <<\'PY\' > >(tee -a "$GITHUB_STEP_SUMMARY")\n')
        fh.write(textwrap.indent(script, '          ') + '\n          PY\n')
    if census_script(tee_yml) != script:
        fails.append('the tee shape extracted a different script than the redirect shape does')
    odd_yml = os.path.join(tmp, 'build-odd.yml')
    with open(odd_yml, 'w') as fh:
        fh.write('      - name: Unit test census (decides the build)\n        run: |\n')
        fh.write('          python3 - <<\'PY\' > /dev/null\n')
        fh.write(textwrap.indent(script, '          ') + '\n          PY\n')
    try:
        census_script(odd_yml)
        fails.append('an unrecognised redirection was accepted silently instead of being named')
    except SystemExit as e:
        if 'unrecognised shape' not in str(e):
            fails.append('an unrecognised redirection failed with the wrong message: %s' % e)

    for m in fails:
        print('FAIL:', m)
    print('census_evidence_selftest: 15 checks, %d failed' % len(fails))
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
