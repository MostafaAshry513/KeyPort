#!/usr/bin/env bash
# KeyPort completion-popup contrast frames: one popup frame per theme (selected + unselected rows) for QA
# to judge the selected-row contrast (kp-popup-contrast). Usage: popup_themes.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/logcount.inc.sh"   # logmark(): a mark, so a phase cannot read an earlier phase's line
. "$(dirname "$0")/lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/count.inc.sh"   # a read that failed is not a 0: dev_count/xml_count leave the variable empty and name the file
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
. "$(cd "$(dirname "$0")" && pwd)/lib/popup_items.inc.sh"   # popup_items_probe(): the popup this script's one committing row stands on
. "$(dirname "$0")/lib/focus_gate.inc.sh"   # focus_gate(): did each chord key reach a focused editor, and which cause when one did not
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
# NO-SIGNAL: the row could not read its subject - the saved file never came back - so it measured nothing. Never a PASS.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
# MANUAL HERE IS resn's DEFAULT RESULT AND NOT A HUMAN-JUDGEMENT VERDICT: the abstention is the "NO-SIGNAL:" prefix on the
# evidence, and aggregate_counts.py counts the row from that prefix (:108) and never rolls MANUAL or NO-SIGNAL up to PASS
# (:163), so the rollup is right whichever word the Result column carries. QA_MATRIX's MANUAL is the other meaning - a row
# a person judges from a screenshot. The evidence prefix is what decides; the Result column is not the abstention.
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE, and this script's own writer is where that is decided for its rows:
  # row_cells' res applies the rule, but resn here is a local copy and until now it never called it. The row's reason is
  # kept and the names it could not stand on are added to it, so the cell says which file and why the verdict changed.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  dump_to "$1" || return 1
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
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; dismiss_anr anr0; adb shell input keyevent 3; sleep 2

# helpers
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  dismiss_anr anrw 4; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"; skipaf
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# merged_flip_rows: the FLIP-ONLY sign-off set (QA 2026-12-03; trimmed to the unique rows 2026-12-04).
# The completion rows this script used to repeat - MID, EOF, NEG, FLIP-KEYS, TAB-LIVE, FLIP-ONE, FLUSH,
# EOF-LAND, EOF-LAND-VIS, IME-FILE - run in completion_ime_rows.sh and are not duplicated here. What stays
# is the coverage that exists ONLY in the flipped-popup context, on the head with kp-completion-accept merged:
#   the three accept guards through the flipped popup (ESC-FLIP, TAB-FLIP, PY-OK-FLIP), the IME-down side
#   placement (SIDE-BELOW, SIDE-RIGHT), rotation (ROTATE-POPUP, ROTATE-POPUP-RETRIGGER), the sticky-scroll floors
#   (STICKY-ROWS, STICKY-ROWS-TALL) and ESC-TAP.
# Requires the accept-merge build: Esc/Tab verdicts are only meaningful with the guard in.
# Every row runs with the popup FLIPPED (EOF, soft keyboard up). Verdicts come from committed text and the
# saved file; frames are the visual proof for QA.
#
# THE COUNT HERE IS THE EMISSIONS, AND IT IS WRITTEN FROM THEM. Eleven ids over sixteen row lines - a judged row
# and its NO-SIGNAL twin are two lines and one id: ESC-FLIP 127, TAB-FLIP 137, POPUP-ITEMS-FLIP 160+162,
# PY-OK-FLIP 172+174+176, SIDE-BELOW 202, SIDE-RIGHT 222, STICKY-ROWS 339, STICKY-ROWS-TALL 403+405,
# ROTATE-POPUP 410+415, ROTATE-POPUP-RETRIGGER 496, ESC-TAP 504. Until 2026-12-25 this paragraph carried a
# remembered total that was two ids short, and a classification was taken from that sentence rather than from the
# file: it produced five ids that were said to be missing and sent a reader hunting for two rows that were here
# the whole time. A count of a file's own rows is a claim about that file, so it is written by reading the file,
# and whoever changes a row changes this line in the same commit.
#
# WHY THE ROTATION ROWS LOOK ABSENT TO A GREP. Both ROTATE-POPUP lines sit under `if [ "${RP_UP:-0}" = 1 ]` at
# 409. RP_UP is 1 only when the last popup event before the rotation was a show, update or pos line (269), so a
# run whose popup had already gone takes the 415 branch and writes its NO-SIGNAL twin instead. A run that
# reports no ROTATE-POPUP judgement has reported that its subject disappeared - a fact about the run, not an
# absent row - and the two lines at 410 and 415 are the pair that says so.
# THE FIXTURE IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING sp.py IS ABOVE THE FOLD: on 2026-12-25 the
# tree's own dump stopped before the file the rows needed while it was on the device the whole time. The miss travels
# in MFWHY, the sentence the rows before the first navigation already write as their abstention.
TPWHY=""; tree_pick sp.py 8 || TPWHY="the tree tap never reached sp.py: $TREE_WHY; "
sleep 4
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; }
port() { adb shell settings put system user_rotation 0; sleep 3; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
# THE WARMUP TAP IS DERIVED FROM THE EDITOR'S OWN RECTANGLE, NOT A LITERAL. 400,600 was a fixed point with nothing behind
# it: on 32402453 the app logged file.open name=pct.md seven seconds before a chord row typed into it and reported that the
# editor had refused the keys, so three rows measured a document that was never this script's fixture. WHICH ACTION OPENED
# pct.md IS NOT ESTABLISHED, and this comment does not claim one: the box's own dump puts 400,600 outside the pct.md row it
# quoted ([237,551][352,599]), so either the tree moved between the dump and the tap or the tap hit another row. The patch
# does not need to know. A point that is not derived from the editor's own bounds can land in the tree, a popup or the
# palette, and the answer is to stop guessing - the same fault as the terminal taps in gap_rows.sh
# (todo-01MAMYTVMW6YSM8Q89JE0ZG4DW), where a literal 1200,700 is off-screen on a 1080-wide display.
edmid() { # dump name -> "x y w h" for the middle of the editor node; rc 2 when the node is too small, 1 when there is none
  texts "$1" >/dev/null 2>&1
  python3 - "$OUT/$1.xml" <<'PYR'
import sys, re
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    raise SystemExit(1)
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    if 'CodeEditor' not in n:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        raise SystemExit(1)
    x0, y0, x1, y1 = map(int, b.groups())
    w, h = x1 - x0, y1 - y0
    if w < 200 or h < 200:   # a clipped or one-pixel node is not a place to tap
        raise SystemExit(2)
    print(x0 + w // 2, y0 + h // 2, w, h)
    raise SystemExit(0)
raise SystemExit(1)
PYR
}
tapup() { # taps the middle of the editor's own rectangle; TAPUP_OK=1 only when that rectangle was there and usable
  local pt rc
  TAPUP_OK=0; TAPUP_WHY=""; TAPUP_AT=""
  pt=$(edmid tup); rc=$?
  case "$rc" in
    0) ;;
    2) TAPUP_WHY="the editor node in tup.xml is smaller than 200x200 px, so it is a clipped or partial node and not a place to tap"; return 1 ;;
    *) TAPUP_WHY="no CodeEditor node was in the dump (tup.xml), so there is no rectangle to tap in the middle of"; return 1 ;;
  esac
  set -- $pt
  adb shell input tap "$1" "$2" >/dev/null 2>&1; sleep 2
  TAPUP_OK=1; TAPUP_AT="$1,$2 (editor ${3}x${4} at $(($1 - ${3} / 2)),$(($2 - ${4} / 2)))"
  return 0
}
adot()  { adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }   # "A." (capital: class A is defined)
# THE TRIGGER IS READ BACK FROM THE EDITOR, NOT ASSUMED. adot sends Shift+A then period, and a keystroke dropped on a busy
# frame leaves a buffer the row then judges as if a dot had been typed - every row here is about what a dot offers. trig
# takes a dump after the keystrokes and answers whether the characters are on the screen; a row that cannot see them
# abstains instead of judging a key against a document that never received one.
# THE TRIGGER IS TYPED AT EOF, SO "ENDS WITH" IS THE CLAIM THE ROW IS MAKING - and the editor's text is ONE attribute.
# sora-editor's view puts the whole buffer into its node's text (sora-editor/src/main/java/io/github/rosemoe/sora/widget/
# CodeEditor.java:4716-4721, info.setText(getText().toStringBuilder())), and the app labels the view "Code editor"
# (MainActivity.kt:1176, :2270). The reader here used to be `grep "text=\"$2"`, which is anchored at the START of that
# attribute: it could only ever match a document whose FIRST characters are the trigger. These rows do Ctrl+End, Enter,
# then A., so the trigger sits at the END of a buffer that has content above it, and the check abstained on every run -
# naming a fact that was not true. Three rows asked that way (ACCEPT-ESC-FLIP, ACCEPT-TAB-FLIP, ACCEPT-POPUP-ITEMS-FLIP),
# and none of them has ever measured the popup they exist for. The walk below is the one arabic_ime_rows.sh:59 already
# uses to read the editor's own text; the claim is the suffix, because the suffix is where the keystrokes put it.
trig() { # dump name, the text the trigger must have left at the END of the buffer (an ERE)
  texts "$1" >/dev/null 2>&1 || return 1
  python3 - "$OUT/$1.xml" "$2" <<'PYT'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    if 'CodeEditor' not in n:
        continue
    t = re.search(' text="([^"]*)"', n)
    buf = html.unescape(t.group(1)) if t else ''
    # A DUMP WITH NO EDITOR NODE IS NOT AN EMPTY BUFFER: it is a screen this row cannot ask, so it abstains.
    if not t:
        raise SystemExit(1)
    raise SystemExit(0 if re.search(sys.argv[2] + r'\Z', buf.rstrip('\n')) else 1)
raise SystemExit(1)   # no CodeEditor node on this screen
PYT
}

# THE STATE THE FEATURE TEXT USED TO CLAIM WITHOUT READING. Every accept row below opens with "IME up, EOF, A.", and until
# 2026-12-26 none of the four read any of it: imeup() is defined above and its first call was at the IME-down phase after
# all four, and this script never asked the app's own dpad-key line whether the chord reached a focused editor. So a
# trigger that never reached the buffer read the same whether the soft keyboard was down, the editor was unfocused, or a
# popup left by the row above swallowed the keystroke - three different facts about the run, written as one sentence about
# the product. These three readers say which one it was, and the cells quote them instead of claiming them.
mfp_ime()   { imeup && echo up || echo down; }
mfp_last_popup() { grep -o -E 'popup-(show|update|pos|hide|dismiss)' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
mfp_popup() { # showing | closed | unknown, decided by the LAST popup event the app wrote before this point
  case "$(mfp_last_popup)" in
    popup-show|popup-update|popup-pos) echo showing ;;
    popup-hide|popup-dismiss)         echo closed ;;
    *)                                echo unknown ;;
  esac
}

# THE APP'S OWN STATEMENT AT THE KEYSTROKE, INSTEAD OF AN INFERENCE FROM EVENT HISTORY. mfp_popup() decides "showing" from
# the last popup event the app wrote, which is a reading of history and not of the moment: a popup-pos followed by a hide
# 100 ms later reads as showing, and a popup that was never up reads the same as one dismissed before the key. On
# 2026-12-28 this script red'd on 7a4cea6d and 948d3cd9 and was green on 52c3566e, and without the state at the keystroke
# neither a red nor a green says whether there was a popup to commit at all. KpCompletionWindow.kt:122 writes one line per
# key the window sees, with showing= and inProgress= for that key, so the state is quoted rather than deduced - and its
# absence is the one fact that decides NO-SIGNAL, because a window that was never up writes no line.
mfp_ck() { grep -o 'commit-key .*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
mfp_ck_field() { printf '%s' "$1" | grep -o "$2=[a-z0-9-]*" | head -1 | cut -d= -f2; }
# READ BEFORE THE CHORD, ASKED AFTER IT. The IME and any popup already up are facts about the moment the keys are sent, so
# they are read first; the dispatch lines only exist once the keys have gone, so the gate runs after. mfp_why() turns the
# pair into the one sentence the cell carries, and it never decides anything on its own: a row that failed its trigger
# quotes this as the reason, a row that passed quotes it as the state it passed in.
# THE FOURTH READING, AND THE ONE THAT MATTERS MOST: WHICH DOCUMENT IS IN FRONT. Three of these four rows typed their chord
# into pct.md - a markdown file the blind tap at 400,600 had opened seven seconds earlier - and each reported "the trigger
# never reached the buffer" as though the editor had refused the keys. The active document is read from the app's own
# file.open line (MainActivity.kt:7362) and cross-checked against the status line's grammar, before every chord, and the
# row abstains by name when it is not sp.py in Python instead of typing into another buffer.
mfp_doc() { # sets MFP_DOC, MFP_GRAM, MFP_DOC_OK and MFP_DOC_WHY
  MFP_DOC=$(sed -n 's/.*file\.open name=\([^ ]*\).*/\1/p' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  MFP_GRAM=""
  texts mfpdoc >/dev/null 2>&1
  grep -q 'text="Python' "$OUT/mfpdoc.xml" 2>/dev/null && MFP_GRAM=Python
  if [ "$MFP_DOC" = "sp.py" ] && [ "$MFP_GRAM" = Python ]; then
    MFP_DOC_OK=1
    MFP_DOC_WHY="the document in front is sp.py in Python (the app's last file.open line names $MFP_DOC, and the status line names Python)"
  else
    MFP_DOC_OK=0
    MFP_DOC_WHY="THE DOCUMENT IN FRONT WAS NOT sp.py: the app's last file.open line names '${MFP_DOC:-nothing in this window}' and the status line $( [ "$MFP_GRAM" = Python ] && echo 'names Python' || echo 'does not name Python' ) (mfpdoc.xml), so a chord sent here lands in another buffer and says nothing about this script's fixture; no key was sent"
  fi
}
mfp_pre()  { MFP_IME=$(mfp_ime); MFP_POP=$(mfp_popup); }
mfp_post() { # $@ = the key codes the chord sent
  MFP_GATE_OK=1; focus_gate "$(cat "$OUT/logcat-full.txt" 2>/dev/null)" "$@" || MFP_GATE_OK=0
  MFP_LINES=$(printf '%s' "$FOCUS_GATE_LINES" | tr '\n' '|')
  MFP_CK=$(mfp_ck)
}
# THE COMMIT-KEY SENTENCE, in every cell that quotes the state, so a reader sees the app's own words rather than a summary.
mfp_ck_sentence() {
  if [ -n "${MFP_CK:-}" ]; then
    printf "; the app's own commit-key line at that keystroke: '%s' (showing=%s inProgress=%s)" "$MFP_CK" "$(mfp_ck_field "$MFP_CK" showing)" "$(mfp_ck_field "$MFP_CK" inProgress)"
  else
    printf "; NO commit-key line was written for this keystroke, so the popup state at the key is not recorded on this build"
  fi
}
mfp_why() {
  if [ "${MFP_GATE_OK:-1}" = 1 ]; then
    printf 'the IME was %s and a popup was %s when the chord was sent, and each of its keys reached a focused editor (%s)%s' "${MFP_IME:-unread}" "${MFP_POP:-unread}" "${MFP_LINES:-no dispatch line read}" "$(mfp_ck_sentence)"
  else
    printf 'the IME was %s and a popup was %s when the chord was sent, and %s (dispatch lines: %s)%s' "${MFP_IME:-unread}" "${MFP_POP:-unread}" "${FOCUS_GATE_CAUSE:-the focus gate failed}" "${MFP_LINES:-none}" "$(mfp_ck_sentence)"
  fi
}

# warmup: the completion rows that used to run first live in completion_ime_rows.sh. Tap into the editor so
# focus and caret are set (the first keystroke after opening a file can be dropped) and the IME is up: every
# row below is a FLIPPED-popup row and only flips with the soft keyboard showing.
TAPWHY=""; tapup || TAPWHY="the warmup tap could not be placed, so nothing below it has an editor to type into: $TAPUP_WHY; "
sleep 1
# THE FIXTURE IS PROVED BEFORE THE TWO ROWS THAT ASSUME IT. ACCEPT-ESC-FLIP and ACCEPT-TAB-FLIP take the editor for
# granted and read a popup out of it; with no project open or the wrong tab in front they red on a screen that was never
# sp.py. sp.py is Python, so the status line naming Python is the proof, and a tree row cannot produce it.
# THE BOUNDARY IS DELIBERATE: this abstains for the rows that run BEFORE the first navigation, and no others. From
# ACCEPT-PY-OK-FLIP on, each row navigates the popup itself and already carries its own NO-SIGNAL for a device count it
# could not read, so a blanket abstain here would hide a real popup defect behind a harness fact.
texts mf-open >/dev/null 2>&1
MFWHY=""
grep -q 'text="Python' "$OUT/mf-open.xml" 2>/dev/null || MFWHY="sp.py is not the open document: the status line names no Python grammar (mf-open.xml), so the two rows below would have read a popup out of a blank or previous document. This is a harness fact, not a product finding"
# A PYTHON GRAMMAR IS NOT THE BOUND FILE. Any python buffer answers the check above, and this script's subject is a dot in
# the sp.py it pushed: a stray python tab in front would satisfy the grammar and answer a question about a document that
# does not hold this script's fixture. The tab or tree row naming sp.py is the other half.
[ -n "$MFWHY" ] || grep -q 'text="sp\.py"' "$OUT/mf-open.xml" 2>/dev/null || MFWHY="the status line names Python, but no tab or tree node on this screen names sp.py (mf-open.xml): the document in front cannot be shown to be the .py fixture this script pushes, so a dot typed here is a dot in some other buffer"
MFWHY="$TAPWHY$TPWHY$MFWHY"
# ACCEPT-ESC-FLIP: the Esc accept-guard through the FLIPPED popup (EOF, with the IME and any open popup READ before
# the chord and quoted in the cell, not assumed): Esc closes the popup,
# the A. line is untouched, caret unchanged (Col 3); Enter after is a plain newline.
# THE STATE AT THE KEYSTROKE DECIDES WHETHER THIS ROW HAS A SUBJECT. Both flip rows need a popup that was UP when Esc or
# Tab arrived; the app's own line says whether it was. Absent means no window saw the key at all, and showing=false means
# there was nothing to commit - either way the row measured a screen without the thing it names, which is NO-SIGNAL.
ck_gate() { # $1 = the row's own description of what it needs
  CK1=""
  if [ -z "${MFP_CK:-}" ]; then
    CK1="the app wrote no commit-key line for this keystroke, so the popup state at the key is not recorded and this row cannot tell a commit from a key that landed on nothing - $1. $(mfp_why); "
  elif [ "$(mfp_ck_field "$MFP_CK" showing)" != true ]; then
    CK1="the app's own commit-key line says the popup was not showing when the key arrived, so there was nothing for this row's guard to reject - $1. $(mfp_why); "
  fi
}
mfp_doc; DOC1=""; [ "$MFP_DOC_OK" = 1 ] || DOC1="$MFP_DOC_WHY; "
if [ -z "$DOC1" ]; then
mfp_pre
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot escflip-before; LB=$(stlnr efb)
mfp_post 29 56
ck_gate "ACCEPT-ESC-FLIP needs the flipped popup to be up when Esc arrives"
TRIG1=""; trig escflip-before 'A\.' || TRIG1="the trigger never reached the buffer: the editor's own node text does not end with 'A.' after Shift+A and the period, and a screen with no editor node on it is not an empty buffer (escflip-before.xml) - $(mfp_why), so this row would have judged a key against a document that never received one; "
adb shell input keyevent 111; sleep 1; shot escflip-mid; SM=$(status efm)
adb shell input keyevent 66; sleep 1.2; shot escflip-after; LA=$(status efa)
fi
if [ -n "$MFWHY" ] || [ -n "$TRIG1" ] || [ -n "$DOC1" ] || [ -n "$CK1" ]; then
  precondition_row "ACCEPT-ESC-FLIP" "ACCEPT-ESC-FLIP: the popup behaviour this row names" "$MFWHY$DOC1$TRIG1$CK1"
else
res ACCEPT-ESC-FLIP "EOF, A. -> FLIPPED popup (escflip-before.png) -> Esc: popup closed, A. line untouched, caret unchanged (status '$SM', expect Ln $LB, Col 3) -> Enter: plain newline (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$SM" | grep -q "Ln $LB, Col 3" && echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see escflip-before.png escflip-mid.png escflip-after.png; the chord's own state: $(mfp_why)"
fi

# ACCEPT-TAB-FLIP: the Tab accept-guard through the FLIPPED popup: A.zz (no member matches) -> Tab must NOT
# commit a stale/mismatched item; it inserts indent. A.zz = 4 chars, caret Col 5 before Tab.
mfp_doc; DOC2=""; [ "$MFP_DOC_OK" = 1 ] || DOC2="$MFP_DOC_WHY; "
if [ -z "$DOC2" ]; then
mfp_pre
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; key z; key z; sleep 3; shot tabflip-before; LB=$(stlnr tfb)
mfp_post 29 56 54
ck_gate "ACCEPT-TAB-FLIP needs a popup that was up when Tab arrives, or its guard rejects nothing"
TRIG2=""; trig tabflip-before 'A\.zz' || TRIG2="the trigger never reached the buffer: the editor's own node text does not end with 'A.zz' after the keystrokes (tabflip-before.xml) - $(mfp_why), so the Tab this row sends would land on a document with no prefix to reject; "
adb shell input keyevent 61; sleep 1.2; shot tabflip-after; LA=$(status tfa)
fi
if [ -n "$MFWHY" ] || [ -n "$TRIG2" ] || [ -n "$DOC2" ] || [ -n "$CK1" ]; then
  precondition_row "ACCEPT-TAB-FLIP" "ACCEPT-TAB-FLIP: the popup behaviour this row names" "$MFWHY$DOC2$TRIG2$CK1"
else
res ACCEPT-TAB-FLIP "EOF, A.zz -> popup empty/stale (tabflip-before.png) -> Tab: inserts indent, commits nothing (status '$LA', expect Ln $LB, Col 6-12), the A.zz line keeps its zz" $(echo "$LA" | grep -qE "Ln $LB, Col ([6-9]|1[0-2])" && echo 1 || echo 0) "see tabflip-before.png tabflip-after.png; the chord's own state: $(mfp_why)"
fi

# ACCEPT-PY-OK-FLIP: the Enter-guard positive control through the FLIPPED popup: a fresh matching flipped
# popup must still commit on Enter. Saved-file count: this is the only row in this script that commits a
# member (the earlier committing rows live in completion_ime_rows.sh), so sp.py must hold exactly 1.
#
# WHAT A COMMITTED MEMBER LOOKS LIKE, AND WHY EVERY COUNT NOW COMES FROM dev_count. A callable is committed WITH ITS
# BRACKETS and the caret between them (PythonCompletionStyle: "function"/"method" -> "$name()", caretFromEnd 1), so
# the line a commit writes is "A.mro()" and the caret sits at Col 7 - not "A.mro" and Col 6.
# THE COUNTERS THAT READ THIS FILE USED TO BE `adb shell grep -c '<pattern>'`, AND THE ONES WITH BRACKETS IN THE PATTERN
# NEVER RAN. The local shell strips the single quotes before adb joins its argv, so the device shell received
# `grep -c ^A\.mro()$ /sdcard/...` and died on the bracket - "Syntax error: ( unexpected" - with the error going to the
# 2>/dev/null beside it. The comment that stood here argued the brackets were literal in BRE and that escaping them would
# count "A.mro" again: true about BRE, and beside the point, because grep was never started. On 2026-12-26 this row read
# "mro=" before and "mro=0" after, beside a buffer that held A.mro() lines, while ACCEPT-PY-OK-FLIP in the same run read
# 1 through dev_count. All four counts below go through dev_count now: it pulls the file with `adb exec-out cat` and
# counts it on the host in ERE, and it leaves the variable EMPTY with a reason when the read fails - a zero and a read
# that never happened are not the same fact, which is the whole of this row's repair.
# ---- ACCEPT-POPUP-ITEMS-FLIP: the popup ACCEPT-PY-OK-FLIP below stands on ----
# This script has one row that commits a member, and a key landing on no popup leaves the caret exactly where an Enter that
# committed nothing leaves it. So the popup is established first, from the app's own lines, by the same probe the other
# script uses (lib/popup_items.inc.sh: provider published members AND a window reporting showing=true with h>0 AND
# items>=1), and the committing row reports NO-SIGNAL naming this one when it is not there. Its own id, not the other
# script's: a doc id names one script's row, so one row emitted from two scripts could only ever be half named.
# THE PROBE PRESSES NOTHING AND DISMISSES NOTHING: it reads the window the row's own keystrokes open, before the row's
# Enter, so the popup is still up when the commit below is pressed and no key is typed twice.
PIW0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
mfp_doc; DOC3=""; [ "$MFP_DOC_OK" = 1 ] || DOC3="$MFP_DOC_WHY; "
if [ -z "$DOC3" ]; then
mfp_pre
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot pyokflip-before; LB=$(stlnr pfb)
mfp_post 29 56
TRIG3=""; trig pyokflip-before 'A\.' || TRIG3="the trigger never reached the buffer: the editor's own node text does not end with 'A.' after Shift+A and the period, and a screen with no editor node on it is not an empty buffer (pyokflip-before.xml) - $(mfp_why); "
else
TRIG3=""
fi
POPUP_OK=0
if [ -z "$DOC3" ]; then
for i in $(seq 1 12); do
  popup_items_probe "$OUT/logcat-full.txt" "$PIW0" && { POPUP_OK=1; break; }
  sleep 0.5
done
fi
PIR=$(texts pip 2>/dev/null | grep -c -E '^(mro|one|two)$')
if [ "$POPUP_OK" = 1 ] && [ -z "$TRIG3" ] && [ -z "$DOC3" ]; then
  res ACCEPT-POPUP-ITEMS-FLIP "after A. is typed at EOF a completion popup with members is showing: items>0, a window reporting showing=true with h>0, and the provider's own published members, jedi>=1 - the verdict stands on the members, not on the window's own showing=true, because a dot that publishes the snippet pack draws items=12 with h>0 and showing=true and not one member (the dump is reported only - the popup is its own window, so 0 rows there is not evidence of absence)" 1 "$PI_EV; dump member rows=$PIR; pyokflip-before.png; the chord's own state: $(mfp_why)"
else
  resn ACCEPT-POPUP-ITEMS-FLIP "after A. is typed at EOF a completion popup with members is showing: items>0, a window reporting showing=true with h>0, and the provider's own published members (jedi>=1)" 0 "${DOC3}${TRIG3}no popup of MEMBERS was established in the window opened since A. was typed - $PI_EV; dump member rows=$PIR; pyokflip-before.png. ACCEPT-PY-OK-FLIP below reports NO-SIGNAL naming this row rather than judging a commit it could not see"
fi

adb shell input keyevent 66; sleep 1.2; shot pyokflip-after; LA=$(status pfa)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
PFNOSIG=""; dev_count PF1 '^A\.mro\(\)$' /sdcard/Documents/kpproj/sp.py || PFNOSIG="$COUNT_WHY"
dev_count PF2 '^A\.one\(\)$' /sdcard/Documents/kpproj/sp.py || PFNOSIG="${PFNOSIG:-$COUNT_WHY}"
dev_count PF3 '^A\.two\(\)$' /sdcard/Documents/kpproj/sp.py || PFNOSIG="${PFNOSIG:-$COUNT_WHY}"
PFN=$(( ${PF1:-0} + ${PF2:-0} + ${PF3:-0} ))
if [ "${POPUP_OK:-0}" != 1 ]; then
  resn ACCEPT-PY-OK-FLIP "EOF, A. -> fresh FLIPPED popup -> Enter: still commits the selected member" 0 "${DOC3}the popup was not established before this row ran (ACCEPT-POPUP-ITEMS-FLIP: $PI_EV), so the commit cannot be told from an Enter that landed on no popup; the status line read '$LA' (expect Ln $LB, Col 6)"
elif [ -n "$PFNOSIG" ]; then
  resn ACCEPT-PY-OK-FLIP "EOF, A. -> fresh FLIPPED popup -> Enter: still commits the selected member" 0 "$PFNOSIG; the status line read '$LA' (expect Ln $LB, Col 6), so this row measured the status line only; see pyokflip-before.png pyokflip-after.png"
else
res ACCEPT-PY-OK-FLIP "EOF, A. -> fresh FLIPPED popup (pyokflip-before.png) -> Enter: still commits the selected member (status '$LA', expect Ln $LB, Col 7 - A.mro() with the caret inside the brackets; saved-file mro()/one()/two() lines=$PFN, expect 1)" $(echo "$LA" | grep -q "Ln $LB, Col 7" && [ "$PFN" = 1 ] && echo 1 || echo 0) "see pyokflip-before.png pyokflip-after.png; the chord's own state: $(mfp_why)"
fi

# ACCEPT-SIDE-BELOW (real row, QA on run 47189600960): the BELOW-caret placement with the IME DOWN
# (dumpsys-verified, mInputShown=false) and the caret on a CLEAN line in the LOWEST VISIBLE rows (7 rows
# above EOF, ~119dp below the caret: no flip, the tall list must clamp). Expectation (QA): the list
# either flips above the caret or stays INSIDE the editor - bottom edge at or above the status line,
# never over the IME or the system bar, and the top never above the editor top. Frames judged.
adb shell input keyevent 111; sleep 1
adb shell input keycombination $CTRL 123; sleep 1; key enter; key enter
for i in 1 2 3 4 5 6; do txt "# pad"; key enter; done
for i in 1 2 3 4 5 6 7; do adb shell input keyevent 19; sleep 0.3; done   # caret up 7: clean empty line, 7 rows above EOF
imeup && adb shell input keyevent 4; sleep 2                              # IME down AFTER all navigation; press BACK only when the IME is up, else BACK exits the app (run 47196096497 home-screen cascade)
IMEP0=$(imeup && echo yes || echo no)
txt "os"; adb shell input keyevent 56; sleep 3                            # tall os. list; input text does not raise the IME
IMEP1=$(imeup && echo yes || echo no)
shot side-below-port; LBP=$(stlnr sbp)
adb shell input keyevent 111; sleep 1
land; sleep 2
imeup && adb shell input keyevent 4; sleep 2
IMEL0=$(imeup && echo yes || echo no)
adb shell input keyevent 67; sleep 1; adb shell input keyevent 56; sleep 3  # retype the dot: the layout change dismissed the popup
IMEL1=$(imeup && echo yes || echo no)
shot side-below-land
adb shell input keyevent 111; sleep 1; port; sleep 2
LB=$(stlnr sbl)
res ACCEPT-SIDE-BELOW "IME down VERIFIED via dumpsys (port: pre=$IMEP0 at-shot=$IMEP1; land: pre=$IMEL0 at-shot=$IMEL1; expect all no), caret on a clean empty line in the lowest visible rows (7 rows above EOF; status port='$LBP' land-after-rotate-back='$LB', both expect non-empty - an empty read means the app was backgrounded), tall os. list BELOW the caret (side-below-port.png side-below-land.png): the list either flips above the caret or stays INSIDE the editor - bottom edge at or above the status line, never over the IME or the system bar, top never above the editor top (frames judged)" $([ "$IMEP0" = no ] && [ "$IMEP1" = no ] && [ "$IMEL0" = no ] && [ "$IMEL1" = no ] && [ -n "$LBP" ] && [ -n "$LB" ] && echo 1 || echo 0) "see side-below-port.png side-below-land.png"

# ACCEPT-SIDE-RIGHT: follow-cursor mode (landscape editor >= 500dp) with the caret near the right edge:
# the popup must stay fully on screen (the horizontal clamp is in updateCompletionWindowPosition now
# that the outside-view flag skips sora's). QA 2026-12-04: the card used to end flush at x=2398 of 2400 with
# its rounded corner off screen, so the row now asserts the margin the app itself logs (popup-pos margin=)
# and keeps the frame as the visual proof of the corner.
land; sleep 2
# THE PHASE TAKES A MARK BEFORE IT TYPES, BECAUSE A popup-pos LINE FROM AN EARLIER PHASE IS NOT THIS PHASE'S ANSWER. This
# row read `tail -1` over the whole capture, so a phase whose keys never arrived - the shape the bracket rows showed in
# landscape - read the PREVIOUS phase's line and judged a screen it did not take. The mark makes the two separable: a line
# after the mark is this phase's popup, and no line after the mark is the other shape, named as such rather than verdicted.
SRLMARK=$(logmark)
adb shell input keycombination $CTRL 123; sleep 1; key enter
txt "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx=os"; adb shell input keyevent 56; sleep 3; shot side-right-land
POS=$(tail -n +$(( ${SRLMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'popup-pos .*' | tail -1)
PRAW=$(printf '%s' "$POS" | sed -n 's/.*rawRight=\(-\{0,1\}[0-9][0-9]*\).*/\1/p')
PEW=$(printf '%s' "$POS" | sed -n 's/.*editorW=\([0-9][0-9]*\).*/\1/p')
PR=$(printf '%s' "$POS" | sed -n 's/.* right=\([0-9][0-9]*\).*/\1/p')
PMARG=$(printf '%s' "$POS" | sed -n 's/.*margin=\(-\{0,1\}[0-9][0-9]*\).*/\1/p')
PINS=$(printf '%s' "$POS" | sed -n 's/.*inset=\([0-9][0-9]*\).*/\1/p')
PCL=$(printf '%s' "$POS" | sed -n 's/.*clamped=\([a-z]*\).*/\1/p')
SR=$(stlnr srl)
PNOTE=""
adb shell input keyevent 111; sleep 1; port; sleep 2
if [ -z "$POS" ]; then
  # TWO SHAPES, AND NEITHER IS A PRODUCT VERDICT. No popup-pos line after the mark means either the popup never opened in
  # this phase - which is what a phase whose keys never arrived looks like, and the status read says which - or this build
  # has no popup-pos branch at all. The row cannot tell those apart from the log alone, so it names both instead of
  # writing a FAIL that a reader would take for a popup defect. The frame is the other half of the evidence.
  resn ACCEPT-SIDE-RIGHT "landscape, caret near the right edge (long x...=os. line, caret row visible and whole): the follow-cursor popup stays fully on screen with its rounded right corner drawn" "not measured: no popup-pos line since the phase mark (${SRLMARK:-none}) - either the popup never opened in this phase, which is what a phase whose keys never arrived looks like, or this build has no popup-pos branch; the status read was '${SR:-none}' (a Ln/Col means the editor had focus and the line was there), and side-right-land.png is the frame that decides which"
else
res ACCEPT-SIDE-RIGHT "landscape, caret near the right edge (long x...=os. line, caret row visible and whole, status '$SR' expect a Ln/Col read): the follow-cursor popup stays fully on screen with its rounded right corner drawn; the app's own clamp reports the unclamped right edge '$PRAW' px against editorW '$PEW' (expect unclamped > editorW, so the clamp had to act, clamped=$PCL) and the clamped right edge '$PR' px against editorW - inset = $((PEW - PINS)), margin '$PMARG' px (expect right within 1 px of editorW - inset and margin equal to inset '$PINS' or inset + 1 - the one-pixel allowance is the float-to-int truncation of panelX, not slack; inset >= 8 px is the portability floor for 4dp at density 2 and above, and no density-3 constant belongs here because this script has run at density 3 and at 2.5); the clamp insets the left edge by the same 4dp, so a 4dp gap on the left is the clamp and not a regression; logged '$POS' (side-right-land.png, judged)" $([ -n "$SR" ] && [ -n "$PRAW" ] && [ -n "$PEW" ] && [ -n "$PR" ] && [ -n "$PMARG" ] && [ -n "$PINS" ] && [ "$PRAW" -gt "$PEW" ] && [ "$PINS" -ge 8 ] && [ "$PR" -ge $((PEW - PINS - 1)) ] && [ "$PR" -le $((PEW - PINS + 1)) ] && { [ "$PMARG" -eq "$PINS" ] || [ "$PMARG" -eq $((PINS + 1)) ]; } && [ "$PCL" = true ] && echo 1 || echo 0) "see side-right-land.png"
fi

# ACCEPT-STICKY-ROWS: the readable-row rule for landscape with the IME up (QA 2026-12-04). Sticky scroll pins
# the enclosing block header as an extra row, which costs one of the ~5.5 rows landscape leaves with the IME
# up, so the app turns it off below nine visible rows (KpEditor.syncStickyToViewport). The row asserts the
# app's own decision line rather than a renderer internal: sticky-rows editorH=.. rowH=.. rows=.. sticky=false
# with rows >= 4 in this configuration. FOUR IS THE OWNER'S FLOOR HERE AND NOT THE ROW'S: on 2026-12-17 he was asked
# whether to hold five whole content rows in the squeezed landscape window or to take four, and answered the Arabic
# equivalent of "whatever you see fit"; the lead took four here. Five is still the floor in portrait and with the IME
# down, and that is ACCEPT-STICKY-ROWS-TALL below - the two rows together say which floor holds where, and neither can
# be read as the other's. Read in the rotate-popup landscape phase, which is
# the state with the IME up (editorH 264, 5 rows); the earlier side-right phase is landscape with the IME
# DOWN (editorH 818, 17 rows), so a stale line from there fails on sticky=true instead of passing silently.
SL=""
SLNOTE=" [sticky-rows line ABSENT on this build: the sticky cap branch is not in it, so this row FAILs by design, not because of a sticky defect. Expected red on the kp-popup-clamp-only build, green on the combined gate build and on main once both are merged.]"

# ACCEPT-ROTATE-POPUP: rotate with the popup open - it must be gone or sanely repositioned, never stuck.
# QA 2026-12-04: the pair has to show the before state too, and each after state twice - one shot as soon as the
# rotation settles and one 4 s later - so a relayout transient can be told apart from a layout bug that stays.
# Run 47250352681: rotate-popup-land.png draws line 9 and line 10 of the folded class A: block with the fold rule
# cutting across line 10, while the portrait before frame hides 4-10 cleanly, so the late shots decide.
goto 12; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3; shot rotate-popup-before
# THE POPUP IS OPEN BEFORE THE ROTATION: popup-pos must be present in the log window before the rotation (the popup
# was shown), and after the rotation the popup must be hidden by the layout change - popup-hide with
# reason=layout-change and n increasing - with no popup-pos until the next key. This is the machine signal the
# screenshot used to carry; the late frames stay for the transient/layout-bug judgement.
RP_MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
RP_POS_BEFORE=$(grep -c 'popup-pos ' "$OUT/logcat-full.txt" 2>/dev/null || true)
RP_HIDE_BEFORE=$(grep -o 'popup-hide n=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | sed -n 's/.*n=\([0-9]*\).*/\1/p')
RP_HIDE_BEFORE=${RP_HIDE_BEFORE:-0}
# THE POPUP HAS TO BE UP WHEN THE ROTATION IS ISSUED, AND THE LOG SAYS WHETHER IT IS. In run 51444792330 the popup was
# dismissed 100 ms after the popup-pos this row was relying on - popup-pos at 21:49:09.561, then popup-hide n=4
# reason=unspecified at 21:49:09.662 - and the rotation's own hide three and a half seconds later logged
# popup-hide-notshowing reason=layout-change, which the row read as "the layout change did not hide the popup".
# THE LAST POPUP EVENT BEFORE THE ROTATION DECIDES: a pos with no hide after it means the popup is up; a hide means there
# is nothing for the layout change to hide, and the row must say that instead of judging the product on it. The count
# RP_POS_BEFORE above cannot see this - it counts the whole file, so it is >= 1 long after the popup has gone.
# EVERY POPUP EVENT COUNTS, NOT ONLY THE TWO THIS ROW USED TO KNOW. hide(reason) is not the only way this window goes
# away: EditorPopupWindow.applyWindowAttributes has an early return and two dismissals that call PopupWindow.dismiss
# directly, and eec81945 gave all of them a line - popup-place, popup-dismiss - precisely because a window that is
# filled, positioned and then not showing reads the same as one never asked to show. A row that compared popup-pos
# against popup-hide alone would see a pos as the last event after one of those dismissals and call the popup up when it
# is gone, which is the same false product verdict this test exists to prevent, arriving through a different exit.
# UP: popup-pos, popup-show, popup-update. DOWN: popup-hide n=, popup-dismiss, popup-place. The LAST event decides.
RP_EVENTS=$(grep -nE 'popup-(pos |show |update |hide n=[0-9]+ reason=|dismiss |place )' "$OUT/logcat-full.txt" 2>/dev/null)
RP_LASTEVENT=$(printf '%s\n' "$RP_EVENTS" | tail -1)
RP_UP=0
printf '%s' "$RP_LASTEVENT" | grep -qE 'popup-(pos |show |update )' && RP_UP=1
land; sleep 3; shot rotate-popup-land
# THE WINDOW ENDS AT THE LAYOUT-CHANGE HIDE, NOT AT THE ROTATION COMMAND. The popup-pos computed against the NEW
# layout (editorW=2279 vs the last portrait line's editorW=959) is the relayout's own positioning pass, written in
# the same frame sequence as the hide (run 50565712739: popup-pos 01:42:44.452, popup-hide n=13 01:42:44.456,
# finishDrawing 01:42:44.491); counting from the rotation command counted that line as "after the rotation".
# So: find the layout-change hide inside the window, then count popup-pos STRICTLY AFTER it - zero expected.
# THE HIDE READ WAITS FOR THE LOG, IT DOES NOT SLEEP A FIXED TIME. logcat is buffered: the hide line can be
# written four milliseconds after the popup-pos but not yet in the file when the read runs (run 50565712739: one
# grep saw n=13, the other saw nothing, on the same file). Poll for the line, bounded: 20 tries x 0.5 s = 10 s.
RP_HIDE_LINE=""
RP_POLL_T0=$(date +%s%3N 2>/dev/null || date +%s)
for _i in $(seq 1 20); do
  RP_HIDE_LINE=$(grep -n 'popup-hide n=[0-9]* reason=layout-change' "$OUT/logcat-full.txt" 2>/dev/null | awk -F: -v m="${RP_MARK:-0}" '$1 > m {print $1; exit}')
  [ -n "$RP_HIDE_LINE" ] && break
  sleep 0.5
done
RP_POLL_T1=$(date +%s%3N 2>/dev/null || date +%s)
RP_POLL_MS=$(( ${RP_POLL_T1:-0} - ${RP_POLL_T0:-0} ))
# A RED CELL MUST SAY "no hide within the poll" AND NOT "no hide": when no hide line arrived, print how long the poll
# waited and the last popup-pos line it did see, so a buffered hide and a hide that never happened read differently.
RP_LAST_POS=$(tail -n +$(( ${RP_MARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'popup-pos .*' | tail -1)
RP_NO_HIDE_NOTE=""
[ -z "$RP_HIDE_LINE" ] && RP_NO_HIDE_NOTE=" [no hide within ${RP_POLL_MS}ms of polling (20 x 0.5s); last popup-pos seen: '${RP_LAST_POS:-none}']"
RP_HIDE=$(awk -v l="${RP_HIDE_LINE:-0}" 'NR==l' "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'popup-hide n=[0-9]* reason=[a-z-]*')
RP_HIDE_N=$(printf '%s' "$RP_HIDE" | sed -n 's/.*popup-hide n=\([0-9]*\).*/\1/p')
RP_HIDE_R=$(printf '%s' "$RP_HIDE" | sed -n 's/.*reason=\([a-z-]*\).*/\1/p')
RP_HIDE_COUNT=$(tail -n +$(( ${RP_MARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'popup-hide n=[0-9]* reason=' || true)
RP_POS_AFTER=$(tail -n +$(( ${RP_HIDE_LINE:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'popup-pos ' || true)
SL=$(grep -o 'sticky-rows .*' "$OUT/logcat-full.txt" | tail -1)
SROW=$(printf '%s' "$SL" | sed -n 's/.*rows=\([0-9][0-9]*\).*/\1/p')
SST=$(printf '%s' "$SL" | sed -n 's/.*sticky=\([a-z]*\).*/\1/p')
# EVERY LINE THIS CELL QUOTES CARRIES ITS OWN STAMP, AND NO NUMBER CROSSES FROM ONE LINE TO ANOTHER. The 17 Dec gate found
# two defects here and they were one class: the width sentence took editorW from a PORTRAIT clamp line (rawRight=898
# editorW=959) and subtracted it from a landscape reading, and the layout line the cell quoted was not in the sixty lines
# before the sticky read at all. So the row keeps each line whole with the logcat stamp it was written at, takes editorW
# and rawRight only from the single clamp line nearest BEFORE the sticky read, and derives only inside one unit:
#   - the five-row floor in px (5 x rowH) and the shortfall against editorH, both px;
#   - the chrome above the editor as the IME line's own "leave N height for app" minus editorH, both px, both stamped.
# Anything a reader could want across the two units is printed as two stamped lines and not as a subtraction.
# THE STICKY LINE IS THIS PHASE'S OR THERE IS NONE. `grep -n ... | tail -1` over the whole capture found the last sticky-rows
# line anywhere in the run, so a phase that never reached its sticky read borrowed the earlier side-right phase's line - the
# same whole-capture read that made ACCEPT-SIDE-RIGHT judge a screen it did not take. That row passes today only because the
# phase order happens to put a line where it looks, and a row that reads the whole capture is wrong whether or not it
# currently passes: if it is left until it fails, the failure gets read as a product defect first.
STICKY_N=$(grep -n -F 'sticky-rows ' "$OUT/logcat-full.txt" 2>/dev/null | awk -F: -v m="${RP_MARK:-0}" '$1 > m {l=$1} END{print l}')
WIN=$(head -n "${STICKY_N:-0}" "$OUT/logcat-full.txt" 2>/dev/null)
SLL=$(printf '%s\n' "$WIN" | grep -F 'sticky-rows ' | tail -1)
SLT=$(printf '%s' "$SLL" | awk '{print $1" "$2}')
CLAMPL=$(printf '%s\n' "$WIN" | grep -F 'popup-pos ' | tail -1)
CLAMPT=$(printf '%s' "$CLAMPL" | awk '{print $1" "$2}')
CLAMPS=$(printf '%s' "$CLAMPL" | grep -o 'popup-pos .*')
LAYLL=$(printf '%s\n' "$WIN" | grep -F 'layout w=' | grep -F 'land=1' | tail -1)
LAYLT=$(printf '%s' "$LAYLL" | awk '{print $1" "$2}')
LAYLS=$(printf '%s' "$LAYLL" | grep -o 'layout w=.*')
LAYPL=$(printf '%s\n' "$WIN" | grep -F 'layout w=' | grep -F 'land=0' | tail -1)
LAYPT=$(printf '%s' "$LAYPL" | awk '{print $1" "$2}')
LAYPS=$(printf '%s' "$LAYPL" | grep -o 'layout w=.*')
# THE CONFIGURATION IS PART OF THE CLAIM. The layout line is the app's own statement of the window it decided in
# (land= and squeeze=), and a sticky read taken from the wrong one of those is the false pass this row exists to
# avoid. When the line is present it has to say landscape and squeezed; when it is absent the row says so and still
# judges the sticky line, because a build that stopped logging layout is not a product verdict about rows.
CONFOK=1; [ -n "$LAYLS" ] && { printf '%s' "$LAYLS" | grep -q 'land=1' && printf '%s' "$LAYLS" | grep -q 'squeeze=1' || CONFOK=0; }
CONFNOTE=""; [ -z "$LAYLS" ] && CONFNOTE=" [no layout line in this window, so the configuration is not proven by the app's own words here - the sticky line is the only witness]"
[ "$CONFOK" = 1 ] || CONFNOTE=" [the nearest landscape layout line does not say land=1 and squeeze=1, so this read is not the configuration the row claims: '$LAYLS']"
IMEL=$(printf '%s\n' "$WIN" | grep -F 'calculateMaxKeyboardBodyHeight' | tail -1)
IMET=$(printf '%s' "$IMEL" | awk '{print $1" "$2}')
IMES=$(printf '%s' "$IMEL" | grep -o 'calculateMaxKeyboardBodyHeight.*')
APPX=$(printf '%s' "$IMES" | sed -n 's/.*leave \([0-9][0-9]*\) height for app.*/\1/p')
SEDH=$(printf '%s' "$SL" | sed -n 's/.*editorH=\([0-9][0-9]*\).*/\1/p')
SROWH=$(printf '%s' "$SL" | sed -n 's/.*rowH=\([0-9][0-9]*\).*/\1/p')
FLOORPX=""; [ -n "$SROWH" ] && FLOORPX=$(( SROWH * 4 ))
SHORT=""; [ -n "$FLOORPX" ] && [ -n "$SEDH" ] && SHORT=$(( FLOORPX - SEDH ))
CHROME=""; [ -n "$APPX" ] && [ -n "$SEDH" ] && CHROME=$(( APPX - SEDH ))
SNOTE=""; [ -z "$SL" ] && SNOTE="$SLNOTE"
if [ -z "$SL" ]; then
  # TWO SHAPES AND NEITHER IS A STICKY VERDICT: the phase never reached its sticky read, which is what a phase whose keys
  # never arrived looks like, or this build has no sticky-rows branch. Named, not verdicted - the same rule the row above
  # applies to its popup line.
  resn ACCEPT-STICKY-ROWS "landscape with the IME up: the app turns sticky scroll off while the viewport is short, so the pinned block header cannot eat a content row" "not measured: no sticky-rows line since the phase mark (${RP_MARK:-none}) - either the phase never reached its sticky read, which is what a phase whose keys never arrived looks like, or this build has no sticky-rows branch; the last popup-pos line this phase saw was '${RP_LAST_POS:-none}' and rotate-popup-land.png is the frame that decides which"
else
res ACCEPT-STICKY-ROWS "landscape with the IME up (the frame rotate-popup-land.png is the record of the screen this line was read on - the whole content rows between the stack and the IME, the caret row whole among them, one partial row clipped at the IME edge - and the frame itself is judged by ACCEPT-ROTATE-POPUP below, not here): the app turns sticky scroll off while the viewport is short, so the pinned block header cannot eat a content row; logged '$SL' (expect sticky=false, which can only hold when rows is under nine, and rows >= 4: FOUR whole content rows between the stack and the IME are the floor in this squeezed landscape window, lowered from five on 2026-12-17 by the owner's decision - asked to choose between holding five and taking four he answered that it was for us to judge, and the lead took four here while keeping five in portrait and with the IME down, which ACCEPT-STICKY-ROWS-TALL measures; editorH, rowH and rows are in that line, and at rowH 48 four rows need editorH >= 192)$SNOTE$CONFNOTE" $([ -n "$SL" ] && [ "$SST" = false ] && [ -n "$SROW" ] && [ "${SROW:-0}" -ge 4 ] && [ -n "$SEDH" ] && [ -n "$FLOORPX" ] && [ "${SEDH:-0}" -ge "${FLOORPX:-0}" ] && [ "$CONFOK" = 1 ] && echo 1 || echo 0) "see rotate-popup-land.png (the screen the line was read on). EVERY LINE BELOW IS QUOTED WITH ITS OWN LOGCAT STAMP AND NOTHING IS TAKEN FROM ONE LINE AND COMBINED WITH ANOTHER'S: the sticky line at '${SLT:-no stamp}' reads '${SL:-no sticky line}'; the clamp line nearest before it, at '${CLAMPT:-none in this window}', reads '${CLAMPS:-no popup-pos line before this reading}' - editorW and rawRight are that one line's own fields; the nearest LANDSCAPE layout line before it, at '${LAYLT:-none in this window}', reads '${LAYLS:-none in this window}', and the nearest PORTRAIT one, at '${LAYPT:-none in this window}', reads '${LAYPS:-none in this window}' (h= is dp, cfg.screenHeightDp; chrome= is a COUNT and rail= a width in those lines, so neither says which row grew, and each stamp says how far its line sits from the sticky read); the IME line at '${IMET:-none in this window}' reads '${IMES:-none}', and its 'leave N height for app' is the app's visible height in px in that same second. THE CHROME, DERIVED ONLY BETWEEN TWO PX READINGS: ${APPX:-?} px of app height less editorH ${SEDH:-?} px is ${CHROME:-not computed} px above the editor now, against the 2026-12-11 run 48697629981 whose editorH read 264 px - a 69 px difference, and 69 px of chrome if the app height was the same 354 px then (that run's IME line is not in this ledger, so the premise is named rather than assumed). FOUR ROWS need editorH >= ${FLOORPX:-?} px at rowH ${SROWH:-?} (4 x rowH), which is ${SHORT:-not computed} px more than this build's ${SEDH:-?} px; the five-row floor that still governs portrait and the IME-down case is measured in ACCEPT-STICKY-ROWS-TALL, at 5 x rowH there, and is not asserted here. THE WIDTH MOVED TOO, and each side is one clamp line's own px: that run's quoted line reads 'popup-pos rawRight=2430 editorW=2151', this run's nearest line is above - so the shorter editor is a layout change on both axes, not an IME that grew. COMPARE chrome= BETWEEN THOSE TWO STAMPED LINES: if the landscape line counts one chrome row where the portrait one counts two and landscape still spends more height, the shape to explain is a chrome row TALLER in landscape, not an extra row - a count of 1 cannot grow a row, only a height can"
fi
sleep 4; shot rotate-popup-land-late
port; sleep 3; shot rotate-popup-port; sleep 4; shot rotate-popup-port-late
adb shell input keyevent 111; sleep 1
# NO DATED TOLERANCE ON THIS ROW, AND THE DELETION IS THE POINT. The one that stood here to 2026-12-31 let a run with no
# portrait unsqueezed layout line in its window return NO-SIGNAL. It was written when the witness really was missing -
# run 50014250101 on 2026-12-17 read a portrait sticky line with no portrait layout line before it - and the leg now
# waits for that line. Since then the witness has arrived on every run, so the tolerance was buying nothing while
# keeping alive the one outcome that hides a leg which still misses: a run with no witness now FAILs and the leg gets
# fixed. A tolerance that outlives its cause is an excuse, and this one had.
# ACCEPT-STICKY-ROWS-TALL: THE FIVE-ROW FLOOR WHERE FIVE IS STILL REQUIRED. On 2026-12-17 the owner was asked whether to
# hold five whole content rows in the squeezed landscape window or to take four, and left it to the lead; four was taken
# there (ACCEPT-STICKY-ROWS above) and five is kept here, in portrait and with the IME down. Without this row the decision
# would leave only the easier configuration measured, and a floor lowered in one window would read as a floor lowered
# everywhere. It reads the app's own sticky-rows line (editorH rowH rows sticky, KpEditor.kt:290) in portrait with the
# IME down, and asserts rows >= 5 - at rowH 48 that is editorH >= 240 px - with the configuration witnessed by the leg
# itself (the rotation below leaves the app in portrait) and by the IME read, and corroborated by the layout line when
# the app wrote one: land=0 and squeeze=0, never the landscape line.
# TWO RELAYOUTS, because the app logs that line on a change and not on every layout pass (KpEditor.kt:294): the window is
# marked, the IME is closed, and the rotation there-and-back guarantees a fresh decision line whose last one is portrait.
TALLMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
imeup && adb shell input keyevent 4; sleep 2
land; sleep 2; port; sleep 3
# WAIT FOR THE PORTRAIT LINE, DO NOT ASSUME IT. Run 50014250101 (2026-12-17) read the sticky line five seconds after the
# rotation back and the nearest layout line before it was still the landscape one (land=1 short=1 squeeze=0), so the row
# could not prove the window it read and refused. The app logs that line on a change (KpEditor.kt:294) and the change is
# asynchronous, so this leg waits, bounded, for a land=0 squeeze=0 line to appear after the mark and records whether one
# arrived. Nothing here judges the row: it makes the witness exist, or says that it did not.
TALLWAIT=0
for _i in $(seq 1 20); do
  tail -n +$(( ${TALLMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -F 'layout w=' | grep -F 'land=0' | grep -F 'squeeze=0' | grep -q . && { TALLWAIT=1; break; }
  sleep 1
done
IMETALL=$(imeup && echo yes || echo no)
shot tall-port-nokb
TALLWIN=$(tail -n +$(( ${TALLMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null)
TALLIDX=$(printf '%s\n' "$TALLWIN" | grep -n -F 'sticky-rows ' | tail -1 | cut -d: -f1)
TALLL=$(printf '%s\n' "$TALLWIN" | grep -F 'sticky-rows ' | tail -1)
TALLT=$(printf '%s' "$TALLL" | awk '{print $1" "$2}')
TALLROW=$(printf '%s' "$TALLL" | sed -n 's/.*rows=\([0-9][0-9]*\).*/\1/p')
TALLH=$(printf '%s' "$TALLL" | sed -n 's/.*editorH=\([0-9][0-9]*\).*/\1/p')
TALLRH=$(printf '%s' "$TALLL" | sed -n 's/.*rowH=\([0-9][0-9]*\).*/\1/p')
TALLST=$(printf '%s' "$TALLL" | sed -n 's/.*sticky=\([a-z]*\).*/\1/p')
TALLFLOOR=""; [ -n "$TALLRH" ] && TALLFLOOR=$(( TALLRH * 5 ))
# THE WITNESS IS A PORTRAIT, UNSCREENED LAYOUT LINE AND IT HAS TO BE THE RIGHT ONE. The nearest one before the read is
# preferred; if the app wrote none before it, the first one after it is a witness too, because the window has not changed
# between them and the line is the app's own statement of the window it decided in. A landscape line is never a witness
# for this row, and with no portrait line at all the row measures nothing: it goes NO-SIGNAL with the reason rather than
# failing, because a row that cannot prove its configuration has no product fact to report.
TALLLAY=$(printf '%s\n' "$TALLWIN" | head -n "${TALLIDX:-0}" | grep -F 'layout w=' | grep -F 'land=0' | grep -F 'squeeze=0' | tail -1)
TALLWHEN=before
if [ -z "$TALLLAY" ]; then
  TALLLAY=$(printf '%s\n' "$TALLWIN" | tail -n +$(( ${TALLIDX:-0} + 1 )) | grep -F 'layout w=' | grep -F 'land=0' | grep -F 'squeeze=0' | head -1)
  [ -n "$TALLLAY" ] && TALLWHEN=after
fi
TALLSTAMP=$(printf '%s' "$TALLLAY" | awk '{print $1" "$2}')
TALLPOSES=$(printf '%s' "$TALLLAY" | grep -o 'layout w=.*')
TALLCONF=0; [ -n "$TALLPOSES" ] && TALLCONF=1
TALLNOTE=""; [ -z "$TALLL" ] && TALLNOTE=" [no sticky-rows line was written after this leg began: the app logs that line on a change (KpEditor.kt:294), so this configuration produced none and the row has no reading to judge - that is not a product verdict about rows.]"
[ "$TALLCONF" = 1 ] || TALLNOTE="$TALLNOTE [no portrait, unsqueezed layout line (land=0 squeeze=0) was written after this leg's mark, before or after the sticky read (waited ${TALLWAIT} for one); the nearest line in the window reads '$(printf '%s\n' "$TALLWIN" | grep -F 'layout w=' | tail -1 | grep -o 'layout w=.*')' and is not a witness for this row, so the reading is not judged]"
TALLFEAT="portrait with the IME down: FIVE whole content rows remain the floor - the configuration where five is still required after the landscape-with-IME floor dropped to four on 2026-12-17 by the owner's decision, which ACCEPT-STICKY-ROWS names in its own text; logged '$TALLL' (expect rows >= 5 and editorH >= 5 x rowH, which at rowH 48 is 240 px), read after the leg closed the IME and rotated back to portrait, with the layout line at '${TALLSTAMP:-none in this window}' reading '${TALLPOSES:-none in this window}' (expect land=0 and squeeze=0, so this is not the landscape reading in disguise) and the IME down at the read (imeup=$IMETALL)$TALLNOTE"
TALLEV="see tall-port-nokb.png (the screen the line was read on). The sticky line at '${TALLT:-no stamp}' reads '${TALLL:-no sticky line}'; the nearest layout line ${TALLWHEN} it, at '${TALLSTAMP:-none in this window}', reads '${TALLPOSES:-none in this window}'; the IME was down at the read (dumpsys input_method mInputShown, imeup=$IMETALL); five rows at rowH ${TALLRH:-?} need editorH >= ${TALLFLOOR:-?} px against this build's ${TALLH:-?} px; sticky reads ${TALLST:-none} and is reported, not asserted, because in a tall window the app keeps sticky on and that costs no content row this floor is about"
TALLV=$([ -n "$TALLL" ] && [ "$IMETALL" = no ] && [ -n "$TALLROW" ] && [ "$TALLROW" -ge 5 ] && [ -n "$TALLH" ] && [ -n "$TALLFLOOR" ] && [ "$TALLH" -ge "$TALLFLOOR" ] && [ "$TALLCONF" = 1 ] && echo 1 || echo 0)
if [ "$TALLCONF" = 1 ]; then
  res ACCEPT-STICKY-ROWS-TALL "$TALLFEAT" "$TALLV" "$TALLEV"
else
  resn ACCEPT-STICKY-ROWS-TALL "$TALLFEAT" "" "no portrait, unsqueezed layout line was written after this leg's rotation (waited ${TALLWAIT} for one, and none was found before or after the sticky read either), so this row cannot prove the window it read was portrait with the IME down; the reading is not judged and this is the leg's witness, not a product fact about rows"
fi

# A DEAD CAPTURE IS NOT A QUIET APP, AND HERE ITS ZEROES POINT AT THE PRODUCT. Every number this cell judges is a count in
# logcat-full.txt, and each one was read with `|| true`: a capture that wrote nothing gives popup-pos before 0, hides in
# window 0 and pos after 0, so the cell below would say the layout change did not hide the popup - a product defect - when
# the truth is that nothing was read. The same sentence the other rows carry for a dead capture comes first.
RP_CAP_WHY=$(logcap_why)
RP_OK=$(python3 -c "b=int('${RP_POS_BEFORE:-0}'); a=int('${RP_POS_AFTER:-0}'); n=int('${RP_HIDE_N:-0}'); nb=int('${RP_HIDE_BEFORE:-0}'); r='${RP_HIDE_R:-none}'; c=int('${RP_HIDE_COUNT:-0}'); u=int('${RP_UP:-0}'); print(1 if u==1 and b>=1 and c>=1 and a==0 and n>nb and r=='layout-change' else 0)")
if [ -n "$RP_CAP_WHY" ]; then
  resn ACCEPT-ROTATE-POPUP "popup open mid-file, rotate portrait -> landscape -> portrait: the popup is hidden by the layout change and no popup-pos is written after the hide" 0 "$RP_CAP_WHY"
elif [ "${RP_UP:-0}" = 1 ]; then
  res ACCEPT-ROTATE-POPUP "popup open mid-file, rotate portrait -> landscape -> portrait: the popup is hidden by the layout change (popup-hide n=${RP_HIDE_N:-none} > previous ${RP_HIDE_BEFORE:-0}, reason=${RP_HIDE_R:-none}, hides in window=${RP_HIDE_COUNT:-0}, expect >= 1 with reason layout-change) and no popup-pos is written strictly after the hide (popup-pos count ${RP_POS_BEFORE:-0} before the rotation, ${RP_POS_AFTER:-0} after the hide, expect 0); the late shots must still match the first (a difference is a transient, a repeat is a layout bug) (judged)$RP_NO_HIDE_NOTE" "$RP_OK" "see rotate-popup-before.png rotate-popup-land.png rotate-popup-land-late.png rotate-popup-port.png rotate-popup-port-late.png; logcat popup-hide and popup-pos lines"
else
  # NO SUBJECT, NOT A PRODUCT VERDICT. The popup was gone before the rotation was issued, so the layout change had
  # nothing to hide and this row has no reading to judge; the dismissal that removed it is named with the stamp the
  # app wrote it at, so the next reader can see which event took the subject away.
  resn ACCEPT-ROTATE-POPUP "popup open mid-file, rotate portrait -> landscape -> portrait: the popup is hidden by the layout change and no popup-pos is written after the hide" "" "the popup was not on screen when the rotation was issued: the last popup event before it is '${RP_LASTEVENT:-none}' (log line ${RP_LASTEVENT%%:*}), so the layout change had nothing to hide and this row has no reading to judge"
fi

# ACCEPT-ROTATE-POPUP-RETRIGGER (hard): the rotate dismiss proven by what lands in the FILE, not by the status bar.
# In landscape with the IME up the dump has no status bar at all (run 47231175848: every read ''), and the popup rows
# are not in the dump either, so the old probe saw nothing even with the popup up. The file is the signal:
# with the popup showing, Enter commits and the line becomes "A.mro()" (the brackets are the product's documented
# callable commit, and the caret lands inside them); with the popup gone, Enter is a plain newline and the "A." line
# stays "A.". Count both line shapes in the saved file before and after each direction: each direction must add
# exactly one "A." and one "A.mro()".
# The saved file is the signal, so the read has to wait for the save. Run 47283193428 read the counts right after a
# rotation and got 0 and 0, then the same two edits turned up in the next phase's numbers (+2 and +2): the ctrl+s had
# not flushed yet. The retry is BOUNDED (15 x 1 s, re-issuing ctrl+s); if the file never moves the counts stay put and
# the row still fails, so a real zero-commit bug cannot pass. Every phase prints its before/after counts, the retries
# it took, the 'A.mroA.' grep (must be 0: a window that survived at stale coordinates commits into the A. line), and
# sp.py's size and mtime after the save.
SP=/sdcard/Documents/kpproj/sp.py
# WHAT THE TWO PRESSES LEFT, IN THE FILE'S OWN WORDS. A count says how many lines of a shape there are; it cannot say
# whether the two A. presses landed on two lines or on one. On 2026-12-26 this row read "+1 +0" - a shape neither of its
# intended paths produces (two A. presses with no commit read +2, a commit reads +1 +1) - and it reported the number
# without being able to say which step broke. aacnt counts the lines that hold both A.s and lastlines prints the file's
# tail, so the cell names the fact instead of leaving a reader to infer it from arithmetic that does not close.
lastlines(){ adb shell "tail -3 $SP" 2>/dev/null | tr -d '\r' | tr '\n' '|'; }
statline() { adb shell "stat -c '%s %Y' /sdcard/Documents/kpproj/sp.py" 2>/dev/null | tr -d '\r'; }
# THE FIELDS ARE SEPARATED BY A PIPE SO AN EMPTY ONE SURVIVES. `read` collapses runs of IFS whitespace, so a failed read
# printed as a space would shift the tries into the count that failed - the same substitution of one fact for another
# this row is being repaired for. With IFS='|' an empty field stays empty and the caller can see which read did not happen.
savedcnt() { # savedcnt <prevA> <prevM> -> "a|m|tries", with an empty a or m when that read failed
  local pa=$1 pm=$2 a m i
  for i in $(seq 1 15); do
    a=""; m=""
    dev_count a '^A\.$' "$SP" || a=""
    dev_count m '^A\.mro\(\)$' "$SP" || m=""
    if [ -z "$a" ] || [ -z "$m" ]; then echo "$a|$m|$i"; return; fi
    if [ "$a" != "$pa" ] || [ "$m" != "$pm" ]; then echo "$a|$m|$i"; return; fi
    ctrl s; sleep 1
  done
  echo "$a|$m|15"
}
# THE PRESS IS RETRIED SEPARATELY FROM THE SAVE, BECAUSE THE TWO FAIL FOR DIFFERENT REASONS. savedcnt below
# re-issues ctrl+s up to fifteen times, and that was the only retry this row had - so when the keypresses after a
# rotation did not land there was nothing to save, fifteen save retries found nothing, and the cell read "+0 +0,
# retries 15 of 15" with no way to tell which of the two had failed. That is gate 50891024823: rot-rt-port.png
# shows the caret still after "A.mro" with no new line, so the presses were what went missing, and the same bytes
# passed alone in 50897268406 on the first save retry.
# The keyboard was pinned soft in that run (the pin step printed one "1 hw.keyboard=no"), so the presses were not
# going into a hardware keyboard - what they were going into was a soft IME that had not come back yet after the
# rotation. Hence: wait for the IME with a bound before the first press, and after the press read the caret back
# and re-send the pair when it did not move. The cell counts PRESS re-sends beside SAVE retries so the next reader
# can tell which of the two failed without opening the log.
imewait() { # imewait <secs> -> "yes after Ns" | "no after Ns"   (a bound, never a sleep long enough to hide a bug)
  local n=${1:-10} i
  for i in $(seq 1 "$n"); do imeup && { echo "yes after ${i}s"; return; }; sleep 1; done
  echo "no after ${n}s"
}
caretread() { local v=""; for i in 1 2 3; do v=$(status "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
pressre() { # pressre <dump-name> <caret-before> -> how many RE-SENDS it took for the caret to move (0 = the first press landed)
  local d=$1 prev=$2 tries=0 cur
  while :; do
    tries=$((tries+1))
    adb shell input keyevent 66; sleep 1.2
    adot; sleep 4; shot "$d"
    cur=$(caretread "${d}c")
    if [ -n "$prev" ] && [ -n "$cur" ] && [ "$cur" != "$prev" ]; then echo "$((tries-1))"; return; fi
    # ONE PRESS PLUS AT MOST THREE RE-SENDS. A press that never lands must not become an unbounded loop, and a row
    # that cannot move the caret at all still fails on the file counts - this only says how hard it tried.
    [ "$tries" -ge 4 ] && { echo "$((tries-1))"; return; }
  done
}

rtverdict() { # rtverdict <empty-reads> <t1> <t2> <passflag> -> abstain-read | abstain-trigger | pass | fail
  # THE ORDER IS THE DECISION. A read that did not happen comes first, because without it there is no delta to judge at
  # all; then the trigger, because both phases ask whether the popup came BACK after an "A." was typed, and a press that
  # never reached the buffer was never a question the product could answer (run 51932400213: phase 2 read +0 +0 with a
  # tail of "...=os." - the period landed, the A did not). Only then is the product's own answer taken.
  [ -n "$1" ] && { echo abstain-read; return; }
  { [ "$2" = no ] || [ "$3" = no ]; } && { echo abstain-trigger; return; }
  [ "$4" = 1 ] && echo pass || echo fail
}

trigland() { # trigland <dump-name> -> yes | yes-text | no   (did the "A." trigger reach the buffer at all?)
  local d=$1
  trig "$d" 'A[.]' && { echo yes; return; }
  # A TRIGGER THAT NEVER LANDED IS NOT A POPUP THAT DID NOT OPEN. adot() is two adb calls - a Shift+A key combination,
  # then the period - and the rotation before this press rebuilds the editor's input connection, which is exactly where a
  # shift can be dropped while the period still lands (the shape a tail of "...=os." leaves: the dot is there, the A is
  # not). One retry through a different channel, and the answer is read from the buffer, never assumed.
  adb shell input text 'A.'; sleep 3; shot "${d}b"
  trig "${d}b" 'A[.]' && { echo yes-text; return; }
  echo no
}
port; sleep 2
ctrl s; sleep 3                                          # flush what the earlier rows left unsaved
dev_count FA0 '^A\.$' "$SP" || FA0=""; dev_count FM0 '^A\.mro\(\)$' "$SP" || FM0=""; dev_count AA0 'A\.A\.' "$SP" || AA0=""
goto 12; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3; shot rot-rt-before
land; sleep 3; shot rot-rt-land
IME1=$(imewait 10)                                       # the soft IME has to be back before a press can land
adb shell input keyevent 66; sleep 1.2                   # popup gone: a plain newline, the A. line must stay "A."
adot; sleep 4; shot rot-rt-retrigger                      # next keystroke must re-trigger the popup
T1=$(trigland rot-rt-retrigger)                          # ...and the trigger itself has to be in the buffer first
# SAVE AND READ BEFORE THE COMMIT, because the commit is what destroys the shape worth reading: the question is whether
# the two A. presses are on one line or on two, and after the next Enter one of them is an A.mro() line either way.
ctrl s; sleep 2; RT1=$(lastlines); dev_count AA1 'A\.A\.' "$SP" || AA1=""
adb shell input keyevent 66; sleep 1.2                   # commit -> A.mro
port; sleep 2; IME1P=$(imewait 10); ctrl s; sleep 3
IFS='|' read -r FA1 FM1 TR1 <<< "$(savedcnt "${FA0:-0}" "${FM0:-0}")"
dev_count B1 'A\.mro\(\)A\.' "$SP" || B1=""; ST1=$(statline)
# other direction: popup up in landscape, rotate to portrait
# A FRESH LINE BEFORE THE TRIGGER, AND THE ENTER THAT USED TO BE HERE IS GONE. The commit that ends phase 1 leaves the
# caret INSIDE the brackets - this row's own subject says so at line 621, and ACCEPT-PY-OK-FLIP reads it at Col 7 of
# "A.mro()" - so an Enter here inserts a newline inside the call, that line stops matching '^A\.mro()$', and the mro
# delta starts at -1; an A. typed straight after it lands inside the brackets and reads "A.mro(A.)", which matches
# neither counter. End then Enter puts the trigger on a line of its own, which is the shape phase 1 measures.
land; sleep 2; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 4; shot rot-rt-land-before
port; sleep 3; shot rot-rt-port
IME2=$(imewait 10)                                       # the same bound on the way back, where the gate lost its presses
P2PRE=$(caretread rtp0)                                  # caret before the press, read in portrait where the status bar exists
PR2=$(pressre rot-rt-port-retrigger "$P2PRE")             # Enter + A., caret read back, re-sent only when it did not move
T2=$(trigland rot-rt-port-retrigger)                     # the same read after the rotation: did the A. land at all?
adb shell input keyevent 66; sleep 1.2
ctrl s; sleep 3
IFS='|' read -r FA2 FM2 TR2 <<< "$(savedcnt "${FA1:-0}" "${FM1:-0}")"
RT2=$(lastlines); dev_count AA2 'A\.A\.' "$SP" || AA2=""; dev_count B2 'A\.mro\(\)A\.' "$SP" || B2=""; ST2=$(statline)
# EVERY READ THIS ROW STANDS ON, NAMED WHEN IT IS EMPTY. dev_count leaves a variable empty when it could not read the
# file, and an empty count is not a zero: subtracting it would produce a delta that looks like a measurement of a file
# nobody read. The loop names each empty read, so the abstain says which one, and the deltas are computed only inside the
# branch that has all eleven readings in hand.
EMPTY=""
for v in FA0 FM0 FA1 FM1 FA2 FM2 AA0 AA1 AA2 RT1 RT2; do [ -n "${!v:-}" ] || EMPTY="$EMPTY $v"; done
if [ -z "$EMPTY" ]; then
  D1A=$((FA1-FA0)); D1M=$((FM1-FM0)); D2A=$((FA2-FA1)); D2M=$((FM2-FM1)); DAA1=$((AA1-AA0)); DAA2=$((AA2-AA1))
else
  D1A='?'; D1M='?'; D2A='?'; D2M='?'; DAA1='?'; DAA2='?'   # '?' is not a delta; it is a read that did not happen
fi
RTFEAT="popup open -> land: Enter is a PLAIN NEWLINE and the next keystroke re-triggers it. phase 1 port->land: before A.=$FA0 mro=$FM0, after A.=$FA1 mro=$FM1 (deltas +$D1A +$D1M, expect 1 and 1; ctrl+s retries $TR1 of 15; trigger landed '$T1'; IME up $IME1 before the press and $IME1P after the way back; the file's tail after the re-trigger reads '$RT1' - both A. presses on one line means the Enter between them was not a newline - and 'A.A.' lines $AA0 -> $AA1, expect 0 -> 0; 'A.mroA.' lines $B1, expect 0; sp.py size/mtime '$ST1') -> popup open -> port: before A.=$FA1 mro=$FM1, after A.=$FA2 mro=$FM2 (deltas +$D2A +$D2M, expect 1 and 1; IME up $IME2; trigger landed '$T2'; press re-sends $PR2 of 3 (caret before the press '$P2PRE'); ctrl+s retries $TR2 of 15; the file's tail after the commit reads '$RT2' and 'A.A.' lines $AA1 -> $AA2, expect 0 -> 0; 'A.mroA.' lines $B2, expect 0; sp.py size/mtime '$ST2')"
RTPASS=$([ "$D1A" = 1 ] && [ "$D1M" = 1 ] && [ "$D2A" = 1 ] && [ "$D2M" = 1 ] && [ "$DAA1" = 0 ] && [ "$DAA2" = 0 ] && [ "${B1:-1}" = 0 ] && [ "${B2:-1}" = 0 ] && [ -n "$ST1" ] && [ -n "$ST2" ] && echo 1 || echo 0)
case "$(rtverdict "$EMPTY" "$T1" "$T2" "$RTPASS")" in
  abstain-read)
    resn ACCEPT-ROTATE-POPUP-RETRIGGER "$RTFEAT" "" "these reads came back empty:$EMPTY - each is a count or a tail this row has to have before it can say whether the Enter between the two A. presses was a newline, whether the re-trigger happened, or whether the commit landed; the reading is not judged and this is the harness's witness, not a product fact" ;;
  abstain-trigger)
    resn ACCEPT-ROTATE-POPUP-RETRIGGER "$RTFEAT" "" "the A. trigger never reached the buffer (phase 1 '$T1', phase 2 '$T2'; tails '$RT1' / '$RT2') - a key that did not land is not a popup that failed to re-open" ;;
  *)
    res ACCEPT-ROTATE-POPUP-RETRIGGER "$RTFEAT" "$RTPASS" "see rot-rt-before.png rot-rt-land.png rot-rt-retrigger.png rot-rt-land-before.png rot-rt-port.png rot-rt-port-retrigger.png" ;;
esac

# ACCEPT-ESC-TAP: Esc closes the popup and the tab strip is tappable right after (a stuck window over
# the strip would eat the tap and the status would not come back).
goto 12; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3
adb shell input keyevent 111; sleep 1; shot esctap-closed
tapt etab '^ *(● )?sp\.py$' && TAPG=yes || TAPG=no   # the tab shows a dirty dot when earlier rows left unsaved edits (run 47189600960: tapped=no)
LA=$(status esctap)
# A TAP THAT MISSED IS NOT A STUCK OVERLAY. This row used to FAIL on tapped=no, which is its own tap not landing on the
# tab strip - the product was never asked anything. Run mf-cb6 read exactly that: "tap the sp.py tab strip right after
# (tapped=no): editor still responds (status 'Ln 13, Col 7')" - a FAIL whose own evidence says the editor answered.
# qa_touch.sh:769 names this row as the example of the swallowed-action family for the same reason. The decision is a
# function so a host self-test can hold it (esctap_verdict_selftest.sh).
esctap_ok() { # tapped(=/=yes)  status-line -> nosignal | 1 | 0
  [ "$1" = yes ] || { echo nosignal; return; }
  printf '%s' "$2" | grep -q 'Ln ' && echo 1 || echo 0
}
ESV=$(esctap_ok "$TAPG" "$LA")
if [ "$ESV" = nosignal ]; then
  resn ACCEPT-ESC-TAP "popup open -> Esc: popup closed, then the tab strip is tappable and the editor still responds" "" "the tab-strip tap did not land (tapped=no: no node matching '^ *(● )?sp.py$' in the dump), so 'the editor still responds' was never measured - a tap that missed is not a stuck overlay (status read anyway: '$LA'); see esctap-closed.png"
else
  res ACCEPT-ESC-TAP "popup open -> Esc: popup closed (esctap-closed.png) -> tap the sp.py tab strip right after (tapped=$TAPG): editor still responds (status '$LA', expect a Ln/Col read), no stuck overlay" "$ESV" "see esctap-closed.png"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
