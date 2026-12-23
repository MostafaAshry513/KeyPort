#!/usr/bin/env bash
# KeyPort F14 highlight rows: the occurrences of the identifier under the caret, drawn behind the text.
# Usage: lsp_highlight_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. pylsp answers textDocument/documentHighlight (documentHighlightProvider: true, measured on
# python-lsp-server 1.15.0 with the jedi backend the APK installs) and the app never asked: the only way to see where
# else a name is used in the file was Shift+F12, a list that moves the caret away, or reading the file by hand.
#
# WHAT THE COUNT IS, MEASURED RATHER THAN ASSUMED. The server includes the caret's OWN occurrence in the answer: on this
# fixture 'greet' appears three times and the answer is three ranges, and 'only_once' appears once and the answer is
# one range, not zero. So the two rows are a differential - three for a name used three times, one for a name used once
# - and a build that painted every word, or none, or a constant, cannot make both true.
#
# THE ROW WAITS FOR THE ANSWER IT NAMES, not for a fixed sleep. The app debounces the request and answers off a thread,
# so a count read immediately after the caret moves can be the previous word's; each row polls logcat for its own line
# and only then reads the number.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="F14-HIGHLIGHT F14-HIGHLIGHT-CONTROL"

APK=$1; OUT=${2:-lsp-highlight-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
stamp_provenance || true
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tap_text() { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  text_attrs_center "$OUT/$1.xml" "$2"; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }

# tab_is TAG NAME MARK [SECONDS]: the file this row is about to measure is the file on screen. Prints a sentence and
# returns 1 when it is not. A tap on a tree row is not proof that its file came to the front: a restored tab keeps its own
# name in the strip and its own text in the editor, so the caret would move inside the wrong file and every answer below
# would be about that file. The load-bearing half is the editor's own text - a string only the fixture carries, which no
# other file this project holds has, so the tab strip naming the file cannot satisfy it on its own.
#
# IT WAITS, BECAUSE ONE DUMP IS A RACE. The first version sampled the screen once, five seconds after the tap, and on
# f17aee25 it read a dump carrying every .py name in the tree and not app.py's own line - while the same run went on to
# rename at uri=.../app.py caret0=2:6, so the file had opened and the dump had caught the tab before its text was on
# screen. A guard that cannot tell "not yet" from "the wrong file" repeats the defect it exists to catch, one layer up, so
# this one polls for the mark and decides only when the deadline passes. On failure it prints the longest text the dump
# carries, which is the editor's own text: that is what says which file the row was actually looking at.
#
# The mark is grepped out of the raw dump, so it must carry no character the XML escapes: a quote arrives as &quot;.
tab_is() {
  local tag=$1 want=$2 mark=$3 secs=${4:-15} end names shown
  end=$(( $(date +%s) + secs ))
  while :; do
    texts "$tag" >/dev/null 2>&1
    grep -qF -- "$mark" "$OUT/$tag.xml" 2>/dev/null && return 0
    [ "$(date +%s)" -ge "$end" ] && break
    sleep 1.5
  done
  names=$(texts "$tag" 2>/dev/null | grep -oE '[A-Za-z0-9_.-]+\.py' | sort -u | paste -sd, -)
  shown=$(python3 - "$OUT/$tag.xml" <<'PYX'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    print(''); raise SystemExit
best = ''
for m in re.finditer(r' text="([^"]*)"', x):
    t = html.unescape(m.group(1))
    if len(t) > len(best):
        best = t
print(best.replace('\n', '\u23ce')[:120])
PYX
)
  if ! grep -qF "text=\"$want\"" "$OUT/$tag.xml" 2>/dev/null; then
    printf 'the tab for %s is not in the dump at all after %ss (the .py names it carries: %s)' "$want" "$secs" "${names:-none}"
    return 1
  fi
  printf 'the editor is not showing %s after %ss: no text carries %s, which only that file has; the longest text on screen reads "%s" (the .py names the dump carries: %s)' "$want" "$secs" "'$mark'" "${shown:-nothing}" "${names:-none}"
  return 1
}
alive() { $ADB shell pidof $PKG >/dev/null; }
# wait_log PATTERN SECONDS: the last line logcat carries matching PATTERN, or non-zero after SECONDS. A row reads the
# answer the app names instead of sleeping a guessed amount.
wait_log() { local pat=$1 secs=${2:-20} end
  # THE DEADLINE IS COMPUTED ON ITS OWN LINE, AND THAT IS THE WHOLE FIX. Written as
  # `local pat=$1 secs=${2:-N} end=$(( $(date +%s) + secs ))` the arithmetic is expanded before `local` assigns
  # anything, so `secs` is still unset and counts as 0: end becomes now, the loop never runs, and the wait returns
  # "not found" in the same second it was asked. Every wait in this script then reported the app as silent while
  # the app had answered - seen on the device as an op=typedef result=ok line in the capture beside a cell saying
  # "no type definition at all", and reproduced on a desk box in one second.
  end=$(( $(date +%s) + secs ))
  while [ "$(date +%s)" -lt "$end" ]; do
    if grep -q -- "$pat" "$OUT/logcat-full.txt" 2>/dev/null; then grep -- "$pat" "$OUT/logcat-full.txt" | tail -1; return 0; fi
    sleep 1
  done
  return 1; }
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [right]=22 [home]=122 [enter]=66)

DIR=/sdcard/Documents/kpproj
# greet appears three times (the def and two calls); only_once appears once. The two answers are the row and its
# control: a build that painted everything, or nothing, or a constant, cannot make both true.
printf 'def greet(name):\n    return "hi " + name\n\nx = greet("a")\ny = greet("b")\nonly_once = 1\n' > "$OUT/hl-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/hl-orig.py" $DIR/hl.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/hl.py >/dev/null 2>&1

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

OPENED=0
[ "$COLD" = 0 ] && for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 3; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 4
  texts openchk >/dev/null 2>&1
  grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && { OPENED=1; break; }
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="the project folder never opened through the picker after three tries (openchk.xml), so no file could be opened"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears, and the count follows the word" "$WHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== F14-HIGHLIGHT =====
# The caret goes to 'greet' on line 1 ('def greet(name):'): a selection over the word, collapsed, leaves the caret
# inside it. The row waits for the line the app writes for THIS word and reads the count from it.
tapt f '^ *hl\.py$'; sleep 5; shot f14-hl-open
TABWHY=$(tab_is tabchk-hl hl.py 'only_once = 1')
if [ -n "$TABWHY" ]; then
  WHY="the app never opened hl.py: ${TABWHY} - so nothing below was measured"
  resn F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears, and the count follows the word" "$WHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keyevent ${K[home]}; sleep 1                # Home
for i in 1 2 3 4 5; do $ADB shell input keycombination $SHIFT ${K[right]}; sleep 0.2; done   # Shift+Right: select 'greet'
$ADB shell input keyevent ${K[right]}; sleep 1               # Right: collapse, caret inside the word
LG=$(wait_log 'word=greet' 20); W1=$?
shot f14-hl-greet
res F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears: with the caret on 'greet' (three occurrences in this file) the app logged highlight.ranges for that word carrying the server's three ranges ($LG), and the wash is in f14-hl-greet.png" $([ "$W1" = 0 ] && echo "$LG" | grep -q 'ranges=3 word=greet' && echo 1 || echo 0) "the id=highlight.ranges line the row waited for, with its count, and the editor screenshot; f14-hl-greet.png"

# ===== F14-HIGHLIGHT-CONTROL =====
# A name that appears once. The server still reports the caret's own occurrence, so the answer is ONE range and not zero
# (measured on this fixture). The differential is the pair - three for greet, then one for only_once - so a paint that
# never clears leaves three and a constant cannot be both.
$ADB shell input keycombination $CTRL ${K[g]}; sleep 1      # Ctrl+G (G is 35; 46 is R, and Ctrl+R is not a prompt)
txt "6"; key enter; sleep 3                                 # line 6: only_once = 1
$ADB shell input keyevent ${K[home]}; sleep 1
$ADB shell input keyevent ${K[right]}; sleep 1
L2=$(wait_log 'word=only_once' 20); W2=$?
shot f14-hl-once
res F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three: greet answered three ranges, then only_once answered one ($L2), so a build that paints everything, paints nothing, or never clears the previous word cannot satisfy both" $([ "$W1" = 0 ] && [ "$W2" = 0 ] && echo "$LG" | grep -q 'ranges=3 word=greet' && echo "$L2" | grep -q 'ranges=1 word=only_once' && echo 1 || echo 0) "the two id=highlight.ranges lines in order, and the editor screenshot after the caret moved; f14-hl-once.png"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
