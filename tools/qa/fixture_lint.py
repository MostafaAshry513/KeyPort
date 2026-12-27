#!/usr/bin/env python3
"""No fixture may state a device fact it did not get from a recording.

WHY A LINT AND NOT A CONVENTION
  Three device-red rows were host-green on 2026-12-12 because each reader was written against a model of the input and
  then tested by a fixture built from the same model: a prompt strip that assumed a space after the dollar sign, a flip
  set that only knew ==/!=/-eq/-ne, and an include resolver that could not see a $HERE/ prefix. In each case the only
  thing that could disagree was the device. A convention cannot catch that, because the person writing the fixture is the
  person who believes the model; a lint can, because it asks a question the author cannot answer from their own head:
  where did these bytes come from?

THE TWO LEGAL PAYLOADS
  RECORDED. A file under fixtures/ with a one-line sidecar `<name>.assert` naming the build, the row it came from, the
  reader that must extract something from it, and the exact string that reader must return. The equality check runs the
  reader against the bytes and compares, so a reader whose model disagrees reds on the recording instead of on a device.
  The build id is what makes a stale recording visible as a stale build rather than as a green.

  SYNTHETIC. A payload a test builds itself, declared with one sentence naming the assumption it encodes:

      # PAYLOAD kind=synthetic assumption="the device draws the idle line as 'keyport$' with no trailing space (run 48962848476)"

  Synthetic stays allowed: most payloads test logic rather than rendering. It has to say so, and the sentence is a
  required field rather than a checkbox, because "synthetic" with no sentence is a form to fill rather than a fact to
  review.

TERMINAL GEOMETRY COMES FROM THE CAPTURE, NEVER FROM THE FIXTURE AUTHOR
  The pty fixture rendered one long line, so it could never wrap the way the device wraps at about 48 columns, and it went
  on passing while seven rows were unmeasured (PTY0b, PTY2, GT5, HF4, PTY5, PTY6, PTY8 - run 48969726021). A payload that
  a wrapping row depends on must therefore declare `wrap=required width=<n>`, where n is the width the capture states or
  the widest line the device's own dump carries, and the payload must actually wrap. A payload that declares wrap=required
  but does not wrap reports its row UNMEASURED - never a pass, and never a green that says "the reader handled the wrap".

USAGE
  fixture_lint.py                       lint the tree, compare the undeclared count with the baseline
  fixture_lint.py --report              the population, split by kind, with the undeclared sites listed
  fixture_lint.py --check               also run the equality check for every recorded payload
  fixture_lint.py --baseline PATH       the retrofit baseline (default tools/qa/fixture_baseline.txt)
  fixture_lint.py --root DIR            lint a different tree (the self-test uses this)
  fixture_lint.py --self-test           prove each rule can red, on a tree built to break it
"""

import argparse
import os
import re
import shlex
import subprocess
import sys

DEVICE_MARKERS = re.compile(r'<hierarchy|content-desc="|<\?xml|KeyPortLsp|keyport\$')
SELFTEST_NAME = re.compile(r'(_selftest\.sh|_selftest\.py|_test\.sh|_test\.py)$')
# A line that EMITS device-shaped bytes is a payload site; a line that MATCHES them is a reader.
EMITS = re.compile(r'printf|echo |cat > |write\(|\.write\(|>>>')
READER_LINE = re.compile(r'^\s*(#|grep|\[\[|\[ |if |assert |re\.search|xml_has|texts|res )')
# A payload is also a device-shaped string assigned to a variable (SCREEN=$'keyport$ ...'), which carries no emission
# verb at all: keying the census on printf/echo undercounted exactly the screen fixtures, and matched the word 'echo'
# when it happened to sit inside the payload text.
ASSIGN = re.compile(r'^\s*[A-Za-z_][A-Za-z0-9_]*=\$?[\'"]')
HEREDOC = re.compile(r"<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?")
TRIPLE = re.compile(r'^(\s*)[rRbBuU]?("""|\'\'\')')
DECL = re.compile(r'#\s*PAYLOAD\b(.*)$')
KV = re.compile(r'(\w+)=("([^"]*)"|\'([^\']*)\'|(\S+))')

REQUIRED_RECORDED = ('build', 'buildrun', 'row', 'reader', 'expect')
PLACEHOLDERS = ('todo', 'tbd', 'fixme', 'xxx', '?', 'unknown')

# A reader is named, never quoted from a data file: the tool owns the command it runs, the payload is only stdin.
ADAPTERS = {
    # the pane's logical input line, exactly what the terminal rows compare against
    'pane_input_line': {'lib': 'tools/qa/lib/term_verified.inc.sh', 'func': 'strip_prompt', 'mode': 'pane_desc'},
    # the pane node's whole content-desc, unescaped - the bytes a reader that takes the pane text sees
    'pane_desc': {'lib': 'tools/qa/lib/term_verified.inc.sh', 'func': 'printf', 'mode': 'pane_desc'},
    # THE SCREEN READERS. These four dumps under fixtures/dumps are editor screens, and the readers that answer them live
    # in tools/qa/bigfile_rows.sh - the same five reader_lint.py pins. They are not pane readers: they take a dump name and
    # read $OUT/<name>.xml, so the adapter writes the payload out under that name, sets OUT to the directory it wrote it
    # in, and calls the function the way the row calls it. {dump} and {arg} are filled from the sidecar, and a reader that
    # takes a second argument declares arg= beside it rather than having one guessed for it.
    'status_line': {'lib': 'tools/qa/bigfile_rows.sh', 'func': 'status_line', 'call': '{func} {dump}'},
    # THE LSP LINES. Not a dump: these readers take the log TEXT as their argument, so the adapter hands them the
    # recorded bytes rather than a file name. lsp_term is the one-value reader - the last layout line's term=
    # field - which is what the keymap row's precondition stands on, so it is what a recording can assert.
    # lsp_term takes the log text in $1, so it is a content reader: the harness hands it the recorded bytes. It was
    # registered as a call-style reader reading {dump}, and {dump} names 'dump' while screen_equality writes
    # 'dump.xml' - so `cat dump` printed nothing and the reader was called with an empty string.
    'lsp_term': {'lib': 'tools/qa/lib/lsp_lines.inc.sh', 'func': 'lsp_term', 'mode': 'raw'},
    'status_fields': {'lib': 'tools/qa/bigfile_rows.sh', 'func': 'status_fields', 'call': '{func} {arg}',
                      'needs_arg': 'the status line to parse'},
    'tab_open': {'lib': 'tools/qa/bigfile_rows.sh', 'func': 'tab_open', 'call': '{func} {dump} {arg}',
                 'needs_arg': 'the tab name to look for'},
    'tab_modified': {'lib': 'tools/qa/bigfile_rows.sh', 'func': 'tab_modified', 'call': '{func} {dump} {arg}',
                     'needs_arg': 'the tab name to look for'},
    'editor_text': {'lib': 'tools/qa/bigfile_rows.sh', 'func': 'editor_text', 'call': '{func} {dump}'},
    # THE SHELL GUARD'S HEADER READER. It takes a dump name and reads $OUT/<name>.xml, like the screen readers above, and
    # it is the reader the two shell rows stand on - so a recording of the state those rows exist for can say what it
    # answers. On a dump with no terminal node it answers the empty string, which is what expect_empty=yes declares; a
    # pane reader cannot be used for that payload at all, because there is no pane node to extract from it.
    'shell_header': {'lib': 'tools/qa/lib/shell_assert.inc.sh', 'func': 'shell_header', 'call': '{func} {dump}'},
}


def parse_decl(text):
    """`kind=synthetic assumption="..."` -> {'kind': 'synthetic', 'assumption': '...'}"""
    out = {}
    for m in KV.finditer(text):
        out[m.group(1)] = m.group(3) if m.group(3) is not None else (
            m.group(4) if m.group(4) is not None else m.group(5))
    return out


def unescape_desc(xml_text):
    """The TerminalPane content-desc as the app rendered it: &#10; is a newline inside the attribute."""
    m = re.search(r'class="[^"]*TerminalPane"[^>]*content-desc="([^"]*)"', xml_text)
    if not m:
        m = re.search(r'content-desc="([^"]*)"[^>]*class="[^"]*TerminalPane"', xml_text)
    if not m:
        return None
    return (m.group(1).replace('&#10;', '\n').replace('&quot;', '"')
            .replace('&lt;', '<').replace('&gt;', '>').replace('&amp;', '&'))


class Site:
    def __init__(self, path, line, kind, decl, body, sidecar=None):
        self.path = path
        self.line = line
        self.kind = kind          # 'heredoc' | 'triple' | 'file'
        self.decl = decl or {}
        self.body = body
        self.sidecar = sidecar

    @property
    def id(self):
        return '%s:%s' % (self.path, self.line)

    @property
    def declared(self):
        return bool(self.decl)

    @property
    def payload_kind(self):
        return self.decl.get('kind', '')


def scan_tree(root):
    """Every payload site: a block in a host self-test that emits device-shaped bytes, or a file under fixtures/."""
    sites = []
    for base, _dirs, files in os.walk(os.path.join(root, 'tools', 'qa')):
        for name in sorted(files):
            path = os.path.join(base, name)
            rel = os.path.relpath(path, root)
            under_fixtures = rel.startswith('tools/qa/fixtures' + os.sep)
            if under_fixtures:
                if name.endswith('.assert'):
                    continue
                side = path + '.assert'
                side = side if os.path.exists(side) else None
                sites.append(Site(rel, 1, 'file', read_sidecar(side) if side else {}, read(path), side))
                continue
            if not SELFTEST_NAME.search(name):
                continue
            text = read(path)
            lines = text.split('\n')
            i = 0
            while i < len(lines):
                m = HEREDOC.search(lines[i])
                if m:
                    tag = m.group(1)
                    j = i + 1
                    body = []
                    while j < len(lines) and lines[j].strip() != tag:
                        body.append(lines[j])
                        j += 1
                    if body and DEVICE_MARKERS.search('\n'.join(body)):
                        sites.append(Site(rel, i + 1, 'heredoc', declaration_above(lines, i),
                                          '\n'.join(body)))
                    i = j + 1
                    continue
                t = TRIPLE.match(lines[i])
                if t:
                    q = t.group(2)
                    j = i + 1
                    body = []
                    while j < len(lines) and q not in lines[j]:
                        body.append(lines[j])
                        j += 1
                    if body and DEVICE_MARKERS.search('\n'.join(body)):
                        sites.append(Site(rel, i + 1, 'triple', declaration_above(lines, i),
                                          '\n'.join(body)))
                    i = j + 1
                    continue
                if (DEVICE_MARKERS.search(lines[i]) and (EMITS.search(lines[i]) or ASSIGN.search(lines[i]))
                        and not READER_LINE.search(lines[i])):
                    sites.append(Site(rel, i + 1, 'line', declaration_above(lines, i), lines[i]))
                i += 1
    return sites


def read(path):
    with open(path, encoding='utf-8', errors='replace') as fh:
        return fh.read()


def declaration_above(lines, i):
    """The nearest '# PAYLOAD' comment above line i, allowing other comment lines in between but no code."""
    j = i - 1
    while j >= 0:
        s = lines[j].strip()
        m = DECL.search(lines[j])
        if m:
            return parse_decl(m.group(1))
        if s == '' or s.startswith('#'):
            j -= 1
            continue
        break
    return {}


def read_sidecar(path):
    """One line, fields as kind=value. A sidecar with a second non-comment line is an error, not a merge."""
    lines = [l for l in read(path).split('\n') if l.strip() and not l.strip().startswith('#')]
    if len(lines) != 1:
        return {'_error': 'the assertion file must be exactly one line, found %d' % len(lines)}
    return parse_decl(lines[0])


def visible_len(line):
    """The width a terminal spends on a line: its characters, with no terminal control sequences counted."""
    return len(re.sub(r'\x1b\[[0-9;]*m', '', line))


def geometry(site):
    """(status, detail) for the geometry rule. status: 'ok' | 'unmeasured' | 'error'."""
    if site.decl.get('wrap') != 'required':
        return 'ok', ''
    width = site.decl.get('width', '')
    if not re.fullmatch(r'\d+', str(width)) or int(width) < 10:
        return 'error', 'wrap=required needs width=<n> from the capture, got %r' % width
    text = site.body or ''
    rendered = unescape_desc(text)
    if rendered is not None:
        text = rendered          # a dump wraps in the attribute, not in the XML source
    longest = max([visible_len(l) for l in text.split('\n')] or [0])
    if longest < int(width) - 1:
        return 'unmeasured', ('declares wrap=required width=%s but its longest line is %d, so it never wraps: '
                              'the row that depends on the wrap is UNMEASURED' % (width, longest))
    return 'ok', ''


def missing_arg(reader, decl):
    """The 'arg' problem for a reader whose call needs a second argument, or None.

    A PLACEHOLDER THAT NEEDS AN ARGUMENT SAYS SO BY ITSELF. needs_arg was only enforced when the adapter declared it, so
    a call of '{func} {arg}' without it rendered the missing value as '' and the reader answered nothing: the lint then
    reported an equality red, which reads as the reader's fault, and that is how a registered-but-unpassed argument cost
    an investigation. The placeholder IS the declaration; needs_arg only adds the sentence that says what the argument
    is. Adapters that declare it behave exactly as before.
    """
    spec = ADAPTERS.get(reader or '', {})
    needs = spec.get('needs_arg') or ('an argument the recording must name' if '{arg}' in spec.get('call', '') else None)
    if needs and not decl.get('arg'):
        return ('arg', 'the reader %r takes a second argument (%s); name it with arg=' % (reader, needs))
    return None


def validate(site):
    """Every rule except the equality check. Returns a list of (code, message)."""
    problems = []
    if not site.declared:
        if site.kind == 'file':
            problems.append(('assertion', 'a payload under fixtures/ needs a one-line .assert beside it naming the '
                                          'build, the row, the reader and the expected extraction'))
        else:
            problems.append(('undeclared', 'no "# PAYLOAD kind=..." declaration above this payload'))
        return problems
    kind = site.payload_kind
    if kind not in ('synthetic', 'recorded'):
        problems.append(('kind', 'kind must be synthetic or recorded, got %r' % kind))
        return problems
    if site.decl.get('_error'):
        problems.append(('sidecar', site.decl['_error']))
    if kind == 'synthetic':
        if site.kind == 'file':
            problems.append(('synthetic-file',
                             'a payload under fixtures/ must be recorded: a file that stands in for a device artifact '
                             'is either bytes a device produced or it is not a fixture'))
        sentence = (site.decl.get('assumption') or '').strip()
        if not sentence:
            problems.append(('assumption', 'synthetic needs assumption="<one sentence naming the assumption>"'))
        else:
            low = sentence.lower()
            if len(sentence.split()) < 6:
                problems.append(('assumption', 'the assumption is %d words, too short to name an assumption: %r'
                                 % (len(sentence.split()), sentence)))
            for bad in PLACEHOLDERS:
                if bad in low:
                    problems.append(('assumption', 'the assumption carries the placeholder %r: %r' % (bad, sentence)))
            if 'width' in site.decl:
                if not re.search(r'(run\s*\d{8,}|capture|dump)', low):
                    problems.append(('width-source',
                                     'width=%s must come from the capture, so the assumption must name it '
                                     '(a run id, a capture or a dump): %r' % (site.decl['width'], sentence)))
    else:  # recorded
        if site.kind != 'file':
            problems.append(('recorded-inline',
                             'a recorded payload must be a file under fixtures/ with a one-line .assert beside it, '
                             'not a block inside a test'))
        if not site.sidecar:
            problems.append(('assertion', 'a recorded payload needs a one-line .assert beside it'))
        # AN EMPTY ANSWER IS AN ANSWER. scrolled-no-surfaces is kept because the screen carried NO status line, so the
        # extraction the row depends on is the empty string - and `expect=` cannot say that, because absent and empty are
        # the same token. expect_empty=yes says it, and it may not be combined with expect=.
        empty_expect = site.decl.get('expect_empty') == 'yes'
        # PROVENANCE IS TOTAL: A RECORDING EITHER NAMES ITS BUILD OR SAYS ITS BUILD WAS NEVER RECORDED. The two dumps below
        # came from a device session on 13 December whose run nobody wrote down, and a dump carries no build id of its own,
        # so there is no value to put in build= - but a sidecar with the field left blank is indistinguishable from one
        # nobody checked. provenance=unrecorded plus the note that says what is known is the third state, and it is stated
        # rather than implied: "provenance not recorded" and "provenance not checked" are different facts about a fixture.
        unrecorded = site.decl.get('provenance') == 'unrecorded'
        if unrecorded and not site.decl.get('note'):
            problems.append(('provenance', 'provenance=unrecorded must carry note="<what is known instead>": the tab name, '
                                           'the date, and that no artifact member matched'))
        for field in REQUIRED_RECORDED:
            if field == 'expect' and empty_expect:
                continue
            if field in ('build', 'buildrun') and unrecorded:
                continue
            if not site.decl.get(field):
                problems.append(('field', 'recorded payload is missing %s=' % field))
        if empty_expect and site.decl.get('expect'):
            problems.append(('field', 'expect= and expect_empty=yes contradict each other: drop one'))
        problem = missing_arg(site.decl.get('reader'), site.decl)
        if problem:
            problems.append(problem)
        if site.decl.get('reader') and site.decl['reader'] not in ADAPTERS:
            problems.append(('reader', 'unknown reader %r (known: %s)'
                             % (site.decl['reader'], ', '.join(sorted(ADAPTERS)))))
        build = site.decl.get('build', '')
        if build and not re.fullmatch(r'[0-9a-f]{7,40}', build):
            problems.append(('build', 'build must be a product sha, got %r' % build))
    status, detail = geometry(site)
    if status == 'error':
        problems.append(('geometry', detail))
    return problems


def equality(site, root):
    """Run the declared reader against the recorded bytes and compare with expect. Returns (ok, got, why)."""
    name = site.decl.get('reader')
    if name not in ADAPTERS:
        return False, '', 'unknown reader %r' % name
    spec = ADAPTERS[name]
    if spec.get('call'):
        return screen_equality(site, root, spec)
    lib, func, mode = spec['lib'], spec['func'], spec['mode']
    if mode == 'pane_desc':
        text = unescape_desc(site.body or '')
        if text is None:
            return False, '', 'the payload carries no TerminalPane content-desc'
    else:
        text = site.body or ''
    script = '. "$1"; shift; %s "$@"' % func
    try:
        proc = subprocess.run(['bash', '-c', script, '_', os.path.join(root, lib), text],
                              capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError) as exc:
        return False, '', 'the reader could not be run: %s' % exc
    if proc.returncode != 0:
        return False, proc.stdout, 'the reader exited %d: %s' % (proc.returncode, proc.stderr.strip()[:200])
    # ONE TRAILING NEWLINE IS THE TRANSPORT, NOT THE ANSWER: a shell function that prints a line ends with one, and
    # the sidecar's expect= is a single line with no newline in it. screen_equality already strips it for the
    # call-style readers; the content readers compare the same way or every line-printing reader reds on the
    # newline instead of on its answer.
    return proc.stdout.rstrip('\n') == site.decl.get('expect', ''), proc.stdout, ''


def shell_function(path, name):
    """The body of a shell function, from 'name() {' to the first line that is exactly '}' - reader_lint's extractor."""
    try:
        text = open(path, errors='replace').read()
    except OSError:
        return None
    m = re.search(r'(?m)^' + re.escape(name) + r'\(\)\s*\{', text)
    if not m:
        return None
    lines = text[m.start():].split('\n')
    body = [lines[0]]
    for line in lines[1:]:
        body.append(line)
        if line == '}':
            break
    return '\n'.join(body)


def screen_equality(site, root, spec):
    """Run a screen reader from bigfile_rows.sh against the recorded bytes, the way the row calls it."""
    body = shell_function(os.path.join(root, spec['lib']), spec['func'])
    if body is None:
        return False, '', 'the reader %r is gone from %s; a rename is a change to the contract the rows rely on' % (
            spec['func'], spec['lib'])
    # A READER THAT CALLS A SIBLING HELPER IN ITS OWN LIB GETS '' HERE AND AN ANSWER BY HAND. The harness extracts ONE
    # function and runs it with OUT set, so a reader whose body calls a helper defined a few lines above it dies with
    # "command not found" - or, if the failure sits inside a pipeline, exits 0 and prints nothing. The linter then reports
    # "returned ''", which reads as the reader's answer rather than as the harness never having given it what it needs.
    # So the siblings are named before the run: a body that calls a function this lib defines elsewhere is a gap in the
    # harness, and it is reported as one.
    import tempfile, shlex
    lib_text = open(os.path.join(root, spec['lib']), encoding='utf-8', errors='replace').read()
    siblings = set(re.findall(r'(?m)^\s*(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\(\)\s*\{', lib_text)) - {spec['func']}
    missing = sorted(s for s in siblings
                     if re.search(r'(?m)(?:^|[;|&{]\s*|\$\(|\bthen\s+|\belse\s+|\bdo\s+)' + re.escape(s) + r'\b', body))
    if missing:
        return False, '', ('the reader %r calls %s, which %s defines and this harness does not include: the reader was '
                           'run without the helper it needs, so its answer here says nothing about the dump'
                           % (spec['func'], ', '.join(missing), spec['lib']))
    tmp = tempfile.mkdtemp()
    try:
        dump = 'dump'
        with open(os.path.join(tmp, dump + '.xml'), 'w') as f:
            f.write(site.body or '')
        call = spec['call'].format(func=spec['func'], dump=shlex.quote(dump),
                                   arg=shlex.quote(site.decl.get('arg', '')))
        run = os.path.join(tmp, 'run.sh')
        with open(run, 'w') as f:
            f.write('set -u\nOUT=%s\n%s\n%s\n' % (shlex.quote(tmp), body, call))
        proc = subprocess.run(['bash', run], capture_output=True, text=True, timeout=60)
        if proc.returncode != 0:
            return False, proc.stdout, 'the reader exited %d: %s' % (proc.returncode, proc.stderr.strip()[:200])
        # THE RECORDED ANSWER IS THE EXTRACTION, NOT THE ECHO. A shell function that prints a line adds a newline, so one
        # trailing newline is the transport rather than the answer - trailing blank lines are stripped, and nothing else is.
        got = proc.stdout.rstrip('\n')
        want = '' if site.decl.get('expect_empty') == 'yes' else site.decl.get('expect', '')
        # AN EMPTY ANSWER FROM A NON-EMPTY EXPECTATION SAYS NOTHING ON ITS OWN. The reader exited 0 and printed nothing,
        # which is either "the dump does not carry it" or "the reader never looked" - so the same body is re-run with a
        # trace and the last lines of it are carried in the message. The verdict does not change; what changes is that the
        # red names the reader's own behaviour instead of reporting silence as an answer.
        why = ''
        if not got and want:
            run2 = os.path.join(tmp, 'run-trace.sh')
            lines = ['set -u', 'OUT=%s' % shlex.quote(tmp), 'export PS4="+ "', 'set -x', body, call]
            with open(run2, 'w') as f:
                f.write(chr(10).join(lines) + chr(10))
            tr = subprocess.run(['bash', run2], capture_output=True, text=True, timeout=60)
            tail = [l for l in tr.stderr.strip().split('\n') if l.strip()][-4:]
            why = 'the reader exited 0 and printed nothing; its trace ends: %s' % ' | '.join(tail)
        return got == want, got, why
    except (OSError, subprocess.SubprocessError) as exc:
        return False, '', 'the reader could not be run: %s' % exc
    finally:
        import shutil
        shutil.rmtree(tmp, ignore_errors=True)


def baseline(path):
    """The retrofit debt: one '<count> <file>' line per test with undeclared payloads."""
    out = {}
    if not os.path.exists(path):
        return out
    for line in read(path).split('\n'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split(None, 1)
        if len(parts) == 2 and parts[0].isdigit():
            out[parts[1]] = int(parts[0])
    return out


# NAMED EXEMPTIONS, AND ONLY THIS KIND. A self-test that builds the device bytes it is testing IS the fixture, so its
# stubs are not a row that read the screen: the payload is the thing under test and the assertion is about what the
# stub answers. The precedent is texts_old() in fresh_certified_selftest.sh, which is whitelisted by name for the same
# reason. An exemption is a sentence here, beside the file it names, and never a line in fixture_baseline.txt - the
# baseline is debt that may only shrink, and this is not debt.
EXEMPT = {
    'tools/qa/lib/openfile_restricted_selftest.sh':
        'adb() and dump_to() are the stubs this self-test tests: the screen is the recording it copies into $OUT/fix, '
        'and the assertion is about what openfile.inc.sh does with those bytes. A row script that read a real screen '
        'would be the debt this lint counts; this one never reads a screen at all.',
}


def run(root, base_path, do_check, report, allow_empty=False):
    # A CENSUS THAT FOUND NOTHING IS NOT A CLEAN TREE. Run from tools/qa, the old code found no payload site, printed
    # "clean (0 payload sites ...)" and exited 0 - a lint passing for the reason it exists to catch. Two answers: a root
    # with no tools/qa under it says so, and a real root with no sites needs --allow-empty.
    qa_dir = os.path.join(root, 'tools', 'qa')
    if not os.path.isdir(qa_dir):
        print('fixture_lint: no tools/qa under %s, so there is nothing to census here - run from the repo root or pass '
              '--root <repo>' % root)
        return 2
    sites = scan_tree(root)
    if not sites and not allow_empty:
        print('fixture_lint: the census found no payload site under %s - that is a finding about the scan, not a clean '
              'tree; pass --allow-empty if the tree really has none' % qa_dir)
        return 2
    problems = []
    unmeasured = []
    undeclared_by_file = {}
    kinds = {'synthetic': 0, 'recorded': 0, 'none': 0}
    for site in sites:
        kinds[site.payload_kind or 'none'] += 1
        if not site.declared and site.kind != 'file':
            undeclared_by_file[site.path] = undeclared_by_file.get(site.path, 0) + 1
            continue
        for code, msg in validate(site):
            problems.append((site.id, code, msg))
        status, detail = geometry(site)
        if status == 'unmeasured':
            unmeasured.append((site.id, site.decl.get('row', '?'), detail))
        if do_check and site.payload_kind == 'recorded':
            ok, got, why = equality(site, root)
            if not ok:
                problems.append((site.id, 'equality',
                                 'the reader %r returned %r, the assertion says %r%s'
                                 % (site.decl.get('reader'), got, site.decl.get('expect'),
                                    (' (%s)' % why) if why else '')))
    base = baseline(base_path)
    grown = []
    for path, count in sorted(undeclared_by_file.items()):
        if os.path.relpath(path, root) in EXEMPT or path in EXEMPT:
            continue
        allowed = base.get(path, 0)
        if count > allowed:
            grown.append((path, allowed, count))
    for path, allowed in base.items():
        if allowed and path not in undeclared_by_file:
            grown.append((path, allowed, 0))  # a debt paid: the baseline must come down in the same commit

    if report:
        print('payload sites: %d in %d files' % (len(sites), len({s.path for s in sites})))
        print('  synthetic: %d   recorded: %d   undeclared: %d'
              % (kinds['synthetic'], kinds['recorded'], kinds['none']))
        print('  declared with wrap=required: %d'
              % len([s for s in sites if s.decl.get('wrap') == 'required']))
        for path, count in sorted(undeclared_by_file.items()):
            print('  debt %3d  %s' % (count, path))
        for sid, row, detail in unmeasured:
            print('  UNMEASURED row=%s  %s  %s' % (row, sid, detail))
    for sid, code, msg in problems:
        print('RED %-14s %s  %s' % (code, sid, msg))
    for path, allowed, count in grown:
        print('RED %-14s %s  baseline %d, now %d (the debt may only shrink, and a new file may not join it)'
              % ('baseline', path, allowed, count))
    if problems or grown:
        print('fixture_lint: %d finding(s)' % (len(problems) + len(grown)))
        return 1
    print('fixture_lint: clean (%d payload sites, %d synthetic, %d recorded, baseline debt %d)'
          % (len(sites), kinds['synthetic'], kinds['recorded'], sum(base.values())))
    return 0


SELFTEST_TREE = {
    'tools/qa/fixture_lint.py': '',
    'tools/qa/lib/term_verified.inc.sh': 'strip_prompt() { printf "%s" "$1"; }\n',
    'tools/qa/fixtures/rec/pty0b.xml': (
        '<hierarchy><node class="app.keyport.ide.TerminalPane" text="" '
        'content-desc="KeyPort shell: BusyBox ash&#10;keyport$ echo first > /sdcard/Download/pty0&#10;b.txt" '
        'bounds="[0,0][1,1]" /></hierarchy>\n'),
    'tools/qa/fixtures/rec/pty0b.xml.assert': (
        'kind=recorded build=94037462 buildrun=49086083751 row=PTY0b reader=pane_input_line '
        'expect="echo first > /sdcard/Download/pty0b.txt" width=48 wrap=required\n'),
    'tools/qa/fixtures/rec/stale.xml': (
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'),
    'tools/qa/fixtures/rec/wrong.xml': (
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="KeyPort shell&#10;keyport$ echo hi" />'
        '</hierarchy>\n'),
    'tools/qa/fixtures/rec/wrong.xml.assert': (
        'kind=recorded build=65eb56bb buildrun=1 row=PTY0b reader=pane_input_line expect="echo hi"\n'),
    'tools/qa/fixtures/rec/incomplete.xml': (
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'),
    'tools/qa/fixtures/rec/incomplete.xml.assert': (
        'kind=recorded build=65eb56bb buildrun=1 reader=pane_input_line expect="keyport$"\n'),
    # THE SCREEN ADAPTERS, on a tree built to break them: a reader that lives in bigfile_rows.sh and answers from a dump
    # named on the command line, exactly the shape the four corpus dumps need. One recording agrees with it, one does not,
    # and one names a reader that takes a second argument and does not give it.
    'tools/qa/bigfile_rows.sh': (
        '#!/usr/bin/env bash\n'
        'status_line() { # dump -> the node\'s own description\n'
        '  python3 - "$OUT/$1.xml" <<\'PYX\'\n'
        'import html, re, sys\n'
        'x = open(sys.argv[1], errors="ignore").read()\n'
        'm = re.search(r\'content-desc="([^"]*)"\', x)\n'
        'print(html.unescape(m.group(1)) if m else "")\n'
        'PYX\n'
        '}\n'
        'tab_modified() { # dump tab -> yes/no\n'
        '  grep -q "$2" "$OUT/$1.xml" && echo yes || echo no; }\n'),
    'tools/qa/fixtures/dumps/screen-ok.xml': '<hierarchy><node content-desc="Plain text  Ln 1, Col 1" /></hierarchy>\n',
    'tools/qa/fixtures/dumps/screen-ok.xml.assert': (
        'kind=recorded build=94037462 buildrun=49086083751 row=BIG-CAP reader=status_line '
        'expect="Plain text  Ln 1, Col 1"\n'),
    'tools/qa/fixtures/dumps/screen-wrong.xml': '<hierarchy><node content-desc="Plain text  Ln 1, Col 1" /></hierarchy>\n',
    'tools/qa/fixtures/dumps/screen-wrong.xml.assert': (
        'kind=recorded build=94037462 buildrun=49086083751 row=BIG-CAP reader=status_line '
        'expect="Plain text  Ln 1, Col 2"\n'),
    'tools/qa/fixtures/dumps/screen-empty-wrong.xml': '<hierarchy><node content-desc="a status line" /></hierarchy>\n',
    'tools/qa/fixtures/dumps/screen-empty-wrong.xml.assert': (
        'kind=recorded build=94037462 buildrun=49086083751 row=BIG-SCROLL reader=status_line expect_empty=yes\n'),
    'tools/qa/fixtures/dumps/screen-arg.xml': '<hierarchy><node content-desc="big.txt" /></hierarchy>\n',
    'tools/qa/fixtures/dumps/screen-arg.xml.assert': (
        'kind=recorded build=94037462 buildrun=49086083751 row=BIG-CAP reader=tab_modified expect=yes\n'),
    'tools/qa/fixtures/rec/nosidecar.xml': (
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'),
    'tools/qa/synthetic_ok_selftest.sh': (
        '#!/usr/bin/env bash\n'
        '# PAYLOAD kind=synthetic assumption="the device draws the idle line as keyport$ with no trailing space (run 48962848476)"\n'
        'cat > "$OUT/pane.xml" <<\'XML\'\n'
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'
        'XML\n'),
    # an ASSIGNED payload, which the first census could not see: no emission verb anywhere on the line
    'tools/qa/assigned_selftest.sh': (
        '#!/usr/bin/env bash\n'
        'SCREEN=$\'keyport$ echo TXT1OK1\\nTXT1OK1\'\n'),
    'tools/qa/assigned_ok_selftest.sh': (
        '#!/usr/bin/env bash\n'
        '# PAYLOAD kind=synthetic assumption="the device draws the echoed command then its output, with the marker redrawn after it (run 48962848476)"\n'
        'SCREEN=$\'keyport$ echo TXT1OK1\\nTXT1OK1\'\n'),
    'tools/qa/synthetic_bare_selftest.sh': (
        '#!/usr/bin/env bash\n'
        'cat > "$OUT/pane.xml" <<\'XML\'\n'
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'
        'XML\n'),
    'tools/qa/synthetic_noreason_selftest.sh': (
        '#!/usr/bin/env bash\n'
        '# PAYLOAD kind=synthetic assumption="TODO"\n'
        'cat > "$OUT/pane.xml" <<\'XML\'\n'
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'
        'XML\n'),
    'tools/qa/synthetic_width_selftest.sh': (
        '#!/usr/bin/env bash\n'
        '# PAYLOAD kind=synthetic width=48 assumption="a terminal with one short line"\n'
        'cat > "$OUT/pane.xml" <<\'XML\'\n'
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>\n'
        'XML\n'),
    'tools/qa/synthetic_nowrap_selftest.sh': (
        '#!/usr/bin/env bash\n'
        '# PAYLOAD kind=synthetic wrap=required width=48 assumption="one long line, deliberately not wrapped"\n'
        'cat > "$OUT/pane.xml" <<\'XML\'\n'
        '<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$ echo short" /></hierarchy>\n'
        'XML\n'),
}


def self_test():
    """Every rule reds on a tree built to break it, and the clean parts of the same tree stay green."""
    import tempfile
    fails = 0
    with tempfile.TemporaryDirectory() as tmp:
        for rel, text in SELFTEST_TREE.items():
            path = os.path.join(tmp, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, 'w', encoding='utf-8') as fh:
                fh.write(text)
        base = os.path.join(tmp, 'baseline.txt')
        with open(base, 'w', encoding='utf-8') as fh:
            fh.write('# retrofit debt\n1 tools/qa/synthetic_bare_selftest.sh\n')

        def expect(name, want_codes, do_check=False, base_path=None):
            base_path = base_path or base
            nonlocal fails
            proc = subprocess.run([sys.executable, os.path.abspath(__file__), '--root', tmp,
                                   '--baseline', base_path] + (['--check'] if do_check else []),
                                  capture_output=True, text=True)
            out = proc.stdout
            # ONE TEST, BECAUSE THE OTHER WAS THE SAME TEST. The two forms were ('RED %-14s' % c) and ('RED %s' % c), and
            # the padded string CONTAINS the bare one, so any code printed padded also matched the bare test: the first
            # comparison could not change the answer, which is why both flipped silently (harness: line 647 twice). The
            # padded form was written for a printer that padded codes to 14 columns, and "RED <code>" is inside every
            # such line anyway, so dropping it removes a redundant comparison rather than a check.
            missing = [c for c in want_codes if ('RED %s' % c) not in out]
            ok = not missing
            print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   [missing %s]\n%s' % (missing, out)))
            if not ok:
                fails += 1

        expect('a recording whose reader disagrees with its assertion reds (equality)', ['equality'], do_check=True)
        expect('a SCREEN reader whose answer disagrees with the recording reds (equality)', ['equality'], do_check=True)
        expect('a screen reader that takes a second argument and is given none reds', ['arg'])
        # AND THE SAME MISTAKE IN A NEW ADAPTER: '{arg}' in the call, no needs_arg declared, no arg= in the recording.
        # This one is checked in process rather than through the tree, because the adapters are a module constant and a
        # subprocess run cannot be given a new one - the rule is what is being witnessed, not the tree around it.
        ADAPTERS['selftest_arg_only'] = {'lib': 'tools/qa/bigfile_rows.sh', 'func': 'status_line', 'call': '{func} {arg}'}
        try:
            got = missing_arg('selftest_arg_only', {})
        finally:
            del ADAPTERS['selftest_arg_only']
        if got and got[0] == 'arg':
            print('  PASS  a {arg} call with no needs_arg reds for the missing argument')
        else:
            print('  FAIL  a {arg} call with no needs_arg stayed green: %r' % (got,))
            fails += 1
        expect('a recording that says the answer is EMPTY, against a reader that answers, reds (equality)', ['equality'],
               do_check=True)
        expect('a recorded payload with no .assert reds', ['assertion'])
        expect('a recorded payload missing row= reds', ['field'])
        expect('a complete recording whose reader agrees stays green', [])
        empty = os.path.join(tmp, 'baseline_empty.txt')
        with open(empty, 'w', encoding='utf-8') as fh:
            fh.write('# no debt allowed\n')
        expect('a synthetic payload with no declaration reds as growth', ['baseline'], base_path=empty)
        expect('a synthetic payload whose sentence is a placeholder reds', ['assumption'])
        expect('a width with no capture named reds', ['width-source'])
        expect('a wrap=required payload that never wraps reports UNMEASURED', [])
        expect('a synthetic payload with a real sentence stays green', [])
        expect('an ASSIGNED payload with no declaration reds as growth', ['baseline'], base_path=empty)
        expect('an assigned payload with a declaration stays green', [])
        # and the UNMEASURED line must be printed for the unwrapped payload
        proc = subprocess.run([sys.executable, os.path.abspath(__file__), '--root', tmp,
                               '--baseline', base, '--report'], capture_output=True, text=True)
        if 'UNMEASURED' in proc.stdout and 'synthetic_nowrap_selftest.sh' in proc.stdout:
            print('  PASS  the unwrapped payload is reported UNMEASURED, not passed')
        else:
            print('  FAIL  the unwrapped payload was not reported UNMEASURED\n' + proc.stdout)
            fails += 1
        # THE HARNESS'S OWN TWO BLIND SPOTS, driven directly rather than through the spec table.
        # (1) A READER THAT CALLS A SIBLING. The harness extracts one function, so a reader whose body calls a helper
        # defined above it in the same lib runs without that helper - and the message used to read as the reader's
        # answer. It must now name the missing sibling as a gap in the harness.
        sibdir = os.path.join(tmp, 'sib')
        os.makedirs(sibdir, exist_ok=True)
        siblib = os.path.join(sibdir, 'sib_rows.sh')
        with open(siblib, 'w', encoding='utf-8') as fh:
            fh.write('inner_term() { grep -o "term=[01]" "$OUT/$1.xml" | head -1; }' + chr(10)
                     + 'sib_term() { inner_term "$1"; }' + chr(10))
        class _Site:
            body = '<node term="0" />' + chr(10)
            decl = {'expect': 'term=0', 'arg': ''}
        spec = {'lib': os.path.relpath(siblib, tmp), 'func': 'sib_term', 'call': '{func} {dump}'}
        ok, got, why = screen_equality(_Site, tmp, spec)
        if ok or 'inner_term' not in why:
            print('  FAIL  a reader that calls a missing sibling was not reported as a harness gap: %r' % (why,))
            fails += 1
        else:
            print('  PASS  a reader that calls a missing sibling names the sibling, not the reader')
        # (2) A PIPELINE THAT HIDES THE FAILURE. grep finds nothing, head exits 0, the run exits 0 and prints nothing,
        # and the old message said only "returned ''". The trace has to be carried so the red says what happened.
        with open(siblib, 'w', encoding='utf-8') as fh:
            fh.write('pipe_term() { grep -o "term=[01]" "$OUT/$1.xml" 2>/dev/null | head -1; }' + chr(10))
        class _Empty:
            body = '<node />' + chr(10)
            decl = {'expect': 'term=0', 'arg': ''}
        spec = {'lib': os.path.relpath(siblib, tmp), 'func': 'pipe_term', 'call': '{func} {dump}'}
        ok, got, why = screen_equality(_Empty, tmp, spec)
        if ok or got != '' or 'trace ends' not in why:
            print('  FAIL  an empty answer from a zero exit did not carry its trace: %r %r' % (got, why))
            fails += 1
        else:
            print('  PASS  a zero exit with no output carries the reader trace, not just a blank')

        # the empty-census guards: a wrong root and a root with nothing to census both exit non-zero
        proc = subprocess.run([sys.executable, os.path.abspath(__file__), '--root', os.path.join(tmp, 'tools', 'qa')],
                              capture_output=True, text=True)
        if proc.returncode == 2 and 'no tools/qa under' in proc.stdout:
            print('  PASS  a root that is not a repo root exits 2 and says why')
        else:
            print('  FAIL  a wrong root did not diagnose itself\n' + proc.stdout + proc.stderr)
            fails += 1
        empty = os.path.join(tmp, 'empty')
        os.makedirs(os.path.join(empty, 'tools', 'qa'), exist_ok=True)
        proc = subprocess.run([sys.executable, os.path.abspath(__file__), '--root', empty], capture_output=True, text=True)
        ok = proc.returncode == 2 and 'found no payload site' in proc.stdout
        proc2 = subprocess.run([sys.executable, os.path.abspath(__file__), '--root', empty, '--allow-empty'],
                               capture_output=True, text=True)
        ok = ok and proc2.returncode == 0
        print(('  PASS  ' if ok else '  FAIL  ') + 'an empty census exits 2 unless --allow-empty, which exits 0')
        if not ok:
            fails += 1
        # a baseline that is larger than the debt is itself a finding: the debt must come down in the same commit
        base2 = os.path.join(tmp, 'baseline2.txt')
        with open(base2, 'w', encoding='utf-8') as fh:
            fh.write('5 tools/qa/synthetic_bare_selftest.sh\n1 tools/qa/gone_selftest.sh\n')
        proc = subprocess.run([sys.executable, os.path.abspath(__file__), '--root', tmp, '--baseline', base2],
                              capture_output=True, text=True)
        if 'RED baseline' in proc.stdout:
            print('  PASS  a baseline above the real debt reds (the debt must shrink in the same commit)')
        else:
            print('  FAIL  a stale baseline stayed green\n' + proc.stdout)
            fails += 1
    # THE SUMMARY LINE STATES THE COUNT AND NOTHING ELSE. It read `'PASS' if fails == 0 else '%d FAIL' % fails`, so a
    # flip of that comparison printed "0 FAIL" while the return beside it still exited 0 - a line that looks like a
    # verdict, disagreeing with the verdict. The mutation harness read it as a case whose failure nothing counted, which
    # is the shape it exists to find; here the count was right and the sentence was wrong. The exit below is the verdict,
    # and it is the only place the count is compared.
    print('fixture_lint self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv=None):
    ap = argparse.ArgumentParser(description='no fixture may state a device fact it did not get from a recording')
    ap.add_argument('--root', default='.')
    ap.add_argument('--baseline', default=None)
    ap.add_argument('--check', action='store_true', help='also run the equality check for every recorded payload')
    ap.add_argument('--report', action='store_true')
    ap.add_argument('--allow-empty', action='store_true', help='accept a tree with no payload site at all')
    ap.add_argument('--self-test', action='store_true')
    args = ap.parse_args(argv)
    if args.self_test:
        return self_test()
    root = os.path.abspath(args.root)
    base = args.baseline or os.path.join(root, 'tools/qa/fixture_baseline.txt')
    return run(root, base, args.check, args.report, args.allow_empty)


if __name__ == '__main__':
    sys.exit(main())
