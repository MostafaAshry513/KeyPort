#!/usr/bin/env bash
# KeyPort F14 rows: Python LSP (the embedded pylsp over Chaquopy) - hover, definition, references, rename,
# outline, format, and the cold-start warm-up.
# Usage: python_lsp_rows.sh app-debug.apk outdir
#
# Local only: no sshd and no VPS. The fixture is a .py file pushed to /sdcard/Download and opened through
# the SAF picker (the app has no VIEW intent filter), so every verdict comes from the app under test alone.
#
# Each verdict is a durable effect, never a toast and never a screenshot:
#   PY1 hover      the docstring text node appears in the uiautomator dump (the hover panel renders it)
#   PY2 definition the caret status line (Ln N) moves to the definition's line
#   PY3 references Shift+F12 lists them and Enter jumps the caret to a reference line; an empty list leaves
#                  the caret where it was, so this row goes red when references do not come back
#   PY4 rename     the SAVED file on /sdcard/Download contains the new name
#   PY5 outline    Alt+O lists the symbols and Enter jumps the caret to the first symbol's line
#   PY6 format     the SAVED file contains the formatted line "x = 1 + 2"
#   PY7 warm-up    a cold start's first language request answers: "lsp: ready" in logcat, then the hover text
#
# NOT covered here, and not claimed as covered: the F14 acceptance line "a dead server restarts". Killing the
# embedded pylsp and proving the client restarts it needs a way to kill the Chaquopy interpreter from outside
# the app, which the app does not expose; a row for it would have to add a hook to the app, so it stays
# unwritten and is counted as uncovered under F14 in ROADMAP.md.
#
# LSP_OFF=1 runs the same steps against a build with the Python language client disabled
# (tools/qa/mutations/python-lsp-off.patch). Every row must FAIL on that build; the PYCTL row passes only
# when they all do, so a row that cannot go red fails the control. The verdicts themselves are the py*_ok
# predicates below, and tools/qa/python_lsp_selftest.sh checks them against both evidence sets without an
# emulator (LSP on -> every row passes, LSP off -> every row fails).

# ---- row predicates: each row's verdict, pure so the self-test can run them on both evidence sets ----
py1_ok() { # caret-line  hover-panel-text
  { [ "$1" = 1 ] && printf '%s' "$2" | grep -qF 'Say hello to name.'; } && echo 1 || echo 0; }
py2_ok() { # caret-before  caret-after-definition
  { [ "$1" = 8 ] && [ "$2" = 1 ]; } && echo 1 || echo 0; }
py3_ok() { # caret-before  caret-after-Enter (a reference line: 1 the definition, 7 the other call)
  { [ "$1" = 8 ] && { [ "$2" = 1 ] || [ "$2" = 7 ]; }; } && echo 1 || echo 0; }
py4_ok() { # prompt-shown  saved-file
  { [ "$1" = yes ] && printf '%s' "$2" | grep -q 'def welcome(' && ! printf '%s' "$2" | grep -q 'def greet('; } && echo 1 || echo 0; }
py5_ok() { # caret-before  caret-after-Enter (the first symbol, line 1)
  { [ "$1" = 11 ] && [ "$2" = 1 ]; } && echo 1 || echo 0; }
py6_ok() { # file-before-was-unformatted  saved-file
  { [ "$1" = yes ] && printf '%s' "$2" | grep -q 'x = 1 + 2'; } && echo 1 || echo 0; }
py7_ok() { # hover-answered (0 = yes)  logcat-has-lsp-ready
  { [ "$1" = 0 ] && [ "$2" = yes ]; } && echo 1 || echo 0; }

if [ "${LSP_PREDICATES_ONLY:-0}" = 1 ]; then return 0 2>/dev/null || exit 0; fi

APK=$1; OUT=${2:-lsp-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
FIX=/tmp/pylsp_fixture.py
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [1]=8 [2]=9 [up]=19 [down]=20)
F2=132; F12=142
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
altk()  { $ADB shell input keycombination $ALT ${K[$1]}; sleep 1; }
ashift(){ $ADB shell input keycombination $ALT $SHIFT ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
right() { $ADB shell input keyevent 22; sleep 0.4; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
tap_text() { # id  text-regex  -> echoes "x y" of the first node whose text or content-desc matches
  dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
alive() { $ADB shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
ROWN=0; ROWPASS=0
# A row whose precondition fails has not tested anything: the caret is not on an identifier, the palette
# never opened, the file never loaded. That is not PASS, and it is not FAIL either - a FAIL says the
# behaviour is broken, and a reader who sees FAIL looks for a product bug. It is not SKIP either, which
# means the row did not apply to this build. PRECONDITION says the row ran, its setup did not hold, and
# the row therefore says nothing about the feature.
precond() { # id feature why
  echo "| $1 | $2 | PRECONDITION | $3 |" >> "$OUT/results.md"; echo "$1 PRECONDITION $3"; }

row() { # id feature ok evidence
  ROWN=$((ROWN+1)); [ "$3" = 1 ] && ROWPASS=$((ROWPASS+1))
  # No inversion under LSP_OFF. The rows used to flip their own verdicts on the control build, which made a
  # mutation leg whose results.md was all PASS: the workflow's own red assertion could not see the mutation at
  # all, and a green leg and a mutation leg looked identical in the artifact. The rows now go red on their own
  # merits and PYCTL below asserts that every one of them did.
  res "$1" "$2" "$3" "$4"
}
fresh() { $ADB shell am force-stop $PKG; sleep 1; $ADB shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
goto()  { ctrl g; txt "$1"; key enter; sleep 1; }
tapup() { $ADB shell input tap 400 600; sleep 2; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logtail(){ tail -n +${LOGMARK:-1} "$OUT/logcat-full.txt"; }
polltext() { # id tries needle -> the dump shows needle (each dump is ~1.5s)
  local i; for i in $(seq 1 ${2:-15}); do texts "$1" | grep -qF -- "$3" && return 0; sleep 1; done; return 1; }
palwait() { # id : the palette is open in LIST mode (its "> " header prefix is the only text it renders)
  local i; for i in $(seq 1 15); do texts "$1" | grep -qE '^> ?$' && return 0; sleep 1; done; return 1; }
catfile() { $ADB exec-out cat /sdcard/Download/pylsp.py 2>/dev/null; }
fixture() { cat > "$FIX" <<'PYF'
def greet(name):
    """Say hello to name."""
    return "hi " + name


def main():
    print(greet("world"))
    greet("again")


x=1+2
PYF
}
# The fixture is rewritten and re-pushed before every row: rename and format change the saved file.
openfix() {
  fixture; $ADB push "$FIX" /sdcard/Download/pylsp.py >/dev/null
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/pylsp.py >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
  local n=0 ok=0
  while [ $n -lt 5 ]; do tapt "saf_$n" '^pylsp\.py$' && { ok=1; break; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  if [ $ok = 0 ]; then tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Downloads$'
    n=0; while [ $n -lt 5 ]; do tapt "saf_d$n" '^pylsp\.py$' && { ok=1; break; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done; fi
  sleep 4; tapup; return $((1-ok))
}

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

# ===== PY0: precondition. The fixture is on the device and opens as a Python tab with a live caret. =====
openfix; P0=$?
TAB=$(texts py0 >/dev/null; grep -oE 'text="(● )?pylsp\.py"' "$OUT/py0.xml" | head -1 | sed 's/text="//;s/"$//;s/^● //')
L0=$(stlnr py0)
res PY0 "fixture opens through the SAF picker as a Python tab (tab '$TAB', status 'Ln $L0, Col')" \
  $([ "$P0" = 0 ] && [ -n "$TAB" ] && [ -n "$L0" ] && echo 1 || echo 0) "py0.xml; picker: $([ "$P0" = 0 ] && echo file tapped || echo file not found)"

# ===== PY1: Alt+H hover shows the docstring at the cursor. =====
openfix; goto 1; right; right; right; right; sleep 1
C1=$(stlnr py1a)
altk h
polltext py1b 20 'Say hello to name.'; HOK=$?; shot py1b
HT=$(texts py1b | grep -F 'Say hello to name.' | head -1 | cut -c1-60)
row PY1 "Alt+H hover on 'greet' shows its docstring (caret Ln $C1, hover panel: '${HT:-none}')" \
  "$(py1_ok "$C1" "$(texts py1b | tr '\n' ' ')")" "py1a.xml py1b.xml py1b.png"

# ===== PY2: F12 on a call site jumps to the definition. =====
# Ln 8 is '    greet("again")', so the identifier starts at Col 5. goto puts the caret at Col 1, which is
# before the indentation - F12 there asks the server for the definition of nothing, and the first run of
# this row (run 47709461171) failed for exactly that reason while hover and rename, which move the caret
# onto the identifier first, both passed. The four rights are the precondition, and the row now says so
# instead of reporting a product failure it never tested.
openfix; goto 8; right; right; right; right; sleep 1
D0=$(stlnr py2a); C0=$(status py2a | sed -E 's/.*Col ([0-9]+).*/\1/')
if [ "$D0" = 8 ] && [ "$C0" = 5 ]; then
  $ADB shell input keyevent $F12; sleep 5
  D1=$(stlnr py2b)
  row PY2 "F12 on the call at Ln $D0 jumps to the definition (status 'Ln $D1', expect Ln 1)" \
    "$(py2_ok "$D0" "$D1")" "py2a.xml py2b.xml"
else
  precond PY2 "F12 on the call at Ln 8 jumps to the definition" "caret is at Ln '$D0' Col '$C0', need Ln 8 Col 5 (the 'g' of greet): the row never reached the behaviour it tests"
fi

# ===== PY3: Shift+F12 lists the references and Enter jumps to one. =====
# Same precondition as PY2, and it is the reason this row reported "palette did not open" on run
# 47709461171: with the caret at Col 1 the references of a builtin are an empty list, so there was no
# palette to open and Enter inserted a newline instead. The row now positions the caret and says
# PRECONDITION when it cannot, rather than reporting references as broken.
openfix; goto 8; right; right; right; right; sleep 1
R0=$(stlnr py3a); RC0=$(status py3a | sed -E 's/.*Col ([0-9]+).*/\1/')
if [ "$R0" = 8 ] && [ "$RC0" = 5 ]; then
  $ADB shell input keycombination $SHIFT $F12; sleep 6
  palwait py3b; PAL=$?; shot py3b
  key enter; sleep 3
  R1=$(stlnr py3c)
  row PY3 "Shift+F12 lists the references of 'greet' (palette open: $([ "$PAL" = 0 ] && echo yes || echo no)) and Enter jumps the caret from Ln $R0 to Ln $R1 (expect a reference line, 1 or 7)" \
    "$(py3_ok "$R0" "$R1")" "py3a.xml py3b.xml py3c.xml"
else
  precond PY3 "Shift+F12 lists the references of 'greet' and Enter jumps to one" "caret is at Ln '$R0' Col '$RC0', need Ln 8 Col 5 (the 'g' of greet): the row never reached the behaviour it tests"
fi

# ===== PY4: F2 renames a local symbol and the saved file carries the new name. =====
openfix; goto 1; right; right; right; right; sleep 1
$ADB shell input keyevent $F2; sleep 3
texts py4a | grep -q 'Rename to' && PROMPT=yes || PROMPT=no
txt welcome; key enter; sleep 6
ctrl s; sleep 4
F4=$(catfile)
echo "$F4" > "$OUT/py4-saved.py"
row PY4 "F2 renames 'greet' to 'welcome' (prompt shown: $PROMPT) and Ctrl+S saves it (saved file: 'def welcome(' x$(echo "$F4" | grep -c 'def welcome('), 'def greet(' x$(echo "$F4" | grep -c 'def greet('))" \
  "$(py4_ok "$PROMPT" "$F4")" "py4a.xml py4-saved.py"

# ===== PY5: Alt+O lists the Python symbols and Enter jumps to the first one. =====
openfix; goto 11; sleep 1
O0=$(stlnr py5a)
altk o; sleep 2
palwait py5b; PAL5=$?; shot py5b
key enter; sleep 3
O1=$(stlnr py5c)
row PY5 "Alt+O lists the pylsp document symbols (palette open: $([ "$PAL5" = 0 ] && echo yes || echo no)) and Enter jumps the caret from Ln $O0 to Ln $O1 (expect Ln 1, the first symbol)" \
  "$(py5_ok "$O0" "$O1")" "py5a.xml py5b.xml py5c.xml"

# ===== PY6: Alt+Shift+F formats the file and Ctrl+S saves the formatted text. =====
openfix; goto 11; sleep 1
B6=$(catfile); echo "$B6" | grep -q 'x=1+2' && RAW=yes || RAW=no
ashift f; sleep 6
ctrl s; sleep 4
F6=$(catfile); echo "$F6" > "$OUT/py6-saved.py"
row PY6 "Alt+Shift+F formats (before: unformatted 'x=1+2' present: $RAW) and Ctrl+S saves it (saved file has 'x = 1 + 2': x$(echo "$F6" | grep -c 'x = 1 + 2'))" \
  "$(py6_ok "$RAW" "$F6")" "py6-saved.py"

# ===== PY7: the first language request after a cold start answers (server warm-up). =====
markl; openfix; goto 1; right; right; right; right; sleep 1
altk h
polltext py7b 25 'Say hello to name.'; WOK=$?
LT=$(logtail | grep -E 'lsp: (starting pylsp|ready)' | sed -E 's/.*(lsp: [a-z ]+).*/\1/' | tr '\n' ' ')
logtail | grep -q 'lsp: ready' && READY=yes || READY=no
row PY7 "cold start, then the first request is the hover: it answers (docstring shown: $([ "$WOK" = 0 ] && echo yes || echo no)) and the server logged: ${LT:-nothing}" \
  "$(py7_ok "$WOK" "$READY")" "py7b.xml; KeyPort lsp log lines: ${LT:-none}"

if [ "${LSP_OFF:-0}" = 1 ]; then
  CTRL_OK=1; [ "$ROWPASS" = 0 ] || CTRL_OK=0
  res PYCTL "control build (Python LSP off): all $ROWN F14 rows must go red (they passed: $ROWPASS)" $CTRL_OK \
    "a row that still passes on this build cannot go red on the bug it claims to catch"
fi
kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"

# THE SCRIPT GATES ITSELF. It used to end on an echo, so it exited 0 whatever the rows said: a run where seven
# of eight rows measured nothing was indistinguishable from a run where eight passed, and the only thing that
# could notice was the workflow's count - which is the wrong place, because it cannot see WHY a row was not a
# PASS. The three verdicts that mean "nothing was measured" - NO-SIGNAL, INVALID and PRECONDITION - exit 2,
# apart from a FAIL (exit 1) which means the behaviour is broken.
# A failed PY0 is the one FAIL that explains all the others: the fixture never opened, so every row below it
# measured a screen that was not there. Run 47715576660 was six red text rows from one broken precondition, read
# as six product failures. PY0 red is a NO-SIGNAL for the leg, not a row verdict.
if grep -q "^| PY0 |.*| FAIL |" "$OUT/results.md"; then
  line="| PYSETUP | the fixture never opened through the SAF picker | NO-SIGNAL: PY0 failed, so every row below it measured nothing | py0.xml |"
  echo "$line" >> "$OUT/results.md"; echo "$line"
  echo "QA NO-SIGNAL: the fixture never opened; the seven rows below PY0 are not product findings on this build"
  exit 2
fi
if grep -q "| FAIL |" "$OUT/results.md"; then
  echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"
  # A mutation leg EXPECTS its rows to go red, and PYCTL above is the row that says all of them did. Exiting 1
  # here would fail the control job on the result it asked for, so the guard decides which verdict is a failure:
  # under LSP_OFF the leg passes only when PYCTL passed, which requires every row to have gone red.
  if [ "${LSP_OFF:-0}" = 1 ]; then
    if grep -q "| PYCTL | .* | PASS |" "$OUT/results.md"; then
      echo "LSP_OFF=1: every F14 row went red on the control build, which is what this leg asks for"; exit 0
    fi
    echo "QA CONTROL FAILED: a row still passed on the LSP-off build, so it cannot go red on the bug it claims to catch"; exit 1
  fi
  exit 1
fi
bad=0
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"; bad=2; fi
if grep -q "| INVALID |" "$OUT/results.md"; then echo "QA INVALID rows (no screen was obtained, so these rows measured nothing):"; grep "| INVALID |" "$OUT/results.md"; bad=2; fi
if grep -q "| PRECONDITION |" "$OUT/results.md"; then echo "QA PRECONDITION rows (the row ran but its setup did not hold, so it measured nothing):"; grep "| PRECONDITION |" "$OUT/results.md"; bad=2; fi
[ "$bad" = 0 ] || exit 2
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row"; exit 2; fi
exit 0
