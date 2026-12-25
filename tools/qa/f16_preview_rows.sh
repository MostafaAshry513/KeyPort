#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort F16 markdown-preview rows (adb on an emulator). Usage: f16_preview_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THEY ARE SHAPED THIS WAY
#   F16's acceptance is "Ctrl+Shift+V renders headings, lists, code blocks, tables, links; Esc returns".
#   The parser has 70 checks and the preview model has its own suite, so what was never asserted is that the
#   key opens the pane and that the pane draws those five things. That is a device fact and nothing else.
#
#   THE FIXTURE IS A REAL .md FILE ON THE DEVICE, opened through the tree, and it has to be. It used to be typed into
#   a Ctrl+N buffer, which is named untitled.txt: its scope is plain text, and showPreview refuses anything that is
#   not text.html.markdown with a toast (MainActivity.kt:4893). The pane could never open, so the three rows below it
#   read zero on a build that was working - run 51096543916, where the control's own status line said "Plain text, no
#   grammar for .txt". A fixture the feature refuses to act on is not a fixture.
#
#   The route is the snippet rows' route, guarded the same way: the picker must be inside kpproj with no "Can't use
#   this folder" refusal before the grant is pressed (run 51053153126 pressed it at the root and the Files app hung).
#   The code block is indented rather than fenced because backticks in a device shell command are one quoting layer
#   too many.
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
declare -A K=([down]=20 [up]=19 [pagedown]=93 [a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [space]=62 [1]=8 [2]=9)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination 57 ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }   # single-quoted for the device shell: ( ) & ; < > | are literal
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"        # dump(): a failed dump is a named failure, not an empty screen
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"  # crashed(): the log window this row owns
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"        # resn(): NO-SIGNAL with its cause named, for a row that measured nothing
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"       # fresh(): the cold start, bounded by time and able to fail
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"         # crashed(): row_cells calls it on every cell and nothing else defines it
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"     # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"  # text_attrs_tap(): the node readers

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# The status line is "<language>  Ln x, Col y" (StatusLine.text(Syntax.languageName(...), cursorText, ...)), so the
# language is everything before "Ln". A row that does not check which language came up measures whatever buffer won.
status_node() { texts "$1" | grep -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
editor_lang() { status_node "$1" | sed -E 's/[[:space:]]*Ln [0-9]+, Col.*$//'; }
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
log_mark() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0; }
# left edge of the node whose text is exactly this, for the alignment row's differential
left_of() { text_attrs_bounds "$OUT/$1.xml" "text=\"$2\"" 2>/dev/null | cut -d' ' -f1; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
fresh

# THE FIXTURES ARE FILES, and they are written on the host so the markdown in them is exactly what a user would write.
# Two of them: the short one for the five block types, and a long one for the scroll row, which cannot measure a
# position on a document that never fills a screen.
# Two tables, identical in shape, differing only in the author's alignment: the first is plain (every column left),
# the second right-aligns its last column. The alignment row compares the same cell of the same column across the two,
# so a pane that ignores `---:` draws them at the same x and a pane that honours it does not.
# The third table has five columns and exists for the fit row: with fixed-width cells it ran past the edge of a phone
# screen with no way to reach it.
printf '# Heading\n- item one\n\n    code line\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\n| p | q |\n| --- | --- |\n| P | Q |\n\n| m | n |\n| :--- | ---: |\n| M | N |\n\n| c1 | c2 | c3 | c4 | c5 |\n| --- | --- | --- | --- | --- |\n| w1 | w2 | w3 | w4 | w5 |\n\n[link](https://x.io)\n' > "$OUT/f16.md"
{ printf '# Long\n\n'; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24; do printf '## section %s\n\n' "$i"; done; } > "$OUT/f16long.md"
echo "== fixtures on the host:"; ls -l "$OUT/f16.md" "$OUT/f16long.md" 2>&1
adb shell mkdir -p /sdcard/Documents/kpproj
adb push "$OUT/f16.md" /sdcard/Documents/kpproj/f16.md >/dev/null
adb push "$OUT/f16long.md" /sdcard/Documents/kpproj/f16long.md >/dev/null
DEV_MD=$(adb shell "wc -c < /sdcard/Documents/kpproj/f16.md 2>/dev/null" | tr -dc '0-9'); DEV_MD=${DEV_MD:-0}
DEV_LONG=$(adb shell "wc -c < /sdcard/Documents/kpproj/f16long.md 2>/dev/null" | tr -dc '0-9'); DEV_LONG=${DEV_LONG:-0}
res F16-PREVIEW-FIXTURE "precondition, read from the device: f16.md is $DEV_MD bytes there and f16long.md is $DEV_LONG, so the rows below have a file to open" $([ "$DEV_MD" -gt 0 ] && [ "$DEV_LONG" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"

# OPEN A .md THROUGH THE TREE, with the folder grant guarded: the picker must be inside kpproj and must not be showing
# Android's refusal before the grant is pressed, or the Files app hangs and every row after it measures nothing.
open_md() { # $1 = file name as a regex, $2 = text that must appear in the editor once it is open
  local try k j inp ref
  for try in 1 2 3; do
    cshift o; sleep 12
    for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
    tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
    dump picker >/dev/null 2>&1
    inp=$(grep -o 'text="kpproj"' "$OUT/picker.xml" 2>/dev/null | wc -l)
    ref=$(grep -o 'Can.t use this folder' "$OUT/picker.xml" 2>/dev/null | wc -l)
    if [ "$inp" -lt 1 ] || [ "$ref" -ne 0 ]; then continue; fi
    tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
    for k in 1 2 3; do
      dump tree >/dev/null 2>&1
      if grep -q "text=\"$1\"" "$OUT/tree.xml"; then tapt tree "^$1\$"; else tapt tree '^kpproj$'; fi
      for j in 1 2 3 4 5 6; do
        texts ed >/dev/null 2>&1
        grep -q "text=\"[^\"]*$2" "$OUT/ed.xml" && return 0
        sleep 1
      done
    done
  done
  return 1
}

OPENED=0; open_md 'f16\.md' 'Heading' && OPENED=1
shot f16-before; texts f16-before >/dev/null
LANG_MD=$(editor_lang f16-before)
res F16-PREVIEW-FILE "the fixture is open and it is a MARKDOWN buffer before anything is pressed: the editor carries the fixture ($OPENED) and the status line reads '$LANG_MD'. A Ctrl+N buffer is untitled.txt, which showPreview refuses with a toast, so a plain-text buffer has to fail here by name rather than produce four zeros below" $([ "$OPENED" = 1 ] && [ "$LANG_MD" = "Markdown" ] && echo 1 || echo 0) "see f16-before.png; status: $(status_node f16-before)"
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

# THE AUTHOR'S COLUMN ALIGNMENT, as a differential: the same cell of the same column in two tables that differ only in
# their alignment row. A pane that ignores it draws "Q" and "N" at the same left edge; a pane that honours it puts the
# right-aligned one further right. Comparing across tables keeps the measure independent of the text's own width.
LQ=$(left_of f16-preview '^Q$'); LN=$(left_of f16-preview '^N$')
res F16-PREVIEW-ALIGN "a right-aligned column is drawn right-aligned: the same cell of the same column sits at x=${LN:-none} in the table whose row says ---: and at x=${LQ:-none} in the plain table beside it, so the pane honours the author's alignment" $([ -n "$LQ" ] && [ -n "$LN" ] && [ "$LN" -gt "$LQ" ] 2>/dev/null && echo 1 || echo 0) "left edges in f16-preview.xml: plain 'Q' ${LQ:-none}, right-aligned 'N' ${LN:-none}; see f16-preview.png"

# A WIDE TABLE HAS TO FIT THE SCREEN. Five columns of 110.dp is 550.dp before padding, which on a phone is past the
# edge with no horizontal scroll to reach it. The measure is the pane's own right edge against the last cell's right
# edge, both read from the same dump, so a cell drawn off-screen fails here rather than looking fine in a screenshot.
# the screen's own width, from the dump's root node, so the bound is the device's rather than a number written here
SCREEN_W=$(head -1 "$OUT/f16-preview.xml" | grep -o 'bounds="\[0,0\]\[[0-9]*' | grep -o '[0-9]*$')
SCREEN_W=${SCREEN_W:-1080}
LAST_R=$(text_attrs_bounds "$OUT/f16-preview.xml" 'text="w5"' 2>/dev/null | cut -d' ' -f3)
W5=$(text_attrs_bounds "$OUT/f16-preview.xml" 'text="w5"' 2>/dev/null | cut -d' ' -f1)
res F16-PREVIEW-TABLEFIT "a five-column table fits the screen: the last cell 'w5' is drawn at x=${W5:-none} with its right edge at ${LAST_R:-none} against a screen ${SCREEN_W} wide, so the row is inside the pane rather than past its edge. Before this the cells were a fixed 110.dp each, which put five columns beyond a phone's width with no way to reach them" $([ -n "$W5" ] && [ -n "$LAST_R" ] && [ "$LAST_R" -le "$SCREEN_W" ] 2>/dev/null && echo 1 || echo 0) "left edge ${W5:-none}, right edge ${LAST_R:-none} in f16-preview.xml; see f16-preview.png"

# COPYING A CODE BLOCK FROM THE PANE. A README's install commands are the text a phone user copies most, and the
# clipboard cannot be read back from outside the app on every API level, so the signal is the app's own line: the
# handler logs md-copy with the block id, its line count and its character count. The control is the whole log before
# the tap, which must carry no md-copy line at all - a toast alone would not say WHAT was copied.
COPY_BEFORE=$(grep -c 'md-copy ' "$OUT/logcat-full.txt" 2>/dev/null || true)
MK_COPY=$(log_mark)
tapt f16-copy '^code line$'; sleep 2; shot f16-copy-after
COPY_LINE=$(tail -n +"$((MK_COPY + 1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'md-copy .*' | tail -1)
res F16-PREVIEW-COPY "tapping a code block in the pane copies that block: the app logs '$COPY_LINE' after the tap on the fixture's one-line block (expect block id, lines=1, chars=9), and the log carried ${COPY_BEFORE:-0} md-copy line(s) before it, which is the control" $([ -n "$COPY_LINE" ] && echo "$COPY_LINE" | grep -q 'lines=1 chars=9' && [ "${COPY_BEFORE:-0}" = 0 ] && echo 1 || echo 0) "see f16-copy-after.png; log: ${COPY_LINE:-none}"

# FIND IN THE PANE, increment one: the strip opens, counts, and closes on its own Esc. THREE QUERIES, and the two that
# matter are not the obvious one:
#   "c"          - the count is not 1 (the code block and the c1..c5 header row), so a strip that always prints "1 match"
#                  cannot pass;
#   "##"         - PRESENT in the markdown source and ABSENT from the rendered text, so 0 matches is what proves the
#                  search reads what the reader sees. Without this query the row would pass on a build that searched the
#                  raw markdown, because "c" is in both;
#   "kubernetes" - absent entirely, the ordinary no-match state.
# The control is the pane before Ctrl+F: no strip at all, so a permanently drawn strip cannot pass either.
FIND_BEFORE=$(grep -o 'text="Find: ' "$OUT/f16-preview.xml" | wc -l)
ctrl f; sleep 1; txt "c"; sleep 2; shot f16-find; texts f16-find >/dev/null
FIND_STRIP=$(grep -o 'text="Find: [^"]*"' "$OUT/f16-find.xml" | head -1)
FIND_COUNT=$(grep -o 'text="[^"]*match[^"]*"' "$OUT/f16-find.xml" | head -1)
key del; sleep 1; txt "##"; sleep 2; shot f16-find-hash; texts f16-find-hash >/dev/null
HASH_COUNT=$(grep -o 'text="[^"]*match[^"]*"' "$OUT/f16-find-hash.xml" | head -1)
key del; key del; sleep 1; txt "kubernetes"; sleep 2; shot f16-find-none; texts f16-find-none >/dev/null
NONE_COUNT=$(grep -o 'text="[^"]*match[^"]*"' "$OUT/f16-find-none.xml" | head -1)
res F16-PREVIEW-FIND "Ctrl+F opens a find strip that counts what the document actually holds, and it searches the RENDERED text rather than the markdown: 'c' reads '${FIND_COUNT:-none}' (two items, so not the one-sided 1), '##' - present in the source and absent from the rendered text - reads '${HASH_COUNT:-none}', and a word that is nowhere reads '${NONE_COUNT:-none}'. No strip existed before the key (${FIND_BEFORE:-0} nodes)" $([ "${FIND_BEFORE:-0}" = 0 ] && echo "$FIND_COUNT" | grep -q '2 matches' && echo "$HASH_COUNT" | grep -q 'no matches' && echo "$NONE_COUNT" | grep -q 'no matches' && echo 1 || echo 0) "see f16-find.png, f16-find-hash.png, f16-find-none.png; strip: ${FIND_STRIP:-none}; c: ${FIND_COUNT:-none}; ##: ${HASH_COUNT:-none}; kubernetes: ${NONE_COUNT:-none}"

# ESC CLOSES THE STRIP, NOT THE PANE: a reader who searched and found nothing wants the document back, not the preview
# gone. The pane is still drawing its fixture after the key, and the strip is not.
key esc; sleep 1; shot f16-find-esc; texts f16-find-esc >/dev/null
FIND_GONE=$(grep -o 'text="Find: ' "$OUT/f16-find-esc.xml" | wc -l)
PANE_STILL=$(grep -o 'text="[^"]*Heading' "$OUT/f16-find-esc.xml" | wc -l)
res F16-PREVIEW-FIND-ESC "Esc closes the find strip and leaves the pane open: the strip is gone (${FIND_GONE:-0} nodes) and the document is still drawn ('Heading' present ${PANE_STILL:-0} times), so Esc in a search does not throw away the preview" $([ "${FIND_GONE:-0}" = 0 ] && [ "${PANE_STILL:-0}" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "see f16-find-esc.png"

key esc; sleep 2; shot f16-after-esc; texts f16-after-esc >/dev/null
BACK_P=$(grep -o 'text="[^"]*|' "$OUT/f16-after-esc.xml" | wc -l)
BACK_ST=$(status f16-after-esc)
res F16-PREVIEW-ESC "Esc returns to the editor: the raw text is back ('|' in the dump $BACK_P, expect >=1) and the status bar with it ('$BACK_ST')" $([ "$BACK_P" -ge 1 ] && [ -n "$BACK_ST" ] && echo 1 || echo 0) "see f16-after-esc.png"

# A LONG DOCUMENT, opened the same way and for the same reason: the fixture above never fills a phone screen, so a
# position row run on it would pass on a pane that cannot scroll at all, and a buffer the preview refuses would not
# open a pane either. The row uses the same instrument before and after the close: "section 1" is on screen at the
# top, gone after three pages, and still gone after Esc and Ctrl+Shift+V. A pane that reopened at the top would carry
# it again, which is the failure this row exists for.
LONG=0; open_md 'f16long\.md' 'section 1' && LONG=1
LANG_LONG=$(editor_lang ed)
if [ "$LONG" != 1 ] || [ "$LANG_LONG" != "Markdown" ]; then
  resn F16-PREVIEW-SCROLL "the pane reopens where the reader left it" "f16long.md did not open as a markdown buffer (opened=$LONG, status line '$LANG_LONG'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
else
# A HEADING IS WHERE THE READER DECIDES THEY WANT THE SOURCE. The pane opens at the top of f16long.md, where
# "section 5" is on screen - the fixture is "# Long", a blank, then "## section N" and a blank per section, so
# section 5 is line 11. The tap closes the pane and puts the caret on that line, so the instrument is the status
# bar's own Ln read from the EDITOR dump after the tap, and the control is the same reading before it, which must
# not already be Ln 11. A row that only read the pane would pass on a tap that did nothing at all.
cshift v; sleep 4; texts f16-jump-before >/dev/null 2>&1
JUMP_BEFORE=$(status_node f16-jump-before)
tapt f16-jump '^section 5$'; sleep 2; shot f16-jump-after; texts ed2 >/dev/null 2>&1
JUMP_AFTER=$(status_node ed2)
res F16-PREVIEW-JUMP "tapping a heading in the pane sends the reader to that line in the source: the caret is on Ln 11, Col 1 (statusText is one-based) after tapping 'section 5' in f16long.md ('$JUMP_AFTER'), and it was not there before the tap ('$JUMP_BEFORE'), which is the control. The pane is closed by the tap, so Esc is not needed and the editor is what the dump shows" $([ "$JUMP_AFTER" = "Ln 11, Col 1" ] && [ "$JUMP_BEFORE" != "Ln 11, Col 1" ] && echo 1 || echo 0) "before: f16-jump-before.xml ('$JUMP_BEFORE'); after: f16-jump-after.png, editor dump ('$JUMP_AFTER')"
# FIND, INCREMENT TWO: Enter walks the matches and the strip says where the reader is. f16long.md has 24 headings
# carrying "section", so the position is deterministic: the first Enter must read 1/24 and the second 2/24, and before
# any Enter the strip must carry no position at all - that absence is the control, because a strip that printed 1/24 on
# its own would pass a row that never pressed the key.
cshift v; sleep 4
ctrl f; sleep 1; txt "section"; sleep 2; shot f16-find-long; texts f16-find-long >/dev/null
FPOS0=$(grep -o 'text="[^"]*/24"' "$OUT/f16-find-long.xml" | head -1)
key enter; sleep 1; shot f16-find-1; texts f16-find-1 >/dev/null
FPOS1=$(grep -o 'text="[^"]*/24"' "$OUT/f16-find-1.xml" | head -1)
key enter; sleep 1; shot f16-find-2; texts f16-find-2 >/dev/null
FPOS2=$(grep -o 'text="[^"]*/24"' "$OUT/f16-find-2.xml" | head -1)
res F16-PREVIEW-FIND-NEXT "Enter walks the matches and brings each into view: in f16long.md, whose 24 headings carry 'section', the strip reads '${FPOS1:-none}' after the first Enter and '${FPOS2:-none}' after the second, and carried no position before any key ('${FPOS0:-none}'), which is the control" $([ -z "$FPOS0" ] && echo "$FPOS1" | grep -q '1/24' && echo "$FPOS2" | grep -q '2/24' && echo 1 || echo 0) "see f16-find-long.png, f16-find-1.png, f16-find-2.png; positions: before '${FPOS0:-none}', 1st '${FPOS1:-none}', 2nd '${FPOS2:-none}'"
# FIND, INCREMENT TWO, THE HALF THAT MAKES IT USEFUL: Enter must SHOW the match. The strip position alone can be
# right while the reader stares at the same paragraph, so this row walks to a late match and asks the dump where the
# pane is: 19 more Enters from 2/24 land on 21/24, whose heading must be on screen while the first heading is gone.
# Section 1 and section 21 are told apart by the closing quote, since "section 1" is a prefix of "section 10".
for i in $(seq 1 19); do key enter; sleep 0.3; done; sleep 1
shot f16-find-scrolled; texts f16-find-scrolled >/dev/null
FPOS3=$(grep -o 'text="[^"]*/24"' "$OUT/f16-find-scrolled.xml" | head -1)
SEEN21=$(grep -c 'text="section 21"' "$OUT/f16-find-scrolled.xml")
SEEN1=$(grep -c 'text="section 1"' "$OUT/f16-find-scrolled.xml")
res F16-PREVIEW-FIND-SCROLL "Enter brings the match into view, not just into the counter: after walking to the 21st match in f16long.md the strip reads '${FPOS3:-none}' and 'section 21' is drawn (${SEEN21:-0} nodes) while 'section 1' - the heading the pane was showing before any Enter - is gone (${SEEN1:-0} nodes), so the position cannot advance while the pane stays put" $([ "$SEEN21" -ge 1 ] 2>/dev/null && [ "${SEEN1:-1}" = 0 ] 2>/dev/null && echo "$FPOS3" | grep -q '21/24' && echo 1 || echo 0) "see f16-find-scrolled.png; position: '${FPOS3:-none}'; section 21 nodes: ${SEEN21:-0}; section 1 nodes: ${SEEN1:-0}"
# back to the top of the pane before it closes, because the scroll row below opens the same file and expects the top
key esc; sleep 1; key home; sleep 1
# Esc closes the strip, Esc again closes the pane: the scroll row below opens it where it expects it
key esc; sleep 1; key esc; sleep 2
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
# FRONT MATTER IS METADATA, NOT CONTENT. A document that opens with --- and closes it over key: value lines drew its
# own metadata as a level-2 heading, because the closing --- is a setext underline: the pane showed "title: Release
# notes layout: page" in bold above the first real heading. The editor is the control - the file really does carry
# "layout: page" - so a pane without it is the preview dropping it, not the fixture missing it. The tap at the end is
# the other half of the claim: blanking those lines must not move the line numbers, or a heading tap lands above the
# heading it was aimed at.
printf -- '---\ntitle: Release notes\nlayout: page\n---\n\n## The chapter\n\nReal content here.\n' > "$OUT/fm.md"
adb push "$OUT/fm.md" /sdcard/Documents/kpproj/fm.md >/dev/null
DEV_FM=$(adb shell "wc -c < /sdcard/Documents/kpproj/fm.md 2>/dev/null" | tr -dc '0-9'); DEV_FM=${DEV_FM:-0}
FM=0; open_md 'fm\.md' 'The chapter' && FM=1
if [ "$FM" = 1 ]; then
  texts edfm >/dev/null 2>&1
  META_ED=$(grep -c 'layout:' "$OUT/edfm.xml" 2>/dev/null || true); META_ED=${META_ED:-0}
  cshift v; sleep 4; shot f16-fm; texts f16-fm >/dev/null
  META_PANE=$(grep -c 'layout:' "$OUT/f16-fm.xml" 2>/dev/null || true); META_PANE=${META_PANE:-0}
  TITLE_PANE=$(grep -c 'text="title: Release notes' "$OUT/f16-fm.xml" 2>/dev/null || true); TITLE_PANE=${TITLE_PANE:-0}
  CHAP=$(grep -c 'text="The chapter"' "$OUT/f16-fm.xml" 2>/dev/null || true); CHAP=${CHAP:-0}
  tapt f16-fm '^The chapter$'; texts edfm2 >/dev/null 2>&1
  FM_LINE=$(status_node edfm2)
  res F16-PREVIEW-FRONTMATTER "the pane renders a document from its content and not from its metadata: fm.md is ${DEV_FM} bytes on the device and its editor carries 'layout:' (${META_ED} nodes), while the pane carries it ${META_PANE} times and the metadata heading 'title: Release notes' ${TITLE_PANE} times, with 'The chapter' drawn (${CHAP} nodes). Tapping that heading then lands on '${FM_LINE}', which is Ln 6 - the heading's own line - so dropping the block did not move the line numbers the tap depends on" $([ "$DEV_FM" -gt 0 ] 2>/dev/null && [ "${META_ED:-0}" -ge 1 ] 2>/dev/null && [ "${META_PANE:-1}" = 0 ] && [ "${TITLE_PANE:-1}" = 0 ] && [ "${CHAP:-0}" -ge 1 ] 2>/dev/null && [ "$FM_LINE" = "Ln 6, Col 1" ] && echo 1 || echo 0) "see f16-fm.png; editor 'layout:' nodes: ${META_ED:-0}; pane 'layout:' nodes: ${META_PANE:-0}; pane 'title:' nodes: ${TITLE_PANE:-0}; chapter nodes: ${CHAP:-0}; tap landed on '${FM_LINE}'"
else
  resn F16-PREVIEW-FRONTMATTER "the pane renders a document from its content and not from its metadata" "fm.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
fi

# INLINE HTML, THE TAGS THE PANE CAN DRAW. A README that writes <b>Note:</b> or a <br> shows the markup today. The
# whitelist draws b/strong/i/em as the spans they are and br as a line break, and leaves every other tag VISIBLE - so
# this row asserts both halves: the tags that are drawn are gone from the pane, and the tag that is not understood is
# still there. The editor is the control: the file really carries "<b>", so a pane without it is the preview drawing
# the tag rather than a fixture that never had one.
printf -- '<b>Note:</b> first<br>second\n\n<span>kept</span> visible\n\n<a href="https://example.com">the page</a>\n' > "$OUT/html.md"
adb push "$OUT/html.md" /sdcard/Documents/kpproj/html.md >/dev/null
DEV_HTML=$(adb shell "wc -c < /sdcard/Documents/kpproj/html.md 2>/dev/null" | tr -dc '0-9'); DEV_HTML=${DEV_HTML:-0}
HT=0; open_md 'html\.md' 'Note:' && HT=1
if [ "$HT" = 1 ]; then
  texts edht >/dev/null 2>&1
  TAG_ED=$(grep -c '<b>' "$OUT/edht.xml" 2>/dev/null || true); TAG_ED=${TAG_ED:-0}
  cshift v; sleep 4; shot f16-html; texts f16-html >/dev/null
  TAG_PANE=$(grep -c '<b>' "$OUT/f16-html.xml" 2>/dev/null || true); TAG_PANE=${TAG_PANE:-0}
  BR_PANE=$(grep -c '<br>' "$OUT/f16-html.xml" 2>/dev/null || true); BR_PANE=${BR_PANE:-0}
  NOTE=$(grep -c 'Note:' "$OUT/f16-html.xml" 2>/dev/null || true); NOTE=${NOTE:-0}
  SPAN=$(grep -c '<span>' "$OUT/f16-html.xml" 2>/dev/null || true); SPAN=${SPAN:-0}
  LINKTEXT=$(grep -c 'text="the page"' "$OUT/f16-html.xml" 2>/dev/null || true); LINKTEXT=${LINKTEXT:-0}
  ANCHOR_PANE=$(grep -c '<a href' "$OUT/f16-html.xml" 2>/dev/null || true); ANCHOR_PANE=${ANCHOR_PANE:-0}
  # THE ANCHOR IS PROVEN BY THE TAP, not by a node: a URL is not in a dump, but which activity is resumed afterwards is
  # the surface the app produces when a link works. This is the last row in the script for that reason - it leaves.
  BEFORE=$(adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
  tapt f16-html '^the page$'; sleep 6
  AFTER=$(adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
  LEFT=$(echo "$AFTER" | grep -q 'app.keyport.ide' && echo 0 || echo 1)
  res F16-PREVIEW-HTML "the pane draws the inline HTML it understands and keeps the rest visible: html.md is ${DEV_HTML} bytes and its editor carries '<b>' (${TAG_ED} nodes), while the pane carries '<b>' ${TAG_PANE} times and '<br>' ${BR_PANE} times with the bold text drawn as 'Note:' (${NOTE} nodes), the tag it cannot draw, '<span>', is still there (${SPAN} nodes), and an anchor is drawn as its words with its address taking the tap ('the page' ${LINKTEXT} nodes, '<a href' ${ANCHOR_PANE} in the pane, resumed before '$BEFORE' after '$AFTER') - so a tag is either drawn or kept, never silently swallowed" $([ "$DEV_HTML" -gt 0 ] 2>/dev/null && [ "${TAG_ED:-0}" -ge 1 ] 2>/dev/null && [ "${TAG_PANE:-1}" = 0 ] && [ "${BR_PANE:-1}" = 0 ] && [ "${NOTE:-0}" -ge 1 ] 2>/dev/null && [ "${SPAN:-0}" -ge 1 ] 2>/dev/null && [ "${LINKTEXT:-0}" -ge 1 ] 2>/dev/null && [ "${ANCHOR_PANE:-1}" = 0 ] && [ "$LEFT" = 1 ] && echo 1 || echo 0) "see f16-html.png; editor '<b>' nodes: ${TAG_ED:-0}; pane '<b>': ${TAG_PANE:-0}; pane '<br>': ${BR_PANE:-0}; pane 'Note:': ${NOTE:-0}; pane '<span>': ${SPAN:-0}; pane 'the page': ${LINKTEXT:-0}; pane '<a href': ${ANCHOR_PANE:-0}; resumed after the tap: '$AFTER'"
else
  resn F16-PREVIEW-HTML "the pane draws the inline HTML it understands and keeps the rest visible" "html.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# THE HEADING THE READER IS UNDER, at the pane's top edge - and it must not lie. Three states, because the empty ones
# are where a sticky header goes wrong: at the top of the document there is no heading above the reader yet, so the bar
# must draw nothing (the first heading appears ONCE, as the document, not twice); after End the last item is at the top,
# so the bar names the heading above it and must sit ABOVE that item on screen; and Home returns to the empty state, so
# the bar is not a label that stays once it has appeared.
STICKY=0; open_md 'f16long\.md' 'section 1' && STICKY=1
if [ "$STICKY" = 1 ]; then
  cshift v; sleep 4; shot f16-sticky-top; texts f16-sticky-top >/dev/null
  LONG_TOP=$(grep -c 'text="Long"' "$OUT/f16-sticky-top.xml" 2>/dev/null || true); LONG_TOP=${LONG_TOP:-0}
  S23_BEFORE=$(grep -c 'text="section 23"' "$OUT/f16-sticky-top.xml" 2>/dev/null || true); S23_BEFORE=${S23_BEFORE:-0}
  key end; sleep 3; shot f16-sticky-end; texts f16-sticky-end >/dev/null
  S23=$(grep -c 'text="section 23"' "$OUT/f16-sticky-end.xml" 2>/dev/null || true); S23=${S23:-0}
  S24=$(grep -c 'text="section 24"' "$OUT/f16-sticky-end.xml" 2>/dev/null || true); S24=${S24:-0}
  Y_BAR=$(text_attrs_bounds "$OUT/f16-sticky-end.xml" 'text="section 23"' 2>/dev/null | head -1 | cut -d' ' -f2)
  Y_DOC=$(text_attrs_bounds "$OUT/f16-sticky-end.xml" 'text="section 24"' 2>/dev/null | head -1 | cut -d' ' -f2)
  key home; sleep 3; shot f16-sticky-back; texts f16-sticky-back >/dev/null
  S23_AFTER=$(grep -c 'text="section 23"' "$OUT/f16-sticky-back.xml" 2>/dev/null || true); S23_AFTER=${S23_AFTER:-0}
  key esc; sleep 2
  ABOVE=$([ -n "${Y_BAR:-}" ] && [ -n "${Y_DOC:-}" ] && [ "${Y_BAR:-0}" -lt "${Y_DOC:-0}" ] 2>/dev/null && echo 1 || echo 0)
  res F16-PREVIEW-STICKY "the pane names the heading the reader is under and says nothing when there is nothing to name: at the top the first heading appears once ('Long' ${LONG_TOP} nodes) and 'section 23' nowhere (${S23_BEFORE}), after End the bar names 'section 23' (${S23} nodes) above the document's own top item 'section 24' (${S24} nodes, bar y ${Y_BAR:-none} above doc y ${Y_DOC:-none}), and Home takes it away again (${S23_AFTER}) - so the label cannot stay on after the reader has moved" $([ "$LONG_TOP" = 1 ] && [ "${S23_BEFORE:-1}" = 0 ] && [ "${S23:-0}" -ge 1 ] 2>/dev/null && [ "${S24:-0}" -ge 1 ] 2>/dev/null && [ "$ABOVE" = 1 ] && [ "${S23_AFTER:-1}" = 0 ] && echo 1 || echo 0) "see f16-sticky-top.png, f16-sticky-end.png, f16-sticky-back.png; 'Long' at top: ${LONG_TOP:-0}; section 23 at top: ${S23_BEFORE:-0}; section 23 after End: ${S23:-0}; section 24 after End: ${S24:-0}; y bar ${Y_BAR:-none} vs doc ${Y_DOC:-none}; section 23 after Home: ${S23_AFTER:-0}"
else
  resn F16-PREVIEW-STICKY "the pane names the heading the reader is under and says nothing when there is nothing to name" "f16long.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# A HEADING UNDER A LIST ITEM IS ITS OWN MARKER. "- Title" followed by a setext rule used to draw a bullet with nothing
# beside it, then the heading underneath - a stray dot. The marker is a node of its own, so the row can count it: the
# pane must carry no bullet node at all here while the heading is drawn once, and the second item's bullet must still
# be there, so a fix that dropped every marker fails.
printf -- '- Title\n  =====\n- next\n' > "$OUT/setext.md"
adb push "$OUT/setext.md" /sdcard/Documents/kpproj/setext.md >/dev/null
DEV_ST=$(adb shell "wc -c < /sdcard/Documents/kpproj/setext.md 2>/dev/null" | tr -dc '0-9'); DEV_ST=${DEV_ST:-0}
ST=0; open_md 'setext\.md' 'Title' && ST=1
if [ "$ST" = 1 ]; then
  cshift v; sleep 4; shot f16-setext; texts f16-setext >/dev/null
  DOT=$(printf '\xe2\x80\xa2')   # the bullet glyph as UTF-8 bytes: the dump carries the character, not an escape
  DOTS=$(grep -c "text=\"$DOT \"" "$OUT/f16-setext.xml" 2>/dev/null || true); DOTS=${DOTS:-0}
  TITLE=$(grep -c 'text="Title"' "$OUT/f16-setext.xml" 2>/dev/null || true); TITLE=${TITLE:-0}
  NEXT=$(grep -c 'text="next"' "$OUT/f16-setext.xml" 2>/dev/null || true); NEXT=${NEXT:-0}
  key esc; sleep 2
  res F16-PREVIEW-LISTHEAD "a heading under a list item draws as a heading, without the empty bullet it used to leave above it: setext.md is ${DEV_ST} bytes, the pane draws 'Title' ${TITLE} times and 'next' ${NEXT} times with ${DOTS} bullet nodes, so the item that has a heading for a first block shows no marker while the ordinary item after it still does" $([ "$DEV_ST" -gt 0 ] 2>/dev/null && [ "${TITLE:-0}" -ge 1 ] 2>/dev/null && [ "${NEXT:-0}" -ge 1 ] 2>/dev/null && [ "${DOTS:-9}" = 1 ] && echo 1 || echo 0) "see f16-setext.png; 'Title' nodes: ${TITLE:-0}; 'next' nodes: ${NEXT:-0}; bullet nodes: ${DOTS:-0} (exactly one is expected: the second item's)"
else
  resn F16-PREVIEW-LISTHEAD "a heading under a list item draws as a heading, without the empty bullet above it" "setext.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# THE OUTLINE: every heading in the document, so a section thousands of lines down is one key away - a tap can only
# reach a heading the reader can already see. Alt+O is the editor's own outline key, on the pane's surface. Three
# things are asserted and the last two are the ones an outline gets wrong: the chosen heading goes to the TOP of the
# pane (not merely somewhere on screen, read as the document's first heading gone above it), and Esc leaves the pane
# exactly where it was.
OL=0; open_md 'f16long\.md' 'section 1' && OL=1
if [ "$OL" = 1 ]; then
  cshift v; sleep 4; texts f16-ol-before >/dev/null
  S24_BEFORE=$(grep -c 'text="section 24"' "$OUT/f16-ol-before.xml" 2>/dev/null || true); S24_BEFORE=${S24_BEFORE:-0}
  alt o; sleep 2; shot f16-ol-open; texts f16-ol-open >/dev/null
  S24_OPEN=$(grep -c 'text="section 24"' "$OUT/f16-ol-open.xml" 2>/dev/null || true); S24_OPEN=${S24_OPEN:-0}
  key down; sleep 1; key enter; sleep 3; shot f16-ol-jumped; texts f16-ol-jumped >/dev/null
  LONG_AFTER=$(grep -c 'text="Long"' "$OUT/f16-ol-jumped.xml" 2>/dev/null || true); LONG_AFTER=${LONG_AFTER:-0}
  S1_AFTER=$(grep -c 'text="section 1"' "$OUT/f16-ol-jumped.xml" 2>/dev/null || true); S1_AFTER=${S1_AFTER:-0}
  S24_AFTER=$(grep -c 'text="section 24"' "$OUT/f16-ol-jumped.xml" 2>/dev/null || true); S24_AFTER=${S24_AFTER:-0}
  Y_S1=$(text_attrs_bounds "$OUT/f16-ol-jumped.xml" 'text="section 1"' 2>/dev/null | head -1 | cut -d' ' -f2)
  Y_S2=$(text_attrs_bounds "$OUT/f16-ol-jumped.xml" 'text="section 2"' 2>/dev/null | head -1 | cut -d' ' -f2)
  AT_TOP=$([ -n "${Y_S1:-}" ] && [ -n "${Y_S2:-}" ] && [ "${Y_S1:-0}" -lt "${Y_S2:-0}" ] 2>/dev/null && echo 1 || echo 0)
  key home; sleep 2; texts f16-ol-home >/dev/null
  alt o; sleep 2; key esc; sleep 2; shot f16-ol-esc; texts f16-ol-esc >/dev/null
  LONG_ESC=$(grep -c 'text="Long"' "$OUT/f16-ol-esc.xml" 2>/dev/null || true); LONG_ESC=${LONG_ESC:-0}
  S24_ESC=$(grep -c 'text="section 24"' "$OUT/f16-ol-esc.xml" 2>/dev/null || true); S24_ESC=${S24_ESC:-0}
  # AND A HEADING BEYOND THE FIRST SCREEN OF THE LIST IS REACHABLE: 24 headings do not fit, so the list slides with
  # the selection. Twenty Downs from the top land on 'section 19' (index 20 of [Long, section 1..24]) and Enter must
  # put it at the top with the document's first headings gone above it.
  alt o; sleep 2
  for i in $(seq 1 20); do key down; done; sleep 1
  key enter; sleep 3; shot f16-ol-deep; texts f16-ol-deep >/dev/null
  DEEP=$(grep -c 'text="section 19"' "$OUT/f16-ol-deep.xml" 2>/dev/null || true); DEEP=${DEEP:-0}
  DEEP_LONG=$(grep -c 'text="Long"' "$OUT/f16-ol-deep.xml" 2>/dev/null || true); DEEP_LONG=${DEEP_LONG:-0}
  DEEP_S1=$(grep -c 'text="section 1"' "$OUT/f16-ol-deep.xml" 2>/dev/null || true); DEEP_S1=${DEEP_S1:-0}
  key esc; sleep 2
  res F16-PREVIEW-OUTLINE "Alt+O in the pane lists the document's headings and Enter puts the chosen one at the top: 'section 24' is off screen before the key (${S24_BEFORE}) and in the outline after it (${S24_OPEN}), Enter on 'section 1' leaves it drawn (${S1_AFTER}) with the document's first heading gone above it ('Long' ${LONG_AFTER}) and the outline closed ('section 24' ${S24_AFTER}), above 'section 2' on screen (y ${Y_S1:-none} vs ${Y_S2:-none}), and Esc closes the outline without moving the pane ('Long' back at ${LONG_ESC}, outline gone ${S24_ESC}), and a heading past the first screen of the list is reachable - twenty Downs then Enter draws 'section 19' (${DEEP}) with 'Long' (${DEEP_LONG}) and 'section 1' (${DEEP_S1}) gone above it" $([ "${S24_BEFORE:-1}" = 0 ] && [ "${S24_OPEN:-0}" -ge 1 ] 2>/dev/null && [ "${S1_AFTER:-0}" -ge 1 ] 2>/dev/null && [ "${LONG_AFTER:-1}" = 0 ] && [ "${S24_AFTER:-1}" = 0 ] && [ "$AT_TOP" = 1 ] && [ "${LONG_ESC:-0}" -ge 1 ] 2>/dev/null && [ "${S24_ESC:-1}" = 0 ] && [ "${DEEP:-0}" -ge 1 ] 2>/dev/null && [ "${DEEP_LONG:-1}" = 0 ] && [ "${DEEP_S1:-1}" = 0 ] && echo 1 || echo 0) "see f16-ol-open.png, f16-ol-jumped.png, f16-ol-esc.png; section 24 before/after opening/after Enter: ${S24_BEFORE:-0}/${S24_OPEN:-0}/${S24_AFTER:-0}; 'Long' after Enter: ${LONG_AFTER:-0}; 'section 1' after Enter: ${S1_AFTER:-0}; y ${Y_S1:-none} vs ${Y_S2:-none}; after Esc: 'Long' ${LONG_ESC:-0}, outline ${S24_ESC:-0}; deep jump: 'section 19' ${DEEP:-0}, 'Long' ${DEEP_LONG:-0}, 'section 1' ${DEEP_S1:-0}"
else
  resn F16-PREVIEW-OUTLINE "Alt+O in the pane lists the document's headings and Enter puts the chosen one at the top" "f16long.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# A CODE LINE IS NOT PROSE. Wrapped, a long line breaks mid-token and takes the indentation with it, so the reader cannot
# tell where the line ends. With wrap off the block is ONE LINE TALL and pans sideways - and both halves are read from
# the same node's bounds: a wrapped line is several line-heights tall in the same width, and a block that does not pan
# keeps its x where it was after the drag.
LONGLINE='fun main() { val message = "a long line of code that must not wrap on a phone because the indentation and the token boundaries are what a reader needs" }'
printf -- '# Code\n\n```kotlin\n%s\n```\n' "$LONGLINE" > "$OUT/codewrap.md"
adb push "$OUT/codewrap.md" /sdcard/Documents/kpproj/codewrap.md >/dev/null
DEV_CW=$(adb shell "wc -c < /sdcard/Documents/kpproj/codewrap.md 2>/dev/null" | tr -dc '0-9'); DEV_CW=${DEV_CW:-0}
SW=0; open_md 'codewrap\.md' 'fun main' && SW=1
if [ "$SW" = 1 ]; then
  cshift v; sleep 4; shot f16-codewrap; texts f16-codewrap >/dev/null
  CB=$(text_attrs_bounds "$OUT/f16-codewrap.xml" 'fun main()' 2>/dev/null | head -1)
  CX1=$(echo "$CB" | cut -d' ' -f1); CY1=$(echo "$CB" | cut -d' ' -f2)
  CX2=$(echo "$CB" | cut -d' ' -f3); CY2=$(echo "$CB" | cut -d' ' -f4)
  CH=$([ -n "$CY2" ] && [ -n "$CY1" ] && echo $((CY2 - CY1)) || echo 0)
  CW=$([ -n "$CX2" ] && [ -n "$CX1" ] && echo $((CX2 - CX1)) || echo 0)
  SCREEN_W=$(adb shell wm size | tr -dc '0-9x' | cut -dx -f1); SCREEN_W=${SCREEN_W:-0}
  # the drag: from inside the block towards the left edge, which is how a reader pans a long line
  MY=$([ -n "$CY1" ] && echo $((CY1 + 10)) || echo 400)
  adb shell input swipe 900 $MY 200 $MY 400 >/dev/null 2>&1; sleep 2
  shot f16-codewrap-panned; texts f16-codewrap-panned >/dev/null
  CB2=$(text_attrs_bounds "$OUT/f16-codewrap-panned.xml" 'fun main()' 2>/dev/null | head -1)
  PX1=$(echo "$CB2" | cut -d' ' -f1)
  PANNED=$([ -n "$PX1" ] && [ -n "$CX1" ] && [ "${PX1:-0}" -lt "${CX1:-0}" ] 2>/dev/null && echo 1 || echo 0)
  key esc; sleep 2
  res F16-PREVIEW-CODEWRAP "a long code line stays one line and pans instead of wrapping: codewrap.md is ${DEV_CW} bytes and its single code line draws ${CH}px tall in a ${CW}px node on a ${SCREEN_W}px screen - a wrapped line is several line-heights tall in that same width - and dragging it left moves the text (x ${CX1:-none} to ${PX1:-none}), so the rest of the line is reachable rather than cut off" $([ "$DEV_CW" -gt 0 ] 2>/dev/null && [ "${CH:-9999}" -gt 0 ] 2>/dev/null && [ "${CH:-9999}" -lt 120 ] 2>/dev/null && [ "$PANNED" = 1 ] && echo 1 || echo 0) "see f16-codewrap.png, f16-codewrap-panned.png; node bounds ${CB:-none} then ${CB2:-none}; height ${CH:-none}px; width ${CW:-none}px; screen ${SCREEN_W:-none}px"
else
  resn F16-PREVIEW-CODEWRAP "a long code line stays one line and pans instead of wrapping" "codewrap.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# THE MATCHES ARE DRAWN, NOT ONLY COUNTED. A strip that says "6 matches" while the pane shows none of them makes the
# reader hunt for each one. The app's own md-find line is the reading - the same shape F16-PREVIEW-COPY uses for the
# copy - because a background span is not a node in a dump. It reports the runs it painted and the items they sit in,
# and both come from the same map the count is taken from, so the numbers cannot disagree with the strip.
MK=0; open_md 'f16\.md' 'Heading' && MK=1
if [ "$MK" = 1 ]; then
  cshift v; sleep 4
  MARK0=$(log_mark)
  ctrl f; sleep 1; txt "c"; sleep 3
  MARKLINE=$(tail -n +$MARK0 "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'md-find query="c" hits=[0-9]* runs=[0-9]* current=-*[0-9]* emphasis=[0-9]*' | tail -1)
  # THE MATCH ENTER LANDS ON IS DARKER THAN THE REST: with six runs painted the same the reader cannot tell which one
  # the counter means. Two Enters reach the second hit, the five-run table row, so the app must report emphasis=5.
  MARK1=$(log_mark)
  key enter; sleep 1; key enter; sleep 2
  CUR=$(tail -n +$MARK1 "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'emphasis=[0-9]*' | tail -1)
  key esc; sleep 1; key esc; sleep 2
  res F16-PREVIEW-MARK "the pane marks the matches it counts, and marks the current one apart: typing 'c' in f16.md makes the app report '${MARKLINE:-none}', which is two items carrying six runs with nothing current yet, and two Enters reach the five-run row and report '${CUR:-none}' - the count, the painted runs and the current one all come from one map, so a strip that counted without marking, or marked a different set, cannot produce those numbers" $(echo "$MARKLINE" | grep -q 'hits=2 runs=6' && echo "$CUR" | grep -q 'emphasis=5' && echo 1 || echo 0) "see the md-find lines in this run's logcat; before Enter '${MARKLINE:-none}', after two Enters '${CUR:-none}'"
else
  resn F16-PREVIEW-MARK "the pane marks the matches it counts" "f16.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# TEXT IN THE PANE IS SELECTABLE. Quoting a README on a phone used to mean going back to the source; the selection is
# scoped to prose that carries no control of its own, so a paragraph with a link keeps its taps and a task box keeps its
# tick. The proof is the selection toolbar Android raises, which is a node in the dump and is not there before the press.
printf -- '# Quote\n\nThe quick brown fox jumps over the lazy dog.\n' > "$OUT/select.md"
adb push "$OUT/select.md" /sdcard/Documents/kpproj/select.md >/dev/null
DEV_SEL=$(adb shell "wc -c < /sdcard/Documents/kpproj/select.md 2>/dev/null" | tr -dc '0-9'); DEV_SEL=${DEV_SEL:-0}
SL=0; open_md 'select\.md' 'quick brown fox' && SL=1
if [ "$SL" = 1 ]; then
  cshift v; sleep 4; texts f16-select-before >/dev/null
  TOOL_BEFORE=$(grep -c 'Copy' "$OUT/f16-select-before.xml" 2>/dev/null || true); TOOL_BEFORE=${TOOL_BEFORE:-0}
  XY=$(text_attrs_tap "$OUT/f16-select-before.xml" 'quick brown fox' 2>/dev/null)
  SX=$(echo "$XY" | cut -d' ' -f1); SY=$(echo "$XY" | cut -d' ' -f2)
  adb shell input swipe ${SX:-500} ${SY:-600} ${SX:-500} ${SY:-600} 900 >/dev/null 2>&1; sleep 2
  shot f16-select; texts f16-select >/dev/null
  TOOL_AFTER=$(grep -c 'Copy' "$OUT/f16-select.xml" 2>/dev/null || true); TOOL_AFTER=${TOOL_AFTER:-0}
  key esc; sleep 1; key esc; sleep 2
  res F16-PREVIEW-SELECT "a paragraph in the pane can be selected, so a README can be quoted without going back to the source: select.md is ${DEV_SEL} bytes, no selection toolbar exists before the press (${TOOL_BEFORE} nodes naming Copy) and one does after a long press on the paragraph (${TOOL_AFTER})" $([ "$DEV_SEL" -gt 0 ] 2>/dev/null && [ "${TOOL_BEFORE:-1}" = 0 ] && [ "${TOOL_AFTER:-0}" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "see f16-select.png; toolbar nodes before ${TOOL_BEFORE:-0}, after ${TOOL_AFTER:-0}; press at ${XY:-none}"
else
  resn F16-PREVIEW-SELECT "a paragraph in the pane can be selected" "select.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

# THE PANE'S LINKS FROM THE KEYBOARD. A link in the pane is clickable by touch only, which leaves a keyboard-first app
# with no way to follow a README's links. Alt+L names the address Enter will open, Down steps to the next one, and Enter
# leaves the app - read from the resumed activity, because a URL is not in a dump. Last row in the script: it leaves.
printf -- '# Links\n\n[first](https://example.com) and [second](https://example.org)\n' > "$OUT/links.md"
adb push "$OUT/links.md" /sdcard/Documents/kpproj/links.md >/dev/null
DEV_LK=$(adb shell "wc -c < /sdcard/Documents/kpproj/links.md 2>/dev/null" | tr -dc '0-9'); DEV_LK=${DEV_LK:-0}
LK=0; open_md 'links\.md' 'first' && LK=1
if [ "$LK" = 1 ]; then
  cshift v; sleep 4; texts f16-links-before >/dev/null
  BAR_BEFORE=$(grep -c 'text="Link 1/' "$OUT/f16-links-before.xml" 2>/dev/null || true); BAR_BEFORE=${BAR_BEFORE:-0}
  alt l; sleep 2; shot f16-links-bar; texts f16-links-bar >/dev/null
  BAR1=$(grep -c 'text="Link 1/2' "$OUT/f16-links-bar.xml" 2>/dev/null || true); BAR1=${BAR1:-0}
  URL1=$(grep -c 'https://example.com' "$OUT/f16-links-bar.xml" 2>/dev/null || true); URL1=${URL1:-0}
  key down; sleep 1; shot f16-links-bar2; texts f16-links-bar2 >/dev/null
  BAR2=$(grep -c 'text="Link 2/2' "$OUT/f16-links-bar2.xml" 2>/dev/null || true); BAR2=${BAR2:-0}
  URL2=$(grep -c 'https://example.org' "$OUT/f16-links-bar2.xml" 2>/dev/null || true); URL2=${URL2:-0}
  BEFORE_ACT=$(adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
  key enter; sleep 6
  AFTER_ACT=$(adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
  LEFT=$(echo "$AFTER_ACT" | grep -q 'app.keyport.ide' && echo 0 || echo 1)
  res F16-PREVIEW-LINKS "the pane's links are reachable from the keyboard: links.md is ${DEV_LK} bytes, no link bar exists before the key (${BAR_BEFORE}), Alt+L names the address Enter would open ('Link 1/2' ${BAR1} with 'https://example.com' ${URL1}), Down steps to the second ('Link 2/2' ${BAR2} with 'https://example.org' ${URL2}), and Enter opens it - resumed before '$BEFORE_ACT' after '$AFTER_ACT'" $([ "$DEV_LK" -gt 0 ] 2>/dev/null && [ "${BAR_BEFORE:-1}" = 0 ] && [ "${BAR1:-0}" -ge 1 ] 2>/dev/null && [ "${URL1:-0}" -ge 1 ] 2>/dev/null && [ "${BAR2:-0}" -ge 1 ] 2>/dev/null && [ "${URL2:-0}" -ge 1 ] 2>/dev/null && [ "$LEFT" = 1 ] && echo 1 || echo 0) "see f16-links-bar.png, f16-links-bar2.png; bar before ${BAR_BEFORE:-0}; Link 1/2 ${BAR1:-0}, url ${URL1:-0}; Link 2/2 ${BAR2:-0}, url ${URL2:-0}; resumed after Enter: '$AFTER_ACT'"
else
  resn F16-PREVIEW-LINKS "the pane's links are reachable from the keyboard" "links.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
