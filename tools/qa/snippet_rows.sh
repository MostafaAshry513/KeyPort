#!/usr/bin/env bash
# KeyPort snippet / tab-stop rows. Needs an AVD with hw.keyboard=no. Usage: snippet_rows.sh app-debug.apk out-dir
#
# F15 (run_f01_f22.sh) was the only snippet row in the repo and it sat outside the gate matrix. These rows put the
# SnippetEngine shapes the user reaches through Tab into the matrix: expansion, stop order, prev(), nested stops, the
# final $0 stop and $1 mirrors, plus a language that has no snippets at all.
#
# Every row asserts a document text (or a caret line) that a broken engine cannot produce, so every row can go red:
#   SNP-EXPAND    no expansion      -> the buffer stays "for"
#   SNP-STOPS     wrong stop order  -> "for nxs in items:" or "for item in nxs:"
#   SNP-BACK      prev() dead       -> "for nQ in xs:" (caret, not a selection)
#   SNP-NESTED    nested stops lost -> "with open(path) as p:" or "with open(p) as f:" never reached
#   SNP-FINAL     $0 unreachable    -> the caret stays on line 1
#   SNP-MIRROR    mirrors unlinked  -> "for (let k = 0; i < arr.length; i++) {"
#   SNP-PLAIN     over-eager expand -> a .txt buffer turns "for" into "for item in items:"
# User snippets (needs kp-user-snippets 29aeb0c): SNP-USER-GLOBAL, SNP-USER-TXT-BUILTIN, SNP-USER-SCOPE,
# SNP-USER-SCOPED, run with kpproj opened as the workspace so the workspace-root snippets.json is read.
# Each row starts from a wiped app and reopens its fixture through the system Files app, the same granting path
# qa_touch.sh uses, so a row never inherits the previous row's buffer or its read grant.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
# cell(): one definition, shared with diff_frames.sh where the branch has it (kp-qa-work 4262716). A branch without
# lib_cell.sh gets the same body inline rather than an empty evidence cell on every row.
if [ -f "$(dirname "$0")/lib_cell.sh" ]; then . "$(dirname "$0")/lib_cell.sh"
else cell() { printf '%s' "$1" | tr '|' '/'; }; fi
adb wait-for-device
adb install -r -t "$APK" >/dev/null || { echo "| install | APK install | FAIL | adb install failed |" >> "$OUT/results.md"; exit 1; }
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([a]=29 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [i]=37 [k]=39 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [tab]=61 [enter]=66 [esc]=111 [del]=67)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
shifttab() { adb shell input keycombination $SHIFT ${K[tab]}; sleep 0.6; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }   # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
# the editor's own text node: the document, with uiautomator's &#10;/&#9; unescaped. NOEDITORNODE when the editor is
# not in the dump at all, which is a guard failure for the row and not a FAIL of the feature.
ed() { python3 - "$OUT/$1.xml" <<'PYX'
import re,sys,html
try: x=open(sys.argv[1],errors='ignore').read()
except Exception: print('NOEDITORNODE'); sys.exit(0)
m=re.search(r'<node [^>]*class="io.github.rosemoe.sora.widget.CodeEditor"[^>]*>',x)
if not m: print('NOEDITORNODE'); sys.exit(0)
t=re.search(r' text="([^"]*)"',m.group(0))
print(html.unescape(t.group(1)) if t else '')
PYX
}
has()  { local t; t=$(ed "$1"); case "$t" in NOEDITORNODE) echo 0;; *"$2"*) echo 1;; *) echo 0;; esac; }
hasnt(){ local t; t=$(ed "$1"); case "$t" in NOEDITORNODE) echo 0;; *"$2"*) echo 0;; *) echo 1;; esac; }
# flat(): cell() (the shared pipe sanitiser) plus newlines and tabs folded to spaces. The editor's own text node is
# multi-line, and a raw newline inside an evidence cell ends the table row on a line that does not start with a pipe.
flat() { cell "$1" | tr '\n\t' '  '; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $(flat "$2") | $r | $(flat "$4") |" >> "$OUT/results.md"; echo "$1 $r $4"; }
resn() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $(flat "$2") | $r | $(flat "NO-SIGNAL: $4") |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; }
tap_text() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
# fixtures: one empty line each, so the caret starts at 1,1 and the first thing typed is the prefix
for f in snp.py snp.js snp.txt; do printf '\n' > /tmp/$f; adb push /tmp/$f /sdcard/Download/$f >/dev/null
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; done
sleep 3
# openf: wipe the app and open the fixture through the system Files app (real read grant), like a user does
openf() { local name=$1 tag=$2
  adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1
  adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "of-$tag"
  tapt "of-$tag" "^$name\$" || tapt "of2-$tag" "$name"; sleep 2
  tapt vchoose '^KeyPort$'
  for k in 1 2 3; do tapt vonce '(?i)^just once$'; sleep 2
    if texts "ofv-$tag" | grep -qi '^open with$'; then [ "$k" = 3 ] && { echo "chooser stuck"; return 1; }; else break; fi; done
  sleep 4; texts "op-$tag" >/dev/null; shot "$tag-open"
  case "$(ed "op-$tag")" in NOEDITORNODE) echo "no editor node"; return 1;; esac
  return 0; }

# SNP-EXPAND: Tab after the prefix expands the snippet with its placeholders
if openf snp.py exp; then
  txt "for"; key tab; sleep 1; T=$(ed exp)
  res SNP-EXPAND "Tab after the prefix 'for' expands the for-loop snippet with its placeholders" \
    $(has exp "for item in items:") "editor text: $T (expect 'for item in items:')"
else resn SNP-EXPAND "Tab after the prefix 'for' expands the for-loop snippet" 0 "the fixture never opened in the editor (see of-exp.png, exp-open.png)"; fi

# SNP-STOPS: F15's shape, inside the matrix: placeholder 1 takes the typed text, Tab moves to placeholder 2
if openf snp.py st; then
  txt "for"; key tab; txt "n"; key tab; txt "xs"; sleep 1; T=$(ed st)
  res SNP-STOPS "Tab walks the placeholders in order: 'for' + Tab + 'n' + Tab + 'xs' gives 'for n in xs:'" \
    $(has st "for n in xs:") "editor text: $T (expect 'for n in xs:')"
else resn SNP-STOPS "Tab walks the placeholders in order" 0 "the fixture never opened in the editor (see of-st.png, st-open.png)"; fi

# SNP-BACK: Shift+Tab returns to the previous placeholder with it selected, so the next character replaces it
if openf snp.py bk; then
  txt "for"; key tab; txt "n"; key tab; txt "xs"; shifttab; txt "Q"; sleep 1; T=$(ed bk)
  res SNP-BACK "Shift+Tab returns to placeholder 1 selected, so 'Q' replaces 'n' and gives 'for Q in xs:'" \
    $(has bk "for Q in xs:") "editor text: $T (expect 'for Q in xs:')"
else resn SNP-BACK "Shift+Tab returns to placeholder 1 selected" 0 "the fixture never opened in the editor (see of-bk.png, bk-open.png)"; fi

# SNP-NESTED: the 'with' snippet has ${2:path} nested inside ${1:open(${2:path})}, so Tab must enter the inner stop
if openf snp.py nd; then
  txt "with"; key tab; key tab; txt "p"; sleep 1; T=$(ed nd)
  res SNP-NESTED "a placeholder nested inside another is its own stop: 'with' + Tab + Tab + 'p' gives 'with open(p) as f:'" \
    $(has nd "with open(p) as f:") "editor text: $T (expect 'with open(p) as f:')"
else resn SNP-NESTED "a placeholder nested inside another is its own stop" 0 "the fixture never opened in the editor (see of-nd.png, nd-open.png)"; fi

# SNP-FINAL: after the last placeholder Tab reaches $0, which sits on the body line, so the caret leaves line 1
if openf snp.py fin; then
  txt "for"; key tab; txt "n"; key tab; txt "xs"; key tab; sleep 1; S=$(status fin); T=$(ed fin)
  case "$S" in *"Ln 2,"*) ok=1;; *) ok=0;; esac
  res SNP-FINAL "after the last placeholder Tab reaches \$0 on the snippet body line (caret on line 2)" $ok \
    "status: $S (expect Ln 2); editor text: $T"
else resn SNP-FINAL "after the last placeholder Tab reaches \$0 on the snippet body line" 0 "the fixture never opened in the editor (see of-fin.png, fin-open.png)"; fi

# SNP-MIRROR: the javascript 'for' snippet uses $1 three times; typing over stop 1 must change all three
if openf snp.js mr; then
  txt "for"; key tab; txt "k"; sleep 1; T=$(ed mr)
  res SNP-MIRROR "a mirrored placeholder updates every copy: js 'for' + Tab + 'k' gives 'for (let k = 0; k < arr.length; k++) {'" \
    $(has mr "for (let k = 0; k < arr.length; k++) {") "editor text: $T"
else resn SNP-MIRROR "a mirrored placeholder updates every copy" 0 "the js fixture never opened in the editor (see of-mr.png, mr-open.png)"; fi

# SNP-PLAIN: a language with no snippets must not expand, and Tab is a plain indent there
if openf snp.txt pl; then
  txt "for"; key tab; sleep 1; T=$(ed pl)
  res SNP-PLAIN "a .txt buffer has no snippets: 'for' + Tab stays 'for' and never becomes 'for item in items:'" \
    $(hasnt pl " in ") "editor text: $T (expect 'for' plus an indent, no ' in ')"
else resn SNP-PLAIN "a .txt buffer has no snippets" 0 "the fixture never opened in the editor (see of-pl.png, pl-open.png)"; fi

# ---------------------------------------------------------------------------------------------------------------------
# User snippets (kp-user-snippets 29aeb0c). The loader reads snippets.json at the root of the OPEN WORKSPACE first and
# filesDir/snippets.json second (MainActivity.kt:3586-3600, UserSnippets.merge). The workspace root is a SAF tree:
# Workspace.files only exists once a folder is opened, and for a root child Entry.path is the display name
# (Workspace.kt:list, parentPath empty), so a folder opened on kpproj sees "snippets.json" and a single file opened
# through the Files app does not (workspace stays null on that path, MainActivity.kt:2547/2560). These rows therefore
# open kpproj as the workspace, the same ctrl+shift+O flow accept_rows.sh and four other scripts use.
# A build without 29aeb0c cannot pass them: the prefix simply stays in the buffer, which is what the evidence shows.
WS=/sdcard/Documents/kpproj; adb shell mkdir -p $WS
cat > /tmp/snippets.json <<'JSON'
{
  "qa global": { "prefix": "greet", "body": "hello from user snippets", "description": "unscoped: every language" },
  "qa python only": { "prefix": "pyscope", "body": "scoped body", "scope": "python" }
}
JSON
printf '\n' > /tmp/usnp.txt; printf '\n' > /tmp/usnp.js; printf '\n' > /tmp/usnp.py
for f in snippets.json usnp.txt usnp.js usnp.py; do adb push /tmp/$f $WS/$f >/dev/null
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$WS/$f >/dev/null 2>&1; done
sleep 2
openws() { # file tag  -> 0 when the folder is the workspace and the file is open in the editor
  local f=$1 tag=$2
  adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; adb shell am force-stop com.google.android.documentsui; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 5
  local ok=0
  for try in 1 2 3; do
    cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
    tapt "ws-$tag-a" '^Documents$'; sleep 2; tapt "ws-$tag-b" '^kpproj$'; sleep 2
    tapt "ws-$tag-c" 'USE THIS FOLDER|Use this folder'; sleep 2; tapt "ws-$tag-d" '^ALLOW$|^Allow$'; sleep 5
    texts "ws-$tag" >/dev/null
    grep -q 'kpproj' "$OUT/ws-$tag.xml" && { ok=1; break; }
  done
  [ "$ok" = 1 ] || { echo "workspace kpproj never opened"; return 1; }
  tapt "ws-$tag-f" "^ *$f\$" || { echo "tree node $f not found"; return 1; }
  sleep 3; texts "wsopen-$tag" >/dev/null; shot "ws-$tag-open"
  case "$(ed "wsopen-$tag")" in NOEDITORNODE) echo "no editor node"; return 1;; esac
  return 0; }

# SNP-USER-GLOBAL: no scope field means every language, so an unscoped user snippet expands in a .txt buffer.
# Red when the file is not loaded at all (prefix stays "greet") or when only built-in languages are consulted.
if openws usnp.txt ug; then
  txt "greet"; key tab; sleep 1; T=$(ed wsopen-ug)
  res SNP-USER-GLOBAL "an unscoped user snippet in snippets.json at the workspace root expands in a .txt buffer" \
    $(has wsopen-ug "hello from user snippets") "editor text: $T (expect 'hello from user snippets')"
else resn SNP-USER-GLOBAL "an unscoped user snippet expands in a .txt buffer" 0 "the kpproj workspace or usnp.txt never opened (see ws-ug.png, ws-ug-open.png)"; fi

# SNP-USER-TXT-BUILTIN: the sharpened SNP-PLAIN. With a user snippet file loaded, the built-in python 'for' must still
# not expand in a .txt buffer. Red if user snippets are merged as global built-ins for every language.
if openws usnp.txt ub; then
  txt "for"; key tab; sleep 1; T=$(ed wsopen-ub)
  res SNP-USER-TXT-BUILTIN "with snippets.json loaded, the built-in python 'for' still does not expand in a .txt buffer" \
    $(hasnt wsopen-ub " in ") "editor text: $T (expect 'for' plus an indent, no ' in ')"
else resn SNP-USER-TXT-BUILTIN "the built-in python 'for' still does not expand in a .txt buffer" 0 "the kpproj workspace or usnp.txt never opened (see ws-ub.png, ws-ub-open.png)"; fi

# SNP-USER-SCOPE: scope "python" must keep the snippet out of a javascript buffer. This is the row that goes red when
# the loader ignores scope and treats every user snippet as global.
if openws usnp.js us; then
  txt "pyscope"; key tab; sleep 1; T=$(ed wsopen-us)
  res SNP-USER-SCOPE "a python-scoped user snippet does not expand in a .js buffer" \
    $(hasnt wsopen-us "scoped body") "editor text: $T (expect 'pyscope' and no 'scoped body')"
else resn SNP-USER-SCOPE "a python-scoped user snippet does not expand in a .js buffer" 0 "the kpproj workspace or usnp.js never opened (see ws-us.png, ws-us-open.png)"; fi

# SNP-USER-SCOPED: and the same snippet does expand in a .py buffer, so the scope filter is not rejecting everything.
if openws usnp.py up; then
  txt "pyscope"; key tab; sleep 1; T=$(ed wsopen-up)
  res SNP-USER-SCOPED "the same python-scoped user snippet does expand in a .py buffer" \
    $(has wsopen-up "scoped body") "editor text: $T (expect 'scoped body')"
else resn SNP-USER-SCOPED "the same python-scoped user snippet does expand in a .py buffer" 0 "the kpproj workspace or usnp.py never opened (see ws-up.png, ws-up-open.png)"; fi

kill $LCPID 2>/dev/null
exit 0
