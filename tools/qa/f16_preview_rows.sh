#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort F16 markdown-preview rows (adb on an emulator). Usage: f16_preview_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THEY ARE SHAPED THIS WAY
#   F16's acceptance is "Ctrl+Shift+V renders headings, lists, code blocks, tables, links; Esc returns".
#   The parser has 70 checks and the preview model has its own suite, so what was never asserted is that the
#   key opens the pane and that the pane draws those five things. That is a device fact and nothing else.
#
#   The fixture is typed into a new buffer (Ctrl+N), so there is no file picker, no SAF prompt and no folder
#   to open first: the only thing this script needs is a running app. It is typed line by line because
#   `input text` cannot send a newline, and it uses an indented code block rather than a ``` fence because
#   backticks in a device shell command are one quoting layer too many.
#
#   The distinguishing signal is the raw text: in the editor the heading line reads "# Heading" and every
#   table line carries a "|". In the preview neither exists, and the words do. F16-PREVIEW-CONTROL records
#   the editor dump BEFORE the key, so a build whose preview never opened cannot pass the three rows below
#   it - the "#" and the "|" would still be there.
#
#   res, resm, dump and fresh are the library's, not this file's: lib/row_cells.inc.sh flattens the cells and
#   carries the app-death and lost-device guards, lib/dump.inc.sh makes a failed dump a named failure instead
#   of an empty screen, lib/ready.inc.sh owns the cold start, and lib/row_window.inc.sh gives crashed() a
#   window that starts at this row. A private copy of any of them is a line the next reader has to review
#   twice, which is why there is none here.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([pagedown]=93 [a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [space]=62 [1]=8 [2]=9)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }   # single-quoted for the device shell: ( ) & ; < > | are literal
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"        # dump(): a failed dump is a named failure, not an empty screen
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"  # crashed(): the log window this row owns
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"       # fresh(): the cold start, bounded by time and able to fail

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
fresh

# The fixture, one line at a time. The blank lines matter: an indented code block needs one before it, and
# the table needs one after the code block or the rows are swallowed as code.
type_fixture() {
  txt "# Heading"; key enter
  txt "- item one"; key enter
  key enter
  txt "    code line"; key enter
  key enter
  txt "| a | b |"; key enter
  txt "| --- | --- |"; key enter
  txt "| 1 | 2 |"; key enter
  key enter
  txt "[link](https://x.io)"
}
ctrl n; sleep 2; type_fixture; sleep 1; shot f16-before; texts f16-before >/dev/null
# EVERY COUNT BELOW IS AN OCCURRENCE COUNT. A uiautomator dump is ONE LINE, so `grep -c` on it returns 1 for a
# screen with one match and 1 for a screen with fifty - a number that can only be 0 or 1. `grep -o PAT | wc -l` counts
# matches. These are presence/absence assertions (-ge 1, -eq 0), so no verdict changes; what changes is that the reader
# can now tell a word drawn twice from a word drawn once.
#
# ALL THIRTEEN CALL SITES IN THIS FILE ARE FIXED, not the seven single_line_count_check can see, because THE DEFECT IS
# THE CALL AND NOT THE CHECKER'S VISIBILITY. The three the lint cannot see are `grep -c 'text="[^"]*|'`, whose pattern
# contains a pipe: the lint's GREP_C capture excludes `|` and so stops matching before the flags, and the site is
# invisible to it. If you are reading this in a month and wondering why those three lines changed when no checker
# named them, that is why - do not read their absence from a lint report as evidence that they were ever correct.
# THE READER MUST MATCH THE WAY THE EDITOR PUBLISHES ITS TEXT, and run 51096543916 showed it did not: the status line
# read "Ln 10, Col 25" - the whole fixture was in the buffer - while an EXACT grep for text="# Heading" found nothing and
# a SUBSTRING grep for a "|" found one node. That is what a single node carrying the whole buffer looks like from here,
# and every exact grep in this file would fail against it while the substring ones pass. So the presence greps are
# substrings, and the first nodes are printed in the cell: the next reader should be able to see the shape of the dump
# rather than infer it from four zeros.
RAW_H=$(grep -o 'text="[^"]*# Heading' "$OUT/f16-before.xml" | wc -l)
NODES=$(texts f16-before | head -3 | cut -c1-60 | tr '\n' ' ')
RAW_P=$(grep -o 'text="[^"]*|' "$OUT/f16-before.xml" | wc -l)
RAW_ST=$(status f16-before)
res F16-PREVIEW-CONTROL "control: before the key the editor holds the raw markdown - the '# Heading' line is in the dump ($RAW_H) and a table line carries '|' ($RAW_P), status '$RAW_ST'" $([ "$RAW_H" -ge 1 ] && [ "$RAW_P" -ge 1 ] && echo 1 || echo 0) "see f16-before.png; first nodes: ${NODES:-none}"

cshift v; sleep 4; shot f16-preview; texts f16-preview >/dev/null
HASH=$(grep -o 'text="[^"]*# Heading' "$OUT/f16-preview.xml" | wc -l)
HEAD=$(grep -o 'text="[^"]*Heading' "$OUT/f16-preview.xml" | wc -l)
PIPE=$(grep -o 'text="[^"]*|' "$OUT/f16-preview.xml" | wc -l)
res F16-PREVIEW-HEADING "Ctrl+Shift+V renders the heading: the 'Heading' node is present ($HEAD) and the '#' is gone ($HASH, expect 0)" $([ "$HEAD" -ge 1 ] && [ "$HASH" -eq 0 ] && echo 1 || echo 0) "see f16-preview.png"

ITEM=$(grep -o 'text="item one"' "$OUT/f16-preview.xml" | wc -l); DASH=$(grep -o 'text="- item one"' "$OUT/f16-preview.xml" | wc -l)
CODE=$(grep -o 'text="code line"' "$OUT/f16-preview.xml" | wc -l)
CELL1=$(grep -o 'text="1"' "$OUT/f16-preview.xml" | wc -l); CELLA=$(grep -o 'text="a"' "$OUT/f16-preview.xml" | wc -l)
LINK=$(grep -o 'text="link"' "$OUT/f16-preview.xml" | wc -l); RAWLINK=$(grep -o 'text="\[link\](https://x.io)"' "$OUT/f16-preview.xml" | wc -l)
res F16-PREVIEW-BLOCKS "the pane draws the other four: list item 'item one' ($ITEM, no '- item one' bullet text $DASH), the indented code line ($CODE), table cells ($CELLA 'a', $CELL1 '1') with no '|' anywhere in the pane ($PIPE), link text 'link' ($LINK, no raw URL $RAWLINK)" $([ "$ITEM" -ge 1 ] && [ "$DASH" -eq 0 ] && [ "$CODE" -ge 1 ] && [ "$CELL1" -ge 1 ] && [ "$PIPE" -eq 0 ] && [ "$LINK" -ge 1 ] && echo 1 || echo 0) "see f16-preview.png"

key esc; sleep 2; shot f16-after-esc; texts f16-after-esc >/dev/null
BACK_P=$(grep -o 'text="[^"]*|' "$OUT/f16-after-esc.xml" | wc -l)
BACK_ST=$(status f16-after-esc)
res F16-PREVIEW-ESC "Esc returns to the editor: the raw text is back ('|' in the dump $BACK_P, expect >=1) and the status bar with it ('$BACK_ST')" $([ "$BACK_P" -ge 1 ] && [ -n "$BACK_ST" ] && echo 1 || echo 0) "see f16-after-esc.png"

# A LONG DOCUMENT, typed into a second buffer. The fixture above never fills a phone screen, so a position row run on
# it would pass on a pane that cannot scroll at all. This one has more headings than the pane holds, and the row uses
# the same instrument before and after the close: "section 1" is on screen at the top, gone after three pages, and
# still gone after Esc and Ctrl+Shift+V. A pane that reopened at the top would carry it again, which is the failure
# this row exists for - the reader scrolling back to their place every time they look at the source.
ctrl n; sleep 2
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24; do txt "section $i"; key enter; done
sleep 1
cshift v; sleep 4; shot f16-scroll-top; texts f16-scroll-top >/dev/null
TOP1=$(grep -o 'text="[^"]*section 1' "$OUT/f16-scroll-top.xml" | wc -l)
key pagedown; sleep 1; key pagedown; sleep 1; key pagedown; sleep 2
shot f16-scroll-mid; texts f16-scroll-mid >/dev/null
MID1=$(grep -o 'text="[^"]*section 1' "$OUT/f16-scroll-mid.xml" | wc -l)
MIDLATE=$(grep -o -E 'text="[^"]*section (1[0-9]|2[0-4])' "$OUT/f16-scroll-mid.xml" | wc -l)
key esc; sleep 2
cshift v; sleep 4; shot f16-scroll-reopen; texts f16-scroll-reopen >/dev/null
AGAIN1=$(grep -o 'text="[^"]*section 1' "$OUT/f16-scroll-reopen.xml" | wc -l)
AGAINLATE=$(grep -o -E 'text="[^"]*section (1[0-9]|2[0-4])' "$OUT/f16-scroll-reopen.xml" | wc -l)
res F16-PREVIEW-SCROLL "the pane reopens where the reader left it: 'section 1' is on screen at the top ($TOP1), gone after three pages ($MID1) with a later heading in its place ($MIDLATE), and still gone after Esc and Ctrl+Shift+V ($AGAIN1) with the later heading still there ($AGAINLATE). The first three numbers are the control: a reader that cannot see a heading, or a pane that did not scroll, cannot satisfy them" $([ "$TOP1" -ge 1 ] && [ "$MID1" -eq 0 ] && [ "$MIDLATE" -ge 1 ] && [ "$AGAIN1" -eq 0 ] && [ "$AGAINLATE" -ge 1 ] && echo 1 || echo 0) "top: f16-scroll-top.png; after three pages: f16-scroll-mid.png; after reopen: f16-scroll-reopen.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
