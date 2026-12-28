#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort feature sweep: server-free editor/palette/view features by keyboard. Usage: qa_features.sh app-debug.apk out-dir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # the one copy of the cold-start wait: the editor took a character, document empty
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
# THE SHARED WRITERS, NOT A COPY OF THEM. These three scripts carried their own res/resm/resn. The bodies were copied from
# lib/row_cells.inc.sh and drifted, and the copies write the verdict straight to results.md without the guards the shared
# ones carry: an `adb shell input` the device refused (INPUT_REFUSED_WHY), a cold start that never arrived (FRESH_FAILED),
# a cell naming a file this run never wrote (row_evidence_missing), a crash check with no log window (CRASH_KIND=nowindow),
# row_guard_fail's harness-vs-product split, and mark_written's record that the row was written at all. No decision kept
# them out: the only reason written down anywhere is fold_rows.sh's "this script needs its own copy: it sources no helper
# file", which was true when it was written and is not true now - it sources seven - and the comment above each copy
# already pointed at "the predicate lib/row_cells.inc.sh's res and resm already carry". So the copies go.
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # res(), resm(): the evidence is checked before the verdict is written
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): NO-SIGNAL, capture-never-judge, and the 3-argument arity
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
install_or_stop "$APK"
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
# THE KEY MAP IS THE LIBRARY'S. This file carried its own copy, and a copy that large answers a name the library
# answers differently without anybody noticing until a row presses the wrong key - which is the drift
# keymap_defaults_check exists for. Sourced before the helpers below, which read ${K[...]}.
. "$(dirname "$0")/lib/keycodes.inc.sh"
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# THE SCREEN READ IS THE HELPER'S, NOT THIS SCRIPT'S. The local body ran `uiautomator dump` and `exec-out cat` with their
# statuses discarded, so a dump that failed left /sdcard/u.xml holding the previous screen and every row below judged an
# image of the past (lib/dump.inc.sh's header carries the measurement: r16r.xml byte-identical to r16pre.xml). The helper
# returns non-zero and sets DUMP_REASON instead, and lib/row_cells.inc.sh's res() abstains on it - so the rows here did not
# change and none of them can now report the product from a screen nobody read.
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  # THE TAP READS THE SCREEN THROUGH THE HELPER TOO. Its own two commands discarded their statuses, so a failed dump left the
  # previous screen in $OUT/$1.xml and this function tapped a node that was no longer there - the caller then judged where the
  # tap landed. 2 is "the screen could not be read", which the callers already tell apart from 1 "the node is not in it".
  dump_to "$1" || return 2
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
pal() { cshift p; sleep 1.2; txt "$1"; sleep 0.8; key enter; sleep 1.5; }          # run a command through the command palette
ln()  { status "$1" | sed -E 's/Ln ([0-9]+).*/\1/'; }
three() { fresh clear; line "aaa"; line "bbb"; txt "ccc"; }   # 3 lines, caret at Ln 3 Col 4
# --- editing ---
three; adb shell input keycombination $SHIFT $ALT 20; sleep 1; ctrl end; sleep 1
res EF01 "Duplicate line (Shift+Alt+Down): 3 lines -> 4 (Ctrl+End Ln $(ln e1))" $([ "$(ln e1)" = 4 ] && echo 1 || echo 0) "e1.xml"
three; cshift k; ctrl end; sleep 1
res EF02 "Delete line (Ctrl+Shift+K): 3 lines -> 2" $([ "$(ln e2)" = 2 ] && echo 1 || echo 0) "e2.xml"
fresh clear; edready; txt "a"; ctrl rb; sleep 1; C=$(col e3)
res EF03 "Indent (Ctrl+]) moves the caret by the tab size (Col $C, expect 6)" $([ "$C" = 6 ] && echo 1 || echo 0) "e3.xml"
fresh clear; edready; txt "abc"; adb shell input keyevent 122; sleep 1; CS="$(col e3b0)"; for i in 1 2 3 4 5; do ctrl rb; sleep 1; CS="$CS $(col e3b$i)"; done
three; ctrl g; txt 2; key enter; sleep 1
three; ctrl f; txt "bbb"; key enter; sleep 1; key esc; sleep 1
res EF05 "Find (Ctrl+F bbb) selects the match on Ln $(ln e5)" $([ "$(ln e5)" = 2 ] && echo 1 || echo 0) "e5.xml"
three; ctrl l; txt "z"; sleep 1; L=$(ln e6); C=$(col e6)
res EF06 "Select line (Ctrl+L) then typing replaces it (Ln $L Col $C)" $([ "$C" = 2 ] && echo 1 || echo 0) "e6.xml"
three; ctrl a; txt "q"; sleep 1
res EF07 "Select all (Ctrl+A) then typing replaces everything (Ln $(ln e7) Col $(col e7), expect 1/2)" $([ "$(ln e7)" = 1 ] && [ "$(col e7)" = 2 ] && echo 1 || echo 0) "e7.xml"
three; ctrl z; sleep 1; ctrl y; adb shell input keycombination $CTRL $SHIFT 54; sleep 1; shot EF08-undo-redo
three; ctrl a; txt "q"; sleep 1; ctrl z; sleep 1; dump e8u >/dev/null; UT=$(grep -c 'aaa&#10;bbb&#10;ccc' "$OUT/e8u.xml"); ctrl y; sleep 1
res EF08u "Ctrl+Z after select-all + typing restores the text aaa/bbb/ccc (matches in dump: $UT, expect 1), Ctrl+Y redoes it (Ln $(ln e8r) Col $(col e8r), expect 1/2)" $([ "$UT" = 1 ] && [ "$(ln e8r)" = 1 ] && [ "$(col e8r)" = 2 ] && echo 1 || echo 0) "e8u.xml e8r.xml"
three; ctrl l; ctrl c; ctrl end; ctrl v; sleep 1
res EF08c "Ctrl+L, Ctrl+C, Ctrl+End, Ctrl+V pastes the copied line (Col $(col e8c), expect 7)" $([ "$(col e8c)" = 7 ] && echo 1 || echo 0) "e8c.xml"
three; ctrl l; ctrl x; sleep 1; C1=$(col e8x); ctrl v; sleep 1
res EF08x "Ctrl+L, Ctrl+X empties the line (Col $C1, expect 1), Ctrl+V brings it back (Col $(col e8y), expect 4)" $([ "$C1" = 1 ] && [ "$(col e8y)" = 4 ] && echo 1 || echo 0) "e8x.xml e8y.xml"
three; adb shell input keycombination $CTRL 66; sleep 1
res EF08e "Insert line below (Ctrl+Enter): 3 lines -> caret on Ln $(ln e8e) (expect 4)" $([ "$(ln e8e)" = 4 ] && echo 1 || echo 0) "e8e.xml"
fresh clear; line "b"; line "a"; pal "Edit: Sort Lines Ascending"; sleep 1; dump e8s >/dev/null; N=$(grep -c 'text="a&#10;b&#10;"' "$OUT/e8s.xml")
res EF08s "Sort Lines Ascending on b/a with a final newline gives a/b/ and keeps the trailing newline (matches $N, expect 1)" $([ "$N" = 1 ] && echo 1 || echo 0) "e8s.xml"
fresh clear; line "c"; line "b"; line "a"; txt "z"; adb shell input keycombination $CTRL 122; sleep 1; adb shell input keycombination $SHIFT 20; adb shell input keycombination $SHIFT 20; sleep 0.5; pal "Edit: Sort Lines Ascending"; sleep 1; dump e8t >/dev/null; N=$(grep -c 'text="b&#10;c&#10;a&#10;z"' "$OUT/e8t.xml")
res EF08t "A selection from line 1 to column 0 of line 3 sorts only lines 1-2 (c,b,a,z -> b,c,a,z; matches $N, expect 1)" $([ "$N" = 1 ] && echo 1 || echo 0) "e8t.xml"
# --- hot exit after a kill, tab size / insertSpaces (debug build: run-as writes the prefs the app reads at start) ---
three; sleep 7; adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null
for i in $(seq 1 30); do sleep 1; texts e24 | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 2; dump e24 >/dev/null; N=$(grep -c 'aaa&#10;bbb&#10;ccc' "$OUT/e24.xml")
res EF24 "Unsaved text survives a process kill (typed aaa/bbb/ccc, waited 7 s, force-stop, relaunch: matches $N, expect 1)" $([ "$N" = 1 ] && echo 1 || echo 0) "e24.xml"

# --- EF24's CONTROL. "matches 0, expect 1" is a number that could be three different things: the process-death path
# losing unsaved text (the feature the row names), a fixture that never typed the text at all, or a save that never
# happened so that the kill is irrelevant. The same fixture and the same 7 s wait run three more times below, and each
# reading can go red on its own, so the FAIL above says which world it is in rather than leaving the reader to guess.
three; sleep 7; dump e24pre >/dev/null; PRE=$(grep -c 'aaa&#10;bbb&#10;ccc' "$OUT/e24pre.xml")
res EF24-pre "Control: the typed text is in the editor before anything kills the process (matches $PRE, expect 1). A 0 here means EF24's own fixture never typed, and the FAIL above is about the fixture" $([ "$PRE" = 1 ] && echo 1 || echo 0) "e24pre.xml"
adb shell input keyevent 3; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null
for i in $(seq 1 30); do sleep 1; texts e24ctl | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 2; dump e24ctl >/dev/null; CTL=$(grep -c 'aaa&#10;bbb&#10;ccc' "$OUT/e24ctl.xml")
res EF24-CTL "Control: same fixture, same 7 s wait, Home then relaunch WITHOUT force-stop, the text is still there (matches $CTL, expect 1). A 0 here means the loss is not about process death at all" $([ "$CTL" = 1 ] && echo 1 || echo 0) "e24ctl.xml"
adb shell "run-as $PKG sh -c 'grep -rl aaa . 2>/dev/null'" > "$OUT/e24-hot.txt" 2>/dev/null; HOT=$(grep -c . "$OUT/e24-hot.txt")
res EF24-hot "Control: the app's own data dir holds the typed text after the wait (files holding it: $HOT, expect >=1; $(tr '\n' ' ' < "$OUT/e24-hot.txt" | cut -c1-120)). A 0 means no hot-exit save was written, so the kill cannot be the whole story" $([ "$HOT" -ge 1 ] && echo 1 || echo 0) "e24-hot.txt"
setprefs() { adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
  printf '<?xml version="1.0" encoding="utf-8" standalone="yes" ?>\n<map><int name="tab" value="%s" /><boolean name="insertSpaces" value="%s" /></map>\n' "$1" "$2" > /tmp/kp_prefs.xml
  adb push /tmp/kp_prefs.xml /data/local/tmp/kp_prefs.xml >/dev/null; adb shell "run-as $PKG sh -c 'mkdir -p shared_prefs; cat /data/local/tmp/kp_prefs.xml > shared_prefs/keyport.xml'"
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
setprefs 2 true; key tab; sleep 1
res EF25 "tabSize 2, insertSpaces true: Tab types 2 spaces (Col $(col e25), expect 3)" $([ "$(col e25)" = 3 ] && echo 1 || echo 0) "e25.xml"
setprefs 4 false; key tab; sleep 1
res EF26 "insertSpaces false: Tab types one tab character (Col $(col e26), expect 2)" $([ "$(col e26)" = 2 ] && echo 1 || echo 0) "e26.xml"
# --- Arabic / RTL on the real app: open a file with mixed-direction and long Arabic lines, wrap on and off ---
AR1=$(printf 'abc \xd8\xa3\xd8\xa8\xd8\xac def')           # 11 chars, mixed direction
AR2=$(for i in $(seq 1 25); do printf '\xd9\x85\xd8\xb1\xd8\xad\xd8\xa8\xd8\xa7 '; done)   # 150 chars, one long Arabic line
printf '%s\n%s' "$AR1" "$AR2" > /tmp/kp_ar.txt
rtl_colors() { # unique colours in the line-2 band of a 1080x2400 screenshot (pure Python, the runner's ImageMagick is not reliable)
  local n; n=$(python3 tools/qa/band_colors.py "$1" 80 405 1000 60 2>/dev/null | tail -1); echo "${n:-0}"; }
rtl_band() { rtl_colors "$OUT/$1.png"; }
rtl_run() { # wrap(true|false) tag
  adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
  printf '<?xml version="1.0" encoding="utf-8" standalone="yes" ?>\n<map><boolean name="wrap" value="%s" /></map>\n' "$1" > /tmp/kp_prefs.xml
  adb push /tmp/kp_prefs.xml /data/local/tmp/kp_prefs.xml >/dev/null; adb push /tmp/kp_ar.txt /data/local/tmp/kp_ar.txt >/dev/null
  adb shell "run-as $PKG sh -c 'mkdir -p shared_prefs files; cat /data/local/tmp/kp_prefs.xml > shared_prefs/keyport.xml; cat /data/local/tmp/kp_ar.txt > files/ar.txt'"
  adb shell am start -a android.intent.action.VIEW -d "file:///data/data/$PKG/files/ar.txt" -t text/plain -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 2
  shot "RT-wrap-$1"
  # RT4: the long Arabic line must show glyphs without scrolling (unique colours in the line-2 band of the 1080x2400 screenshot, text colour vs background)
  local uc; uc=$(rtl_colors "$OUT/RT-wrap-$1.png")
  res "RT4-$2" "Arabic file, wrap $1: the long Arabic line 2 draws glyphs in the visible area at scroll 0 ($uc colours in its band, expect > 4)" $([ "${uc:-0}" -gt 4 ] && echo 1 || echo 0) "RT-wrap-$1.png"
  for i in 1 2 3 4 5; do adb shell input keyevent 22; sleep 0.3; done; sleep 1
  local c1; c1=$(status rt1)
  adb shell input keycombination $CTRL 123; sleep 1; local c2; c2=$(status rt2)
  shot "RT-end-$1"
  adb shell input keycombination $CTRL 122; sleep 1; local c3; c3=$(status rt3)
  res "RT1-$2" "Arabic file, wrap $1: 5x Right on the mixed line abc+Arabic+def moves the caret inside the line ($c1; Col 6 = logical order, Col 7 = visual bidi order like Android text fields)" $([ "$c1" = "Ln 1, Col 6" -o "$c1" = "Ln 1, Col 7" ] && echo 1 || echo 0) "RT-wrap-$1.png rt1.xml"
  res "RT2-$2" "Arabic file, wrap $1: Ctrl+End reaches the end of the long Arabic line ($c2, expect Ln 2, Col 151)" $([ "$c2" = "Ln 2, Col 151" ] && echo 1 || echo 0) "rt2.xml"
  res "RT3-$2" "Arabic file, wrap $1: Ctrl+Home returns to Ln 1, Col 1 ($c3)" $([ "$c3" = "Ln 1, Col 1" ] && echo 1 || echo 0) "rt3.xml"
}
rtl_run true on
rtl_run false off
# RT5/RT6: wrap off, long Arabic line (150 chars, over the 64-char auto-truncate length), scrolled horizontally both ways: glyphs must stay drawn
adb shell input swipe 950 900 100 900 300; sleep 1; shot RT-scroll-left
uc=$(rtl_band RT-scroll-left)
res RT5 "Arabic file, wrap false: after scrolling the long RTL line horizontally one way it still draws glyphs ($uc colours in its band, expect > 4)" $([ "${uc:-0}" -gt 4 ] && echo 1 || echo 0) "RT-scroll-left.png"
adb shell input swipe 100 900 950 900 300; sleep 1; adb shell input swipe 100 900 950 900 300; sleep 1; shot RT-scroll-right
uc=$(rtl_band RT-scroll-right)
res RT6 "Arabic file, wrap false: after scrolling back the other way past the start it still draws glyphs ($uc colours in its band, expect > 4)" $([ "${uc:-0}" -gt 4 ] && echo 1 || echo 0) "RT-scroll-right.png"
# --- view ---
# ZOOM IS READ FROM THE APP'S OWN PREFS, NOT FROM THE SCREEN. Ctrl+= runs zoom(2f) (MainActivity.kt:440 and the
# dispatchKeyEvent branch at :2038), and zoom() writes prefs "font" on every press (:3059-3063), so the font size the
# chord produced is a number in shared_prefs/keyport.xml. A whole-screen hash also changes when a caret blinks or the
# clock ticks, which is why a hash could not say the font changed. three() clears the app, and the row reads its own
# baseline after the fixture rather than assuming the default.
FONT() { adb shell run-as $PKG cat shared_prefs/keyport.xml 2>/dev/null | grep -o 'name="font" value="[0-9.]*"' | grep -o '[0-9.]*' | tail -1; }
# THIS ROW MEASURES A DELTA, NOT A VALUE, BECAUSE THE APP IT STARTS FROM HAS NO FONT KEY AT ALL. three() is `fresh clear`
# plus three lines, so app data is wiped and zoom() has not written prefs "font" yet - it writes it on a press
# (MainActivity.kt:3059-3063). A baseline read there is always empty, which is why this row could only ever report
# NO-SIGNAL on every tree and every build: A's run 48484315536 found it, and no fix on the app side could have moved it.
# So the first press establishes the baseline and the next two are measured against it. One press is +2, so two are +4,
# and the row no longer assumes any default font size.
ef09_zoom_ok() { # $1 reading after the first press, $2 reading after two more -> 1 rose by 4, 0 did not, 2 nothing to compare
  [ -n "$1" ] && [ -n "$2" ] || { echo 2; return; }
  awk -v a="$1" -v b="$2" 'BEGIN{exit !((a+0)>0 && (b+0)>0)}' || { echo 2; return; }
  awk -v a="$1" -v b="$2" 'BEGIN{exit !((b+0)==(a+0)+4)}' && { echo 1; return; }
  echo 0
}
three; ctrl equals; sleep 1; F0=$(FONT); H0=$(sha); ctrl equals; ctrl equals; sleep 1; H1=$(sha); shot EF09-zoom; F1=$(FONT)
EV=$(ef09_zoom_ok "$F0" "$F1")
if [ "$EV" = 2 ]; then
  resn EF09 "Zoom in (Ctrl+= x2) raises the editor font size by 4 in the app's own prefs" "the first press of Ctrl+= left no font value in shared_prefs/keyport.xml ('${F0:-none}'), so there is no baseline for the next two presses ('${F1:-none}' after them); the app was cleared by three(), so any value there can only come from the chord"
elif [ "$EV" = 0 ]; then
  res EF09 "Zoom in (Ctrl+= x2) raises the editor font size by 4 in the app's own prefs" 0 "prefs font ${F0} -> ${F1} across two more presses of Ctrl+=, not the +4 two presses of zoom(2f) write (MainActivity.kt:3059); screen ${H0} -> ${H1}"
else
  res EF09 "Zoom in (Ctrl+= x2) raises the editor font size by 4 in the app's own prefs" 1 "prefs font ${F0} -> ${F1}: the first press wrote the baseline and the next two raised it by 4 (zoom(2f), MainActivity.kt:3059); screen ${H0} -> ${H1} as the second reading (EF09-zoom.png)"
fi
res EF09-CTL "the EF09 verdict refuses a font that did not move and one that moved by the wrong step, and reports nothing to compare when a reading is missing" $([ "$(ef09_zoom_ok 12 16)" = 1 ] && [ "$(ef09_zoom_ok 12 12)" = 0 ] && [ "$(ef09_zoom_ok 12 14)" = 0 ] && [ "$(ef09_zoom_ok '' 16)" = 2 ] && [ "$(ef09_zoom_ok 12 '')" = 2 ] && echo 1 || echo 0) "12 -> 16 = 1; 12 -> 12 = 0; 12 -> 14 = 0; no baseline -> 2; no second reading -> 2"
H0=$(sha); alt z; sleep 1; H1=$(sha)
shot EF10-wrap
resm EF10 "Toggle word wrap (Alt+Z): the wrap layout itself is a screenshot judgement ($H0 -> $H1; a crash already reds this row through the emitter)" 1 "EF10-wrap.png"
fresh clear; H0=$(sha); ctrl b; sleep 1.2; H1=$(sha); shot EF11-sidebar
res EF11 "Toggle sidebar (Ctrl+B) changes the screen" $([ "$H0" != "$H1" ] && echo 1 || echo 0) "EF11-sidebar.png"
# --- palette / navigation ---
fresh clear; ctrl p; sleep 1.5; texts e12 >/dev/null
res EF12 "Quick open (Ctrl+P) with no folder shows 'No folder open'" $(grep -q 'No folder open' "$OUT/e12.xml" && echo 1 || echo 0) "e12.xml"; key esc
fresh clear; cshift p; sleep 1.5; txt "wrap"; sleep 1; texts e13 >/dev/null
res EF13 "Command palette filters (typing 'wrap' shows 'Toggle Word Wrap')" $(grep -q 'Toggle Word Wrap' "$OUT/e13.xml" && echo 1 || echo 0) "e13.xml"; key esc
fresh clear; cshift m; sleep 1.5; texts e14 >/dev/null
res EF14 "Problems (Ctrl+Shift+M) on a clean doc says 'No problems'" $(grep -q 'No problems' "$OUT/e14.xml" && echo 1 || echo 0) "e14.xml"; key esc
fresh clear; ctrl e; sleep 1.5; texts e15 >/dev/null; shot EF15-recent
resm EF15 "Recent files (Ctrl+E): palette list or 'No recent files' toast" 1 "EF15-recent.png"; key esc
# THE DOCUMENT, NOT THE NAME. A tab label, a tree row, a recent-files entry and a palette item all carry a file's name, so
# a row that greps for the name cannot tell an open document from a list entry that names it - the same false green the
# merged-flip rows were cut for. The status line LEADS with the grammar the app resolved for the open document
# (PureLogic.kt:130 compact and :146 text, both fed Syntax.languageName at MainActivity.kt:2153), so 'JSON' followed by the
# cursor is a document in front of the user with its grammar resolved, and no list can produce it. A tab with no name, or
# one whose name resolves to no grammar, reads "Plain text" there instead - which is the blank-buffer case these three rows
# have to be able to red on, and the reason the name alone is no longer enough.
lang_on() { grep -qE "text=\"$2[[:space:]]+Ln [0-9]+, Col [0-9]+" "$OUT/$1.xml" 2>/dev/null; }
fresh clear; adb shell "input keycombination $CTRL 39"; sleep 0.3; adb shell input keycombination $CTRL 47; sleep 2; texts e16 >/dev/null
res EF16 "Ctrl+K Ctrl+S opens keybindings.json tab" $(grep -q 'keybindings' "$OUT/e16.xml" && lang_on e16 JSON && echo 1 || echo 0) "e16.xml: the tab carries the file's name AND the status line leads with JSON and the cursor, so the tab is in front with its grammar resolved and not a list entry naming it"
fresh clear; ctrl comma; sleep 2; texts e17 >/dev/null
res EF17 "Ctrl+, opens settings.json with the documented keys" $(lang_on e17 JSON && grep -q 'fontSize' "$OUT/e17.xml" && echo 1 || echo 0) "e17.xml: the status line leads with JSON and the editor body carries the documented fontSize key (Settings.kt:185). The file name alone is no longer enough: a tab label carries it, and so does a tab whose body never loaded"
# THE QUERY NAMES THE COMMAND, NOT A PREFIX OF TWO. "toggle auto save" ranks "File: Toggle Auto Save (on focus loss)" and
# "File: Toggle Auto Save (after a delay)" within 0 points of each other, so the row took whichever the ranking put first and
# then judged a setting it had not chosen - a measurement of the scorer, not of the toggle. Typing the command's own name
# removes the tie instead of abstaining on it: the observation was too coarse at the query, not at the screen.
fresh clear; pal "File: Toggle Auto Save (on focus loss)"; ctrl comma; sleep 2; texts e18 >/dev/null
res EF18 "palette 'File: Toggle Auto Save (on focus loss)', named in full so the ranking cannot pick the other autosave command: settings.json shows autosave on" $(lang_on e18 JSON && grep -q 'onFocusChange' "$OUT/e18.xml" && echo 1 || echo 0) "e18.xml: the status line leads with JSON and the body carries the value the toggle writes, autosave onFocusChange (MainActivity.kt:561 sets the flag, :5074 maps it into the json). The autosave KEY is in every settings file the app writes (Settings.kt:190), so grepping for it passed on a file that still said off"
# --- files ---
fresh clear; txt "x"; ctrl n; ctrl n; sleep 1; texts e19 >/dev/null; N=$(grep -o 'untitled' "$OUT/e19.xml" | wc -l)
res EF19 "Ctrl+N twice gives 3 tabs (untitled nodes $N)" $([ "$N" -ge 3 ] && echo 1 || echo 0) "e19.xml"
for i in 1 2; do ctrl w; sleep 0.8; done; texts e20 >/dev/null; N=$(grep -o 'untitled' "$OUT/e20.xml" | wc -l)
res EF20 "Ctrl+W closes two of them (untitled nodes $N, expect 1; a dirty-close prompt would show instead)" $([ "$N" -ge 1 ] && [ "$N" -le 2 ] && echo 1 || echo 0) "e20.xml"
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only ju# ===== AUTOSAVE-AFTER-DELAY and AUTOSAVE-REMOTE-ARMED (2026-12-26 features, report 2026-12-26-02008e7.md) =====
# The after-delay autosave and the server autosave landed with JVM rule tests only. These two rows read the app's own
# lines (autosave.mode / autosave.delay / autosave.remote) and, for the local file, the bytes on the device: the marker
# typed into a real file must be in that file after the delay the app itself reports.
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_scroll_to(): taps a row in the Document picker by its own bounds
printf 'autosave fixture\n' > "$OUT/autosave.txt"
fixture_push "$OUT/autosave.txt" autosave.txt
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/autosave.txt >/dev/null 2>&1; sleep 2
pal 'File: Toggle Auto Save (after a delay)'; sleep 2
AMODE=$(grep -o 'autosave.mode mode=[a-zA-Z]* delay=[0-9]*' "$OUT/logcat-full.txt" | tail -1)
adb shell am force-stop com.google.android.documentsui
ctrl o; sleep 4
if picker_scroll_to 'autosave.txt'; then
  sleep 4; adb shell input tap 400 600; sleep 2
  MARK="zzauto$RANDOM"
  txt "$MARK"; sleep 1
  DLY=$(printf '%s' "$AMODE" | sed -n 's/.*delay=\([0-9]*\).*/\1/p'); DLY=${DLY:-0}
  for i in $(seq 1 $(( DLY / 1000 + 8 ))); do sleep 1; done
  DEV=$(adb exec-out cat /sdcard/Download/autosave.txt 2>/dev/null | tr -d '\r')
  HIT=$(printf '%s' "$DEV" | grep -c "$MARK")
  ALOG=$(grep -o "autosave.delay doc='[^']*' target=disk delay=[0-9]*" "$OUT/logcat-full.txt" | tail -1)
  res AUTOSAVE-AFTER-DELAY "after a delay, a local file is written without Ctrl+S: the app reported '$AMODE', the timer fired ('$ALOG') and the marker '$MARK' is in the device file ($HIT)" \
    $([ -n "$AMODE" ] && [ -n "$ALOG" ] && [ "$HIT" -ge 1 ] && echo 1 || echo 0) "logcat autosave.mode/autosave.delay lines; /sdcard/Download/autosave.txt"
else
  resn AUTOSAVE-AFTER-DELAY "after a delay, a local file is written without Ctrl+S" "autosave.txt did not open through the Document picker: $PICKER_WHY"
fi
# The server half's SWITCH is a machine signal of its own; the refusal needs an SFTP server and is a device leg.
pal 'File: Toggle Auto Save on the Server (SFTP)'; sleep 2
RLOG=$(grep -o 'autosave.remote enabled=[a-z]* delay=[0-9]*' "$OUT/logcat-full.txt" | tail -1)
res AUTOSAVE-REMOTE-ARMED "Auto Save on the Server names the state it put the app in and the delay it will use: '$RLOG'" \
  $([ -n "$RLOG" ] && echo 1 || echo 0) "logcat autosave.remote line"
pal 'File: Toggle Auto Save on the Server (SFTP)'; sleep 1

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
