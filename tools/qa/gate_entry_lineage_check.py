#!/usr/bin/env python3
"""REFUSE a gate entry that is a claim about a commit main does not hold.

An entry cites run_commit (the tree its run was measured on) and product_commit (the app bytes it claims about).
Either one naming a sha that is not an ancestor of main is a claim about a commit that does not exist: the gate then
runs green over dead entries and looks exactly like a gate that runs green. Tonight eleven of fifteen entries cited
build 49926223227 on shas killed by the 04:15 identity rewrite, and nothing in the gate noticed.

This is a refusal, not a warning - the same shape as commit_identity_check, which refuses a range whose commits are
not his. Exit 1 names the entry, the field and the sha.
"""
import json, subprocess, sys, os, argparse

def git(*a):
    return subprocess.run(('git',)+a, capture_output=True, text=True)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--file', default='tools/qa/gate_entry.json')
    ap.add_argument('--base', default='main')
    ap.add_argument('--json', action='store_true')
    a = ap.parse_args()
    if not git('rev-parse','--verify','--quiet',a.base+'^{commit}').returncode == 0:
        print('gate entry lineage: REFUSED - base %r is not a commit in this clone' % a.base)
        return 1
    base_sha = git('rev-parse', a.base).stdout.strip()
    data = json.load(open(a.file, encoding='utf-8'))
    entries = data['entries'] if isinstance(data, dict) and 'entries' in data else data
    findings = []
    for e in entries:
        row = e.get('script') or '(unnamed entry)'
        for field in ('run_commit','product_commit'):
            sha = (e.get(field) or '').strip()
            if not sha:
                findings.append((row, field, '', 'is empty'))
                continue
            if git('cat-file','-e',sha+'^{commit}').returncode != 0:
                findings.append((row, field, sha, 'does not exist in this clone'))
            elif git('merge-base','--is-ancestor',sha,base_sha).returncode != 0:
                findings.append((row, field, sha, 'is not an ancestor of %s' % a.base))
    if a.json:
        print(json.dumps({'entries':len(entries),'base':base_sha,'refused':len(findings),
                          'findings':[{'entry':r,'field':f,'sha':s,'why':w} for r,f,s,w in findings]}, indent=2))
    else:
        for row, field, sha, why in findings:
            print('gate entry lineage: REFUSED - %s: %s %s %s' % (row, field, sha[:9] or '(none)', why))
        if findings:
            print('gate entry lineage: REFUSED - %d finding(s) across %d entr(ies): these are claims about commits %s does not hold'
                  % (len(findings), len(entries), a.base))
        else:
            print('gate entry lineage: %d entr(ies), every run_commit and product_commit an ancestor of %s'
                  % (len(entries), a.base))
    return 1 if findings else 0

if __name__ == '__main__':
    sys.exit(main())
