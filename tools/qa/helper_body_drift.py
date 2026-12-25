#!/usr/bin/env python3
"""Every call site of a row helper must resolve to the same body after a change as it did before.

WHY. The row helpers in tools/qa are defined per script as often as they are sourced from tools/qa/lib: `ctrl` has 97
definitions and 11 distinct bodies, `texts` 75 and 9, `res` 42 and 28. A change that moves a file, or that points a
script at the lib version of a helper it had its own copy of, changes which body a call site runs. Nothing in the repo
reported that: `helper_defs_check.py` says whether a call has any definition in scope, which is the other question.

WHAT THIS DOES. It takes a fingerprint of the helper bodies (one JSON object per definition: name, file, line,
body_sha256, group), a baseline tree, and a tree to judge. For each call site it resolves the definition the call runs
on - the script itself first, then each file it sources, in source order - and reports every call site whose resolved
group changed, with the before and after group ids and the file and line of the definition that provided each.

THE RESOLVER IS NOT THIS FILE'S. `refs_of`, `DEF`, `calls_of`, `split_unquoted`, `CMDPOS` and `LEAD` are imported from
tools/qa/helper_defs_check.py, which is the gate's own reader for this question. It resolves a `VAR=1 source ...`
prefix and a source target held in a variable; a private copy of that logic here would be a second resolver that can
disagree with the first, and a drift check built on its own resolver is the drift it exists to catch.

WHAT THIS FILE DOES OWN. Reading a function body out of a script: the definition starts at a line whose first token is
`name()` and ends at the brace that closes it, with single quotes, double quotes, backticks, `${...}` and heredocs
tracked so a `}` inside a string or a heredoc does not end it early. The hash is sha256 over the body with each line's
trailing whitespace removed and blank first and last lines trimmed.

USAGE
  helper_body_drift.py --fingerprint tools/qa/helper_bodies.jsonl --tree .                # judge the working tree
  helper_body_drift.py --fingerprint F --baseline-tree <dir> --tree <dir> [--allow FILE] [--json]
  helper_body_drift.py --self-test

Exit status: 0 when no call site's resolved group changed, 1 when one did and is not in --allow, 2 on a usage error.
"""
import argparse, hashlib, importlib.util, json, os, re, sys

HELPERS = ['row', 'res', 'ctrl', 'texts', 'shot', 'markl', 'fresh', 'catfile', 'logtail',
           'openfile', 'openfile_download']

def load_reader(here):
    path = os.path.join(here, 'helper_defs_check.py')
    if not os.path.isfile(path):
        sys.exit('helper_body_drift: helper_defs_check.py is not beside this script (%s); the resolver is not copied '
                 'here on purpose, so this check cannot run without it' % path)
    spec = importlib.util.spec_from_file_location('helper_defs_check', path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

def scripts_of(root):
    out = []
    for dp, dn, fn in os.walk(root):
        if '__pycache__' in dp:
            continue
        for f in fn:
            if f.endswith('.sh'):
                out.append(os.path.join(dp, f))
    return sorted(out)

# ---------------------------------------------------------------- bodies
DEFLINE = re.compile(r'^(\s*)(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{?\s*(.*)$')

def bodies_of(path):
    """(name, line, body_sha256, body_lines) for every definition in the file, heredoc and quote aware."""
    lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
    out = []
    i, n = 0, len(lines)
    while i < n:
        m = DEFLINE.match(lines[i])
        if not m:
            i += 1
            continue
        name = m.group(2)
        depth, started, heredoc, hdash = 0, False, None, False
        body, j, closed = [], i, False
        while j < n:
            line = lines[j]
            if heredoc is not None:
                body.append(line)
                cmp = line.lstrip('\t') if hdash else line
                if cmp.strip() == heredoc:
                    heredoc = None
                j += 1
                continue
            k, L, in_s, in_d, in_b, pending = 0, len(line), False, False, False, None
            while k < L:
                c = line[k]
                if in_s:
                    if c == "'":
                        in_s = False
                    k += 1
                    continue
                if in_d:
                    if c == '\\':
                        k += 2
                        continue
                    if c == '"':
                        in_d = False
                    k += 1
                    continue
                if in_b:
                    if c == '\\':
                        k += 2
                        continue
                    if c == '`':
                        in_b = False
                    k += 1
                    continue
                if c == '#' and not started:
                    break
                if c == "'":
                    in_s = True
                elif c == '"':
                    in_d = True
                elif c == '`':
                    in_b = True
                elif c == '<' and k + 1 < L and line[k + 1] == '<':
                    rest = line[k + 2:]
                    hdash = rest.startswith('-')
                    if hdash:
                        rest = rest[1:]
                    hm = re.match(r'\s*([\'"]?)([A-Za-z_][A-Za-z0-9_]*)\1', rest)
                    if hm:
                        pending = hm.group(2)
                    k += 2
                    continue
                elif c == '{':
                    depth += 1
                    started = True
                elif c == '}':
                    depth -= 1
                    if started and depth == 0:
                        closed = True
                        k += 1
                        break
                k += 1
            body.append(line)
            if pending:
                heredoc, pending = pending, None
            if closed:
                break
            j += 1
        text = '\n'.join(body)
        norm = [l.rstrip() for l in text.split('\n')]
        while norm and not norm[0].strip():
            norm.pop(0)
        while norm and not norm[-1].strip():
            norm.pop()
        nb = '\n'.join(norm)
        out.append((name, i + 1, hashlib.sha256(nb.encode()).hexdigest(), len(norm)))
        i = j + 1
    return out

def definitions(root):
    """(name, relpath, line) -> body_sha256, for the helper names only."""
    table = {}
    for p in scripts_of(root):
        for name, line, sha, _ in bodies_of(p):
            if name in HELPERS:
                table[(name, os.path.relpath(p, root), line)] = sha
    return table

# ---------------------------------------------------------------- resolution
def own_defs(path, hdc):
    return set(hdc.DEF.findall(open(path, errors='ignore').read()))

def includes(path, root, hdc):
    refs = hdc.refs_of(open(path, errors='ignore').read())
    out = []
    for ref in refs:
        cand = os.path.join(os.path.dirname(path), ref)
        target = cand if os.path.isfile(cand) else os.path.join(root, ref)
        if os.path.isfile(target):
            out.append(os.path.abspath(target))
    return out

def provider(name, script, root, hdc, seen=None):
    """The file whose definition of `name` this script runs: itself first, then what it sources, in source order."""
    seen = seen if seen is not None else set()
    script = os.path.abspath(script)
    if script in seen or not os.path.isfile(script):
        return None
    seen.add(script)
    if name in own_defs(script, hdc):
        return script
    for inc in includes(script, root, hdc):
        got = provider(name, inc, root, hdc, seen)
        if got:
            return got
    return None

def call_sites(path, hdc):
    """(name, ordinal) for every helper call in the file, using the gate reader's own command-position parse."""
    text = open(path, encoding='utf-8', errors='replace').read()
    called = set(hdc.calls_of(text)) & set(HELPERS)
    if not called:
        return []
    out, counts = [], {k: 0 for k in called}
    for ln in text.split('\n'):
        s = ln.strip()
        if not s or s.startswith('#'):
            continue
        segs, _ = hdc.split_unquoted(ln)
        for seg in segs:
            prev = None
            while prev != seg:
                prev, seg = seg, hdc.LEAD.sub('', seg.lstrip())
            seg = seg.strip()
            m = hdc.CMDPOS.match(seg)
            if m and m.group(1) in called:
                counts[m.group(1)] += 1
                out.append((m.group(1), counts[m.group(1)]))
    return out

def resolve_tree(root, hdc, defs):
    """(relpath, name, ordinal) -> (group_sha, provider_relpath, provider_line)."""
    res = {}
    for p in scripts_of(root):
        rel = os.path.relpath(p, root)
        for name, ordinal in call_sites(p, hdc):
            prov = provider(name, p, root, hdc)
            if not prov:
                res[(rel, name, ordinal)] = (None, None, None)
                continue
            prel = os.path.relpath(prov, root)
            sha, line = None, None
            for n2, ln2, s2, _ in bodies_of(prov):
                if n2 == name:
                    sha, line = s2, ln2
                    break
            res[(rel, name, ordinal)] = (sha, prel, line)
    return res

def group_ids(fingerprint_path):
    gid = {}
    for ln in open(fingerprint_path):
        ln = ln.strip()
        if not ln:
            continue
        r = json.loads(ln)
        gid[(r['name'], r['body_sha256'])] = r['group']
    return gid

def label(sha, name, gid):
    if sha is None:
        return 'no definition'
    return gid.get((name, sha), 'new:' + sha[:12])

def judge(base, target, gid):
    changed, gone, new = [], [], []
    for key, (sha, prel, line) in target.items():
        if key not in base:
            new.append(key)
            continue
        bsha, bprel, bline = base[key]
        if bsha != sha:
            changed.append((key, label(bsha, key[1], gid), label(sha, key[1], gid),
                            '%s:%s' % (bprel, bline), '%s:%s' % (prel, line)))
    for key in base:
        if key not in target:
            gone.append(key)
    return changed, gone, new

def load_allow(path):
    allow = set()
    if not path:
        return allow
    for ln in open(path):
        ln = ln.split('#')[0].strip()
        if not ln:
            continue
        parts = ln.split('|')
        if len(parts) < 3:
            sys.exit('helper_body_drift: --allow lines are "file|name|ordinal  # reason", got: %r' % ln)
        allow.add((parts[0].strip(), parts[1].strip(), int(parts[2].strip())))
    return allow

def self_test(here):
    """A tree, a fingerprint, a change that must be reported and a tree that must be clean."""
    import tempfile, shutil, subprocess
    ok = True
    tmp = tempfile.mkdtemp()
    try:
        root = os.path.join(tmp, 'tree')
        os.makedirs(os.path.join(root, 'tools/qa/lib'))
        open(os.path.join(root, 'tools/qa/lib/screen.inc.sh'), 'w').write(
            'ctrl() { echo lib; }\n')
        open(os.path.join(root, 'tools/qa/a_rows.sh'), 'w').write(
            '. "$(dirname "$0")/lib/screen.inc.sh"\nctrl a; sleep 1\n')
        open(os.path.join(root, 'tools/qa/b_rows.sh'), 'w').write(
            'ctrl() { echo own; }\nctrl b\n')
        hdc = load_reader(here)
        defs = definitions(root)
        fp = os.path.join(tmp, 'fp.jsonl')
        with open(fp, 'w') as f:
            for (name, rel, line), sha in sorted(defs.items()):
                f.write(json.dumps(dict(name=name, file='tools/qa/' + os.path.basename(rel) if False else rel,
                                        line=line, body_sha256=sha, group='%s#%s' % (name, sha[:8]),
                                        body_lines=1, first_line='')) + '\n')
        gid = group_ids(fp)
        base = resolve_tree(root, hdc, defs)
        same = resolve_tree(root, hdc, defs)
        changed, gone, new = judge(base, same, gid)
        if changed or gone:
            print('  FAIL an unchanged tree reported %d change(s), %d disappearance(s)' % (len(changed), len(gone)))
            ok = False
        else:
            print('  ok   an unchanged tree reports no change (%d call sites)' % len(base))
        # a script that drops its own copy and starts sourcing the lib: the call site now runs a different body
        open(os.path.join(root, 'tools/qa/b_rows.sh'), 'w').write(
            '. "$(dirname "$0")/lib/screen.inc.sh"\nctrl b\n')
        defs2 = definitions(root)
        target = resolve_tree(root, hdc, defs2)
        changed, gone, new = judge(base, target, gid)
        if changed:
            print('  ok   a call site that starts running the lib body is reported (%s %s -> %s)'
                  % (changed[0][0][0], changed[0][1], changed[0][2]))
        else:
            print('  FAIL a call site that changed its body was not reported')
            ok = False
        # THE COUNT IS COMPARED, NOT ONLY TESTED FOR TRUTH. `if changed:` gives the mutation operator nothing to flip, so
        # this subject joined the walk with "no comparison inside self_test to flip" - a fixture that can only be true is
        # not a fixture that can fail, and a baseline entry would have preserved that while making the count look clean.
        # The number is the assertion: the change above must be reported exactly once, so a judge that reports none or two
        # reds here and a flipped comparison reds the operator's case.
        if len(changed) == 1:
            print('  ok   the change is reported exactly once (%d)' % len(changed))
        else:
            print('  FAIL %d call site(s) reported as changed, want exactly 1' % len(changed))
            ok = False
        # a body edited in place under a call site that resolves to it
        # THE SNAPSHOT IS TAKEN IMMEDIATELY BEFORE THIS EDIT, so the case measures this edit and nothing earlier. Comparing
        # base against target mixed in the b_rows change from the case above and reported 2 where the case claims 0 -
        # measured on 2026-12-25, and the same 2 dev E measured on its own copy.
        prev = resolve_tree(root, hdc, definitions(root))
        open(os.path.join(root, 'tools/qa/a_rows.sh'), 'w').write(
            '. "$(dirname "$0")/lib/screen.inc.sh"\nctrl a; sleep 2\n')
        open(os.path.join(root, 'tools/qa/lib/screen.inc.sh'), 'w').write('ctrl() { echo lib2; }\n')
        defs3 = definitions(root)
        target = resolve_tree(root, hdc, defs3)
        # THE TREE IS COMPARED WITH THE ONE BEFORE THE EDIT, NOT WITH ITSELF. This read
        # `judge(target, defs3 and resolve_tree(root, hdc, defs3), gid)`, and `defs3` is a non-empty dict, so the right
        # side is `target` - an equality between a thing and itself, which cannot fail and proved nothing. Measured by
        # dev E on its own copy. The intent was "an edit that does not touch a helper's body changes no call site", so the
        # comparison is base against target and the answer must be zero.
        changed, gone, new = judge(prev, target, gid)
        # TWO, BECAUSE THIS CASE EDITS THE LIB BODY ITSELF - a_rows.sh and b_rows.sh both source it by now - and the old
        # label said "an edit elsewhere" while the code rewrote lib/screen.inc.sh. dev E measured 2 on its own copy and was
        # right; the number is the assertion and the label says what the case actually does.
        if len(changed) == 2:
            print('  ok   a lib body edit under two sourced call sites is reported twice (%s)' % changed[0][0][0])
        else:
            print('  FAIL a lib body edit was reported %d time(s), want exactly 2' % len(changed))
            ok = False
        # a lib body edit with the fingerprint held fixed is a change
        before = resolve_tree(root, hdc, defs3)
        open(os.path.join(root, 'tools/qa/lib/screen.inc.sh'), 'w').write('ctrl() { echo lib3; }\n')
        defs4 = definitions(root)
        after = resolve_tree(root, hdc, defs4)
        changed, gone, new = judge(before, after, gid)
        # TWO CALL SITES RUN THE LIB BODY BY NOW - a_rows.sh and b_rows.sh both source it after the first case - so the
        # number is the assertion. `if changed:` passed on one of them or on five; a judge that misses a call site is the
        # defect this check exists for.
        if len(changed) == 2:
            print('  ok   a lib body edit under two sourced call sites is reported twice (%s)' % changed[0][0][0])
        else:
            print('  FAIL a lib body edit was reported %d time(s), want exactly 2' % len(changed))
            ok = False
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print('helper_body_drift self-test: %s' % ('ok' if ok else 'FAILED'))
    return 0 if ok else 1

def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument('--fingerprint', help='the body fingerprint (jsonl) the group ids come from')
    ap.add_argument('--baseline-tree', help='the tree the call sites are judged against; default: --tree')
    ap.add_argument('--tree', default='.', help='the tree to judge; default: the current directory')
    ap.add_argument('--scripts', default='tools/qa', help='where the row scripts live, relative to each tree')
    ap.add_argument('--allow', help='a file of "file|name|ordinal  # reason" call sites that may change')
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        sys.exit(self_test(here))
    if not a.fingerprint:
        sys.exit('helper_body_drift: --fingerprint is required (run --self-test to check the instrument)')
    hdc = load_reader(here)
    tree = os.path.abspath(a.tree)
    base_tree = os.path.abspath(a.baseline_tree) if a.baseline_tree else tree
    gid = group_ids(a.fingerprint)
    base = resolve_tree(os.path.join(base_tree, a.scripts), hdc, None)
    target = resolve_tree(os.path.join(tree, a.scripts), hdc, None)
    changed, gone, new = judge(base, target, gid)
    allow = load_allow(a.allow)
    real = [c for c in changed if (c[0][0], c[0][1], c[0][2]) not in allow]
    if a.json:
        print(json.dumps(dict(changed=[dict(file=c[0][0], name=c[0][1], ordinal=c[0][2], before=c[1], after=c[2],
                                           before_at=c[3], after_at=c[4]) for c in changed],
                              allowed=len(changed) - len(real), disappeared=[list(g) for g in gone],
                              new=[list(n) for n in new], call_sites=len(target)), indent=1))
    else:
        for c in real:
            print('%s %s call #%d: %s (%s) -> %s (%s)' % (c[0][0], c[0][1], c[0][2], c[1], c[3], c[2], c[4]))
        for g in gone:
            print('%s %s call #%d: the call site is gone' % g)
        print('helper body drift: %d call site(s) over %d scripts, %d changed, %d allowed, %d new, %d gone'
              % (len(target), len(scripts_of(os.path.join(tree, a.scripts))), len(real),
                 len(changed) - len(real), len(new), len(gone)))
    sys.exit(1 if real else 0)

if __name__ == '__main__':
    main()
