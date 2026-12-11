#!/usr/bin/env python3
"""The tool that writes code has to be able to read it back.

WHY THIS EXISTS
  apply_patch.sh applies a patch and commits it, and until now nothing parsed what it wrote. On 800c8348 a
  one-character quoting error went into tools/qa/host_all.py's CHECKS table - a row name written in single quotes
  around a name containing an apostrophe - and the patch landed clean. The file no longer parsed, so every host check
  died inside `host_all.py --self-test` before running a single check, and the checker the patch existed to add never
  ran on the push that added it. apply_patch.sh runs doc_citations, matrix_counts, doc_rows, helper_defs_check and
  unassigned_reads_check, and none of them imports host_all.

  So: every .py a patch writes is compiled, and every .sh is parsed with `bash -n`, before the commit. A failure names
  the file and the line and refuses the landing, which is the same standard as a generated document having to be
  re-emitted: the thing that writes it proves it can read it.

  It reads the working tree, not the patch, because that is what the commit will contain - a patch can apply cleanly
  and still leave a file that does not parse when two hunks land next to each other.

WHAT IT DOES NOT DO
  It is a syntax gate, not a linter and not a type check. A file that parses and is wrong is what the rest of the
  suite is for. .yml, .json and .md are out of scope: wf_lint and gate_entry_check own those, and a JSON reader here
  would be a second opinion nobody asked for.

USAGE
  parse_written.py PATH [PATH ...]      check each path that is a .py or .sh (missing paths are skipped: a patch may
                                        delete a file)
  parse_written.py --self-test          prove both directions on fixtures
"""
import ast
import os
import subprocess
import sys
import tempfile


def check_paths(paths):
    """[(path, line, message)] for every file that does not parse. Empty is the only green."""
    problems = []
    for path in paths:
        if not os.path.isfile(path):
            continue
        if path.endswith('.py'):
            try:
                with open(path, 'rb') as f:
                    ast.parse(f.read(), filename=path)
            except SyntaxError as e:
                problems.append((path, e.lineno or 0, '%s: %s' % (type(e).__name__, e.msg)))
            except ValueError as e:
                problems.append((path, 0, 'cannot be read as Python: %s' % e))
        elif path.endswith('.sh'):
            r = subprocess.run(['bash', '-n', path], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            if r.returncode != 0:
                msg = (r.stderr or b'').decode('utf-8', 'replace').strip() or 'bash -n exited %d' % r.returncode
                line = 0
                for tok in msg.replace(':', ' ').split():
                    if tok.isdigit():
                        line = int(tok)
                        break
                problems.append((path, line, msg.splitlines()[0] if msg else 'does not parse'))
    return problems


def self_test():
    d = tempfile.mkdtemp(prefix='parse-written-selftest-')
    good_py = os.path.join(d, 'good.py')
    bad_py = os.path.join(d, 'bad.py')
    good_sh = os.path.join(d, 'good.sh')
    bad_sh = os.path.join(d, 'bad.sh')
    other = os.path.join(d, 'notes.yml')
    with open(good_py, 'w', encoding='utf-8') as f:
        f.write("def f():\n    return 1\n")
    # The exact shape that landed on 800c8348: an apostrophe inside a single-quoted string.
    with open(bad_py, 'w', encoding='utf-8') as f:
        f.write("CHECKS = [\n    ('an entry gap and its script's allowance agree', 1),\n]\n")
    with open(good_sh, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\nset -eu\necho ok\n')
    with open(bad_sh, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\nif [ 1 = 1 ]; then\n  echo no fi\n')
    with open(other, 'w', encoding='utf-8') as f:
        f.write('a: [unclosed\n')
    fails = 0

    def case(name, paths, want, why):
        nonlocal fails
        problems = check_paths(paths)
        got = 1 if problems else 0
        ok = got == want
        print('%-58s %s (exit %d, want %d)  %s' % (name[:58], 'ok' if ok else 'WRONG', got, want, why))
        if not ok:
            fails += 1
            for p in problems:
                print('    %r' % (p,))
        return problems

    case('a file that parses', [good_py, good_sh], 0, 'CONTROL: the gate must not red a healthy patch')
    problems = case('a python file that does not parse', [bad_py], 1, 'the 800c8348 shape')
    named = bool(problems) and problems[0][0].endswith('bad.py') and problems[0][1] > 0
    print('%-58s %s  %s' % ('the red names the file and the line', 'ok' if named else 'WRONG',
                            'a red that cannot say where is a red somebody has to re-find'))
    if not named:
        fails += 1
        for p in problems:
            print('    %r' % (p,))
    problems = case('a shell file that does not parse', [bad_sh], 1, 'bash -n, not a grep for syntax')
    named = bool(problems) and problems[0][0].endswith('bad.sh') and problems[0][1] > 0
    print('%-58s %s  %s' % ('the shell red names the file and the line', 'ok' if named else 'WRONG',
                            'bash -n puts the line in its message'))
    if not named:
        fails += 1
    case('a path the patch deletes', [os.path.join(d, 'gone.py')], 0,
         'a deleted file cannot parse and is not a defect')
    case('a file this gate does not own', [other], 0,
         'yml/json/md belong to wf_lint and gate_entry_check, not here')
    if fails:
        print('parse_written self-test: %d case(s) wrong' % fails)
        return 1
    print('parse_written self-test: 8 of 8 cases as expected')
    return 0


def main(argv):
    if not argv:
        print('parse_written: give it the paths a patch writes, or --self-test')
        return 1
    if argv == ['--self-test']:
        return self_test()
    problems = check_paths(argv)
    for path, line, msg in problems:
        print('parse_written: %s:%d: %s' % (path, line, msg))
    if problems:
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
