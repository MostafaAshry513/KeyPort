#!/usr/bin/env python3
"""Every name a QA script reads must be assigned somewhere in that script or in a file it sources.

A script that reads a name nobody assigned does not fail loudly. The shell expands it to the empty string, the
command that carried it still runs, and the row measures a world the fixture never built. Run 48709053555 is the
worked example: caret_rows.sh sends every chord through ${K[...]} and neither the script nor any of the seven libs it
sources declared K, so `cshift p` became `input keycombination 113 59` - Ctrl+Shift and no letter. Nothing errored.
Seven chord rows reddened a product that was never asked, three chord rows passed because the chord they needed never
happened, and the ledger looks exactly like a ledger of measurements.

helper_defs_check catches a helper that is called and never defined. This is the same defect one name class over, and
nothing in the tree saw it. So this check is static, and its unit is the closure: the script plus every lib it
sources, transitively, because a name assigned in a lib is assigned.

KNOWN LIMIT. A read inside single quotes is text for another shell - `adb shell 'echo $D'` is the device's D - so it is
not scanned. A genuine unassigned read that happens to sit inside a quoted adb command is therefore invisible here.

THREE STATES, NOT TWO. A name assigned nowhere in a complete closure is a hit. A name nothing assigns in a closure
that SOURCES A FILE THE TREE DOES NOT HAVE, and that the script hands to a command defined nowhere here, is UNKNOWN:
the missing file could be the setter, so the check names the file and says it could not judge the read. The rule is
narrow on purpose - a missing file does not excuse a name nothing is asked to assign.

WHAT IT DOES NOT DO. It does not order anything. A name assigned inside a function that only runs after the read is
assigned as far as this check is concerned - the check is about a name that appears nowhere as an assignment, not
about flow. It also does not judge a read that carries a default: ${NAME:-x}, ${NAME-x}, ${NAME:=x} and ${NAME:+x}
cannot be empty by accident, so they are not this defect.

Usage: unassigned_reads_check.py [--scripts tools/qa] [--baseline tools/qa/unassigned_reads_baseline.txt] [--self-test]
"""
import argparse
import glob
import os
import re
import sys

# An assignment is a name followed by = (or +=), a name after declare/local/export/readonly/typeset/read/for/mapfile/
# printf -v, or an array element K[i]=. The quote before it is allowed because a fixture may write one inside a
# quoted string, and treating that as an assignment can only hide a hit, never invent one.
ASSIGN = [
    re.compile(r'(?:^|[\s;&|(\'"])([A-Za-z_][A-Za-z0-9_]*)\+?='),
    re.compile(r'\b(?:declare|local|export|readonly|typeset)\b([^;|&\n]*)'),
    re.compile(r'\bread\b(?:\s+-[A-Za-z]+)*\s+([^;|&\n]*)'),
    re.compile(r'\bfor\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\b'),
    re.compile(r'\b(?:mapfile|readarray)\b(?:\s+-[A-Za-z]+)*\s+([A-Za-z_][A-Za-z0-9_]*)'),
    re.compile(r'\bprintf\s+-v\s+([A-Za-z_][A-Za-z0-9_]*)'),
]
WORD = re.compile(r'^[A-Za-z_][A-Za-z0-9_]*$')
FUNC = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')
# A function that writes a variable whose NAME it was given: `local var=$1 ... eval "$var=\$n"` or
# `printf -v "$1"`. Its callers assign names without any `NAME=` appearing at the call site, which is why
# xml_count OFP, hideime HWC CAPT0 and their kin read as unassigned to a literal-assignment scan.
LOCAL_FROM_ARG = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)=\$(\d)')
DIRECT_ARG = re.compile(r'printf\s+-v\s+"?\$(\d)')
READ_BRACED = re.compile(r'(?<!\\)\$\{([A-Za-z_][A-Za-z0-9_]*)')
READ_PLAIN = re.compile(r'(?<![$\\{\'])\$([A-Za-z_][A-Za-z0-9_]*)')
# THE SAME READ, WRITTEN IN PYTHON. A script that reads a value inside a python heredoc has no `$NAME` for the two patterns
# above, so the check had no subject for it at all: gap_rows.sh became that shape under 0020 and its baseline entries could
# only be deleted, not re-cut. These two name the value the heredoc reads, so it is a read like any other and has to be
# assigned like any other.
READ_PY_ENVIRON = re.compile(r"os\.environ(?:\.get)?\[?[(]?\s*['\"]([A-Za-z_][A-Za-z0-9_]*)['\"]")
READ_PY_GETENV = re.compile(r"os\.getenv\(\s*['\"]([A-Za-z_][A-Za-z0-9_]*)['\"]")
SOURCE = re.compile(r'^\s*(?:[A-Za-z_][A-Za-z0-9_]*=\S*\s+)*(?:\.|source)\s+("[^"]+"|\S+)')
SINGLE_QUOTED = re.compile(r"'[^']*'")
# A REFERENCE IS A DOLLAR THAT WOULD EXPAND, and three shapes are not references. The braced pattern above gained a
# backslash lookbehind because `\${TM_CURRENT_WORD}` inside a double-quoted string renders that text and expands
# nothing - md_snippet_rows.sh:685 prints exactly that, describing a snippet variable, and the checker called it an
# unassigned read. Single quotes are masked per line above; a QUOTED HEREDOC (<<'EOF') is the same fact across lines,
# and it has to be masked before the line walk or every line of the body is read as the outer shell's code.
QUOTED_HEREDOC = re.compile(r"<<-?'([A-Za-z_][A-Za-z0-9_]*)'\n(.*?)\n\1", re.S)


def mask_heredocs(text):
    """Blank a quoted heredoc's body, keeping every newline so a reported line number still points at its line."""
    def blank(m):
        body = m.group(2)
        return m.group(0)[:m.start(2) - m.start(0)] + ''.join(c if c == '\n' else ' ' for c in body) + m.group(0)[m.end(2) - m.start(0):]
    return QUOTED_HEREDOC.sub(blank, text)

# Names the shell or awk sets, and names the workflows hand to every script through the environment. A check that
# reddened these would be red on most of the tree and would be learned as noise.
BUILTIN = set('''PATH HOME RANDOM SECONDS BASH_SOURCE BASH_LINENO LINENO PWD OLDPWD IFS TMPDIR USER LANG LC_ALL
    HOSTNAME SHELL UID EUID PPID BASH BASHPID FUNCNAME OPTARG OPTIND REPLY PIPESTATUS'''.split())
AWK = set('''NF NR FS OFS RS ORS FILENAME FNR RSTART RLENGTH SUBSEP'''.split())
ENV_KEY = re.compile(r'^\s*(?:-\s*)?([A-Z][A-Z0-9_]{2,})\s*[:=]', re.M)


def workflow_env(root):
    """Names a workflow hands to the scripts through env:, the job's environment, or an export."""
    names = set()
    for p in glob.glob(os.path.join(root, '.github', 'workflows', '*.yml')) + \
             glob.glob(os.path.join(root, '.github', 'workflows', '*.yaml')):
        try:
            names.update(ENV_KEY.findall(open(p, errors='ignore').read()))
        except OSError:
            pass
    return names


def closure(path, missing=None):
    """The script and every lib it sources, transitively. A name assigned in any of them is assigned.

    `missing` collects the basenames of source lines whose file is not in the tree. A closure with a hole is not the
    same as a closure that assigns nothing, and the two must not print the same sentence.
    """
    seen, order = set(), []

    def walk(p):
        p = os.path.normpath(p)
        if p in seen or not os.path.exists(p):
            return
        seen.add(p)
        order.append(p)
        for line in open(p, errors='ignore').read().split('\n'):
            m = SOURCE.match(line)
            if not m:
                continue
            # The tree sources in four shapes - "$(dirname "$0")/lib/x", "$(cd ... && pwd)/lib/x",
            # "$(dirname "${BASH_SOURCE[0]}")/lib/x" and "$HERE/lib/x" - and also sources plain .sh files that are
            # not libs. The basename is what they all end in, so that is what is resolved.
            #
            # THE NAME IS THE FIRST *.sh TOKEN, NOT WHATEVER FOLLOWS THE LAST SLASH. A source line may pass arguments -
            # `R12_HELPERS_ONLY=1 source ".../r12_rows.sh" "$APK" "$ROOT/setup"` - and taking the rest of the line turned
            # the path plus its two arguments into a name that does not end in .sh, so the source was skipped and every
            # name r12_rows.sh assigns read as unassigned in a script that does source it. A reader that cannot follow a
            # source reports its own blindness as the file's defect.
            rest = line.split('#', 1)[0]
            m2 = re.search(r'([A-Za-z0-9_.-]+\.sh)\b', rest)
            if not m2:
                continue
            base = m2.group(1)
            found = False
            for cand in (os.path.join(os.path.dirname(p), base),
                         os.path.join(os.path.dirname(p), 'lib', base)):
                if os.path.exists(cand):
                    walk(cand)
                    found = True
                    break
            if not found and missing is not None:
                missing.append(base)
    walk(path)
    return order


def missing_sources(path):
    """The source lines in this script's closure whose file is not in the tree."""
    miss = []
    closure(path, miss)
    return miss


def passed_to_undefined(text, files, name):
    """True when this script hands the name to a command that nothing in its closure defines.

    WHY THIS IS THE NARROW CASE AND NOT A LICENCE. A name passed to a helper the closure does not define may be
    assigned by that helper - that is exactly what `local -n ref=$1` does in lib/adb_argv.inc.sh - so if the closure
    also has a source line whose file is missing, "nothing assigns this" is not a fact this check can assert. The rule
    is deliberately narrow: the source must be missing AND the name must be handed to a command that is defined
    nowhere here. A name read with no such call beside it stays a hit even when a lib is missing, because a missing
    file is not an excuse for every read in the script.
    """
    defined = {m.group(1) for m in re.finditer(r'(?m)^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{',
                                               '\n'.join(open(f, errors='ignore').read() for f in files))}
    for line in text.split('\n'):
        code = line.split('#', 1)[0]
        for m in re.finditer(r'(?:^|[;|&(]\s*|\$\()\s*([A-Za-z_][A-Za-z0-9_]*)[ \t]+([^\n;|&)]*)', code):
            cmd = m.group(1)
            if cmd in defined:
                continue
            args = [a.strip('"\'') for a in m.group(2).split()]
            if name in args:
                return True
    return False


def assignment_index(scripts_dir):
    """{name: [(kind, basename)]} for every name a lib or a script under scripts_dir assigns.

    WHY THIS EXISTS. The check's unit is the closure, which is right, but a bare "nothing in the script or its libs
    assigns it" reads the same whether the name is assigned nowhere in the tree or assigned one file away in a lib the
    script does not source. The second is the shape kp-178 left behind: twelve members source lib/ready.inc.sh and read
    $OVERLAY_UP, which only three scripts assign, and ime_overlay_rows reads $FRESH_FAILED from lib/row_cells.inc.sh
    while it still keeps its own fresh(), so nothing in its closure sets it. Both were caught by this check, and both
    cost a reader a trip to find out why. Naming the file turns a red into the next edit.

    A name set only by another SCRIPT is the same defect with no lib to point at - $OVERLAY_UP is one - so both kinds
    are indexed and the sentence says which it found.
    """
    out = {}
    for p in sorted(glob.glob(os.path.join(scripts_dir, 'lib', '*.sh'))):
        for name in assigned_names(open(p, errors='ignore').read()):
            out.setdefault(name, []).append(('lib', os.path.basename(p)))
    for p in sorted(glob.glob(os.path.join(scripts_dir, '*.sh'))):
        for name in assigned_names(open(p, errors='ignore').read()):
            out.setdefault(name, []).append(('script', os.path.basename(p)))
    return out


def half_adopted(name, files, index):
    """The sentence to add when a read is assigned in a file this script's closure does not include."""
    in_closure = {os.path.basename(p) for p in files}
    entries = index.get(name) or []
    # The closure assigns it: the hit is a real unassigned read somewhere else, not a half-adoption, and the note must
    # not send the reader to a file they already source.
    if any(f in in_closure for _, f in entries):
        return ''
    missing = [k for k in entries if k[1] not in in_closure]
    if not missing:
        return ''
    libs = [f for k, f in missing if k == 'lib']
    scr = [f for k, f in missing if k == 'script']
    if libs:
        return ('  $%s is assigned in %s, which this script does not source: it reads a name a lib provides without '
                'adopting that lib' % (name, ', '.join('lib/' + f for f in libs)))
    return ('  $%s is assigned only in %s, a script this one does not source: the name is empty here unless this '
            'script sets it too' % (name, ', '.join(scr)))


def setter_positions(text):
    """{function: {argument positions it assigns}} for every function that assigns a variable named by an argument."""
    lines = text.split('\n')
    out = {}
    i = 0
    while i < len(lines):
        m = FUNC.match(lines[i])
        if not m:
            i += 1
            continue
        name = m.group(1)
        body, depth, j = [], 0, i
        while j < len(lines):
            body.append(lines[j])
            depth += lines[j].count('{') - lines[j].count('}')
            j += 1
            if depth <= 0 and j > i:
                break
        text_body = '\n'.join(body)
        pos = set()
        for arg in DIRECT_ARG.findall(text_body):
            pos.add(int(arg))
        for var, arg in LOCAL_FROM_ARG.findall(text_body):
            if re.search(r'eval\s+"?\$' + re.escape(var) + r'=|printf\s+-v\s+"?\$' + re.escape(var), text_body):
                pos.add(int(arg))
        if pos:
            out[name] = pos
        i = j
    return out


def assigned_by_setters(text, setters):
    """Names passed to a setter at a position that setter writes."""
    out = set()
    if not setters:
        return out
    for line in text.split('\n'):
        code = line.split('#', 1)[0]
        m = re.match(r'^\s*(?:[A-Za-z_][A-Za-z0-9_]*=\S*\s+)*(?:if\s+!?\s*|elif\s+!?\s*|then\s+|else\s+|!\s*)?([A-Za-z_][A-Za-z0-9_]*)\s+(.*)$', code)
        if not m or m.group(1) not in setters:
            continue
        args = m.group(2).replace(';', ' ').split()
        for pos in setters[m.group(1)]:
            if 1 <= pos <= len(args) and WORD.match(args[pos - 1]):
                out.add(args[pos - 1])
    return out


# A NAMEREF ASSIGNS THE CALLER'S NAME, AND NO TEXTUAL READER CAN SEE IT. `local -n ref=$1` makes $ref a reference to the
# variable the caller passed, so everything the function does to $ref is an assignment to a name written in another file -
# lib/adb_argv.inc.sh:16-23 does exactly this, and every script converted to adb_argv was reported as reading a variable
# nothing assigns. The check penalised the conversion it was meant to encourage.
NAMEREF_DECL = re.compile(r'(?:^|[;\s])(?:local|declare|typeset)\s+-n\s+([A-Za-z_][A-Za-z0-9_]*)=\$\{?(\d)\}?')


# A DECLARATION IS NOT A WRITE. `local -n ref=$1` only says that $ref will refer to the caller's variable; a function
# that declares the nameref and never assigns through it assigns nothing, and the caller's name stays empty. The first
# version of this reader accepted the declaration alone, so a helper whose nameref branch is dead - or whose body was
# left as `local -n out=$1; :` while its author moved the assignment elsewhere - marked every name passed to it as
# assigned. That is the one failure mode this check cannot afford: it turns a real unassigned read into silence.
NAMEREF_WRITE = r'(?:^|[;&|(\s]){v}\+?=|\bprintf\s+-v\s+"?{v}\b|(?:^|[;&|(\s]){v}\[[^\]]*\]\+?='


def nameref_writes(body, var):
    """True when the body assigns THROUGH the nameref: `ref=`, `ref+=`, `ref[i]=`, `printf -v ref`."""
    return re.search(NAMEREF_WRITE.format(v=re.escape(var)), body) is not None


def nameref_setters(text):
    """{function: argument position} for each function that assigns its caller's variable through a nameref."""
    out = {}
    for m in re.finditer(r'(?m)^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{', text):
        name, i, depth = m.group(1), m.end(), 1
        while i < len(text) and depth:
            if text[i] == '{':
                depth += 1
            elif text[i] == '}':
                depth -= 1
            i += 1
        body = text[m.end():i]
        d = NAMEREF_DECL.search(body)
        # The declaration line itself reads `ref=$1`, which is why it is removed before the body is asked whether it
        # writes through $ref. Without that, every declaration would look like a write and the decoy would pass.
        if d and nameref_writes(body.replace(d.group(0), ' '), d.group(1)):
            out[name] = int(d.group(2))
    return out


def assigned_by_nameref(text, setters):
    """The names this script hands to a helper that assigns through a nameref of that argument."""
    out = set()
    for fn, idx in setters.items():
        for m in re.finditer(r'(?m)(?:^|[;|&(]\s*|\$\()' + re.escape(fn) + r'[ \t]+([^\n;|&)]*)', text):
            args = m.group(1).split()
            if len(args) >= idx:
                cand = args[idx - 1].strip('"\'')
                if WORD.match(cand):
                    out.add(cand)
    return out


def assigned_names(text):
    out = set()
    for rgx in ASSIGN:
        for m in rgx.finditer(text):
            for word in re.split(r'[\s,]+', m.group(1).strip()):
                word = word.split('=')[0].strip('"\'')
                if WORD.match(word):
                    out.add(word)
    return out


def reads(text):
    """{name: [line numbers]} for reads that carry no default. A single-quoted span is text for another shell, not a
    read by this one: `adb shell 'D=/sdcard/x; echo $D'` assigns and reads D on the device, not here."""
    out = {}
    for n, line in enumerate(mask_heredocs(text).split('\n'), 1):
        stripped = line.lstrip()
        if stripped.startswith('#'):
            continue
        bare = SINGLE_QUOTED.sub("''", line)
        for m in READ_BRACED.finditer(bare):
            name = m.group(1)
            rest = bare[m.end():]
            close = rest.find('}')
            body = rest[:close] if close >= 0 else rest
            if body[:1] in (':',) and body[1:2] in ('-', '=', '+'):
                continue
            if body[:1] == '-':
                continue
            out.setdefault(name, []).append(n)
        for m in READ_PLAIN.finditer(bare):
            name = m.group(1)
            # "$SAF12" after a "${SAF12:-}" guard on the same line is the same read, already exempted.
            if re.search(r'\$\{' + re.escape(name) + r':?[-=+]', bare):
                continue
            out.setdefault(name, []).append(n)
        # A VALUE READ INSIDE A PYTHON HEREDOC IS A READ. os.environ.get('X') and os.getenv('X') name the same thing the
        # two patterns above name in shell, and without them a script that moves its read into a heredoc leaves the
        # check's subject entirely - which is what happened to gap_rows.sh under 0020.
        for rx in (READ_PY_ENVIRON, READ_PY_GETENV):
            for m in rx.finditer(line):
                out.setdefault(m.group(1), []).append(n)
    return out


def scan(scripts_dir, env_names):
    hits = []
    for path in sorted(glob.glob(os.path.join(scripts_dir, '*.sh'))):
        if path.endswith('.inc.sh'):
            continue
        files = closure(path)
        closure_text = '\n'.join(open(p, errors='ignore').read() for p in files)
        assigned = assigned_names(closure_text) | assigned_by_setters(
            open(path, errors='ignore').read(), setter_positions(closure_text)) | assigned_by_nameref(
            open(path, errors='ignore').read(), nameref_setters(closure_text))
        merged = {}
        for member in files:
            for name, lines in reads(open(member, errors='ignore').read()).items():
                where = merged.setdefault(name, [])
                where.extend('%s:%d' % (os.path.basename(member), n) for n in lines)
        for name, lines in sorted(merged.items()):
            if name in assigned or name in BUILTIN or name in AWK or name in env_names:
                continue
            # The key is the path as it reads from the repo root, so a caller can scan a base tree at /tmp/... and
            # compare the answer with this tree's: two absolute paths for the same file never match.
            hits.append(('tools/qa/' + os.path.relpath(path, scripts_dir), name, ','.join(str(n) for n in lines)))
    return hits


def load_baseline(path):
    """<script>|<name>|<lines>  # classification - an entry is a reviewed, dated statement about one name."""
    out = {}
    if not path or not os.path.exists(path):
        return out
    for line in open(path, errors='ignore'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        body = line.split('#', 1)[0].strip()
        parts = body.split('|')
        if len(parts) < 2:
            continue
        out[(os.path.normpath(parts[0]), parts[1].strip())] = line
    return out


def apply_baseline(hits, baseline):
    keyed = {(p, n): (p, n, l) for p, n, l in hits}
    new = [v for k, v in keyed.items() if k not in baseline]
    stale = [k for k in baseline if k not in keyed]
    return new, stale


def self_test():
    import tempfile
    cases = []

    def fixture(files):
        d = tempfile.mkdtemp()
        for name, body in files.items():
            p = os.path.join(d, name)
            os.makedirs(os.path.dirname(p), exist_ok=True) if os.path.dirname(p) else None
            open(p, 'w').write(body)
        return d

    # 1. the defect itself: a name read and never assigned anywhere.
    d = fixture({'s.sh': 'ctrl() { adb shell input keycombination $CTRL ${K[$1]}; }\nCTRL=113\n'})
    cases.append(('a name read and never assigned is a hit', [('K', 's.sh:1')],
                  [(n, l) for _, n, l in scan(d, set())]))
    # 2. assigned in the script: no hit.
    d = fixture({'s.sh': 'CTRL=113\necho "$CTRL"\n'})
    cases.append(('a name the script assigns is not a hit', [], [(n, l) for _, n, l in scan(d, set())]))
    # 3. assigned in a sourced lib, transitively: no hit.
    d = fixture({'s.sh': '. "$(dirname "$0")/lib/a.inc.sh"\necho "$K1"\n',
                 'lib/a.inc.sh': '. "$(dirname "$0")/b.inc.sh"\n',
                 'lib/b.inc.sh': 'K1=44\n'})
    cases.append(('a name assigned in a transitively sourced lib is not a hit', [], scan(d, set())))
    # 4. a defaulted read is not this defect.
    d = fixture({'s.sh': 'echo "${ADB:-adb}" "${X-}" "${Y:=1}"\n'})
    cases.append(('a read that carries a default is not a hit', [], scan(d, set())))
    # 5. a single-quoted span is another shell's text.
    d = fixture({'s.sh': "adb shell 'D=/sdcard/x; echo $D'\n"})
    cases.append(('a read inside a single-quoted span is not a read here', [], scan(d, set())))
    # 6. an env name the workflow supplies is not a hit.
    d = fixture({'s.sh': 'echo "$SHARD_ROWS"\n'})
    cases.append(('a name the workflow supplies is not a hit', [], scan(d, {'SHARD_ROWS'})))
    # 7. a lib is not scanned as a script: it is read in its caller's closure.
    d = fixture({'lib/x.inc.sh': 'echo "$NOPE"\n'})
    cases.append(('a .inc.sh file is not scanned as a script', [], scan(d, set())))
    # 8. a setter that assigns a variable named by its argument: xml_count OFP assigns OFP.
    d = fixture({'s.sh': 'xml_count() { local var=$1; eval "$var=\\$n"; }\nxml_count OFP "x" f\necho "$OFP"\n'})
    cases.append(('a name a setter assigns by indirection is not a hit', [], scan(d, set())))
    # 9. a two-argument setter assigns both names it was given.
    d = fixture({'s.sh': 'hide() { local wy=$1 t0=$2; printf -v "$wy" %s x; printf -v "$t0" %s 1; }\nhide HWC CAPT0\necho "$HWC $CAPT0"\n'})
    cases.append(('a two-argument setter assigns both names', [], scan(d, set())))
    # 10. a source line carrying an assignment prefix still sources.
    d = fixture({'s.sh': 'LIB=1 . "$(dirname "$0")/lib/k.inc.sh"\necho "$KV"\n', 'lib/k.inc.sh': 'KV=1\n'})
    cases.append(('a source line with an assignment prefix still counts', [], scan(d, set())))
    # 11. a read inside a sourced lib is caught, and named with the file it is in.
    d = fixture({'s.sh': '. "$(dirname "$0")/lib/r.inc.sh"\n', 'lib/r.inc.sh': 'echo "$OVERLAY_UP"\n'})
    cases.append(('a read inside a sourced lib is a hit, named by its file', [('OVERLAY_UP', 'r.inc.sh:1')],
                  [(n, l) for _, n, l in scan(d, set())]))
    # 12. the baseline: a covered hit is not new, an entry that no longer reproduces is stale.
    hits = [('a.sh', 'K', '2')]
    new, stale = apply_baseline(hits, {('a.sh', 'K'): 'a.sh|K|2 # real'})
    cases.append(('a baselined hit is not new and nothing is stale', ([], []), (new, stale)))
    new, stale = apply_baseline([], {('a.sh', 'K'): 'a.sh|K|2 # real'})
    cases.append(('an entry that no longer reproduces is stale', ([], [('a.sh', 'K')]), (new, stale)))
    new, stale = apply_baseline(hits, {})
    cases.append(('a hit the baseline does not cover is new', ([('a.sh', 'K', '2')], []), (new, stale)))

    # 12b. A REFERENCE IS A DOLLAR THAT WOULD EXPAND. Three shapes render text and expand nothing, and one shape is a
    # real read that must still be caught - the last case is the one that proves the fix did not turn the checker off.
    # Without these, a row that PRINTS a snippet variable is a hit, and the only ways out are to rewrite the row's own
    # evidence to please a scanner or to add a baseline line: one makes the row worse, the other is forbidden. A checker
    # with no honest escape is a checker that forces a lie.
    d = fixture({'s.sh': 'echo "\\${TM_CURRENT_WORD}"\n'})
    cases.append(('an escaped dollar in double quotes is text, not a read', [], scan(d, set())))
    d = fixture({'s.sh': "echo 'the variable is ${TM_CURRENT_WORD}'\n"})
    cases.append(('a dollar inside single quotes is text, not a read', [], scan(d, set())))
    d = fixture({'s.sh': "cat <<'EOF'\necho \"${TM_CURRENT_WORD}\" and $OTHER\nEOF\necho done\n"})
    cases.append(('a dollar inside a quoted heredoc is text, not a read', [], scan(d, set())))
    d = fixture({'s.sh': 'echo "\\${TM_CURRENT_WORD}"\necho "${REALLY_UNASSIGNED}"\n'})
    cases.append(('a real read beside an escaped one is still caught, at its own line',
                  [('REALLY_UNASSIGNED', 's.sh:2')], [(n, l) for _, n, l in scan(d, set())]))
    d = fixture({'s.sh': "cat <<'EOF'\n$A\n$B\nEOF\necho \"$C\"\n"})
    cases.append(('a read after a quoted heredoc keeps its own line number',
                  [('C', 's.sh:5')], [(n, l) for _, n, l in scan(d, set())]))

    # 13. THE HALF-ADOPTED LIB, named at the point of the hit. A script that sources row_cells but not ready.inc.sh
    # reads FRESH_FAILED, which only ready.inc.sh assigns: the hit is right and the sentence says which lib is missing.
    d = fixture({'lib/row_cells.inc.sh': 'row_flatten() { :; }\n',
                 'lib/ready.inc.sh': 'FRESH_FAILED=""\nfresh() { FRESH_FAILED=x; }\n',
                 's.sh': '. "$(dirname "$0")/lib/row_cells.inc.sh"\n[ -n "$FRESH_FAILED" ] && echo x\n'})
    hits13 = [(n, l) for _, n, l in scan(d, set())]
    idx = assignment_index(d)
    note13 = half_adopted('FRESH_FAILED', closure(os.path.join(d, 's.sh')), idx)
    cases.append(('a name a lib the script does not source assigns is a hit, and the note names the lib',
                  ([('FRESH_FAILED', 's.sh:2')], True, 'lib/ready.inc.sh'),
                  (hits13, bool(note13), note13.split('assigned in ')[1].split(',')[0] if note13 else '')))
    # 14. a name assigned by a lib that IS in the closure gets no note: it is a genuine unassigned read, not a
    # half-adoption, and the sentence must not send the reader to a lib they already source.
    d = fixture({'lib/a.inc.sh': 'K=1\n', 's.sh': '. "$(dirname "$0")/lib/a.inc.sh"\necho "$MISSING"\n'})
    note14 = half_adopted('MISSING', closure(os.path.join(d, 's.sh')), assignment_index(d))
    cases.append(('a name no lib assigns gets no note', '', note14))

    # 15. a name only ANOTHER SCRIPT assigns: no lib to point at, and the sentence says so. $OVERLAY_UP is this shape -
    # three scripts set it, and the twelve that source the lib and read it would print an empty sentence.
    d = fixture({'lib/ready.inc.sh': 'welcome() { echo "did not close${OVERLAY_UP:+: $OVERLAY_UP}"; }\n',
                 'other.sh': 'OVERLAY_UP="did not close"\n',
                 's.sh': '. "$(dirname "$0")/lib/ready.inc.sh"\nwelcome\n'})
    note15 = half_adopted('OVERLAY_UP', closure(os.path.join(d, 's.sh')), assignment_index(d))
    cases.append(('a name only another script assigns is named as a script, not a lib',
                  (True, 'other.sh'), (bool(note15) and 'a script this one does not source' in note15,
                                      note15.split('assigned only in ')[1].split(',')[0] if note15 else '')))
    # 16. a name the closure DOES assign gets no note, even when other files assign it too.
    d = fixture({'lib/a.inc.sh': 'K=1\n', 'other.sh': 'K=2\n', 's.sh': '. "$(dirname "$0")/lib/a.inc.sh"\necho "$K"\n'})
    cases.append(('a name the closure assigns gets no note', '', half_adopted('K', closure(os.path.join(d, 's.sh')), assignment_index(d))))

    # 17. THE NAMEREF THAT WRITES: a helper declaring `local -n out=$1` and assigning through it assigns its argument.
    d = fixture({'lib/fill.inc.sh': 'fill() { local -n out=$1; out=1; }\n',
                 's.sh': '. "$(dirname "$0")/lib/fill.inc.sh"\nfill MYARG\necho "$MYARG"\n'})
    cases.append(('a helper that writes through a nameref assigns the name it was given', [],
                  [(n, l) for _, n, l in scan(d, set())]))
    # 18. THE DECOY, and the case this rule exists for: the same declaration with NO write through it assigns nothing.
    # A reader that accepts the declaration as an assignment would report this script clean, and the caller's name
    # expands to the empty string in a row that then measures a world its fixture never built.
    d = fixture({'lib/fill.inc.sh': 'fill() { local -n out=$1; :; }\n',
                 's.sh': '. "$(dirname "$0")/lib/fill.inc.sh"\nfill DECOY\necho "$DECOY"\n'})
    cases.append(('a helper that DECLARES a nameref and never writes through it assigns nothing, so the read is a hit',
                  [('DECOY', 's.sh:3')], [(n, l) for _, n, l in scan(d, set())]))
    # 19. the narrow UNKNOWN: a source the tree does not have, and the name handed to a command nothing defines.
    d = fixture({'s.sh': '. "$(dirname "$0")/lib/gone.inc.sh"\nfill MAYBE\necho "$MAYBE"\n'})
    cases.append(('a missing source plus a name handed to an undefined command is UNKNOWN, naming the missing file',
                  ([('MAYBE', 's.sh:3')], True, 'gone.inc.sh'),
                  ([(n, l) for _, n, l in scan(d, set())],
                   bool(missing_sources(os.path.join(d, 's.sh'))),
                   (missing_sources(os.path.join(d, 's.sh')) or [''])[0])))
    # 20. the same missing source, but the name is not handed to any command: still a hit. A missing file is not an
    # excuse for every read in the script, which is what makes the rule narrow enough to be worth having.
    d = fixture({'s.sh': '. "$(dirname "$0")/lib/gone.inc.sh"\necho "$LONELY"\n'})
    cases.append(('a missing source does not excuse a name nothing is asked to assign',
                  ([('LONELY', 's.sh:2')], False),
                  ([(n, l) for _, n, l in scan(d, set())],
                   passed_to_undefined(open(os.path.join(d, 's.sh')).read(), closure(os.path.join(d, 's.sh')), 'LONELY'))))

    bad = 0
    for desc, want, got in cases:
        if want != got:
            bad += 1
            print('WRONG: %s - wanted %r, got %r' % (desc, want, got))
    print('unassigned reads self-test: %d of %d cases as expected' % (len(cases) - bad, len(cases)))
    return 0 if bad == 0 else 1


def enter_tree():
    """Make this script's own tree the working directory, so every path in this file means the same thing wherever the
    check is run from.

    WHY. Every default here was relative to the current directory, so a run from tools/qa - which is where every other
    self-test in that directory is run from - globbed tools/qa/tools/qa, found nothing, and printed "scanned 0 scripts
    ... 0 new" with exit status 0: an empty population and a clean one printed the same sentence, in the same words,
    with the same exit status. Run from anywhere else it judged whatever tree the caller happened to be standing in -
    a copy of tools/qa left under /tmp made one run read 124 scripts of a tree that is not this one and call it clean.

    tools/qa/apply_patch.sh compares a patched tree against a base tree by running these checks from two directories,
    and it compares their printed paths, so the answer has to be this script's tree AND the paths have to be written
    the way they were written before: relative to the tree root. Changing the working directory does both; rewriting
    the paths to absolute ones would have made every base-tree defect look new and refused every landing.
    """
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    if os.getcwd() != root:
        os.chdir(root)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--baseline', default=os.path.join('tools', 'qa', 'unassigned_reads_baseline.txt'))
    ap.add_argument('--list', action='store_true',
                    help='print one "script|NAME" per hit and nothing else, for a caller that diffs two trees')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    enter_tree()
    if not glob.glob(os.path.join(a.scripts, '**', '*.sh'), recursive=True):
        print('could not look: no scripts under %s - an empty population is not a clean one, and this is the check a '
              'caller trusts to say a patch added no unassigned read' % a.scripts, file=sys.stderr)
        return 2
    root = os.path.dirname(os.path.dirname(os.path.abspath(a.scripts)))
    hits = scan(a.scripts, workflow_env(root))
    if a.list:
        for path, name, _ in hits:
            print('%s|%s' % (os.path.basename(path), name))
        return 0
    baseline = load_baseline(a.baseline)
    new, stale = apply_baseline(hits, baseline)
    index = assignment_index(a.scripts)
    # A HIT BESIDE A MISSING LIB IS NOT THE SAME FINDING AS A HIT IN A COMPLETE CLOSURE. When the script sources a file
    # the tree does not have and hands the name to a command nothing here defines, the missing file could be the setter
    # that assigns it, and this check cannot tell. It says so, names the file, and keeps the two populations apart in
    # the summary - an UNKNOWN printed as a hit would be a claim, and printed as nothing would be a silent pass.
    unknown, claimed = [], []
    for path, name, lines in new:
        miss = missing_sources(path)
        if miss and passed_to_undefined(open(path, errors='ignore').read(), closure(path), name):
            unknown.append((path, name, lines, miss[0]))
        else:
            claimed.append((path, name, lines))
    new = claimed
    for path, name, lines, lib in unknown:
        print('%s reads $%s at line %s; UNKNOWN, not a hit: the script sources %s, which is not in the tree, and hands '
              '$%s to a command nothing in its closure defines - a setter in that missing file could assign it, so this '
              'check will not call the read unassigned until the file is restored or the name is assigned here'
              % (path, name, lines, lib, name))
    for path, name, lines in new:
        print('%s reads $%s at line %s and nothing in the script or its libs assigns it' % (path, name, lines))
        note = half_adopted(name, closure(path), index)
        if note:
            print(note)
    for path, name in stale:
        print('%s|%s is in the baseline and no longer reproduces; delete the line' % (path, name))
    # THE BASELINE'S DEBT IS ON THE LINE EVERY RUN. A `real:` entry is a name that expands to nothing at the place it
    # is used, so the count of them is the size of the hole this check exists to close; it goes to 0 or it stays visible.
    real = [k for k, line in baseline.items() if 'real:' in line]
    print('scanned %d scripts under %s; %d hit(s), %d in the baseline (%d real), %d new, %d stale, %d unknown'
          % (len(glob.glob(os.path.join(a.scripts, '*.sh'))) - len(glob.glob(os.path.join(a.scripts, '*.inc.sh'))),
             a.scripts, len(hits), len(baseline), len(real), len(new), len(stale), len(unknown)))
    if unknown:
        print('%d read(s) could not be judged because a sourced file is missing from the tree: this is not a clean '
              'result, it is the part of the tree this check could not see' % len(unknown))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main())
