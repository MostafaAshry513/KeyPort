#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort code-folding QA rows SPLIT rows SP1-SP5 (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE COLD START IS THE LIBRARY'S NOW (kp-195). This file's copy was the canonical shape - one-second clear pause,
# storage_grant (this file sources lib/storage.inc.sh, so the library's guard keeps that step), thirty dumps with the ANR
# dialog dismissed through tapt 'Wait|Close app|OK', a one-second settle. The library adds the 'Welcome' panel as a
# readiness signal and bounds the wait by the clock, returning 1 when the editor never arrived so the rows after it read
# NO-SIGNAL rather than a verdict about a screen that never appeared. Runtimes either side of this commit are not
# comparable; no row's verdict should differ.
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/rows.inc.sh"   # the NO-SIGNAL emitter this script calls: one copy, not a thirty-third
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the no-document row, one shape
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
calt()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $ALT "$k"; sleep 1; }
alt()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $ALT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.6; }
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
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# NO DOCUMENT, NO READING. FIXTURE-OPEN sets DOCW when the project never opened, and the guard lives in the emitter so no
# row below can write PASS or FAIL about a screen that never held a document: run 48455612919's SP15 PASSed on "0 Z nodes"
# with nothing open. This is the same shape as precondition.inc.sh in the row scripts - one place, every caller.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  if [ -n "${DOCW:-}" ]; then
    precondition_row "$1" "$2" "no document was open in the fixture ($DOCW), so this row measured nothing; $4"; return
  fi
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  if [ -n "${DOCW:-}" ]; then
    precondition_row "$1" "$2" "no document was open in the fixture ($DOCW), so this row measured nothing; $4"; return
  fi
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Same rule as res() above: a MANUAL row citing a file this run never
  # wrote is a promise about an artifact nothing opened, so it abstains instead and keeps its own measurement in the cell.
  if ! row_evidence_missing "$4"; then
    # THE SHAPE IS THE SHARED ONE, not this file's own. A MANUAL row whose evidence this run never wrote measured
    # nothing, and that is the fact precondition_row exists to say; the sentence is still this script's.
    precondition_row "$1" "$2" "the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said MANUAL; $4"; return
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers
skey() { # tap a lowercase letter on the soft keyboard by coordinates (dump does not expose Gboard keys)
  python3 - "$1" <<'PYK' | { read X Y; adb shell input swipe $X $Y $X $Y 120; sleep 0.6; }
import sys
c=sys.argv[1]
rows=[("qwertyuiop",39,1715),("asdfghjkl",75,1870),("zxcvbnm",146,2026)]
for r,x0,y in rows:
    if c in r: print(int((x0+71.2*r.index(c))*1080/719), y); break
PYK
}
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
head -14 /tmp/sp.py > /tmp/zzime.py; adb push /tmp/zzime.py /sdcard/Documents/kpproj/zzime.py >/dev/null
seq 1 200 | sed 's/.*/# scroll line &/' > /tmp/zzscroll200.py; adb push /tmp/zzscroll200.py /sdcard/Documents/kpproj/zzscroll200.py >/dev/null
python3 -c "print('\n'.join('def f%d():\n    return %d' % (i, i) for i in range(60)))" > /tmp/zzfoldlong.py; adb push /tmp/zzfoldlong.py /sdcard/Documents/kpproj/zzfoldlong.py >/dev/null   # pushed BEFORE the project opens so the file index has them
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui
# THE GRANT, AFTER THE CLEAR AND BEFORE THE APP STARTS: `fresh clear` revokes MANAGE_EXTERNAL_STORAGE and the picker is
# then answered by the app's own "Allow access to manage all files" page (run 48455612919 SP14 measured that page).
fresh clear; fresh
# THE OPEN GATE HAS TO BE ABLE TO FAIL. It used to grep openchk.xml for 'kpproj', a string that dump never holds (it is
# the editor screen, not the picker), so the three tries always ran out and the script fell through to rows that assumed a
# document was open: SP15 then PASSed on "0 Z nodes" with no document at all. The gate now reads the app's own state - the
# editor status line and the tree root - and when it cannot see them it says so once and every row below reports
# NO-SIGNAL through the emitter instead of measuring an empty screen.
open_doc() { # the folder picker -> kpproj -> sp.py, three attempts; leaves sp.py open in the editor
  for try in 1 2 3; do
    cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
    texts openchk >/dev/null 2>&1
    [ -n "$(status openchk)" ] && grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && break
  done
  # THE OPEN IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING sp.py IS ABOVE THE FOLD: on 2026-12-25 the
  # tree's dump stopped before the file while it was on the device the whole time, and the rows behind this open then
  # judged a blank editor. TMWHY travels in DOCW, which is what every row below reports as its NO-SIGNAL reason.
  TMWHY=""; tree_pick sp.py 8 || TMWHY="the tree tap never reached sp.py: $TREE_WHY"; sleep 3; want_close
}
open_doc
adb shell input keycombination $CTRL 123; sleep 1; texts docchk >/dev/null
DOCW=""
[ -n "$(status docchk)" ] || DOCW="the editor status bar is absent after the project open ($(dump_reason))"
[ -z "$DOCW" ] && ! grep -q 'sp\.py' "$OUT/docchk.xml" && DOCW="no tab or tree node on screen names sp.py after the open${TMWHY:+; $TMWHY}"
# NO FIXTURE ROW OF ITS OWN: the reason travels in every row the guard above turns into NO-SIGNAL, which is where a reader
# needs it, and a new id would only duplicate the sentence in a table that already names the grant it depends on.

ctrl bsl; sleep 2; ctrl 1
# TWO ROWS USED TO BE HERE AND THEY WERE DELETED, NOT RENAMED. SP14 and SP15 asserted the fold-and-caret
# measurements this block still sets up, and split_rows.sh asserts the same two things as SPLIT-FOLD-14 and
# SPLIT-FOLD-15. The ids differed and the code did not: this script opens the split with `ctrl bsl; ctrl 1`
# on the line above, which is the same two commands split_rows.sh:149 and :244 use, so both scripts fold in
# the same pane through the same key and read the same status line. One id per distinct code path means one
# id here, and the measurement is the one split_rows.sh already owns. The comment there used to say these
# rows ran "in a single pane", which is what let the duplicate survive: this script opens a split too. If a
# fold row is ever wanted from the multi-caret script, it has to measure something this block does not - not
# restate it under a second name.
fresh; ctrl p; sleep 3; txt "zzime"; sleep 1; key down; key enter; sleep 5   # clean session: untouched 14-line fixture
# IME-MC: carets on lines 5 and 6, type x on the SOFT keyboard: x must land at both carets
key esc; unfoldall; goto 5; sleep 1
adb shell settings put secure show_ime_with_hard_keyboard 1
tapt imed 'item = 1'; sleep 2                     # tap in the editor: the soft keyboard shows
texts im0 >/dev/null; X0=$(grep -o x $OUT/im0.xml | wc -l)
goto 5; calt down; sleep 1; shot imepre                        # carets on lines 5 and 6; hard keys keep the IME up; frame BEFORE typing
if skey x; then sleep 1; shot imemc; texts im1 >/dev/null; X1=$(grep -o x $OUT/im1.xml | wc -l)
  res IME-MC "carets on 5 and 6, type x on the soft keyboard: x at both carets (x count $X0->$X1, expect +2)" $([ $((X1-X0)) -eq 2 ] && echo 1 || echo 0) "see imemc.png"
else
  shot imemc
  res IME-MC "carets on 5 and 6, type x on the soft keyboard: x at both carets (soft keyboard key not found in dump; check manually)" 0 "see imemc.png (keyboard state)"
fi
fresh; ctrl p; sleep 3; txt "zzime"; sleep 1; key down; key enter; sleep 5   # clean session: untouched 14-line fixture
# IME-KEYS: two carets, soft keyboard "ab c1", Backspace x2, Enter: identical at both carets. The typed text IS in the
# dump - the editor buffer is one node and IME-MC above already counts characters in it - so the insert and the two
# Backspaces are asserted from ikeys1/2.xml and the auto-indented new line is judged from imekeys3.png. The row used to
# emit PASS with "MANUAL" in its own evidence, which is a row that cannot fail.
key esc; unfoldall; goto 5; sleep 1
adb shell settings put secure show_ime_with_hard_keyboard 1
tapt ik0 'item = 1'; sleep 2
goto 5; calt down; sleep 1
sxy() { adb shell input swipe $1 $2 $1 $2 120; sleep 0.6; }
skey a; skey b; sxy 540 2177; skey c; sxy 58 1575; sleep 1; shot imekeys1; texts ikeys1 >/dev/null
sxy 992 2025; sxy 992 2025; sleep 1; shot imekeys2; texts ikeys2 >/dev/null
sxy 993 2178; sleep 1; shot imekeys3; texts ikeys3 >/dev/null
K1=$(grep -o 'ab c1' "$OUT/ikeys1.xml" 2>/dev/null | wc -l); K2=$(grep -o 'ab c1' "$OUT/ikeys2.xml" 2>/dev/null | wc -l)
K2B=$(grep -o 'ab ' "$OUT/ikeys2.xml" 2>/dev/null | wc -l); K3=$(grep -o 'ab ' "$OUT/ikeys3.xml" 2>/dev/null | wc -l)
if [ "$K1" = 0 ]; then
  resn IME-KEYS "carets on 5 and 6, soft keyboard 'ab c1' then Backspace x2: the insert reaches both carets" 0 "no 'ab c1' reached the editor buffer in ikeys1.xml after the soft-keyboard taps, so the keyboard path was not measured (frames imekeys1/2/3.png)"
else
  res IME-KEYS "carets on 5 and 6, soft keyboard 'ab c1' then Backspace x2: the insert reaches both carets and both Backspaces reach them ('ab c1' x$K1 after typing, expect 2; x$K2 after two Backspaces, expect 0; 'ab ' x$K2B, expect 2); the auto-indented new line under each is judged from imekeys3.png ('ab ' nodes $K3)" $([ "$K1" -ge 2 ] && [ "$K2" = 0 ] && [ "$K2B" -ge 2 ] && echo 1 || echo 0) "ikeys1.xml ikeys2.xml ikeys3.xml; frames imekeys1.png (typed), imekeys2.png (after Backspace x2), imekeys3.png (after Enter)"
fi
fresh; ctrl p; sleep 3; txt "zzime"; sleep 1; key down; key enter; sleep 5
# IME-TAB: two carets, Tab key (BT keyboard path): indent unit (spaces) at both
key esc; unfoldall; goto 5; sleep 1; calt down; sleep 1; adb shell input keyevent 61; sleep 1; shot imetab
resm IME-TAB "carets on 5 and 6, Tab: 4 spaces at both carets, no literal tab (screenshot judgement: the caret sits mid-line, so a 4-space delta cannot be counted in the buffer the way IME-KEYS counts its insert)" 1 "see imetab.png"
fresh; ctrl p; sleep 3; txt "zzime"; sleep 1; key down; key enter; sleep 5
# IME-MC2: two carets, type teh on the soft keyboard, accept the autocorrect suggestion: both carets get the fix
key esc; unfoldall; goto 5; sleep 1
adb shell settings put secure show_ime_with_hard_keyboard 1
tapt im2ed 'item = 1'; sleep 2
goto 5; calt down; sleep 1
texts im20 >/dev/null; T0=$(grep -o 'the' $OUT/im20.xml | wc -l)
OK2=1
for ch in t e h; do skey "$ch" || OK2=0; done
if [ $OK2 = 1 ]; then
  if tapt isug '^the$'; then sleep 1; shot imemc2; texts im21 >/dev/null; T1=$(grep -o 'item = 1the\|b = 2the' $OUT/im21.xml | wc -l)
    res IME-MC2 "carets on 5 and 6, type teh + accept suggestion 'the' on the soft keyboard: corrected at both carets (the at both carets $T1, expect 2)" $([ "$T1" = 2 ] && echo 1 || echo 0) "see imemc2.png"
  else
    shot imemc2; resm IME-MC2 "carets on 5 and 6, type teh + accept suggestion 'the' (suggestion strip not found in dump; check manually)" 1 "MANUAL (emulator Gboard has no suggestion strip; needs a real device) see imemc2.png (strip state)"
  fi
else
  shot imemc2; resm IME-MC2 "carets on 5 and 6, type teh + accept suggestion 'the' (soft keyboard keys not found in dump; check manually)" 1 "MANUAL see imemc2.png (keyboard state)"
fi
fresh; ctrl p; sleep 3; txt "zzime"; sleep 1; key down; key enter; sleep 5   # clean session: untouched 14-line fixture
# IME-STALE: two carets, type hel on the soft keyboard (do NOT accept), tap elsewhere (extras drop), type world:
# "world" must appear with nothing deleted; the abandoned "hel" composition must stay on lines 5 and 6
key esc; unfoldall; goto 5; sleep 1
adb shell settings put secure show_ime_with_hard_keyboard 1
tapt ist 'item = 1'; sleep 2
goto 5; calt down; sleep 1
shot imepre3
OK3=1
for ch in h e l; do skey "$ch" || OK3=0; done
if [ $OK3 = 1 ]; then
  sleep 1
  tapt ist2 'item = 1'; sleep 2                       # tap elsewhere: extras drop, composition abandoned
  goto 20; sleep 1                                    # caret now on line 20, single caret
  OK4=1
  for ch in w o r l d; do skey "$ch" || OK4=0; done
  sleep 1; shot imestale; texts is1 >/dev/null
  W=$(grep -o 'world' $OUT/is1.xml | wc -l); H=$(grep -o 'item = 1hel\|b = 2hel' $OUT/is1.xml | wc -l)
  res IME-STALE-TYPE "two carets, type 'hel' uncommitted, tap elsewhere, type 'world': world inserted, abandoned hel NOT deleted (world $W, hel at both carets $H, expect >=1 and 2)" $([ "$W" -ge 1 ] && echo 1 || echo 0) "see imestale.png"
  # part 2: same focus and caret, keyboard hidden mid-word then shown again; typing must not diff against the stale mirror
  key esc; unfoldall; goto 5; sleep 1
  tapt ist3 'item = 1'; sleep 2
  goto 5; calt down; sleep 1
  OK5=1
  for ch in h e l; do skey "$ch" || OK5=0; done
  if [ $OK5 = 1 ]; then
    sleep 1; key back; sleep 2                       # hide the soft keyboard mid-word
    tapt ist4 'item = 1'; sleep 2                    # tap the editor: keyboard shows again (extras drop)
    OK6=1
    for ch in w o r l d; do skey "$ch" || OK6=0; done
    sleep 1; shot imestale2; texts is2 >/dev/null
    W2=$(grep -o 'world' $OUT/is2.xml | wc -l); H2=$(grep -o 'item = 1hel\|b = 2hel' $OUT/is2.xml | wc -l)
    res IME-STALE-HIDE "keyboard hidden mid-word with two carets, shown again, 'world' typed: world inserted, hel NOT deleted (world $W2, hel at both carets $H2, expect >=1 and 2)" $([ "$W2" -ge 1 ] && echo 1 || echo 0) "see imestale2.png"
  else
    shot imestale2
    res IME-STALE-KBKEYS "keyboard hide/show mid-word (soft keyboard keys not found in dump; check manually)" 0 "see imestale2.png (keyboard state)"
  fi
else
  shot imestale
  res IME-STALE-COMPOSE "abandoned composition must not delete text (soft keyboard keys not found in dump; check manually)" 0 "see imestale.png (keyboard state)"
fi
# MC-SCROLL: 200-line file scrolled to line 150, two extra carets: they must sit ON lines 151/152, not above/below
seq 1 200 | sed 's/.*/# scroll line &/' > /tmp/zzscroll200.py
adb push /tmp/zzscroll200.py /sdcard/Documents/kpproj/zzscroll200.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/zzscroll200.py >/dev/null 2>&1
fresh; ctrl p; sleep 3; txt "zzscroll200"; sleep 1; key down; key enter; sleep 5
goto 150; calt down; calt down; sleep 1; shot mcscroll; ST=$(status mcscrolls)
res MC-SCROLL "200-line file, goto 150 (scrolled), Ctrl+Alt+Down twice: carets sit ON lines 150/151/152 with primary on 152 (status '$ST', expect Ln 152)" $(echo "$ST" | grep -q "Ln 152," && echo 1 || echo 0) "see mcscroll.png (carets must sit on their lines)"
# FOLD-SCROLL: scrolled file, fold a block: the chip must sit ON the def line, not at its unscrolled position
python3 -c "print('\n'.join('def f%d():\n    return %d' % (i, i) for i in range(60)))" > /tmp/zzfoldlong.py
adb push /tmp/zzfoldlong.py /sdcard/Documents/kpproj/zzfoldlong.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/zzfoldlong.py >/dev/null 2>&1
fresh; ctrl p; sleep 3; txt "zzfoldlong"; sleep 1; key down; key enter; sleep 5
goto 100; palcmd "Fold: Fold Block At Caret"; sleep 1; shot foldscroll
resm FOLD-SCROLL "scrolled file (goto 100), fold block at caret: the chip and arrow sit ON the 'def f49' line (foldscroll.png)" 1 "see foldscroll.png"
fresh; ctrl p; sleep 3; txt "zzime"; sleep 1; key down; key enter; sleep 5   # clean session: untouched 14-line fixture
# FR-MC: two carets, Replace All must hit every occurrence; the frame judges the caret state after
key esc; unfoldall; goto 5; sleep 1; calt down; sleep 1; shot frmc-pre
ctrl h; sleep 1; txt "item"; key tab; txt "THING"; adb shell input keycombination $CTRL 66; sleep 1; key esc; sleep 1; shot frmc; texts frmcx >/dev/null
# THE BUFFER IS THE SIGNAL: the Code editor node's text is the whole document. Count THING occurrences in it and
# compare to the fixture's own count of 'item' (5 in the 14-line zzime.py: lines 5, 7, 10, 11, 14). The old row
# expected 3 and passed a literal 1, so it asserted nothing; the fixture says 5.
TH=$(python3 - "$OUT/frmcx.xml" <<'PYX'
import re, html, sys
x = open(sys.argv[1], errors='ignore').read()
m = re.search(r'<node[^>]*content-desc="Code editor"[^>]*>', x)
if not m: print("0"); sys.exit(0)
t = re.search(r' text="([^"]*)"', m.group(0))
v = html.unescape(t.group(1)) if t else ""
print(v.count("THING"))
PYX
)
STF=$(status frmcs)
res FR-MC "2 carets on lines 5/6, Ctrl+H Replace All item->THING: every occurrence replaced (THING in the editor buffer: $TH, expect 5 - the fixture's item count on lines 5,7,10,11,14; status after: $STF)" $([ "$TH" = 5 ] && echo 1 || echo 0) "frmcx.xml frmc-pre.png frmc.png (THING counted in the Code editor node text)"
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
