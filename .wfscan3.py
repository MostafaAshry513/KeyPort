import os, re, json
WF = '.github/workflows'

def indent_of(l):
    return len(l) - len(l.lstrip(' '))

def parse_steps(path):
    lines = open(path, errors='ignore').read().split('\n')
    blocks = []; i = 0
    cur_name = None; cur_if = None; cur_coe = None
    while i < len(lines):
        l = lines[i]; s = l.strip()
        if s.startswith('- name:') or s.startswith('name:'):
            nm = s.split('name:', 1)[1].strip().strip('"\'')
            if nm:
                cur_name = nm; cur_if = None; cur_coe = None
        if s.startswith('if:') or s.startswith('- if:'):
            cur_if = s.split('if:', 1)[1].strip()
        if s.startswith('continue-on-error:'):
            cur_coe = s.split(':', 1)[1].strip()
        m = re.match(r'^(\s*)(- )?run:\s*(.*)$', l)
        if m:
            rest = m.group(3).strip()
            if rest in ('|', '>', '|-', '>-', '|+', '>+'):
                j = i + 1; body = []
                while j < len(lines):
                    lj = lines[j]
                    if lj.strip() == '':
                        body.append((j + 1, '')); j += 1; continue
                    if indent_of(lj) <= len(m.group(1)):
                        break
                    body.append((j + 1, lj)); j += 1
                blocks.append(dict(file=path, line=i + 1, name=cur_name, cond=cur_if,
                                   coe=cur_coe, body=body, inline=None))
                i = j; continue
            blocks.append(dict(file=path, line=i + 1, name=cur_name, cond=cur_if,
                               coe=cur_coe, body=[], inline=rest))
        i += 1
    return blocks

INV = re.compile(r'tools/qa/[A-Za-z0-9_./-]+|(^|[;&|(]\s*)(bash|sh)\s+[^\s;|&]*\.sh\b|\./gradlew|python3\s+-m\s+pytest')
rows = []
for fn in sorted(os.listdir(WF)):
    if not fn.endswith('.yml'):
        continue
    for b in parse_steps(os.path.join(WF, fn)):
        eff = [(n, t.strip()) for n, t in b['body'] if t.strip() and not t.strip().startswith('#')]
        if b['inline'] is not None:
            eff = [(b['line'], b['inline'])]
        if not eff:
            continue
        txt = '\n'.join(t for _, t in eff)
        inv = [(n, t) for n, t in eff if INV.search(t)]
        if not inv:
            continue
        last_n, last = eff[-1]
        if re.match(r'^[A-Z_]{2,}$', last):
            for k in range(len(eff) - 2, -1, -1):
                if '<<' in eff[k][1]:
                    last_n, last = eff[k]; break
        ok = (last_n == inv[-1][0]) or re.search(r'(rc=\$\?|exit\s+\$)', txt) is not None
        rows.append(dict(file=b['file'], line=b['line'], name=b['name'], cond=b['cond'], coe=b['coe'],
                         last=(last_n, last), inv=[(n, t[:100]) for n, t in inv][-2:], ok=bool(ok),
                         ncmd=len(eff), set_e=bool(re.search(r'set\s+-[a-z]*e', txt))))
json.dump(rows, open('/tmp/wf_inv.json', 'w'), indent=1)
print('script-running blocks:', len(rows), '| last line is not the invocation:', sum(1 for r in rows if not r['ok']))
for r in rows:
    if r['ok']:
        continue
    print('\n%s:%d  %s' % (r['file'], r['line'], (r['name'] or '?')[:70]))
    for n, t in r['inv']:
        print('   INV  %d: %s' % (n, t))
    print('   LAST %d: %s' % (r['last'][0], r['last'][1][:120]))
    if r['coe']:
        print('   continue-on-error:', r['coe'])
