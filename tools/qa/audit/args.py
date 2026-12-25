#!/usr/bin/env python3
"""A branch runs its own command's action, with the same argument.

For every command id a keyRan() branch names, it compares the first call and its argument in the branch against
the same in that id's cmdIds lambda. KeymapDispatchTest compares action NAMES only, so a branch calling
openPalette(FILES) where its row says COMMANDS passes the test; this is the check for that half.

WHAT IT CANNOT DO: a shared line - keyRan(if (shift) "a" else "b"); if (shift) f(x) else g(y) - produces one
false positive per id on that line. 22 raw mismatches came down to zero real ones by reading each branch.

Usage: python3 tools/qa/audit/args.py [REPO_ROOT]
"""
import os
import sys
import re
ROOT=sys.argv[1] if len(sys.argv)>1 else '/workspace/keyport'
src=open(ROOT+'/app/src/main/kotlin/app/keyport/ide/MainActivity.kt').read()

def brace_match(s,i):
    # i indexes the '{'
    d=0
    while i<len(s):
        if s[i]=='{': d+=1
        elif s[i]=='}':
            d-=1
            if d==0: return s[s.index('{',i-1)+1:i] if False else None
        i+=1
    return None

def body_after(s,start):
    o=s.find('{',start)
    if o<0: return None
    d=0; i=o
    while i<len(s):
        if s[i]=='{': d+=1
        elif s[i]=='}':
            d-=1
            if d==0: return s[o+1:i]
        i+=1
    return None

CALL=re.compile(r'\b([A-Za-z_][A-Za-z0-9_]*)\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)')
def first_call(b):
    if b is None: return None
    for m in CALL.finditer(b):
        n=m.group(1)
        if n in ('if','when','return','let','also','run','forEach','editOp','runCatching','let'): continue
        return (n, re.sub(r'\s+','',m.group(2)))
    return None

# id -> lambda body
ids={}
for m in re.finditer(r'"([A-Za-z0-9.\-]+)"\s+to\s+\{', src):
    ids[m.group(1)]=body_after(src,m.start())

# keyRan literals -> branch text window
br={}
lines=src.split('\n')
for i,l in enumerate(lines):
    for m in re.finditer(r'keyRan\(', l):
        st=m.end(); d=1; j=st
        while j<len(l) and d>0:
            if l[j]=='(': d+=1
            elif l[j]==')': d-=1
            j+=1
        arg=l[st:j-1]; m2=m
        class _M:
            def __init__(s2,g): s2.g=g
            def group(s2,n): return s2.g
        m=_M('keyRan('+arg+')')
        for idv in re.findall(r'"([^"]+)"', arg):
            after=l[l.find(m.group(0))+len(m.group(0)):]
            br.setdefault(idv, after)

print(f"{len(ids)} command ids, {len(br)} ids with a keyRan branch\n")
bad=0
for idv,after in sorted(br.items()):
    if idv not in ids:
        print(f"?? {idv}: branch says it but no cmdIds entry"); bad+=1; continue
    a=first_call(ids[idv]); b=first_call(after)
    if a is None or b is None:
        print(f"-- {idv}: could not read a call (lambda={a}, branch={b})"); continue
    if a[0]!=b[0] or a[1].replace(' ','')!=b[1].replace(' ',''):
        bad+=1
        print(f"XX {idv}\n     cmdIds : {a[0]}({a[1]})\n     branch : {b[0]}({b[1]})")
print(f"\n{bad} disagreements")
