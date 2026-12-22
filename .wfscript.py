import os, re
WF = '.github/workflows'
def indent_of(l):
    return len(l) - len(l.lstrip(' '))
UTIL = r'(echo|printf|tee|cat|ls|rm|sleep|kill|mkdir|cp|mv|touch|chmod|chown|cd|set\s+[-+]\w)'
for fn in sorted(os.listdir(WF)):
    if not fn.endswith('.yml'):
        continue
    lines = open(os.path.join(WF, fn), errors='ignore').read().split('\n')
    i = 0
    while i < len(lines):
        l = lines[i]
        m = re.match(r'^(\s*)(- )?script:\s*(.*)$', l)
        if not m:
            i += 1; continue
        base = len(m.group(1))
        rest = m.group(3).strip()
        start = i + 1
        if rest in ('|', '>', '|-', '>-'):
            j = i + 1; body = []
            while j < len(lines):
                lj = lines[j]
                if lj.strip() == '':
                    j += 1; continue
                if indent_of(lj) <= base:
                    break
                body.append((j + 1, lj.strip())); j += 1
        else:
            body = [(start, rest)]; j = i + 1
        # split the one-liner on ; and look at the final segment
        eff = body
        last_n, last = eff[-1]
        segs = re.split(r'(;|&&|\|\|)', last)
        final = segs[-1].strip() if segs else last
        joiner = segs[-2].strip() if len(segs) >= 2 else ''
        bad = []
        if re.match(r'^(fi|done|esac|\})$', final): bad.append('final=%s' % final)
        elif re.match(UTIL + r'\b', final) and joiner != '&&': bad.append('utility(joiner=%s)' % (joiner or 'none'))
        if re.search(r'\|\|\s*true\s*$', last): bad.append('||true')
        if re.match(r'^exit\s+0\s*$', last): bad.append('exit0')
        if re.search(r'\|\s*(tee|cat|head|tail|sort|uniq|wc|jq|sed|awk|grep)\b', last) and 'pipefail' not in '\n'.join(t for _, t in eff):
            bad.append('pipe-no-pipefail')
        if bad:
            print('%s:%d  %s' % (fn, start, ';'.join(bad)))
            print('    last: %s' % last[:220])
        i = j
