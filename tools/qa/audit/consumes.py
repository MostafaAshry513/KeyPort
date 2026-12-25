#!/usr/bin/env python3
"""For every arm of dispatchKeyEvent: does the path that ACTS also CONSUME the key?

WHY THIS EXISTS. armchords.py says which chord reaches an arm. Reachable is not consumed: an arm can be guarded
correctly, do its work, and then fall out of the function, so the key goes on to the text field and types a character.
Every check written before this one compares ids and chords, and both look right in that case. This asks the question
the audit started from of all 77 arms instead of the one chord that exposed it.

HOW IT DECIDES. An arm's own `return` is what the caller sees: true stops the key, false lets it go on, super asks the
view. An arm whose own block holds no return is decided by the blocks around it - a `when` inside
`if (focus == PREVIEW) { when (k) { ... }; return true }` consumes through that outer return, and reporting its arms
as falling out would be wrong in the other direction. So each arm is settled by the first enclosing block that ends in
a return, and the block's line is printed with it. An arm that acts on a path and does not consume on that path is the
defect shape this file exists to count.

WHAT IT CANNOT DO. It reads dispatchKeyEvent only, and it reads conditions as written: `if (snippetTab(...))` is a
call, so its result is a runtime fact and the arm is listed as branch-dependent rather than decided. Arms inside a
lambda handed to another function are not walked, as in armchords.py.

USAGE
  python3 tools/qa/audit/consumes.py [ROOT]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('-') else os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
PATH = os.path.join(ROOT, 'app/src/main/kotlin/app/keyport/ide/MainActivity.kt')
BARE = {'KEYCODE_SHIFT_LEFT', 'KEYCODE_SHIFT_RIGHT', 'KEYCODE_CTRL_LEFT', 'KEYCODE_CTRL_RIGHT',
        'KEYCODE_ALT_LEFT', 'KEYCODE_ALT_RIGHT'}
ACT = re.compile(r'\b(keyRan|keyEaten|openPalette|openMenuBar|menuKey|pdbKey|runCmdId|editOp|zoom|save|saveAll|'
                 r'showPreview|toggle\w+|focus\w+|switch\w+|newDoc|outline|hoverAtCursor|lsp\w+|problemStep|'
                 r'indentSelection|snippetTab|multiKey|barKey|keymapKey|cycleTheme|jumpBracket|startReplace|'
                 r'closePreview|closeTerminal|closeActive|closeTabs|closeSettings|scrollBy|reopenClosed|gotoText)\b')


def strip(src):
    out = []
    for line in src.split('\n'):
        buf, i, n, instr = [], 0, len(line), False
        while i < n:
            c = line[i]
            if instr:
                if c == '\\':
                    i += 2
                    continue
                if c == '"':
                    instr = False
                i += 1
                continue
            if c == '"':
                instr = True
                i += 1
                continue
            if c == '/' and i + 1 < n and line[i + 1] == '/':
                break
            buf.append(c)
            i += 1
        out.append(''.join(buf))
    return out


code = strip(open(PATH, encoding='utf-8').read())
start = next((i for i, l in enumerate(code) if 'override fun dispatchKeyEvent' in l), None)
if start is None:
    sys.exit('consumes: dispatchKeyEvent not found - the parser is out of date')
depth, end, opened = 0, len(code), False
for i in range(start, len(code)):
    depth += code[i].count('{') - code[i].count('}')
    if '{' in code[i]:
        opened = True
    if opened and depth <= 0:
        end = i
        break

depth_at, d = {}, 0
for i in range(start, end + 1):
    depth_at[i] = d
    d += code[i].count('{') - code[i].count('}')

# blocks: (open_line, close_line, content_depth), paired in character order so `} else {` closes before it opens
blocks, stack = [], []
for i in range(start, end + 1):
    for ch in code[i]:
        if ch == '{':
            stack.append([i, None, depth_at[i] + 1])
        elif ch == '}':
            if stack:
                b = stack.pop()
                b[1] = i
                blocks.append(tuple(b))

def last_stmt_return(open_line, close_line, cd):
    """The return that ends this block, if the block's last statement at its own depth is a return."""
    cand = None
    for i in range(open_line + 1, close_line + 1):
        if depth_at[i] != cd:
            continue
        s = code[i].strip()
        if not s or s.startswith('}'):
            continue
        cand = i
    if cand is not None and code[cand].strip().startswith('return'):
        return cand, code[cand].strip()
    return None

arms = []
for i in range(start, end + 1):
    st = code[i].strip()
    if 'KEYCODE_' in st and ('->' in st or st.startswith('if (')):
        arms.append((i, depth_at[i]))

parent = {}
for b in blocks:
    outer = [o for o in blocks if o is not b and o[0] < b[0] and b[1] <= o[1] and o[2] < b[2]]
    parent[b] = max(outer, key=lambda o: o[2]) if outer else None


def span_of(idx, ad):
    """The arm's own lines: its statement, with every block it opens, and nothing that follows it.

    A condition split across lines - `if (a && b &&\n    c) return true` - is one statement, so the span continues
    while parentheses are open or the line ends in an operator. Without this the return on the second line fell
    outside the arm and a consuming arm was reported as falling through.
    """
    lines, d = [code[idx]], ad + code[idx].count('{') - code[idx].count('}')
    if d <= ad and not _continues(lines[0]):
        return lines, idx
    for j in range(idx + 1, end + 1):
        lines.append(code[j])
        d += code[j].count('{') - code[j].count('}')
        if d <= ad and not _continues(' '.join(lines)):
            return lines, j
    return lines, end


def _continues(text):
    t = text.rstrip()
    return t.endswith('&&') or t.endswith('||') or t.count('(') > t.count(')')


def own_depth(st, ad):
    if '->' in st:
        return ad + 1 if st.split('->', 1)[1].strip().startswith('{') else ad
    return ad + 1 if st.rstrip().endswith('{') else ad


def direct_return(b):
    """The block's trailing statement, when that statement is a return at the block's own depth.

    The depth of each statement is computed from its own offset in the line, so `{ keyRan(); return true }` - a block
    that opens and closes on one line - reads as a return, while the `return true` buried in
    `if (x) { if (y) a() else { panelKey(event); return true } }` does not: that line is a statement of the block, but
    the return inside it is two levels down and says nothing about what the block hands back.
    """
    last = None
    for i in range(b[0], b[1] + 1):
        line = code[i]
        for m in re.finditer(r'[^;{}]*\breturn\b[^;{}]*', line):
            seg = m.group(0)
            dd = depth_at[i] + line[:m.start() + (len(seg) - len(seg.lstrip()))].count('{') - \
                line[:m.start() + (len(seg) - len(seg.lstrip()))].count('}')
            if dd == b[2]:
                last = 'return ' + seg.split('return', 1)[1].strip()
    return last


def acts(b):
    return any(ACT.search(code[i]) for i in range(b[0], b[1] + 1))


def consumes(b, seen=()):
    r = direct_return(b)
    if r:
        return r.startswith('return true')
    kids = [k for k in blocks if parent.get(k) is b]
    if not kids:
        return False
    return all(consumes(k) for k in kids)


rows = []
for idx, ad in arms:
    lines, span_end = span_of(idx, ad)
    od = own_depth(code[idx].strip(), ad)
    acts_arm = any(ACT.search(l) for l in lines)
    rets, d = [], ad
    for line in lines:
        for m in re.finditer(r'\breturn\b\s*([^;{}]*)', line):
            dd = d + line[:m.start()].count('{') - line[:m.start()].count('}')
            rets.append((dd, m.group(1).strip()))
        d += line.count('{') - line.count('}')
    own = [e for dd, e in rets if dd <= od]
    deep = [e for dd, e in rets if dd > od]
    holder = [b for b in blocks if b[0] < idx <= b[1] and b[2] <= ad]
    holder = max(holder, key=lambda b: b[2]) if holder else None
    kids = [b for b in blocks if parent.get(b) is holder and idx <= b[0] <= span_end]
    acting_kids = [b for b in kids if acts(b)]

    if any(e.startswith('true') for e in own):
        verdict, consumed = 'CONSUMES', True
    elif any(e.startswith('super.') for e in own):
        verdict, consumed = 'DELEGATES', None
    elif any(e.startswith('false') for e in own):
        verdict, consumed = 'PASSES', False
    elif acting_kids and all(consumes(k) for k in acting_kids):
        verdict, consumed = 'BRANCH', True          # every path that acts also returns true
    elif deep:
        verdict, consumed = 'BRANCH', True
    else:
        consumed = None
        verdict = 'FALLS OUT'
        anc = [b for b in blocks if b[0] < idx <= b[1] and b[2] <= ad]
        for b in sorted(anc, key=lambda b: -b[2]):
            r = direct_return(b)
            if r:
                consumed = r.startswith('return true')
                verdict = 'VIA ENCLOSING' if consumed else 'VIA ENCLOSING, NOT CONSUMED'
                break
    defect = acts_arm and consumed is False
    key = ', '.join(c.replace('KEYCODE_', '') for c in re.findall(r'KeyEvent\.(KEYCODE_[A-Z0-9_]+)', code[idx])
                    if c not in BARE)
    rows.append((idx + 1, key, verdict, code[idx].strip()[:88], defect))

order = ['CONSUMES', 'VIA ENCLOSING', 'BRANCH', 'DELEGATES', 'PASSES', 'VIA ENCLOSING, NOT CONSUMED', 'FALLS OUT']
print('arms: %d' % len(rows))
for k in order:
    print('  %-28s %d' % (k, sum(1 for r in rows if r[2] == k)))
print()
print('ACT AND DO NOT CONSUME ON THAT PATH:')
bad = [r for r in rows if r[4]]
for ln, key, verdict, src, _ in bad:
    print('  :%-5d %-18s %-28s %s' % (ln, key, verdict, src[:66]))
print('  none' if not bad else '  %d arm(s)' % len(bad))
if '--table' in sys.argv:
    print()
    for ln, key, verdict, src, _ in rows:
        print('  :%-5d %-22s %-28s %s' % (ln, key, verdict, src[:62]))
