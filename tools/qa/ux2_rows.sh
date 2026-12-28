#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort UX2 rows (adb on an emulator): the bars and the menu bar. Usage: ux2_rows.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/chrome_budget.inc.sh"   # the chrome budget in dp, one definition for every row that asserts it
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one quote-aware node reader: text_attrs_tap, text_attrs_bounds, text_attrs_boxes
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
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
desc()  { grep -o 'content-desc="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/content-desc="//;s/"$//'; }
marker(){ desc "$1" | grep -qiE "$2" && echo 1 || echo 0; }          # 1 = the node is in the dump
lnof()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }             # the line the caret is on
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# resn is resm under a second name: same verdict column (MANUAL unless the app died or crashed);
# the only difference is that the evidence is prefixed NO-SIGNAL. It is not a stronger or weaker row.
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
. "$(dirname "$0")/ux2_exits_pred.sh"   # the UX2-EXITS verdict, tested in ux2_exits_selftest.sh
. "$(dirname "$0")/ux2_menuscroll_pred.sh"   # the UX2-MENUSCROLL verdict, tested in ux2_menuscroll_selftest.sh
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # "x y" of the first node whose text/content-desc matches $2 (ERE) in dump $1; 1 when there is none
  dump_to "$1" || return 1
  # THE READER IS THE LIBRARY'S. The copy here was `<node [^>]*>`, which stops at the first '>' inside an attribute - and a
  # terminal screen's content-desc holds shell redirects, so a node parsed as if it carried nothing. text_attrs_tap carries
  # the quote-aware match, compares the label unescaped the way the screen shows it (a dump writes '>' as '-&gt;'), and
  # answers what this did: the centre of the first matching node, nothing and status 1 when no node matches.
  text_attrs_tap "$OUT/$1.xml" "$2"
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
onscreen() { # dump-name exact-text -> 1 when a node with that text has bounds inside the display
  # TWO QUESTIONS ABOUT THE SAME NODES, AND BOTH ASK THE LIBRARY. The node whose text is exactly this one: text_attrs_bounds
  # takes an attribute=value pair, so `text="X"` selects what `t.group(1) == want` selected and, like that loop, passes over
  # a node that carries no bounds. The display's own width: the root node's box, which is the box the old search took - the
  # first one starting at 0,0.
  local box W l tp r bt
  box=$(text_attrs_bounds "$OUT/$1.xml" "text=\"$2\"" 2>/dev/null) || { echo 0; return 0; }
  W=$(text_attrs_boxes "$OUT/$1.xml" 2>/dev/null | awk '$1 == 0 && $2 == 0 { print $3; exit }')
  read -r l tp r bt <<< "$box"
  if [ "${W:-0}" -gt 0 ] && [ "$l" -ge 0 ] && [ "$r" -le "$W" ] && [ "$bt" -gt "$tp" ]; then echo 1; else echo 0; fi
}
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
adb shell mkdir -p /sdcard/Documents/kpproj; python3 -c "print('\u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645'); print('\u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645')" >> /tmp/sp.py
adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  dismiss_anr anrw 4; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
tree_pick sp.py 8; sleep 3; want_close
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; }
port() { adb shell settings put system user_rotation 0; sleep 3; }
port; adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1; want_close
# palette: open with ctrl+shift+p, tap the on-screen Close; frames before/after
cshift p; sleep 1.5; shot ux2-palette-open; texts ux2-palette-open >/dev/null; P0=$(marker ux2-palette-open 'close palette'); PB=$(lnof ux2-palette-open)
tapt pc '(?i)close palette' || adb shell input tap 1020 175; sleep 1.5; shot ux2-palette-closed; texts ux2-palette-closed >/dev/null
P1=$(marker ux2-palette-closed 'close palette'); key down; sleep 1; texts ux2-palette-after >/dev/null; PA=$(lnof ux2-palette-after); key up; sleep 1
# find: ctrl+f, then close
ctrl f; sleep 1.5; shot ux2-find-open; texts ux2-find-open >/dev/null; F0=$(marker ux2-find-open 'close find'); FB=$(lnof ux2-find-open)
tapt fc '(?i)close find' || adb shell input tap 1030 300; sleep 1.5; shot ux2-find-closed; texts ux2-find-closed >/dev/null
F1=$(marker ux2-find-closed 'close find'); key down; sleep 1; texts ux2-find-after >/dev/null; FA=$(lnof ux2-find-after); key up; sleep 1
# goto: ctrl+g, then close
ctrl g; sleep 1.5; shot ux2-goto-open; texts ux2-goto-open >/dev/null; G0=$(marker ux2-goto-open 'close go to line'); GB=$(lnof ux2-goto-open)
tapt gc '(?i)close go to line' || adb shell input tap 1030 300; sleep 1.5; shot ux2-goto-closed; texts ux2-goto-closed >/dev/null
G1=$(marker ux2-goto-closed 'close go to line'); key down; sleep 1; texts ux2-goto-after >/dev/null; GA=$(lnof ux2-goto-after); key up; sleep 1
# UX2-EXITS measured instead of looked at. Each bar's Close is a contentDescription node, so the dump has it:
# present before the tap (the control - a bar that never opened must not pass), absent after it, and the caret
# then moves one line down, which only happens if the editor has focus and not the bar's own field.
EOK=0; [ "$(panel_ok "$P0" "$P1" "$PB" "$PA" && echo 1 || echo 0)" = 1 ] && \
[ "$(panel_ok "$F0" "$F1" "$FB" "$FA" && echo 1 || echo 0)" = 1 ] && \
[ "$(panel_ok "$G0" "$G1" "$GB" "$GA" && echo 1 || echo 0)" = 1 ] && EOK=1
res UX2-EXITS "palette, find and go-to-line each show an on-screen Close that returns to the editor: the Close node is present before the tap and gone after it, and the caret then moves one line down (focus back in the editor, not in the bar field)" "$EOK" "palette open=$P0 closed=$P1 ln $PB->$PA | find open=$F0 closed=$F1 ln $FB->$FA | goto open=$G0 closed=$G1 ln $GB->$GA"

# ---- portrait menu bar follows the open group (F10, then Right x4 and x8) ----
port; adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1; want_close
alt f; sleep 1.2; texts ux2-ms0 >/dev/null; MOPEN=$(grep -c 'File: Close File' "$OUT/ux2-ms0.xml")
for i in 1 2 3 4; do adb shell input keyevent 22; sleep 0.5; done; sleep 1; shot ux2-menuscroll-r4; texts ux2-ms4 >/dev/null
for i in 1 2 3 4; do adb shell input keyevent 22; sleep 0.5; done; sleep 1.5; shot ux2-menuscroll-r8; texts ux2-ms8 >/dev/null
VI=$(grep -c 'View: Toggle Word Wrap' "$OUT/ux2-ms4.xml"); TI=$(grep -c 'Terminal: New Terminal' "$OUT/ux2-ms8.xml")
TLS=$(onscreen ux2-ms8 'Terminal')
adb shell input keyevent 111; sleep 1
# UX2-MENUSCROLL measured from the dumps. The bar's eleven group labels and the open group's command labels
# are Text nodes, so "View is the open group" is the presence of "View: Toggle Word Wrap" and nothing else.
# The precondition is its own row: if F10 opened no menu there is nothing to scroll, and calling that a FAIL
# of the target would say the scroll is broken when the menu never appeared.
res UX2-MENUSCROLL-PRE "portrait: F10 opens a menu group at all (its File items in the dump)" $([ "${MOPEN:-0}" -ge 1 ] && echo 1 || echo 0) "File items in the dump: ${MOPEN:-0}"
if [ "${MOPEN:-0}" -ge 1 ]; then
  res UX2-MENUSCROLL "portrait: F10 then Right x4 opens the View group and Right x8 opens Terminal with its bar label on screen (item nodes in the dump, label bounds inside the display)" "$(menuscroll_ok "$MOPEN" "$VI" "$TI" "$TLS" && echo 1 || echo 0)" "view items=$VI terminal items=$TI terminal label on screen=$TLS"
else
  resn UX2-MENUSCROLL "not reached: the menu never opened, see UX2-MENUSCROLL-PRE" 0 "menu items in the dump: ${MOPEN:-0}"
fi
# ---- landscape chrome budget: editor top/height with and without the soft keyboard ----
edbounds() { # dump name -> "editor-top editor-height screen-bottom"; 2 when the screen could not be read
  # THE READ IS THE LIBRARY'S, AND ITS REFUSAL IS THIS FUNCTION'S SECOND ANSWER. The two lines that used to be here read
  # the device directly, so a dump that failed left the previous screen on it and this function measured a picture of a
  # state that had already ended - and the caller then did arithmetic on it and wrote a verdict about the chrome.
  dump_to "$1" || return 2
  # THE SCREEN'S BOTTOM IS THE DEEPEST NODE, NOT THE ROOT'S EDGE. A list can report rows below the display, which is why
  # the old reader took the maximum over every node rather than the root's height; text_attrs_boxes lists the same boxes,
  # so the number keeps that meaning instead of quietly becoming the root node's own bottom.
  local H box l t r bt
  H=$(text_attrs_boxes "$OUT/$1.xml" 2>/dev/null | awk '{ if ($4 + 0 > m) m = $4 + 0 } END { print m + 0 }')
  # THE EDITOR'S MARKER IS AN ATTRIBUTE, SO THE SELECTION IS A SUBSTRING: content-desc="Code editor" is what MainActivity
  # puts on the editor View, and text_attrs_bounds answers the box of the first node carrying it.
  box=$(text_attrs_bounds "$OUT/$1.xml" 'content-desc="Code editor"' 2>/dev/null) || { echo "0 0 ${H:-0}"; return 0; }
  read -r l t r bt <<< "$box"
  echo "$t $((bt - t)) ${H:-0}"
}
# A FAILED READ IS NOT THREE EMPTY FIELDS. `read PT0 PE0 PH0 <<< "$(edbounds kb0)"` on a refused read leaves all three
# empty, and `[ "$PT0" -gt 0 ]` on an empty string is a bash error that writes a FAIL about a screen nobody read. ebread
# answers 2 and the two rows below write NO-SIGNAL instead of a verdict.
ebread() { # <dump name> <var> <var> <var> : 2 when the screen could not be read, 0 with the three fields set
  local out rc
  out=$(edbounds "$1"); rc=$?
  [ "$rc" = 2 ] && return 2
  read -r "$2" "$3" "$4" <<< "$out"
}

# ---- portrait: opening the soft keyboard must not move the editor top (only its bottom may shrink) ----
port; adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1; want_close; sleep 1
shot ux2-kb-port-before
if ! ebread kb0 PT0 PE0 PH0; then
  resn UX2-KBSHIFT "not measured: the screen could not be read before the soft keyboard opened" 0 "the dump failed: ${DUMP_REASON:-see kb0.xml}"
else
  adb shell input tap 400 700; sleep 1.5; adb shell input tap 400 700; sleep 2.5; shot ux2-kb-port-after
  if ! ebread kb1 PT1 PE1 PH1; then
    resn UX2-KBSHIFT "not measured: the screen could not be read after the soft keyboard opened" 0 "the dump failed: ${DUMP_REASON:-see kb1.xml}"
  else
    res UX2-KBSHIFT "portrait: editor top is ${PT0}px before and ${PT1}px after the soft keyboard opens (must be equal; editor height ${PE0} -> ${PE1}px)" $([ "$PT0" -gt 0 ] && [ "$PT0" = "$PT1" ] && echo 1 || echo 0) "see ux2-kb-port-before.png ux2-kb-port-after.png"
  fi
fi
adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1
land; adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1; want_close; sleep 1
shot ux2-chrome-land-noime
if ! ebread ch0 T0 EH0 H0; then
  resn UX2-CHROME "not measured: the screen could not be read before the soft keyboard opened in landscape" 0 "the dump failed: ${DUMP_REASON:-see ch0.xml}"
else
  adb shell input tap 800 400; sleep 1.5; adb shell input tap 800 400; sleep 2.5; shot ux2-chrome-land-ime
  if ! ebread ch1 T1 EH1 H1; then
    resn UX2-CHROME "not measured: the screen could not be read with the soft keyboard up in landscape" 0 "the dump failed: ${DUMP_REASON:-see ch1.xml}"
  else
# THE BUDGET IS dp, NOT A PERCENTAGE. A percentage of the height measures the screen: the same chrome passes on a
# taller display and fails on a shorter one, which is the defect the matrix's terminal-open row carried until it was
# converted. The budget comes from lib/chrome_budget.inc.sh, the same definition the matrix row reads, so the two
# cannot drift. Both measurements are reported, keyboard down and keyboard up, because they can differ and a single
# number would hide which one moved.
DEN=$(adb shell wm density | grep -o '[0-9]*' | tail -1)
DENN=$DEN; case $DENN in ''|*[!0-9]*) DENN=160; DPSRC="density ${DEN:-unknown} unreadable, assumed 160" ;; *) DPSRC="density $DEN" ;; esac
DP0=$(( T0 * 160 / DENN )); DP1=$(( T1 * 160 / DENN ))
res UX2-CHROME "landscape: chrome above the editor is ${DP0}dp (${T0}px of ${H0}px) without the keyboard and ${DP1}dp (${T1}px of ${H1}px) with it; editor height ${EH0}px / ${EH1}px; $DPSRC; target top chrome <= ${CHROME_BUDGET_DP}dp" $([ "$T0" -gt 0 ] && [ "$DP0" -le "$CHROME_BUDGET_DP" ] && [ "$DP1" -le "$CHROME_BUDGET_DP" ] && echo 1 || echo 0) "see ux2-chrome-land-noime.png ux2-chrome-land-ime.png"
  fi
fi
adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1
# ---- overlays stay inside the editor: a foldable row half above the top edge must not draw into the menu bar (landscape, keyboard up) ----
land; adb shell dumpsys input_method | grep -q 'mInputShown=true' || { adb shell input tap 800 300; sleep 1.5; }
goto 1; sleep 1; adb shell input swipe 600 360 600 240 900; sleep 1.5; shot ux2-clip-arrow; texts ux2-clip-arrow >/dev/null
# THE BAND IS THE MENU BAR'S OWN, AND THE COLUMN IS THE EDITOR'S OWN - NOT A SCREEN CONSTANT SCALED BY W/2400. The old
# sampler multiplied a hardcoded band (x 150-200, y 88-122 at 2400 wide) by the screenshot's width, so its y moved with
# the width: a landscape window whose menu bar sits lower put the sampled band in the editor, and one whose bar sat
# higher sampled the status bar. Both read as a product verdict. The dump's bounds and the screenshot are the same frame
# in the same pixels - screencap returns device pixels - so nothing here is scaled.
CL=$(python3 - "$OUT/ux2-clip-arrow.png" "$OUT/ux2-clip-arrow.xml" <<'PYX'
import sys, re, html
try:
    from PIL import Image
    im = Image.open(sys.argv[1]).convert('RGB'); W, H = im.size
except Exception:
    print(-1); sys.exit()
x = open(sys.argv[2], errors='ignore').read()
LAB = re.compile(r'^(File|Settings|Edit|Search|View|Go|Code|Run|Terminal|Git|Remote)$')
items = []; ed = None
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    a = list(map(int, b.groups()))
    t = re.search(r' text="([^"]*)"', n)
    if t and LAB.match(html.unescape(t.group(1))): items.append(a)
    c = re.search(r'class="([^"]*)"', n)
    if c and 'CodeEditor' in c.group(1):
        ed = a[0] if ed is None else min(ed, a[0])
# THE BAND IS THE TOPMOST ROW OF MENU ITEMS, not every node whose text matches. The rail carries Search, Git, Run and
# Settings too, so a union over all of them covers most of the screen and every pixel counts as a leak - which is exactly
# what this sampler did on the first try (17,037 bright px on a frame with no leak at all). The menu bar is the row at
# the smallest y, so the items are clustered by y and the topmost cluster is the bar.
if not items or ed is None or ed <= 0:
    print(-1); sys.exit()
items.sort(key=lambda a: a[1])
top = items[0][1]
band = [a for a in items if abs(a[1] - top) <= 20]
l = min(a[0] for a in band); r = max(a[2] for a in band); t = min(a[1] for a in band); bt = max(a[3] for a in band)
def in_item(px):
    return any(a[0] <= px <= a[2] for a in band)
bad = 0
for px in range(max(l, ed), min(W, r, ed + 90)):
    if in_item(px): continue
    for py in range(max(0, t), min(H, bt)):
        rr, gg, bb = im.getpixel((px, py))
        if max(rr, gg, bb) > 110: bad += 1
print(bad)

PYX
)
resm UX2-CLIPARROW "landscape + keyboard, editor scrolled so a foldable row sits half above its top edge: no bright pixels (fold arrow) in the menu bar's own band, sampled in the gutter beside the editor's own left edge (bright px $CL; -1 = the bar or the editor was not in the dump, so nothing was measured)" 1 "ux2-clip-arrow.png ux2-clip-arrow.xml (the band and the editor edge the sample came from)"
adb shell dumpsys input_method | grep -q 'mInputShown=true' && adb shell input keyevent 4; sleep 1
# ---- Settings panel scrolled to its last row, landscape ----
adb shell input tap 60 855; sleep 2; shot ux2-settings-land-top
for i in 1 2 3 4 5 6; do adb shell input swipe 1300 850 1300 250 200; sleep 0.5; done; shot ux2-settings-land-bottom
resm UX2-SETTINGS "landscape: Settings panel scrolled to its last row, nothing clipped by the nav bar (ux2-settings-land-bottom.png)" 1 "see ux2-settings-land-top.png ux2-settings-land-bottom.png"
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
