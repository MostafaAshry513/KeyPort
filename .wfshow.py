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
                blocks.append(dict(file=path, line=i + 1, name=cur_name, cond=cur_if, coe=cur_coe, body=body, inline=None))
                i = j; continue
            blocks.append(dict(file=path, line=i + 1, name=cur_name, cond=cur_if, coe=cur_coe, body=[], inline=rest))
        i += 1
    return blocks

rows = json.load(open('/tmp/wf_rows.json'))
allb = {}
for fn in sorted(os.listdir(WF)):
    if not fn.endswith('.yml'):
        continue
    for b in parse_steps(os.path.join(WF, fn)):
        allb[(b['file'], b['line'])] = b

# group by (name, last-line text)
groups = {}
for r in rows:
    key = ((r['name'] or '?'), r['last'][1])
    groups.setdefault(key, []).append(r)

print('distinct groups:', len(groups), 'of', len(rows), 'occurrences')
for (name, last), occ in groups.items():
    first = occ[0]
    b = allb.get((first['file'], first['line']))
    print('\n' + '=' * 100)
    print('GROUP %s   (%d occurrence(s))' % (name[:80], len(occ)))
    print('  at: ' + ', '.join('%s:%d' % (o['file'].split('/')[-1], o['line']) for o in occ))
    print('  reasons: ' + '; '.join(first['reasons']) + ' | set -e in block: %s | pipefail: %s' % (first['set_e'], first['pipefail']))
    if b is None:
        print('  (block not found)'); continue
    eff = [(n, t.rstrip()) for n, t in b['body'] if t.strip() and not t.strip().startswith('#')]
    if b['inline'] is not None:
        eff = [(b['line'], b['inline'])]
    print('  --- body (%d cmds) ---' % len(eff))
    for n, t in eff[:44]:
        print('  %4d %s' % (n, t))
    if len(eff) > 44:
        print('  ... (%d more)' % (len(eff) - 44))
