#!/usr/bin/env python3
"""Advertised chords and the branches that should answer them.

Every palette row is a Cmd("name", "keys"); the keymap table is Keymap.DEFAULTS; the implementation is the hand
branches in dispatchKeyEvent. This prints the rows whose keycode no branch mentions, and the table chords no
branch answers.

WHAT IT CANNOT DO: it compares KEYCODES, not modifiers. A branch that answers Ctrl+W but not Ctrl+Shift+W passes
here - which is exactly how Ctrl+Shift+W survived in the tree. Use it to find chords with no route, never to
judge whether a route is the right one.

Usage: python3 tools/qa/audit/chords.py [REPO_ROOT]
"""
import os
import sys
import re, os, json, sys
ROOT=sys.argv[1] if len(sys.argv)>1 else '/workspace/keyport'
MA=os.path.join(ROOT,'app/src/main/kotlin/app/keyport/ide/MainActivity.kt')
ST=os.path.join(ROOT,'app/src/main/kotlin/app/keyport/ide/Settings.kt')
ma=open(MA).read(); st=open(ST).read()

def norm(ch):
    ch=ch.strip().lower()
    parts=[p.strip() for p in ch.split('+')]
    mods=[]
    key=parts[-1] if parts else ''
    # handle '+' as key: "ctrl+plus"
    order={'ctrl':0,'shift':1,'alt':2,'meta':3}
    out=[p for p in parts[:-1] if p in order]
    out.sort(key=lambda p: order[p])
    return '+'.join(out+[key])

KEYMAP={'esc':'KEYCODE_ESCAPE','tab':'KEYCODE_TAB','enter':'KEYCODE_ENTER','space':'KEYCODE_SPACE',
 'up':'KEYCODE_DPAD_UP','down':'KEYCODE_DPAD_DOWN','left':'KEYCODE_DPAD_LEFT','right':'KEYCODE_DPAD_RIGHT',
 'home':'KEYCODE_MOVE_HOME','end':'KEYCODE_MOVE_END','pgup':'KEYCODE_PAGE_UP','pgdn':'KEYCODE_PAGE_DOWN',
 'pageup':'KEYCODE_PAGE_UP','pagedown':'KEYCODE_PAGE_DOWN','`':'KEYCODE_GRAVE','\\':'KEYCODE_BACKSLASH',
 ',':'KEYCODE_COMMA','.':'KEYCODE_PERIOD','/':'KEYCODE_SLASH','-':'KEYCODE_MINUS','=':'KEYCODE_EQUALS',
 '+':'KEYCODE_PLUS','plus':'KEYCODE_PLUS','[':'KEYCODE_LEFT_BRACKET',']':'KEYCODE_RIGHT_BRACKET',
 ';':'KEYCODE_SEMICOLON',"'":'KEYCODE_APOSTROPHE','del':'KEYCODE_FORWARD_DEL','delete':'KEYCODE_FORWARD_DEL',
 'backspace':'KEYCODE_DEL','insert':'KEYCODE_INSERT'}
def keycode(k):
    if k in KEYMAP: return KEYMAP[k]
    if re.fullmatch(r'f([1-9]|1[0-9]|2[0-4])',k): return 'KEYCODE_F'+k[1:]
    if re.fullmatch(r'[a-z]',k): return 'KEYCODE_'+k.upper()
    if re.fullmatch(r'[0-9]',k): return 'KEYCODE_'+k
    return None

cmds=[(n,k) for n,k in re.findall(r'Cmd\("([^"]*)",\s*"([^"]*)"',ma)]
dm=re.search(r'val DEFAULTS: List<Binding> = listOf\((.*?)\n\s*\)\.map',st,re.S)
defaults=set()
if dm:
    for k in re.findall(r'"([^"]+)"\s+to\s+"([^"]+)"',dm.group(1)):
        defaults.add(norm(k[0]))
lines=ma.split('\n')
disp='\n'.join(lines[2814:3153])   # dispatchKeyEvent body
rest_ma='\n'.join(lines[:2814]+lines[3153:])
others={}
for f in ['TerminalPane.kt','MdPreviewView.kt','DiffView.kt','BigViewer.kt','KpEditor.kt','LinkTerminalActivity.kt']:
    p=os.path.join(ROOT,'app/src/main/kotlin/app/keyport/ide',f)
    if os.path.exists(p): others[f]=open(p).read()

rows=[]
for name,keys in cmds:
    multi=keys.split()
    if not multi:
        rows.append((name,keys,'(none)','',False,False,[])); continue
    first=multi[0]
    n=norm(first)
    kc=keycode(n.split('+')[-1])
    in_def=n in defaults
    in_disp=(kc in disp) if kc else False
    where=[f for f,t in others.items() if kc and kc in t]
    rows.append((name,keys,n,kc,in_def,in_disp,where))

print(f"advertised Cmds: {len(rows)}   keymap DEFAULTS: {len(defaults)}")
print("\n== advertised, NOT in keymap table, keycode NOT in dispatchKeyEvent ==")
for r in rows:
    if not r[4] and not r[5]:
        print(f"  {r[0]!r:52} keys={r[1]!r:18} chord={r[2]:18} kc={r[3]}  also-in={r[6]}")
print("\n== advertised, NOT in keymap table, keycode IS in dispatch (hand branch only) ==")
for r in rows:
    if not r[4] and r[5]:
        print(f"  {r[0]!r:52} keys={r[1]!r:18} chord={r[2]:18} kc={r[3]}")
print("\n== advertised, in keymap table, keycode NOT in dispatch ==")
for r in rows:
    if r[4] and not r[5]:
        print(f"  {r[0]!r:52} keys={r[1]!r:18} chord={r[2]:18} kc={r[3]}  also-in={r[6]}")
