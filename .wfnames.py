import os, re
WF = '.github/workflows'
def indent_of(l):
    return len(l) - len(l.lstrip(' '))
KEY = re.compile(r'fail|gate|guard|assert|verify|require|must|red\b|block|check|gate-|ensure|prove', re.I)
for fn in sorted(os.listdir(WF)):
    if not fn.endswith('.yml'):
        continue
    lines = open(os.path.join(WF, fn), errors='ignore').read().split('\n')
    i = 0
    cur_name = None
    while i < len(lines):
        l = lines[i]; s = l.strip()
        if s.startswith('- name:') or s.startswith('name:'):
            cur_name = s.split('name:', 1)[1].strip().strip('"\'')
        m = re.match(r'^(\s*)(- )?run:\s*(.*)$', l)
        if m:
            base = len(m.group(1)); rest = m.group(3).strip()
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
                body = [(i + 1, rest)]; j = i + 1
            if cur_name and KEY.search(cur_name):
                last_n, last = body[-1] if body else (i + 1, '')
                if re.match(r'^[A-Z_]{2,}$', last):
                    for k in range(len(body) - 2, -1, -1):
                        if '<<' in body[k][1]:
                            last_n, last = body[k]; break
                print('%s:%d  %-62s | last: %s' % (fn, body[0][0] if body else i + 1, cur_name[:62], last[:90]))
            i = j; continue
        i += 1
