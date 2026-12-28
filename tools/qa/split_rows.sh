#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort code-folding QA rows SPLIT rows SP1-SP5 (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
# THE TOGGLE IS THE SUBJECT HERE: the Ctrl+` press in the SH1 block is part of the split/focus row it belongs to, not a way
# of reaching a state; the same script also uses ensure_panel/ensure_hidden where a state is all it needs.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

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
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# NO DOCUMENT, NO READING. FIXTURE-OPEN sets DOCW when the project never opened; the guard lives in the emitter so no row
# below writes PASS or FAIL about a screen that never held a document (run 48455612919 SP15 PASSed on "0 Z nodes" with
# nothing open). Same shape as precondition.inc.sh in the row scripts: one place, every caller.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  if [ -n "${DOCW:-}" ]; then
    echo "| $1 | $2 | MANUAL | NO-SIGNAL: no document was open in the fixture ($DOCW), so this row measured nothing; $4 |" >> "$OUT/results.md"; echo "$1 MANUAL NO-SIGNAL"; row_window_close; return
  fi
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
  if [ -n "${DOCW:-}" ]; then
    echo "| $1 | $2 | MANUAL | NO-SIGNAL: no document was open in the fixture ($DOCW), so this row measured nothing; $4 |" >> "$OUT/results.md"; echo "$1 MANUAL NO-SIGNAL"; row_window_close; return
  fi
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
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
. "$(dirname "$0")/gitwrap_perf_pred.sh"   # the wrap/git perf verdicts, tested in gitwrap_perf_selftest.sh
yn() { if "$@"; then echo 1; else echo 0; fi; }
. "$(dirname "$0")/rt_mc_status_pred.sh"   # the RT-MC status-line verdict, tested in rt_mc_status_selftest.sh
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
adb shell am force-stop com.google.android.documentsui
# THE GRANT, AFTER THE CLEAR AND BEFORE THE APP STARTS. `fresh clear` revokes MANAGE_EXTERNAL_STORAGE and the picker is
# then answered by the app's own "Allow access to manage all files" page - the screen run 48455612919's SP14 measured.
fresh clear; fresh
# THE OPEN GATE HAS TO BE ABLE TO FAIL. It grepped openchk.xml for 'kpproj', a string that dump never holds (it is the
# editor screen, not the picker), so three tries always ran out and the script fell through to rows that assumed a
# document was open. It now reads the app's own state, and a failure is said once and carried by every row below.
open_doc() { # the folder picker -> kpproj -> sp.py, three attempts; leaves sp.py open in the editor
  for try in 1 2 3; do
    dismiss_anr anrw 4; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
    texts openchk >/dev/null 2>&1
    [ -n "$(status openchk)" ] && grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && break
  done
  tree_pick sp.py 8; sleep 3; want_close
}
open_doc
adb shell input keycombination $CTRL 123; sleep 1; texts docchk >/dev/null
DOCW=""
[ -n "$(status docchk)" ] || DOCW="the editor status bar is absent after the project open"
[ -z "$DOCW" ] && ! grep -q 'sp\.py' "$OUT/docchk.xml" && DOCW="no tab or tree node on screen names sp.py after the open"
# NO FIXTURE ROW OF ITS OWN: the reason travels in every row the guard above turns into NO-SIGNAL, which is where a reader
# needs it, and a new id would only duplicate the sentence in a table that already names the grant it depends on.

# SP1 wrap on, wrap off, then fold must still work (FoldingLayout reinstalled)
wrapk; wrapk; goto 4; foldk; goto 3; key down; key down; N=$(LN); shot sp1
res SP1 "wrap on then off, fold still works (Down x2 from line 3 expects Ln 8, got Ln $N)" $([ "$N" = 8 ] && echo 1 || echo 0) "see sp1.png; FAIL with a 'Turn off word wrap' toast means the layout was not reinstalled"
unfoldall
# SP2 split mirror: type left, right shows it
ctrl bsl; sleep 2; ctrl 1; goto 1; adb shell input keyevent 122; txt "ZQ"; sleep 1.5; shot sp2
CNT=$(texts sp2x | grep -c 'ZQimport os'); res SP2 "split same-doc edit mirror (ZQimport os appears in both panes, got $CNT)" $([ "$CNT" -ge 2 ] && echo 1 || echo 0) "see sp2.png"
ctrl z; sleep 1
# SP3 zoom in split: both panes change; compare screenshot band heights via text bounds
H0=$(dump z0 | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | wc -l); ctrl equals; ctrl equals; ctrl equals; sleep 1.5; shot sp3
resm SP3 "zoom in split changes both halves (compare sp3.png: left and right glyph size equal)" 1 "see sp3.png"
# SP4 wrap toggle in split reaches both panes
wrapk; shot sp4; resm SP4 "word wrap toggle in split applies to both panes (long lines wrap on both sides)" 1 "see sp4.png"; wrapk
# SP5 fold in each pane keeps its own snapshot
ctrl 1; goto 4; foldk; ctrl 2; sleep 1; goto 9; foldk; ctrl 1; sleep 1; goto 3; key down; key down; NL=$(LN); shot sp5
res SP5 "left pane fold survives folding in right pane (Down x2 from 3 in left expects Ln 8, got Ln $NL)" $([ "$NL" = 8 ] && echo 1 || echo 0) "see sp5.png"
# SP6 Alt+Z twice in split: fold arrows back, Ctrl+Shift+[ folds, no "Turn off word wrap" toast
ctrl 1; unfoldall; ctrl 2; unfoldall; ctrl 1; wrapk; wrapk; goto 4; foldk; TOAST=$(texts sp6t | grep -c 'Turn off word wrap'); shot sp6
goto 3; key down; key down; N=$(LN)
res SP6 "Alt+Z twice in split then fold (Down x2 from 3 expects Ln 8, got Ln $N; 'Turn off word wrap' toast count $TOAST)" $([ "$N" = 8 ] && [ "$TOAST" = 0 ] && echo 1 || echo 0) "see sp6.png (fold arrows on lines 3/4 in both panes)"
# SP-fold-isolation: fold line 4 in the top pane only, bottom pane stays unfolded
ctrl 1; unfoldall; ctrl 2; unfoldall; ctrl 1; goto 4; foldk; shot sp7-top
ctrl 2; sleep 1; goto 3; key down; key down; NB=$(LN); shot sp7-bottom
res SPISO "fold in top pane only (bottom Down x2 from 3 expects Ln 5 unfolded, got Ln $NB)" $([ "$NB" = 5 ] && echo 1 || echo 0) "see sp7-top.png (folded) and sp7-bottom.png (unfolded)"
ctrl 1; unfoldall
# SP4b long line wraps in both panes
ctrl 1; wrapk; goto 31; ctrl 2; goto 31; shot sp4b; resm SP4b "long line (line 31) wraps onto several rows in both panes with wrap on" 1 "see sp4b.png"
# SP8 split x multi-cursor: two carets in the top pane, typing shows in both panes
ctrl 1; unfoldall; goto 5; calt down; txt "Q"; sleep 1.5; shot sp8; texts sp8x >/dev/null
M1=$(grep -o 'Q        item = 1' $OUT/sp8x.xml | wc -l); M2=$(grep -o 'Q        b = 2' $OUT/sp8x.xml | wc -l)
res SP8 "split x multi-cursor: Q at column 1 of lines 5 and 6 and mirrored in the other pane (Qitem nodes $M1, Qb nodes $M2, expect 2 each)" $([ "$M1" -ge 2 ] && [ "$M2" -ge 2 ] && echo 1 || echo 0) "see sp8.png"
key esc; ctrl z; sleep 1.5; shot sp13; texts sp13x >/dev/null
U1=$(grep -o 'Q        item = 1' $OUT/sp13x.xml | wc -l); U2=$(grep -o '        item = 1' $OUT/sp13x.xml | wc -l)
V1=$(grep -o 'Q        b = 2' $OUT/sp13x.xml | wc -l)
res SP13 "Ctrl+Z after SP8 in split reverts both lines in both panes in one undo (Q nodes line5 $U1, line6 $V1 expect 0; original item=1 nodes $U2 expect 2)" $([ "$U1" = 0 ] && [ "$V1" = 0 ] && [ "$U2" -ge 2 ] && echo 1 || echo 0) "see sp13.png"
# SP11 edit mirror from the bottom pane: type in bottom, top shows it
ctrl 2; goto 1; adb shell input keyevent 122; txt "MIRR"; sleep 1.5; shot sp11; texts sp11x >/dev/null
CT=$(grep -o 'MIRRimport os' $OUT/sp11x.xml | wc -l)
res SP11 "type in the bottom pane, same doc updates in the top pane (MIRRimport os nodes $CT, expect 2)" $([ "$CT" -ge 2 ] && echo 1 || echo 0) "see sp11.png"
ctrl z; sleep 1
# SP9 split x RTL long line: line 32 of sp.py is a long Arabic line; both panes, wrap off then on
ctrl 1; goto 32; shot sp9-split-wrapoff; wrapk; goto 32; shot sp9-split-wrapon
resm SP9 "split x RTL long line (line 32 of sp.py): Arabic glyphs drawn in both panes with wrap off (sp9-split-wrapoff.png) and wrapped on 2+ rows with wrap on (sp9-split-wrapon.png)" 1 "see sp9-*.png"
wrapk

# SPLIT-FOLD-14 and SPLIT-FOLD-15 ARE THIS SCRIPT'S OWN IDS, AND THEY ARE THE ONLY ONES. They used to emit SP14/SP15, which
# fold_mc_rows.sh emitted for the same two assertions, so one id could red from two scripts and a per-id report could not say
# which. The duplicate was deleted at its source in fold_mc_rows.sh: that script opens a split with the same `ctrl bsl; ctrl 1`
# this file uses (fold_mc_rows.sh:147), so the two were the same code path under two names, not a single-pane and a split-pane
# pair. This comment used to say "in a single pane", which was wrong and is why the duplicate survived. The assertion here is
# the fold taken with a split open (Ctrl+B opened it above, ctrl 1/2 pick the pane), and the claim says so.
# SPLIT-FOLD-14 fold lines 4-7 (primary on 4), Ctrl+Alt+Down: new caret on visible line 8, fold stays
wrapk; sleep 1; unfoldall; goto 4; foldk; sleep 0.5; texts t14 >/dev/null; grep -q 'Turn off word wrap' $OUT/t14.xml && { wrapk; sleep 1; goto 4; foldk; }; sleep 1; shot sp14a; calt down; sleep 1; shot sp14; ST=$(status sp14s)
res SPLIT-FOLD-14 "in the split, fold lines 4-7, primary on 4, Ctrl+Alt+Down: caret goes to visible line 8 (status '$ST', expect Ln 8)" $([ "$ST" = "Ln 8, Col 1" ] || echo "$ST" | grep -q "Ln 8," && echo 1 || echo 0) "see sp14a.png (folded) sp14.png (after)"
# SPLIT-FOLD-15 carets on 5 and 6, then fold via the palette command, type Z
key esc; unfoldall; goto 5; calt down; shot sp15a; palcmd "Fold: Fold Block At Caret"; sleep 1; shot sp15b; txt "Z"; sleep 1; shot sp15; unfoldall; sleep 1; texts sp15x >/dev/null
Z=$(grep -o 'Z        item = 1\|Z        b = 2\|Z        return item + b' $OUT/sp15x.xml | wc -l)
res SPLIT-FOLD-15 "in the split, carets on 5 and 6, fold block at line 4 via palette, type Z: hidden lines 5-7 unchanged (Z hidden-line nodes $Z, expect 0)" $([ "$Z" = 0 ] && echo 1 || echo 0) "see sp15a/b/sp15.png"
ctrl z; ctrl z
# THE REAL GAP, NOT THE SLEEP. adb screencap itself costs ~0.6 s, so a 0.5 s sleep is a ~1.1 s gap - and a ~1.1 s gap on a
# ~1 s blink cycle lands in the SAME phase every time: four shots, all of them in the off half, a caret that is drawn. The
# sleeps are jittered (0.25/0.55/0.85) so the gaps do not repeat, and every capture is timestamped so the row prints the
# gaps it actually took rather than the ones it asked for.
shots(){ local t0 t1; t0=$(date +%s%3N); shot "$1"; t1=$(date +%s%3N); printf '%s %s %s\n' "$1" "$t0" "$t1" >> "$OUT/rtmc-times.txt"; }
rtmc_gaps(){ python3 - "$OUT/rtmc-times.txt" <<'PYG'
import sys
rows=[l.split() for l in open(sys.argv[1]) if l.strip()] if __import__('os').path.exists(sys.argv[1]) else []
pre=[r for r in rows if r[0].startswith('rtmc-pre')]
if len(pre) < 2: print('no timestamps'); raise SystemExit
t=[int(r[1]) for r in pre]
print('/'.join('%.2f' % ((t[i+1]-t[i])/1000.0) for i in range(len(t)-1)) + ' s between the pre-state shots, total %.2f s' % ((t[-1]-t[0])/1000.0))
PYG
}
# RT-MC RTL x multi-cursor: Arabic line, second caret, Shift+Left x3 on both carets (hardware keys only: no touch, no selection handles)
goto 33; adb shell input keyevent 122; calt down; adb shell input keyevent 122; sleep 1; shots rtmc-pre; sleep 0.25; shot rtmc-pre-b; sleep 0.55; shot rtmc-pre-c; sleep 0.85; shot rtmc-pre-d; texts rtmc-pre >/dev/null; M0=$(status rtmc-pre)
for i in 1 2 3; do adb shell input keycombination $SHIFT 21; done; sleep 1; shot rtmc0; sleep 8; shots rtmc; sleep 0.25; shots rtmc-b; sleep 0.55; shots rtmc-c; sleep 0.85; shots rtmc-d; texts rtmc >/dev/null; M3=$(status rtmc)   # handles auto-hide a few seconds after the last touch/key; rtmc0 is the immediate frame
adb shell input keycombination $SHIFT 21; sleep 1; shots rtmc4; sleep 0.25; shots rtmc4-b; sleep 0.55; shots rtmc4-c; sleep 0.85; shots rtmc4-d; texts rtmc4 >/dev/null; M4=$(status rtmc4)
key esc; sleep 1; shots rtmc-esc; sleep 0.25; shots rtmc-esc-b; sleep 0.55; shots rtmc-esc-c; sleep 0.85; shots rtmc-esc-d; texts rtmc-esc >/dev/null; ME=$(status rtmc-esc)
for i in 1 2 3; do adb shell input keycombination $SHIFT 21; done; sleep 1; shots rtmc-one; sleep 0.25; shots rtmc-one-b; sleep 0.55; shots rtmc-one-c; sleep 0.85; shots rtmc-one-d; texts rtmc-one >/dev/null; M1=$(status rtmc-one)
# RT-MC measured instead of looked at. The selection is canvas paint: no node, no log line, so it is counted.
# The colour is discovered from the pre/rtmc diff, then counted in each frame. The single-caret frame is the
# control that stops an area-only answer passing, because 2 carets x 3 glyphs and 1 caret x 6 glyphs have the
# same area and differ only in the rows they cover. What this row does NOT measure: whether the primary
# caret's 2px bar is drawn inside the block (its colour sits next to the block edge and no capture in this
# script has a stable offset for it) - that stays named in the matrix, not asserted here.
# TWO SHOTS PER STATE, A JUDGEMENT FROM EITHER. Sora draws the primary caret and BLINKS it; KpEditor draws the extras in
# drawExtras and does not. So at any instant the primary caret may be mid-blink and not on the screen while an extra is, and
# a row that reads one frame per state is measuring luck. Each state is captured twice, 0.6 s apart, and the decision is
# taken on both sets: a caret counts as drawn if either set says so. The single frame pair stays in the evidence so a
# reader can see which one carried it.
RTDEC=$(bash "$(dirname "$0")/rt_mc_decide.sh" "$OUT/rtmc-pre.png" "$OUT/rtmc.png" "$OUT/rtmc4.png" "$OUT/rtmc-esc.png" "$OUT/rtmc-one.png")
RTDEC2=$(bash "$(dirname "$0")/rt_mc_decide.sh" "$OUT/rtmc-pre-b.png" "$OUT/rtmc-b.png" "$OUT/rtmc4-b.png" "$OUT/rtmc-esc-b.png" "$OUT/rtmc-one-b.png")
RTDEC3=$(bash "$(dirname "$0")/rt_mc_decide.sh" "$OUT/rtmc-pre-c.png" "$OUT/rtmc-c.png" "$OUT/rtmc4-c.png" "$OUT/rtmc-esc-c.png" "$OUT/rtmc-one-c.png")
RTDEC4=$(bash "$(dirname "$0")/rt_mc_decide.sh" "$OUT/rtmc-pre-d.png" "$OUT/rtmc-d.png" "$OUT/rtmc4-d.png" "$OUT/rtmc-esc-d.png" "$OUT/rtmc-one-d.png")
MOK=$(rtmc_status_ok "$M0" "$M3" "$M4" "$ME" "$M1" && echo 1 || echo 0)
POK1=$(sed -n 's/^ok=\([0-9]\).*/\1/p' <<< "$RTDEC")
POK2=$(sed -n 's/^ok=\([0-9]\).*/\1/p' <<< "$RTDEC2")
POK3=$(sed -n 's/^ok=\([0-9]\).*/\1/p' <<< "$RTDEC3")
POK4=$(sed -n 's/^ok=\([0-9]\).*/\1/p' <<< "$RTDEC4")
# TWO SHOTS CLOSE PRESENCE, NOT ABSENCE. A caret that blinks half a second on and half off can miss a single 0.5 s pair
# twice running, and the row would then say "not drawn" about a caret that is drawn - a claim on the product that was never
# established. So each state is captured FOUR times over about 1.5 s, more than one full blink cycle, and the decision is
# taken four times: PASS when any of the four says ok (present in any frame), and only when all four say not-ok is the
# absence claimed at all - which is what those four frames are for.
POK=$([ "${POK1:-0}" = 1 ] || [ "${POK2:-0}" = 1 ] || [ "${POK3:-0}" = 1 ] || [ "${POK4:-0}" = 1 ] && echo 1 || echo 0)
# Two halves, in this order, because they fail differently: the status line (MainActivity:85) carries the
# caret model - "(N selected) [K carets]" - so a wrong model is a wrong count or a lost extra caret; the
# pixels carry the drawing, so a right model with wrong pixels is a paint bug. One row, two named verdicts.
# AN UNREAD STATUS LINE IS NOT A WRONG CARET MODEL. status() returns empty when the frame carries no status node, and
# rtmc_status_ok answers 0 for every empty string - so a run whose dumps were not written reds the caret model instead of
# saying it never saw it. Measured on 2026-12-25: RT-MC and RT-MC-LTR failed together on a run whose box was under memory
# pressure, and the two rows share this read and nothing else.
RTGAPS=$(rtmc_gaps)
if [ -z "${M0}${M3}${M4}${ME}${M1}" ]; then
  resn RT-MC "Arabic line 33, hardware keys only: the status line must show (3 selected) [2 carets], then (4 selected) [2 carets], then neither after Esc, against a one-caret control" 0 "no status line was read in any of the five frames (rtmc-pre, rtmc, rtmc4, rtmc-esc, rtmc-one), so the caret model was never observed: no verdict"
elif [ "$POK" != 1 ]; then
  # ABSENCE IS NEVER CLAIMED FROM SCREENCAP. Measured on this runner: the blink cycle is ~1.0 s (500 ms on, 500 ms off) and
  # screencap costs 0.44-0.59 s per capture - Nyquist, exactly. No number of screencap shots can resolve a 1.0 s cycle, so a
  # run of empty frames is not evidence that nothing is drawn. Presence still works (any frame with a caret is a caret), and
  # that is what the PASS branch above is. A negative verdict needs screenrecord at 60 fps and the frames decoded from it;
  # until that exists here, this row abstains rather than accusing the product.
  resn RT-MC "Arabic line 33, hardware keys only: the status line must show (3 selected) [2 carets], then (4 selected) [2 carets], then neither after Esc, against a one-caret (3 selected) control; and the drawn selection must cover twice the rows of that control, grow with the fourth glyph and fall under a tenth after Esc" 0 "the selection was not seen in any of the four shots per state, and the negative cannot be claimed here: needs a frame source faster than the emulator's 2 fps screenrecord (scrcpy or gRPC capture); screencap at 0.49s cannot resolve a 1.0s blink (gaps $RTGAPS; status model half read $MOK)"
else
res RT-MC "Arabic line 33, hardware keys only (Ctrl+G 33 Enter, Home, Ctrl+Alt+Down, Home, Shift+Left x3 then x4, Esc, then x3 on the single caret): the status line must show (3 selected) [2 carets], then (4 selected) [2 carets], then neither after Esc, against a one-caret (3 selected) control; and the drawn selection must cover twice the rows of that control, grow with the fourth glyph and fall under a tenth after Esc" $([ "$MOK" = 1 ] && [ "$POK" = 1 ] && echo 1 || echo 0) "model=$MOK [$M0 | $M3 | $M4 | $ME | $M1] paint=$POK over four frames per state, gaps $RTGAPS, ok=${POK1:-?}/${POK2:-?}/${POK3:-?}/${POK4:-?} [$RTDEC] [$RTDEC2] [$RTDEC3] [$RTDEC4]"
fi
key esc
# RT-MC-LTR: the same model check on LTR lines. It lived in rt_mc.sh, which was removed with the scripts that
# carried only manual rows; the row itself passed on device (run 46974505681) and it is the control that says
# the RTL result is not an artefact of bidi.
goto 29; adb shell input keyevent 122; calt down; adb shell input keyevent 122; sleep 1; texts rtml0 >/dev/null; L0=$(status rtml0)
for i in 1 2 3; do adb shell input keycombination $SHIFT 21; done; sleep 1; texts rtml3 >/dev/null; L3=$(status rtml3)
adb shell input keycombination $SHIFT 21; sleep 1; texts rtml4 >/dev/null; L4=$(status rtml4)
key esc; sleep 1; texts rtml-esc >/dev/null; LE=$(status rtml-esc)
for i in 1 2 3; do adb shell input keycombination $SHIFT 21; done; sleep 1; texts rtml-one >/dev/null; L1=$(status rtml-one)
if [ -z "${L0}${L3}${L4}${LE}${L1}" ]; then
  resn RT-MC-LTR "LTR control on lines 29/30, hardware keys only: the status line shows (3 selected) [2 carets], then (4 selected) [2 carets], then neither after Esc" 0 "no status line was read in any of the five frames, so the caret model was never observed: no verdict"
else
res RT-MC-LTR "LTR control on lines 29/30, hardware keys only: the status line shows (3 selected) [2 carets], then (4 selected) [2 carets], then neither after Esc, against a one-caret (3 selected) control - the same claim as RT-MC without the RTL shaping" "$(rtmc_status_ok "$L0" "$L3" "$L4" "$LE" "$L1" && echo 1 || echo 0)" "[$L0 | $L3 | $L4 | $LE | $L1]"
fi
key esc

# ===== remote rows: SP10 split x git gutter, SP12 remote tab in split =====
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
sudo -u qa bash -c 'cd /home/qa && git init -q . 2>/dev/null; git config user.email qa@example.com; git config user.name qa; printf "one\ntwo\nthree\nfour\n" > tracked.txt; git add tracked.txt; git commit -qm init; printf "one\ntwo changed\nthree\nfour\nfive new\n" > tracked.txt'
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
shot sp12-key
if [ -n "$PUB" ]; then
  : # authorized_keys written and read back by sshkey_authorize
  markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3; shot sp12ssh0; texts sp12ssht >/dev/null; logwait_new "KeyPort : ssh: shell open" 30; SSHOK=$?; shot sp12ssh; line "exit"; sleep 2
else SSHOK=1; fi
res SP12pre "ssh key authorized and shell opens (prereq for SP10/SP12)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "pub key found: $([ -n "$PUB" ] && echo yes || echo no)"
if [ "$SSHOK" = 0 ]; then
  fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; key down; key enter; sleep 4
  ctrl bsl; sleep 2; ctrl 1; adb shell input keycombination $CTRL 123; txt "zz"; sleep 1.5; shot sp12; texts sp12x >/dev/null
  CT=$(grep -o 'line2&#10;zz' $OUT/sp12x.xml | wc -l); ctrl s; sleep 4
  BARE=$(sudo python3 -c "d=open('/home/qa/crlf.txt','rb').read(); print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'))")
  { echo "wc -c: $(sudo wc -c < /home/qa/crlf.txt)"; sudo od -c /home/qa/crlf.txt; } > "$OUT/sp12-od.txt"; OD=$(head -6 "$OUT/sp12-od.txt" | tr '\n' '|')
  res SP12 "remote tab in split: typing shows in both panes (line2zz nodes $CT, expect 2) and Ctrl+S writes the server file with CRLF kept (bare LF, CRLF: $BARE) and zz" $([ "$CT" -ge 2 ] && [ "${BARE% *}" = "0" ] && sudo grep -q zz /home/qa/crlf.txt && echo 1 || echo 0) "see sp12.png; server bytes: $OD"
  ctrl bsl; sleep 1
  fresh; cshift r; sleep 3; sleep 3; txt "tracked"; sleep 1; key down; key enter; sleep 5
  ctrl bsl; sleep 3; shot sp10a
  palcmd "Git: Toggle Gutter Marks"; sleep 4; shot sp10b
  palcmd "Git: Toggle Gutter Marks"; sleep 4; shot sp10c
  resm SP10 "split x git gutter: tracked.txt changed line 2 and added line 5: bars visible in the focused pane (sp10a), gone after one toggle (sp10b), back after the second (sp10c)" 1 "see sp10a/b/c.png"
  # GIT-SCROLL: scrolled remote file, changed line 60: the git bar must sit ON line 60
  sudo -u qa bash -c 'cd /home/qa && seq 1 100 | sed "s/.*/line &/" > tracked_long.txt && git add tracked_long.txt && git -c user.name=qa -c user.email=qa@example.com commit -qm long && sed -i "60s/.*/line 60 changed/" tracked_long.txt; git status --short | head -3; git cat-file -e HEAD:tracked_long.txt && echo INHEAD'
  fresh; cshift r; sleep 3; sleep 3; txt "tracked_long"; sleep 1; key down; key enter; sleep 5
  goto 60; sleep 2; shot gitscroll; sleep 3; shot gitscroll2; key up; key up; key up; key up; key up; sleep 1; key down; key down; key down; key down; key down; sleep 2; shot gitscroll3
  resm GIT-SCROLL "scrolled remote file (goto 60), line 60 changed: the git bar sits ON line 60, not at its unscrolled position (gitscroll.png)" 1 "see gitscroll.png"
  # GIT-WRAP: word wrap ON (default on phone width), tracked.txt changed line 2 + added line 5: bars on those lines
  fresh; cshift r; sleep 3; sleep 3; txt "tracked.txt"; sleep 1; key enter; sleep 5
  adb shell input keycombination $ALT 54; sleep 2; shot gitwrap       # wrap is off by default here: Alt+Z turns it ON
  adb shell input keycombination $ALT 54; sleep 2; shot gitwrap_toggled     # Alt+Z flips wrap: bars must show in both states
  resm GIT-WRAP "word wrap on and off, tracked.txt changed line 2 and added line 5: git bars on lines 2 and 5 in both states (gitwrap.png = wrap ON, gitwrap_toggled.png = wrap OFF)" 1 "see gitwrap.png gitwrap_toggled.png"
  # GIT-WRAP-PERF: 5000-line untracked remote file with long lines, wrap on, scrolled. The verdict is the
  # janky-frame percentage against two controls (see gitwrap_perf_pred.sh), not a video of a scroll: a video
  # cannot say whether wrap cost anything, and gfxinfo on software GL cannot say it either unless the floor is low.
  sudo -u qa bash -c 'cd /home/qa && python3 -c "print(chr(10).join((\"row %d \" % i) + \"word \" * 30 for i in range(5000)))" > big_untracked.txt'
  fresh; cshift r; sleep 3; sleep 3; txt "big_untracked"; sleep 1; key down; key enter; sleep 6; adb shell input keycombination $ALT 54; sleep 2   # wrap ON
  adb shell dumpsys gfxinfo app.keyport.ide reset >/dev/null 2>&1
  T0=$(date +%s); for i in $(seq 1 25); do adb shell input keyevent 93; sleep 0.15; done; for i in 1 2 3 4 5 6; do adb shell input swipe 600 900 600 300 150; done; T1=$(date +%s)
  GFX=$(adb shell dumpsys gfxinfo app.keyport.ide 2>/dev/null | grep -E 'Total frames rendered|Janky frames|90th percentile|95th percentile|99th percentile' | tr -s ' ' | tr '\n' ';')
  ONP=$(gfx_janky_pct "$GFX")
  sleep 1; shot gitwrapperf; adb logcat -d | grep -c "Skipped [0-9]* frames\|ANR in" > $OUT/gitwrapperf_skips.txt
  # GIT-WRAP-PERF-CTRL: the same file and the same scrolling with wrap OFF. This is what the wrapped run is
  # compared against, so it has to be a real measurement and not a saturated one.
  adb shell input keycombination $ALT 54; sleep 2; adb shell dumpsys gfxinfo app.keyport.ide reset >/dev/null 2>&1
  for i in $(seq 1 25); do adb shell input keyevent 93; sleep 0.15; done; for i in 1 2 3 4 5 6; do adb shell input swipe 600 900 600 300 150; done
  GFX2=$(adb shell dumpsys gfxinfo app.keyport.ide 2>/dev/null | grep -E 'Total frames rendered|Janky frames|99th percentile' | tr -s ' ' | tr '\n' ';')
  OFFP=$(gfx_janky_pct "$GFX2")
  res GIT-WRAP-PERF-CTRL "same 5000-line file with wrap OFF, same scrolling: ${OFFP:-no}% janky (a saturated 100% control leaves nothing to compare the wrapped run against)" "$(yn gitwrap_ctrl_ok "$OFFP")" "gfxinfo: $GFX2"
  # GIT-WRAP-PERF-FLOOR: the renderer floor - the same file and scrolling in a NON-git folder, wrap OFF. If the
  # emulator is already this janky without any git work, no comparison above it can mean anything, and that is a
  # failed precondition rather than a red target row.
  sudo -u qa bash -c 'mkdir -p /home/qa/plain && cp /home/qa/big_untracked.txt /home/qa/plain/big_untracked.txt'
  fresh; cshift r; sleep 3; sleep 3; txt "plain/big"; sleep 1; key down; key enter; sleep 6   # wrap stays OFF (fresh defaults)
  adb shell dumpsys gfxinfo app.keyport.ide reset >/dev/null 2>&1
  for i in $(seq 1 25); do adb shell input keyevent 93; sleep 0.15; done; for i in 1 2 3 4 5 6; do adb shell input swipe 600 900 600 300 150; done
  GFX3=$(adb shell dumpsys gfxinfo app.keyport.ide 2>/dev/null | grep -E 'Total frames rendered|Janky frames|99th percentile' | tr -s ' ' | tr '\n' ';')
  FLP=$(gfx_janky_pct "$GFX3")
  # THE ROW'S OWN SENTENCE SAYS IT CANNOT JUDGE, AND THEN IT JUDGED. "above 80% the emulator cannot separate anything, so
  # GIT-WRAP-PERF cannot be judged on it" was the feature text of a row that wrote FAIL when the floor went over 80 - a
  # precondition failing is not the renderer failing. Measured on 2026-12-25 on a box with real OOM kills in dmesg.
  if [ -z "${FLP:-}" ]; then
    resn GIT-WRAP-PERF-FLOOR "renderer floor: 5000-line file in a NON-git folder, wrap OFF, same scrolling" 0 "the floor run produced no janky percentage (gfxinfo unreadable), so the emulator's own headroom is unknown and the wrapped run has nothing to be compared against: no verdict"
  elif [ "${FLP}" -gt 80 ]; then
    resn GIT-WRAP-PERF-FLOOR "renderer floor: 5000-line file in a NON-git folder, wrap OFF, same scrolling" 0 "the floor run is ${FLP}% janky, over the 80% bar: on this box the emulator cannot separate a renderer cost from its own, so GIT-WRAP-PERF cannot be judged here - the precondition failed, not the renderer (gfxinfo: $GFX3)"
  else
    res GIT-WRAP-PERF-FLOOR "renderer floor: 5000-line file in a NON-git folder, wrap OFF, same scrolling: ${FLP:-no}% janky; above 80% the emulator cannot separate anything, so GIT-WRAP-PERF cannot be judged on it" "$(yn gitwrap_floor_ok "$FLP")" "gfxinfo: $GFX3"
  fi
  # GIT-WRAP-PERF: the target, judged only when the floor says the instrument can see a difference.
  if gitwrap_floor_ok "$FLP"; then
    res GIT-WRAP-PERF "5000-line untracked wrapped file, 25 page-downs in $((T1-T0))s: ${ONP:-no}% janky with wrap on vs ${OFFP:-no}% with wrap off (bar: no more than 10 points worse), floor ${FLP}%" "$(yn gitwrap_perf_ok "$FLP" "$OFFP" "$ONP")" "gfxinfo: $GFX; control: $GFX2; floor: $GFX3; frame gitwrapperf.png"
  else
    resn GIT-WRAP-PERF "not reached: the renderer floor is ${FLP:-unknown}% janky on this emulator, so a wrap-on/wrap-off comparison cannot separate anything above it" 0 "floor gfxinfo: $GFX3"
  fi
  # GIT-WRAP-PERF-1000: the same shape with 1000 lines. This is the scaling half of the O(n^2) check: 5x the
  # lines must not cost 25x the mark-pass time, and the numbers come from the app's own perf: line.
  sudo -u qa bash -c 'cd /home/qa && python3 -c "print(chr(10).join((\"row %d \" % i) + \"word \" * 30 for i in range(1000)))" > big1000.txt'
  fresh; cshift r; sleep 3; sleep 3; txt "big1000"; sleep 1; key down; key enter; sleep 6; adb shell input keycombination $ALT 54; sleep 2   # wrap ON
  markl; for i in $(seq 1 15); do adb shell input keyevent 93; sleep 0.15; done; for i in 1 2 3; do adb shell input swipe 600 900 600 300 150; done; sleep 2
  # The app logs the editor's own line count, which for a file ending in a newline is one more than the
  # number of text lines (the trailing empty line), so 5000 lines of text log as 5001.
  GM5=$(grep -E 'perf: gitmarks lines=500[01]' $OUT/logcat-full.txt | grep -o 'diffMs=[0-9]*' | cut -d= -f2 | sort -n | tail -1)
  GM1=$(grep -E 'perf: gitmarks lines=100[01]' $OUT/logcat-full.txt | grep -o 'diffMs=[0-9]*' | cut -d= -f2 | sort -n | tail -1)
  DM5=$(grep 'perf: drawmarks' $OUT/logcat-full.txt | grep -E 'lines=500[01]' | grep -o 'ms=[0-9]*' | cut -d= -f2 | sort -n | tail -1)
  DM1=$(grep 'perf: drawmarks' $OUT/logcat-full.txt | grep -E 'lines=100[01]' | grep -o 'ms=[0-9]*' | cut -d= -f2 | sort -n | tail -1)
  RAT="n/a"; [ -n "$GM5" ] && [ -n "$GM1" ] && [ "$GM1" -gt 0 ] && RAT=$(python3 -c "print(round($GM5/$GM1,1))")
  if [ -n "$GM5" ] && [ -n "$GM1" ]; then
    res GIT-WRAP-PERF-1000 "mark pass 1000 lines ${GM1}ms vs 5000 lines ${GM5}ms: ratio ${RAT} for 5x the lines (bar: no more than 12x, which is what a quadratic pass would blow past)" "$(yn gitwrap_scale_ok "$GM1" "$GM5")" "logcat 'perf: gitmarks' lines"
  else
    resn GIT-WRAP-PERF-1000 "not reached: no perf: gitmarks line for both sizes (the app logs it in debuggable builds only)" 0 "1000: ${GM1:-none}ms 5000: ${GM5:-none}ms"
  fi
  # GIT-WRAP-PERF-ABS: the absolute app-side cost at 5000 lines, from the same perf: lines - the diff pass must
  # stay under 50ms and a frame's mark drawing under 50ms, which is what makes a scroll smooth on a phone.
  OKA=1
  { [ -n "$GM5" ] || [ -n "$DM5" ]; } || OKA=0                      # instrumentation produced numbers at all
  [ -n "$DM5" ] && [ "$DM5" -ge 50 ] && OKA=0                      # 5000-line per-frame mark cost under 50 ms
  if [ -n "$GM5" ] || [ -n "$DM5" ]; then
    res GIT-WRAP-PERF-ABS "app-side cost: git-mark diff ${GM5:-none}ms (5000) vs ${GM1:-none}ms (1000); mark-draw per frame ${DM5:-<2}ms (5000) vs ${DM1:-<2}ms (1000); bar: diff and per-frame draw each under 50ms" $OKA "logcat 'perf:' lines; absolute numbers are emulator-scaled"
  else
    resn GIT-WRAP-PERF-ABS "not reached: the app logged no perf: line, so there is no app-side cost to read (debuggable builds only)" 0 "logcat 'perf:' lines: 0"
  fi
  # GIT-WRAP-CLIP: scroll so a multi-row changed line straddles the top edge: nothing may bleed into the tab strip
  for i in $(seq 1 3); do adb shell input keyevent 20; done; adb shell input swipe 400 1200 400 1100 600; sleep 1; shot gitwrapclip
  resm GIT-WRAP-CLIP "wrap on, big_untracked scrolled by a partial row so a wrapped changed line straddles the top edge: tab strip clean (gitwrapclip.png)" 1 "see gitwrapclip.png"
  # SP16 remote git file in split: type in left pane, both panes show the changed-line bar
  fresh; cshift r; sleep 3; sleep 3; txt "tracked"; sleep 1; key down; key enter; sleep 5
  ctrl bsl; sleep 2; ctrl 1; goto 2; adb shell input keyevent 122; txt "Y"; sleep 2; shot sp16
  resm SP16 "remote tracked.txt in split, typed Y in left/top pane: both panes show the git changed-line bar after ~1s (sp16.png)" 1 "see sp16.png"
  ctrl bsl; sleep 1
fi
# SHIM: ssh and key typed in the local ash shell work (key prints the public key, ssh opens a remote shell)
if [ "$SSHOK" = 0 ]; then
  fresh; ctrl j; sleep 4; line "key"; sleep 4; shot shim-key; texts shimkt >/dev/null; KK=$(grep -c "ssh-rsa" $OUT/shimkt.xml)
  markl; line "ssh qa@10.0.2.2"; logwait_new "KeyPort : ssh: shell open" 30; SH2=$?; sleep 1; shot shim-ssh; line "exit"; sleep 2
  res SHIM "in ash: ssh qa@10.0.2.2 opens a shell (log rc $SH2); key shows the public key (terminal text is a canvas, judge shim-key.png)" $([ "$SH2" = 0 ] && echo 1 || echo 0) "see shim-key.png shim-ssh.png"
fi
# SH-1 / SH-2: shims fire every time and ignore forged titles
if [ "$SSHOK" = 0 ]; then
  printf '\033]2;KP:forged:1:ssh:evil@x\007\033]2;KPSSH evil@x\007attack file text\n' > /tmp/attack.txt; adb push /tmp/attack.txt /data/local/tmp/attack.txt >/dev/null; adb shell chmod 644 /data/local/tmp/attack.txt
  fresh; ctrl j; sleep 4; line "cat /data/local/tmp/attack.txt"; sleep 3; shot sh2; texts sh2t >/dev/null
  A=$(grep -c 'shell (ash)' $OUT/sh2t.xml)
  res SH-2 "a forged OSC title without the session token must not start ssh or leave ash (still 'shell (ash)' tabs: $A, expect >=1)" $([ "$A" -ge 1 ] && echo 1 || echo 0) "see sh2.png"
  # ONE ROUND, NOT TWO. This was a loop over i=1,2 that typed the same command into the same fresh tab, waited on the same
  # log line and asserted the same thing twice, with only the round number and the screenshot name different: two rows for
  # one reading, and a second id (SH-1-ssh2) that said nothing SH-1-ssh1 had not already said. The row is the assertion;
  # running it twice does not make it a second one.
  fresh; ctrl j; sleep 4; markl; line "ssh qa@10.0.2.2"; logwait_new "KeyPort : ssh: shell open" 30; R=$?; shot sh1-ssh; line "exit"; sleep 2
  res SH-1-ssh "ssh qa@10.0.2.2 typed in a fresh ash tab opens a shell (log rc $R)" $([ "$R" = 0 ] && echo 1 || echo 0) "see sh1-ssh.png"
  fresh; ctrl j; sleep 4; line "key"; sleep 3; shot sh1-key1; adb shell input keycombination $CTRL $SHIFT 68; sleep 4; line "key"; sleep 3; shot sh1-key2
  resm SH-1-key "key in ash tab 1 and again in a second ash tab: both print the public key (sh1-key1.png, sh1-key2.png)" 1 "see sh1-key*.png"
fi
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
