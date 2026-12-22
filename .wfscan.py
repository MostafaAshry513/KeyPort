import os, re, json, sys

WF = '.github/workflows'

def indent_of(l):
    return len(l) - len(l.lstrip(' '))

def parse_steps(path):
    lines = open(path, errors='ignore').read().split('\n')
    blocks = []   # dicts: file, line, name, if, coe, shell, body(list of (n, text)), inline
    i = 0
    cur_name = None; cur_if = None; cur_coe = None; cur_shell = None; cur_indent = None
    while i < len(lines):
        l = lines[i]
        s = l.strip()
        if s.startswith('- name:') or s.startswith('name:'):
            # step or job name: keep the most recent one at a shallower indent
            nm = s.split('name:', 1)[1].strip().strip('"\'')
            if nm:
                cur_name = nm; cur_if = None; cur_coe = None; cur_shell = None
        if s.startswith('if:') or s.startswith('- if:'):
            cur_if = s.split('if:', 1)[1].strip()
        if s.startswith('continue-on-error:'):
            cur_coe = s.split(':', 1)[1].strip()
        if s.startswith('shell:'):
            cur_shell = s.split(':', 1)[1].strip()
        m = re.match(r'^(\s*)(- )?run:\s*(.*)$', l)
        if m:
            ind = len(m.group(1)) + (2 if m.group(2) else 0)
            rest = m.group(3).strip()
            start = i + 1
            if rest in ('|', '>', '|-', '>-', '|+', '>+'):
                j = i + 1
                body = []
                while j < len(lines):
                    lj = lines[j]
                    if lj.strip() == '':
                        body.append((j + 1, ''))
                        j += 1
                        continue
                    if indent_of(lj) <= len(m.group(1)):
                        break
                    body.append((j + 1, lj))
                    j += 1
                blocks.append(dict(file=path, line=i + 1, name=cur_name, cond=cur_if, coe=cur_coe,
                                   shell=cur_shell, body=body, inline=None))
                i = j
                continue
            else:
                blocks.append(dict(file=path, line=i + 1, name=cur_name, cond=cur_if, coe=cur_coe,
                                   shell=cur_shell, body=[], inline=rest))
        i += 1
    return blocks

def effective(body):
    out = []
    for n, t in body:
        s = t.strip()
        if not s or s.startswith('#'):
            continue
        out.append((n, s))
    return out

def flags_for(blk):
    f = []
    if blk['inline'] is not None:
        eff = [(blk['line'], blk['inline'])]
        text_all = blk['inline']
    else:
        eff = effective(blk['body'])
        text_all = '\n'.join(t for _, t in blk['body'])
    if not eff:
        return f, eff, text_all
    last_n, last = eff[-1]
    # heredoc terminator at end: step back to the line that opened it
    if re.match(r'^[A-Z_]{2,}$', last):
        # find the opener
        for k in range(len(eff) - 2, -1, -1):
            if '<<' in eff[k][1]:
                last_n, last = eff[k][0], eff[k][1]
                break
    low = last
    if re.search(r'(^|[;\s])fi$', low) or re.search(r'(^|[;\s])done$', low) or re.search(r'(^|[;\s])esac$', low):
        f.append('ENDS_IN_CONTROL')
    if re.search(r'^(if|for|while|case)\b', low) and not re.search(r';\s*(then|do)\b.*;\s*(fi|done)$', low):
        f.append('ENDS_IN_CONTROL_HEAD')
    if re.search(r'\|\|\s*true\s*$', low):
        f.append('OR_TRUE')
    if re.search(r'(^|[;&|]\s*)(echo|printf|tee|cat|ls|rm|sleep|kill|mkdir|cp|mv|touch|chmod|chown|cd)\b', low) and not re.search(r'\|', low):
        f.append('ENDS_IN_UTILITY')
    if re.search(r'\|\s*(tee|cat|head|tail|grep|sort|uniq|wc|jq|sed|awk|base64|xxd|tr|cut)\b[^|]*$', low):
        f.append('ENDS_IN_PIPELINE')
    if re.search(r'^\s*exit\s+0\s*$', low):
        f.append('EXIT0')
    if re.search(r'&\s*$', low):
        f.append('ENDS_BACKGROUND')
    if re.search(r'^\[.*\]\s*$|^\[\[.*\]\]\s*$|^test\s', low):
        f.append('ENDS_IN_TEST')
    if 'set -e' not in text_all and 'set -euo' not in text_all and 'set -eu' not in text_all:
        f.append('NO_SET_E')
    if 'pipefail' not in text_all:
        f.append('NO_PIPEFAIL')
    if 'GITHUB_STEP_SUMMARY' in text_all:
        f.append('SUMMARY')
    if '${PIPESTATUS' in text_all or 'PIPESTATUS[' in text_all:
        f.append('PIPESTATUS')
    if re.search(r'\brc=\$\?', text_all) or re.search(r'rc=\$\?', text_all):
        f.append('RC_CAPTURE')
    if re.search(r'^\s*exit\s+\$\{?rc', text_all, re.M):
        f.append('EXIT_RC')
    return f, eff, text_all

allb = []
for fn in sorted(os.listdir(WF)):
    if not fn.endswith(('.yml', '.yaml')):
        continue
    for blk in parse_steps(os.path.join(WF, fn)):
        f, eff, text_all = flags_for(blk)
        blk['flags'] = f; blk['last'] = eff[-1] if eff else None; blk['eff'] = eff
        blk['ncmd'] = len(eff)
        allb.append(blk)

json.dump([{k: v for k, v in b.items() if k != 'eff'} for b in allb], open('/tmp/wf_blocks.json', 'w'), indent=1)
print('run blocks:', len(allb))
susp = [b for b in allb if any(x in b['flags'] for x in ('ENDS_IN_CONTROL', 'OR_TRUE', 'ENDS_IN_UTILITY', 'ENDS_IN_PIPELINE', 'EXIT0', 'ENDS_BACKGROUND', 'ENDS_IN_TEST', 'ENDS_IN_CONTROL_HEAD'))]
print('suspicious:', len(susp))
for b in susp:
    print('%s:%d  [%s]  %s' % (b['file'], b['line'], ','.join(b['flags']), (b['name'] or '?')[:70]))
    print('    last: %s' % (b['last'][1][:200] if b['last'] else ''))
