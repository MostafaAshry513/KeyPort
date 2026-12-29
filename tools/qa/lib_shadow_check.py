#!/usr/bin/env python3
"""A SYMBOL DEFINED TWICE IS A SYMBOL SOMEBODY IS ABOUT TO FIX IN ONE PLACE.

Two shapes, and they fail differently:

  SHADOW  a row script defines a function whose name a library it SOURCES also defines. The local definition wins,
          silently, and the lib's body is dead for that script - so a fix to the lib never reaches it. It looks correct
          in both files and behaves as neither.

  COPY    a row script defines a function whose body is the same as a library function's, and does not source that
          library. The two are identical today and drift on the first fix. tools/qa/lib/screen.inc.sh's status() is
          copied into 52 scripts, which is 52 places a single change has to be made and 52 chances to miss one.

WHY IT IS NOT A SWEEP FOR DUPLICATES. A duplicate is not automatically wrong: some scripts define their own emitter
with a deliberately different shape, and the tree has said so in comments for years. What is wrong is a duplicate
nobody decided on. So the baseline is the decision, one line per site with its reason, and it may only SHRINK: a site
that is fixed makes its line stale and reds, and a site that is not in the baseline reds as new.

THE EXEMPTIONS ARE NAMED. row_cells_selftest.sh and row_precondition_selftest.sh define their subject's functions on
purpose - they are the fixtures for those functions - so they are skipped by name rather than by a pattern.

USAGE
  python3 tools/qa/lib_shadow_check.py               # check against the baseline, exit 1 on a finding
  python3 tools/qa/lib_shadow_check.py --report      # every site, no verdict
  python3 tools/qa/lib_shadow_check.py --write-baseline
  python3 tools/qa/lib_shadow_check.py --self-test
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BASELINE = os.path.join(HERE, 'lib_shadow_baseline.txt')
# DEBT AND DECISIONS ARE TWO KINDS AND LIVE IN TWO FILES. The debt file's rule is that it may only shrink: a family that
# is closed makes its line stale and reds, and a new line is a red. The decisions file's rule is the opposite one - every
# line carries a reason, and the count is allowed to move, because a variant somebody chose is a declaration about code
# that is meant to differ rather than a debt waiting to be paid. One file holding both could not say which of the two a
# new line was, and its header then read as a rule that was true of half its contents.
DECISIONS = os.path.join(HERE, 'lib_shadow_decisions.txt')
EXEMPT = {'row_cells_selftest.sh', 'row_precondition_selftest.sh'}
DEF = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\(\)\s*\{', re.M)
SOURCE = re.compile(r'lib/([A-Za-z0-9_.-]+\.inc\.sh)')


HEREDOC = re.compile(r"<<-?\s*[\'\"]?([A-Za-z_][A-Za-z0-9_]*)[\'\"]?")


def strip_heredocs(src):
    """The source with every heredoc BODY removed.

    A DEFINITION INSIDE A HEREDOC IS NOT A DEFINITION IN THIS SCRIPT. dump_source_selftest.sh writes the old mutual shape
    into a temporary file and runs it in a separate bash - those two lines are the control that file exists to prove, and
    reading them as its own definitions made it look like the defect it tests for. The opening line is kept, because that
    is the statement the script makes; only the body goes.
    """
    out, lines, i = [], src.split('\n'), 0
    while i < len(lines):
        line = lines[i]
        out.append(line)
        m = HEREDOC.search(line)
        i += 1
        if not m:
            continue
        tag = m.group(1)
        while i < len(lines) and lines[i].strip() != tag:
            i += 1
        i += 1
    return '\n'.join(out)


def strip_comments(src):
    """The source with `#` comments removed, so a lib named in prose is not a lib this script sources.

    THE SOURCE SCAN IS A CLAIM ABOUT WHAT THE SHELL LOADS. A comment that mentions lib/dump.inc.sh explains the code; it
    does not source it. Counting it made welcome_selftest.sh look like a shadow of a library it never loads, and that
    false red would have arrived with the widening rather than with a change to the code it describes.
    """
    return '\n'.join(re.sub(r'(?<!\S)#.*$', '', l) for l in src.split('\n'))


def body_of(src, name):
    m = re.search(r'^%s\(\)\s*\{' % re.escape(name), src, re.M)
    if not m:
        return None
    i, depth = m.end() - 1, 0
    while i < len(src):
        if src[i] == '{':
            depth += 1
        elif src[i] == '}':
            depth -= 1
            if depth == 0:
                return src[m.end():i]
        i += 1
    return None


def norm(body):
    return re.sub(r'\s+', ' ', body or '').strip()


def functions(src):
    return sorted(set(m.group(1) for m in DEF.finditer(src)))


def lib_table(root):
    """{symbol: [(lib file, normalized body)]} over every .inc.sh under tools/qa/lib."""
    out = {}
    for path in sorted(glob.glob(os.path.join(root, 'tools', 'qa', 'lib', '*.inc.sh'))):
        try:
            src = open(path, errors='ignore').read()
        except OSError:
            continue
        for f in functions(src):
            out.setdefault(f, []).append((os.path.relpath(path, root), norm(body_of(src, f))))
    return out


def sites(root):
    """[(file, symbol, rule, why)] for every shadowed and every copied function."""
    libs = lib_table(root)
    out = []
    # THE POPULATION INCLUDES THE SELFTESTS INSIDE lib/. They were outside the count entirely - the glob stopped at
    # tools/qa/*.sh - and they are the files most likely to hold this defect, because a selftest is where a fixture stands
    # in for a library on purpose. A check whose population excludes the likeliest case reads as coverage and is not.
    # AND THE SUBDIRECTORIES, BECAUSE A GLOB THAT STOPS AT ONE LEVEL IS A COUNT OF WHAT ITS AUTHOR PICTURED. Measured on
    # 2026-12-29: 84 scripts live below tools/qa - grammar-probe/, grammar-probe/load/, maestro/, jvm/ - and three of them
    # source a library. None of the three shadows anything at this tree, so this widening changes no verdict today; it is
    # here because the next file will not be so lucky, and because "84 files, 0 findings" and "84 files, 0 of which were
    # read" are the same sentence until a fixture proves which. The recursive glob is deduplicated against the two above,
    # since lib/*_selftest.sh matches both.
    # lib/ IS EXCLUDED FROM THE RECURSIVE HALF AND NAMED ON ITS OWN LINE ABOVE: every *.inc.sh there is a LIBRARY, not a
    # site, and reading them as sites made each one a "copy" of every other library it happens to share a function body
    # with - two hundred new findings about the libraries themselves on the first run. The selftests inside lib/ are the
    # only files there that are sites, and they are already in the population by name.
    qa_dir = os.path.join(root, 'tools', 'qa')
    below = [p for p in glob.glob(os.path.join(qa_dir, '*', '**', '*.sh'), recursive=True)
             if os.path.relpath(p, qa_dir).split(os.sep)[0] != 'lib']
    population = sorted(set(
        glob.glob(os.path.join(qa_dir, '*.sh'))
        + glob.glob(os.path.join(qa_dir, 'lib', '*_selftest.sh'))
        + below))
    for path in population:
        base = os.path.basename(path)
        if base in EXEMPT:
            continue
        try:
            raw = open(path, errors='ignore').read()
        except OSError:
            continue
        # A DEFINITION INSIDE A HEREDOC IS NOT A DEFINITION IN THIS SCRIPT. dump_source_selftest.sh writes the old mutual
        # shape into a temporary file and runs it in a separate bash; those lines are the control it exists to prove.
        src = strip_heredocs(raw)
        rel = os.path.relpath(path, root)
        sourced = {os.path.basename(s) for s in SOURCE.findall(strip_comments(src))}
        for f in functions(src):
            if f not in libs:
                continue
            mine = norm(body_of(src, f))
            hit_sourced = [l for l in libs[f] if os.path.basename(l[0]) in sourced]
            if hit_sourced:
                out.append((rel, f, 'shadow', hit_sourced[0][0],
                            'the script sources %s and then defines its own %s(), so the lib\'s body is dead here and a '
                            'fix to it never arrives' % (hit_sourced[0][0], f),
                            'identical' if hit_sourced[0][1] and hit_sourced[0][1] == mine else 'different'))
                continue
            # THE THIRD CLASS, WHICH THE FIRST CUT COULD NOT SEE. A file that does not source the lib and defines the
            # name with a DIFFERENT body is neither a shadow nor a copy: it is a local variant somebody chose. It is
            # not a finding - it is not duplicating anything - but it is the reason a copy cannot be closed with one
            # source line, and a census that leaves it out says 31 files are free when the source line would hand each
            # of them four functions it already has.
            if not any(b and b == mine for p2, b in libs[f]):
                # A STUB IS NOT A VARIANT AND NOT A SHADOW. In a selftest under lib/, a name the library defines and the
                # file does not source is the fixture standing in for the dependency: the cases must not reach a device
                # or a reader, so the stand-in is the point. It is a finding until it is declared in the decisions file
                # with the reason it stands in for, because "it is a stub" is exactly the sentence a real shadow would
                # also like to use.
                if rel.startswith('tools/qa/lib/') and base.endswith('_selftest.sh'):
                    out.append((rel, f, 'stub', libs[f][0][0],
                                'defines its own %s() and does not source %s: a stand-in for the dependency the cases must '
                                'not reach, and it needs a reason in %s' % (f, libs[f][0][0], os.path.basename(DECISIONS)),
                                'different'))
                else:
                    out.append((rel, f, 'variant', libs[f][0][0],
                                'defines its own %s() and does not source %s, so the two bodies are independent' % (f, libs[f][0][0]),
                                'different'))
                continue
            same = [l for l in libs[f] if l[1] and l[1] == mine]
            if same:
                # WHY A COPY IS NOT ALWAYS A DELETION. Sourcing the lib would close this copy, and would also hand the
                # file every OTHER function that lib defines - and in this tree the 56 status() copies all sit in files
                # that define ctrl(), texts() and txt() themselves with bodies that DIFFER from screen.inc.sh's. So
                # adopting the lib is a reconciliation of four functions, not the deletion of one, and a rule that
                # reported the copy as a one-line fix would be reporting a change nobody can make safely. The names
                # that would collide travel with the reason, measured, so the next reader sees the obstacle.
                clash = sorted(n for n in functions(src)
                               if n in libs and n != f and not any(b and b == norm(body_of(src, n)) for p, b in libs[n]))
                out.append((rel, f, 'copy', same[0][0], 'the body is %s()\'s body from %s and that lib is not sourced here, so the '
                            'two drift on the first fix%s'
                            % (f, same[0][0],
                               ('; adopting the lib also means reconciling %s, whose local bodies differ from it'
                                % ', '.join('%s()' % n for n in clash[:6])) if clash else ''),
                            'identical'))
    return out


def key(site):
    """(file, family) - ONE LINE PER FAMILY IN A FILE, not one per function.

    The unit is the family, because that is the decision. A file that defines ctrl(), texts(), txt(), tapt() and
    status() from one lib is one decision - adopt that lib or do not - and a baseline with five lines for it shows a
    reader five findings and hides one decision. 183 sites are 56 families, and the number that says how far the tree
    is from clean is the second one.
    """
    return (site[0], site[3])


def read_baseline(path=BASELINE):
    base = {}
    if not os.path.exists(path):
        return base
    for line in open(path, encoding='utf-8'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        parts = [p.strip() for p in line.split('|')]
        if len(parts) >= 2:
            base[(parts[0], parts[1])] = parts[3] if len(parts) > 3 else ''
    return base


def group_by_family(rows):
    """{(file, family): [site, ...]} - the unit the baseline and the census both speak in."""
    out = {}
    for r in rows:
        out.setdefault((r[0], r[3]), []).append(r)
    return out


def reasonless(decisions):
    """Keys in the decisions file with no reason, in order.

    THE REASON IS THE WHOLE DIFFERENCE between this file and the debt file. A variant somebody chose says what it is for;
    a fixture stub says what it stands in for. A line with neither is a baseline entry wearing a declaration's header.
    """
    return sorted(k for k, why in decisions.items() if not why.strip())


def judge(root, base, debt_keys=None, decision_keys=None):
    rows = sites(root)
    # A VARIANT IS NOT A FINDING. It is counted, and it is what a copy in the same file would collide with.
    gate = [r for r in rows if r[2] != 'variant']
    new = [r for r in gate if key(r) not in base]
    carried = [r for r in gate if key(r) in base]
    stale = sorted(set(base) - {key(r) for r in gate})
    return rows, new, carried, stale


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = ROOT
    if '--write-baseline' in argv:
        rows = [r for r in sites(root) if r[2] != 'variant']
        with open(BASELINE, 'w', encoding='utf-8') as f:
            f.write('# Functions a row script defines that a library also defines, or that it copies.\n')
            f.write('# Written by lib_shadow_check.py --write-baseline. The list may only SHRINK: a family that is\n')
            f.write('# closed makes its line stale and reds. <file>|<family>|<functions and rules>|<why>\n')
            for k, group in sorted(group_by_family([r for r in rows if r[2] != 'variant']).items()):
                kinds = sorted({r[2] for r in group})
                fns = sorted({r[1] for r in group})
                f.write('%s|%s|%s %s|%s\n' % (k[0], k[1], '/'.join(kinds), ','.join(fns),
                                               '; '.join(sorted({r[4] for r in group}))[:240]))
        print('lib shadow: wrote %d site(s) to %s' % (len(rows), os.path.basename(BASELINE)))
        return 0
    debt = read_baseline()
    decisions = read_baseline(DECISIONS)
    # A DECISION WITH NO REASON IS A BASELINE LINE WEARING A DECLARATION. The reason column is the whole difference between
    # the two files, so an empty one is a red rather than a shrug.
    unreasoned = reasonless(decisions)
    for k in unreasoned:
        print('  NO-REASON %s  %s  is in %s with no reason; a declaration has to say what the variant is for'
              % (k[0], k[1], os.path.basename(DECISIONS)))
    merged = dict(decisions)
    merged.update(debt)
    rows, new, carried, stale = judge(root, merged)
    shadow = [r for r in rows if r[2] == 'shadow']
    copy = [r for r in rows if r[2] == 'copy']
    variant = [r for r in rows if r[2] == 'variant']
    fams = group_by_family([r for r in rows if r[2] != 'variant'])
    if '--report' in argv:
        for r in rows:
            print('%-6s %s:%s  %s' % (r[2], r[0], r[1], r[4]))
    for r in new:
        print('  NEW    %s  %s()  %s' % (r[0], r[1], r[4]))
    for k in stale:
        print('  STALE  %s  %s  is in %s and no function of it is left; delete the entry'
              % (k[0], k[1], os.path.basename(BASELINE)))
    print('lib shadow: %d site(s) in %d famil(ies) - %d shadowed, %d copied (%d famil(ies) carried in %s as debt), '
          '%d new, %d stale; %d local variant(s) counted, not judged'
          % (len(rows), len(fams), len(shadow), len(copy), len(group_by_family(carried)), os.path.basename(BASELINE),
             len(new), len(stale), len(variant)))
    stub = [r for r in rows if r[2] == 'stub']
    if stub:
        print('lib shadow: %d stub(s) in selftests, each declared in %s with what it stands in for: %s'
              % (len(stub), os.path.basename(DECISIONS), ', '.join(sorted({r[0] for r in stub}))))
    print('lib shadow: %d famil(ies) declared in %s as decisions - variants somebody chose, where the count may move'
          % (len(decisions), os.path.basename(DECISIONS)))
    # THE CENSUS SPEAKS IN FILES AND FAMILIES, because that is the unit a person decides in. A site count says how many
    # lines are duplicated; a file count says how many files have to be looked at, and how many of those would close with
    # one source line against how many need a reconciliation first.
    by_file = {}
    for r in rows:
        by_file.setdefault(r[0], []).append(r)
    # A FILE IS FREE ONLY WHEN THE SOURCE LINE WOULD COLLIDE WITH NOTHING: every lib-named function it defines is
    # identical to the lib's, so deleting them all and sourcing the lib changes no behaviour.
    free_files = [f for f, g in by_file.items()
                  if all(r[5] == 'identical' for r in g if r[2] != 'variant')
                  and not any(r[2] == 'variant' for r in g)]
    print('lib shadow census: %d row script(s) define a function a lib defines; %d of them carry only bodies identical '
          'to the lib (one source line closes every function they duplicate), %d carry at least one body that differs '
          '(a reconciliation, not a deletion)'
          % (len(by_file), len(free_files), len(by_file) - len(free_files)))
    # AND THE SHADOW SPLIT, which is the first thing to delete: a shadow whose body is identical to the lib it shadows
    # is a dead copy of a body that is already there - not a decision, just a duplicate nobody removed.
    dead = [r for r in shadow if r[5] == 'identical']
    print('lib shadow census: %d of the %d shadows hold a body identical to the lib they shadow (dead copies, deletable '
          'without a decision), %d hold a different body (a local variant somebody chose)'
          % (len(dead), len(shadow), len(shadow) - len(dead)))
    return 1 if (new or stale or unreasoned) else 0


def self_test():
    """Both rules, both directions, on a fixture tree that has one of each and one clean case."""
    import tempfile
    bad = 0
    cases = []

    def ok(cond, label):
        cases.append((bool(cond), label))

    root = tempfile.mkdtemp()
    qa = os.path.join(root, 'tools', 'qa')
    lib = os.path.join(qa, 'lib')
    os.makedirs(lib)
    open(os.path.join(lib, 'a.inc.sh'), 'w').write('greet() {\n  echo hi\n}\n')
    # SHADOW: sources the lib and defines the same function.
    open(os.path.join(qa, 'shadow_rows.sh'), 'w').write(
        '. "$(dirname "$0")/lib/a.inc.sh"\ngreet() {\n  echo different\n}\n')
    # COPY: same body as the lib, lib not sourced.
    open(os.path.join(qa, 'copy_rows.sh'), 'w').write('greet() {\n  echo hi\n}\n')
    # CLEAN: its own function, nothing to do with the lib.
    open(os.path.join(qa, 'clean_rows.sh'), 'w').write('mine() {\n  echo mine\n}\n')
    # EXEMPT: a fixture for the function it shadows.
    open(os.path.join(qa, 'row_cells_selftest.sh'), 'w').write(
        '. "$(dirname "$0")/lib/a.inc.sh"\ngreet() {\n  echo fixture\n}\n')
    # A FILE IN A SUBDIRECTORY IS READ AT ALL, WHICH IS THE FAILURE MODE OF A GLOB WIDENING. Without this case, a pattern
    # that matched nothing new would report the same "0 new, 0 stale" as a tree with nothing to find, and nobody could
    # tell the two apart. It shadows, so the check must name it - not merely count it. A tree of its own, because the
    # cases below count the families of the tree above and a fixture dropped into it would be counted as debt there.
    root2 = tempfile.mkdtemp()
    qa2 = os.path.join(root2, 'tools', 'qa')
    os.makedirs(os.path.join(qa2, 'lib'))
    os.makedirs(os.path.join(qa2, 'nested', 'deeper'))
    open(os.path.join(qa2, 'lib', 'a.inc.sh'), 'w').write('greet() {\n  echo hi\n}\n')
    open(os.path.join(qa2, 'nested', 'deeper', 'nested_shadow_selftest.sh'), 'w').write(
        '. "$(dirname "$0")/../../lib/a.inc.sh"\ngreet() {\n  echo nested\n}\n')
    nested = [(os.path.basename(r[0]), r[2]) for r in sites(root2)]
    ok(('nested_shadow_selftest.sh', 'shadow') in nested,
       'a script in a SUBDIRECTORY of tools/qa is read, and its shadow is named (%r)' % (nested,))
    rows = sites(root)
    kinds = {(os.path.basename(r[0]), r[2]) for r in rows}
    ok(('shadow_rows.sh', 'shadow') in kinds, 'a definition that shadows a sourced lib function is a shadow')
    ok(('copy_rows.sh', 'copy') in kinds, 'an identical body with the lib not sourced is a copy')
    ok(not any(r[0].endswith('clean_rows.sh') for r in rows), 'a function the lib does not define is in neither rule')
    ok(not any('row_cells_selftest' in r[0] for r in rows),
       'the named exemptions are skipped by name (%r)' % ([r[0] for r in rows],))
    # THE KEY IS (file, family): one line per file-and-lib, not one per function, because the decision is per family.
    base = {('tools/qa/shadow_rows.sh', 'tools/qa/lib/a.inc.sh'): 'deliberate: the row rewrites the greeting',
            ('tools/qa/copy_rows.sh', 'tools/qa/lib/a.inc.sh'): 'debt'}
    _rows, new, carried, stale = judge(root, base)
    ok(new == [] and len(carried) == 2 and stale == [], 'a declared site is carried and nothing is stale (%r %r)'
       % (len(carried), stale))
    # THE RATCHET, BOTH DIRECTIONS.
    open(os.path.join(qa, 'copy_rows.sh'), 'w').write('greet() {\n  echo hi\n}\nother() {\n  echo x\n}\n')
    os.remove(os.path.join(qa, 'copy_rows.sh'))
    _rows, new, carried, stale = judge(root, base)
    ok([k[0] for k in stale] == ['tools/qa/copy_rows.sh'], 'a site that is fixed makes its line stale (%r)'
       % ([k[0] for k in stale],))
    open(os.path.join(qa, 'copy_rows.sh'), 'w').write('greet() {\n  echo hi\n}\n')
    open(os.path.join(qa, 'new_rows.sh'), 'w').write('. "$(dirname "$0")/lib/a.inc.sh"\ngreet() {\n  echo n\n}\n')
    _rows, new, carried, stale = judge(root, {('tools/qa/copy_rows.sh', 'tools/qa/lib/a.inc.sh'): 'debt'})
    ok(sorted({r[0] for r in new}) == ['tools/qa/new_rows.sh', 'tools/qa/shadow_rows.sh'],
       'an undeclared family is new, in both rules (%r)' % (sorted({r[0] for r in new}),))
    # A LIB NAMED IN A COMMENT IS NOT A LIB THIS SCRIPT SOURCES. The scan is a claim about what the shell loads, and
    # fourteen families in the debt file were called shadows only because a comment mentioned the library whose functions
    # the file defines locally - so the census counted shadows the file never loads.
    open(os.path.join(qa, 'comment_rows.sh'), 'w').write(
        '# this row repeats what lib/a.inc.sh does, on purpose\ngreet() {\n  echo something else\n}\n')
    rows = sites(root)
    ok(any(r[0].endswith('comment_rows.sh') and r[2] == 'variant' for r in rows),
       'a lib named only in a comment is not a sourcing, so the definition is a variant')
    # AND THE OTHER DIRECTION: the real sourcing line in shadow_rows.sh still makes it a shadow, which the first case
    # above asserts. Without both, "comment" could be implemented by ignoring sourcing altogether.
    ok(any(r[0].endswith('shadow_rows.sh') and r[2] == 'shadow' for r in rows),
       'a real sourcing line is still a sourcing (%r)' % ([r[2] for r in rows if r[0].endswith('shadow_rows.sh')],))
    # A DEFINITION INSIDE A HEREDOC IS NOT THIS SCRIPT'S DEFINITION, and reading it as one made dump_source_selftest.sh
    # look like the defect it exists to prove: it writes the old mutual shape into a temporary file and runs that file in
    # a separate bash.
    open(os.path.join(qa, 'heredoc_rows.sh'), 'w').write(
        'cat > "$tmp/h.sh" <<\'EOS\'\ngreet() {\n  echo hi\n}\nEOS\n')
    rows = sites(root)
    ok(not any(r[0].endswith('heredoc_rows.sh') for r in rows),
       'a definition inside a heredoc is not a definition in this script (%r)' % ([r for r in rows if r[0].endswith('heredoc_rows.sh')],))
    # A STUB IN A LIB SELFTEST IS A FINDING UNTIL IT IS DECLARED. The stand-in is the point, but "it is a stub" is also
    # the sentence a real shadow would like to use, so the reason is the price of the exemption.
    open(os.path.join(lib, 'thing_selftest.sh'), 'w').write('greet() {\n  echo stand-in\n}\n')
    rows = sites(root)
    ok(any(r[0].endswith('lib/thing_selftest.sh') and r[2] == 'stub' for r in rows),
       'a lib selftest that stands in for a library function is a stub, and a stub is gated')
    _rows, new, _c, _s = judge(root, {})
    ok(any('thing_selftest' in k[0] for k in new), 'an undeclared stub is new')
    _rows, new, _carried, _s = judge(root, {('tools/qa/lib/thing_selftest.sh', 'tools/qa/lib/a.inc.sh'): 'a stand-in'})
    ok(not any('thing_selftest' in k[0] for k in new), 'a declared stub with a reason is carried')
    # A LOCAL VARIANT IS COUNTED AND NOT JUDGED: it duplicates nothing, and it is the reason a copy in the same file
    # cannot be closed with one source line.
    open(os.path.join(qa, 'variant_rows.sh'), 'w').write('greet() {\n  echo something else\n}\n')
    rows = sites(root)
    ok(any(r[0].endswith('variant_rows.sh') and r[2] == 'variant' for r in rows),
       'a name the lib defines, defined locally with a different body, is a variant')
    _rows, new, _c, _s = judge(root, {('tools/qa/copy_rows.sh', 'tools/qa/lib/a.inc.sh'): 'debt'})
    ok(not any('variant_rows' in r[0] for r in new), 'and a variant is never a finding')
    # THE DECISIONS FILE'S OWN RULE, BOTH DIRECTIONS. A declaration carries a reason and the count may move; a line with
    # no reason is a debt entry wearing a declaration's header.
    ok(reasonless({('tools/qa/r.sh', 'tools/qa/lib/a.inc.sh'): 'a variant the row chose on purpose'}) == [],
       'a decision with a reason is not a finding')
    ok(reasonless({('tools/qa/r.sh', 'tools/qa/lib/a.inc.sh'): '   '}) == [('tools/qa/r.sh', 'tools/qa/lib/a.inc.sh')],
       'a decision with no reason reds, in both directions')
    if '--sabotage' in sys.argv[1:]:
        cases.append((False, 'sabotage: this case is deliberately false'))
    for good, label in cases:
        print(('  ok   ' if good else '  FAIL ') + label)
        bad += 0 if good else 1
    print('lib_shadow_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
