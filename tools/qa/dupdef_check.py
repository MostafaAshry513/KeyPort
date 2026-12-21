#!/usr/bin/env python3
"""No function name is defined twice across tools/qa/lib/*.inc.sh.

WHY. On 2026-12-19 lib/text_attrs.inc.sh carried text_attrs_node twice - the original three-argument form and a
four-argument form added later. Bash takes the LAST definition, so every three-argument call site silently called
the four-argument one: the class went in as a sidecar path, the attr-file as the class substring, and under set -u
the body died on $4. Nine call sites read the wrong thing and the terminal drivers read no pane text at all, and
nothing looked wrong at the call site, which is the whole reason a caller-grep cannot find this.

WHAT COUNTS AS A DEFINITION. A line that starts a function body at column 0 in an include file - the name, an
optional empty parameter list, then the opening brace: name() { ... }, name () {, function name {, function name() {.
The brace is required and the line has to start at column 0, so a call, a case pattern and an indented continuation
are not definitions. One-liners count: this repo writes the brace at the end of the line, but a one-liner is the same
definition and a check that missed it would pass a duplicated one-liner.
Parsed from the source, not from `declare -f` or from sourcing the files: sourcing runs their top-level code and
one include may legitimately not be loadable on its own.

WHAT THIS IS NOT. It is not a check for a function defined twice in one file only (the same name in two files is
the case that bites, because both are sourced into one shell); it reports both. It says nothing about a name
defined in a lib AND in a row script that sources it - that is a deliberate override in some scripts and the
scripts own that decision - so a name defined in a non-lib file is reported only as a note.
And it reads shell includes only: a Python reader whose new helper takes the name of a function already defined in the
same file is outside it, and that collision is as silent here as it is in bash because the later definition wins. It
nearly happened on 2026-12-21 in row_population_check.py, where a new `ledger_data_rows` would have shadowed the counter
that answers whether the ledger held any row; CHECKER_CENSUS.md, "A reader's name is not free", is where that rule is
written down.
"""
import argparse
import os
import re
import sys

DEF = re.compile(r'^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\s*\)\s*\{')
DEF_KW = re.compile(r'^function\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:\(\s*\))?\s*\{')


def definitions(path):
    """(name, line) for every function definition at column 0 in one file."""
    out = []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            if line.startswith((' ', '\t', '#')):
                continue
            m = DEF.match(line.rstrip('\n')) or DEF_KW.match(line.rstrip('\n'))
            if m:
                out.append((m.group(1), n))
    return out


def scan(libdir):
    """{name: [(file, line), ...]} across every *.inc.sh in libdir, sorted by file then line."""
    seen = {}
    for name in sorted(os.listdir(libdir)):
        if not name.endswith('.inc.sh'):
            continue
        p = os.path.join(libdir, name)
        if not os.path.isfile(p):
            continue
        for fn, line in definitions(p):
            seen.setdefault(fn, []).append((name, line))
    return seen


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--lib', default='tools/qa/lib')
    a = ap.parse_args()
    if not os.path.isdir(a.lib):
        raise SystemExit('dupdef_check: %s is not a directory' % a.lib)
    seen = scan(a.lib)
    dups = {n: v for n, v in seen.items() if len(v) > 1}
    for name in sorted(dups):
        where = ', '.join('%s:%d' % (f, l) for f, l in dups[name])
        print('::error file=%s/%s::%s is defined %d times (%s); bash runs the last one and every call site reads it'
              % (a.lib, dups[name][-1][0], name, len(dups[name]), where))
    print('dupdef: %d function(s) defined across %d include(s), %d defined more than once'
          % (len(seen), len([f for f in os.listdir(a.lib) if f.endswith('.inc.sh')]), len(dups)))
    return 1 if dups else 0


if __name__ == '__main__':
    sys.exit(main())
