#!/usr/bin/env python3
"""A JVM-free port of KeymapDispatchTest's two checks, so a patch can be checked without Gradle.

  everyDefaultChordReachesItsOwnCommand  - each row of tools/qa/keymap_defaults.txt has a branch that names its
                                           keycode and calls its command's action.
  everyRouterCommandIsSaidByItsBranch    - every router row's command id appears in some keyRan() literal.

WHAT IT CANNOT DO: it is a port, not the test. If the Kotlin test changes, this drifts from it, and the Kotlin
one is the authority.

Usage: python3 tools/qa/audit/sim_test.py [REPO_ROOT]
"""
import os
import sys
import re,sys
ROOT=sys.argv[1] if len(sys.argv)>1 else '/workspace/keyport'
src=open(ROOT+'/app/src/main/kotlin/app/keyport/ide/MainActivity.kt').read()
sora=open(ROOT+'/sora-editor/src/main/java/io/github/rosemoe/sora/widget/EditorKeyEventHandler.java').read()
table=open(ROOT+'/tools/qa/keymap_defaults.txt').read().split('\n')
rows=[l.split('\t') for l in table if l.strip() and not l.startswith('#')]
KC={"+":["KEYCODE_PLUS","KEYCODE_EQUALS","KEYCODE_NUMPAD_ADD"],"-":["KEYCODE_MINUS","KEYCODE_NUMPAD_SUBTRACT"],
",":["KEYCODE_COMMA"],"/":["KEYCODE_SLASH"],"`":["KEYCODE_GRAVE"],"\\":["KEYCODE_BACKSLASH"],"tab":["KEYCODE_TAB"],
"up":["KEYCODE_DPAD_UP"],"down":["KEYCODE_DPAD_DOWN"],"left":["KEYCODE_DPAD_LEFT"],"right":["KEYCODE_DPAD_RIGHT"],
"escape":["KEYCODE_ESCAPE"],"enter":["KEYCODE_ENTER"],"space":["KEYCODE_SPACE"],"backspace":["KEYCODE_DEL"],
"delete":["KEYCODE_FORWARD_DEL"],"insert":["KEYCODE_INSERT"],"home":["KEYCODE_MOVE_HOME"],"end":["KEYCODE_MOVE_END"],
"pageup":["KEYCODE_PAGE_UP"],"pagedown":["KEYCODE_PAGE_DOWN"]}
def keycodes(k):
    k=k.strip()
    if k in KC: return KC[k]
    if re.fullmatch(r'f\d+',k): return ["KEYCODE_"+k.upper()]
    if len(k)==1 and k.isalnum(): return ["KEYCODE_"+k.upper()]
    return []
def keyof(ch): return ch.split('+')[-1] if not ch.endswith('++') else '+'
def lambda_of(cmd):
    at=src.find('"%s" to {'%cmd)
    if at<0: return None
    o=src.find('{',at); d=0; i=o
    while i<len(src):
        if src[i]=='{': d+=1
        elif src[i]=='}':
            d-=1
            if d==0: return src[o+1:i]
        i+=1
    return None
def action_of(cmd):
    b=lambda_of(cmd)
    if b is None: return None
    m=re.search(r'([A-Za-z_][A-Za-z0-9_]*)\s*\(',b)
    return m.group(1) if m else None
lines=src.split('\n')
def windows(code):
    out=[]
    for i,l in enumerate(lines):
        if re.search(r'\b'+code+r'\b',l): out.append('\n'.join(lines[i:i+5]))
    return out
def problem(chord,cmd,where):
    codes=keycodes(keyof(chord))
    if not codes: return "no keycode for %r"%keyof(chord)
    if where=='editor':
        ok=any(re.search(r'\b'+c+r'\b',sora) for c in codes)
        return None if ok else "editor but sora has no case"
    if lambda_of(cmd) is None: return "id %r not in cmdIds"%cmd
    w=[x for c in codes for x in windows(c)]
    if not w: return "no router branch names %s"%codes[0]
    a=action_of(cmd)
    if a is None: return None
    if not any(a in x for x in w): return "branch for %s never calls %r"%(codes[0],a)
    return None
bad=[(r[0],r[1],r[2],problem(r[0],r[1],r[2])) for r in rows if len(r)>=4]
bad=[b for b in bad if b[3]]
print("rows:",len(rows),"| failures:",len(bad))
for b in bad: print("  FAIL",b)
# everyRouterCommandIsSaidByItsBranch
said=set()
for m in re.finditer(r'keyRan\(',src):
    st=m.end(); d=1; i=st
    while i<len(src) and d>0:
        if src[i]=='(': d+=1
        elif src[i]==')': d-=1
        i+=1
    arg=src[st:i-1]
    said.update(re.findall(r'"([^"]+)"',arg))
missing=[r[1] for r in rows if len(r)>=4 and r[2]=='router' and r[1] not in said]
print("router ids with no keyRan witness:",missing if missing else "none")
