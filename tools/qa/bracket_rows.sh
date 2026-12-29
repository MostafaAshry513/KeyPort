#!/usr/bin/env bash
# KeyPort bracket rows (kp-brackets). Usage: bracket_rows.sh app-debug.apk outdir
# Landscape, soft keyboard UP. Text arrives as adb key events (the HARDWARE key path: Sora onKeyDown -> commitText).
# The soft-keyboard commitText/deleteSurroundingText path is asserted by BracketImeTest (Robolectric, InputConnection);
# the real Gboard path is the MANUAL row BRACKET-SOFTKEY-HAND. Every device row prints geometry and IME state.

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
# QA: leave the runner's geometry as we found it, on exit as well as at the end of the run, so a later script
# never inherits 2400x1080; the trap and the device guard below are both device WRITES, so library mode arms neither -
# bracket_selftest.sh sources this file with BRACKET_ROWS_LIB=1 for f18_verdict and must not be made to need adb by it.
if [ "${BRACKET_ROWS_LIB:-0}" = 1 ]; then ORIGSIZE=; ORIGDENS=; else ORIGSIZE=$(adb shell wm size | tr -d '\r'); ORIGDENS=$(adb shell wm density | tr -d '\r'); fi
ORIGSIZE_OVR=$(echo "$ORIGSIZE" | sed -n 's/^Override size: *//p' | tr -d ' ')
ORIGDENS_OVR=$(echo "$ORIGDENS" | sed -n 's/^Override density: *//p' | tr -d ' ')
restorewm() {
  if [ -n "$ORIGSIZE_OVR" ]; then adb shell wm size "$ORIGSIZE_OVR" >/dev/null 2>&1; else adb shell wm size reset >/dev/null 2>&1; fi
  if [ -n "$ORIGDENS_OVR" ]; then adb shell wm density "$ORIGDENS_OVR" >/dev/null 2>&1; else adb shell wm density reset >/dev/null 2>&1; fi
}
[ "${BRACKET_ROWS_LIB:-0}" = 1 ] || . "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush, sweep, restore - and not when this file is sourced as a library
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
[ "${BRACKET_ROWS_LIB:-0}" = 1 ] || device_select_require   # one device, or this leg measures nothing; see the note above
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
# land is derived from real state, never assumed: the display size (wm size, which reports the Override line when
# one is set) and the root window bounds from the uiautomator dump. land=1 needs the display to be wider than tall
# and the root window to agree; the tokens are printed into the row evidence so a portrait run cannot pass.
imeup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
curgeom() { adb shell wm size | tr -d '\r' | grep -o '[0-9]\+x[0-9]\+' | tail -1; }
# the dump is one long line, so -m1 would stop only after the whole line: take the first match explicitly.
# THE READ IS THE LIBRARY'S. dump_to deletes the device file before the dump, so a failed dump cannot hand this function
# the previous screen's root bounds - which landof() below would then compare against the display size and use to decide
# the device is in landscape. A refusal prints nothing, and landof's own `[ -n "$rb" ]` already reads that as "no root
# bounds" rather than as a geometry, so no caller changes what it does.
rootb()  { dump_to rb || return 1; grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/rb.xml" 2>/dev/null | head -1; }
landof() {
  local g w h rb rw rh wmland=0 rootland=none land=0
  g=$(curgeom); w=${g%x*}; h=${g#*x}
  [ -n "$w" ] && [ "${w:-0}" -gt "${h:-0}" ] && wmland=1
  rb=$(rootb)
  if [ -n "$rb" ]; then
    rw=$(echo "$rb" | sed -E 's/.*\[[0-9]+,([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\2/')
    rh=$(echo "$rb" | sed -E 's/.*\[[0-9]+,([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\3/')
    # a bounds read that is not a plain number tells us nothing: say so instead of failing a real landscape run.
    if ! [ "$rw" -ge 0 ] 2>/dev/null || ! [ "$rh" -ge 0 ] 2>/dev/null; then rootland=none
    elif [ "$rw" -gt "$rh" ]; then rootland=1; else rootland=0; fi
  fi
  if [ "$wmland" = 1 ] && { [ "$rootland" = none ] || [ "$rootland" = 1 ]; }; then land=1; fi
  echo "land=$land wmland=$wmland rootland=$rootland wm=${g:-?} root=${rb:-none}"
}
rotstate() { echo "$(landof) dens=$(adb shell wm density | tr -d '\r' | tr '\n' ' ') rotation=$(adb shell settings get system user_rotation | tr -d '\r') ime=$(imeup && echo up || echo down)"; }
alive() { adb shell pidof $PKG >/dev/null; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture(): a count that can say the read failed
. "$(dirname "$0")/lib/ime.inc.sh"   # ime_ensure_up(): raise the soft keyboard and say whether it came up
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi   # setup failed: never a PASS, never a verdict on the feature
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE, and this script's own writer is where that is decided for its rows:
  # row_cells' res applies the rule, but resn here is a local copy and until now it never called it. The row's reason is
  # kept and the names it could not stand on are added to it, so the cell says which file and why the verdict changed.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
# F18 reads the app's own op=bracket line instead of the toast, which no dump can see. A count taken before and
# after the chord is what separates "the server said no" from "the chord never reached the editor" - a row that
# only checks result=none cannot tell those apart and passes on a build where the whole feature is dead.
bcount()      { grep -c 'op=bracket' "$OUT/logcat-full.txt" 2>/dev/null || true; }
bracketlast() { grep 'op=bracket' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | tr -d '\r'; }
# f18_verdict before after line want-result want-detail(- for none) [want-caret0 line:col] [fixture-file]
# -> "ok" or the reason it is not ok.
# The caret argument is what lets a case tell "the feature declined" from "the row pressed somewhere else": the
# app prints the caret it acted on, so a case whose press landed on another line reds on the caret instead of
# returning the result=none it was hoping for. The fixture file is quoted back in every failure, so a red says
# what was actually under the caret without opening an artifact.
f18_verdict() {
  local before=$1 after=$2 line=$3 want=$4 wantd=$5 wantc=${6:-} fx=${7:-} gotc fxtxt
  gotc=$(printf '%s' "$line" | grep -o 'caret0=[0-9]*:[0-9]*' | head -1 | cut -d= -f2)
  fxtxt=
  if [ -n "$gotc" ] && [ -n "$fx" ] && [ -f "$fx" ]; then
    fxtxt=$(awk -v n=$(( ${gotc%%:*} + 1 )) 'NR==n { printf " (the line pressed is %d <%s>)", n, $0 }' "$fx")
  fi
  if ! [ "${after:-0}" -gt "${before:-0}" ] 2>/dev/null; then echo "chord-never-arrived before=$before after=$after$fxtxt"; return 1; fi
  if [ -n "$wantc" ] && [ "$gotc" != "$wantc" ]; then echo "pressed at caret0=${gotc:-none}, not $wantc$fxtxt; line <$line>"; return 1; fi
  echo "$line" | grep -q "op=bracket result=$want " || { echo "want result=$want, line <$line>$fxtxt"; return 1; }
  if [ "$wantd" != - ]; then echo "$line" | grep -q " detail=$wantd\$" || { echo "want detail=$wantd, line <$line>$fxtxt"; return 1; }; fi
  echo ok; return 0
}
# lineof <BRE> [file]: 1-based number of the first line matching, empty when there is none. The F18 cases address
# their lines through this instead of a hardcoded number: the red on BRACKET-JUMP-SAME was a row pressing line 9
# of a ten-line fixture whose s-line is line 8, and the app duly reported the caret on line 9.
lineof() { grep -n "$1" "${2:-$OUT/dev-br.js}" 2>/dev/null | head -1 | cut -d: -f1; }
# atline <N> <expected-ERE|empty>: the pre-check for the rows that press a fixture line by NUMBER rather than by
# content. It sets AT_OK and AT_V and always returns 0, like f18_case. Those rows type on the line they press, so a
# fixture edit that adds or removes a line above them would have them type into a different line and then red with
# "saved line does not match" - a message that names the wrong cause. This reds first and names the line it read.
# The two rows that type onto the fixture's empty lines cannot be found by content, so for them the check is that the
# line is still empty. aland folds one address into AL/AV for the row being built; AL is 1 only when every address
# the row checks still holds what the row's text says it holds.
atline() {
  local n=$1 want=$2 got total
  AT_OK=0; AT_V=
  if [ ! -f "$OUT/dev-br.js" ]; then AT_V="no device copy of the fixture to check line $n in"; return 0; fi
  total=$(wc -l < "$OUT/dev-br.js")
  if [ "$total" -lt "$n" ]; then AT_V="line $n is past the end of the device copy ($total lines)"; return 0; fi
  got=$(sed -n "${n}p" "$OUT/dev-br.js" 2>/dev/null)
  if [ "$want" = empty ]; then
    if [ -z "$got" ]; then AT_OK=1; AT_V="line $n is still empty"; else AT_V="line $n is <$got>, expected it empty"; fi
    return 0
  fi
  if printf '%s' "$got" | grep -qE "$want"; then AT_OK=1; AT_V="line $n is <$got>"; else AT_V="line $n is <$got>, not <$want>"; fi
  return 0
}
aland() { atline "$1" "$2"; if [ "$AT_OK" = 1 ]; then AV="${AV:+$AV; }$AT_V"; else AL=0; AV="${AV:+$AV; }$AT_V"; fi; return 0; }
# f18_detail <line> <col|->: the detail the app must print for a jump landing just past the match on that
# line, or "-" when the chord must not jump at all. A dash has to stay a dash: the first run of these
# rows passed it through as at=<line>:- and three cases red on the row's own text while the product was
# declining correctly on the caret the row pressed.
f18_detail() { if [ -z "${2:-}" ] || [ "$2" = - ]; then echo -; else echo "at=$1:$2"; fi; }
# f18_case <line-BRE> <press-col> <want-result> [want-detail-col|-]: press Ctrl+Shift+\ on the line whose content
# matches, caret <press-col> columns into it, then judge the app's own op=bracket line against that exact caret.
# Sets FC_L (line found), FC_V (verdict) and FC_OK. A token that is not in the fixture reds the case here, with
# its own message: a missing line is a failure of the row, never a skip and never a pass.
f18_case() {
  local b0 b1 ln wd
  FC_L=$(lineof "$1"); FC_V=; FC_OK=0; FC_GOTD=
  if [ -z "$FC_L" ]; then FC_V="fixture-line-not-found: no line of $OUT/dev-br.js matches <$1>"; return 0; fi
  wd=$(f18_detail "$FC_L" "${4:--}")
  b0=$(bcount); at "$FC_L" "$2"; adb shell input keycombination $CTRL $SHIFT 73; sleep 1.5
  b1=$(bcount); ln=$(bracketlast)
  # THE GOT VALUE IS CAPTURED HERE, NOT INSIDE f18_verdict. f18_verdict runs as $(f18_verdict ...), and a global set
  # inside a command substitution never reaches the caller: a row that read it would print its fallback on every run,
  # including the red the cell exists to describe. This function runs in the current shell, so FC_GOTD survives.
  FC_GOTD=$(printf '%s' "$ln" | grep -o 'detail=at=[0-9]*:[0-9]*' | head -1)
  FC_V=$(f18_verdict "$b0" "$b1" "$ln" "$3" "$wd" "$(( FC_L - 1 )):$2" "$OUT/dev-br.js")
  [ "$FC_V" = ok ] && FC_OK=1
  return 0
}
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

# tools/qa/bracket_selftest.sh sources this file with BRACKET_ROWS_LIB=1 to get the helpers and the F18 predicate
# and checks them against the shapes a passing build, a dead chord and a string-jumping build would produce.
[ "${BRACKET_ROWS_LIB:-0}" = 1 ] && { trap - EXIT; return 0 2>/dev/null; }

mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; dismiss_anr anr0; adb shell input keyevent 3; sleep 2

U=bk$RANDOM
imehide()  { local i; for i in 1 2 3; do imeup || return 0; adb shell input keyevent 4; sleep 1; done; return 0; }
rep()      { local n=$1 k=$2 i; for i in $(seq 1 $n); do adb shell input keyevent $k; sleep 0.25; done; }
# navigate without the goto bar (it takes focus and may drop the keyboard): Ctrl+Home, Down N-1, Home, Right C
at()       { adb shell input keycombination $CTRL 122; sleep 0.5; rep $(($1-1)) 20; adb shell input keyevent 122; sleep 0.3; rep $2 22; }
devfile()  { adb exec-out cat /sdcard/Documents/kpproj/br.js > "$OUT/dev-br.js" 2>/dev/null; }
printf '// bracket fixture %s\nvar j%s = "x";\n// k%s \ni%s(a[b]c)\nh%s word end\n\n\ns%s(p[q]r)\nt%s = "a(b"\n// u%s (v\n' $U $U $U $U $U $U $U $U > /tmp/br.js
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/br.js /sdcard/Documents/kpproj/br.js >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/br.js >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/br.js >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  dismiss_anr anrw 4; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"; skipaf
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# THE FILE IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING br.js IS ABOVE THE FOLD. A missed tap here is
# not visible to the fixture row on its own: BRACKET-FIXTURE reads the DEVICE copy of br.js, which the push wrote and a
# failed tap never touches, so the rows below would have judged a blank editor and called it a verdict on the product.
# BRTAP is the third clause BRHARNESS can carry.
BRTAP=""; tree_pick br.js 8 || BRTAP="the tree tap never reached br.js: $TREE_WHY, so no document was open for the rows below"
sleep 4
# ---- landscape, keyboard up --------------------------------------------------------------------------------
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 4
GEO=$(adb shell wm size | tr -d '\r' | tr '\n' ' ')
echo "geo start: $(rotstate) $GEO" >> "$OUT/geo.txt"
W=2400; H=1080
# THE KEYBOARD IS RAISED HERE, NOT ASSUMED (lib/ime.inc.sh). The tap below is the raise; what is new is the setting that
# makes the soft IME appear on a device that reports a hard keyboard, and the wait that says whether it came up. On the
# box's twelve-script run this fixture failed on ime=down and the twelve rows behind it reported "landscape, keyboard
# down (must be up)" as if that were a fact about the editor. They are NO-SIGNAL now, and this is what stops them getting
# there in the first place.
ime_raise() { adb shell input tap $((W/2)) $((H/4)); sleep 2; }
IME_WHY=$(ime_ensure_up ime_raise) || true
# WHERE THE TAP LANDED, READ OFF THE DEVICE AT THE MOMENT IT LANDED. Every row below is key-only - at() sends Ctrl+Home and
# arrows, the four jump cases press the chord, the insertion rows type - so if the raise tap at (W/2, H/4) = (1200, 270) is
# outside the editor, the caret never enters the text and all of them type into nothing. Walk 19811d65 showed exactly that:
# eleven of twelve failed with "chord-never-arrived before=0 after=0" and pre-checks that found the file still empty, while
# F18-BRACKET - the one row that taps the editor itself - passed.
#
# The readers live in lib/ime.inc.sh, beside the raise, so every script that raises the keyboard can ask the same question;
# the dump is the caller's because that file defines no dump and shadows none.
dump brgeo >/dev/null 2>&1; GEO_DUMP_WHY=""; [ -s "$OUT/brgeo.xml" ] || GEO_DUMP_WHY=$(dump_reason)
ime_geo_from_dump "$OUT/brgeo.xml" || true
GEO_FOCUS_WIN=$(ime_focus_window)
GEOCELL="landscape geometry after the raise: editor top edge ${IME_GEO_EDGE:-none} against the raise tap at y=270 (the tap is inside the text only if the edge is above 270), focused node '${IME_GEO_FOCUS:-none}', focused window '${GEO_FOCUS_WIN:-unread}'${GEO_DUMP_WHY:+; the landscape dump was not taken: $GEO_DUMP_WHY}"
ctrl s; sleep 2; devfile
PRE=$(grep -c "^i$U(a\[b\]c)\$" "$OUT/dev-br.js")
RS=$(rotstate)
[ -n "$IME_WHY" ] && RS="$RS $IME_WHY"
# THE FIXTURE ROW SPLITS ITS OWN FAILURE IN TWO. Two of its three clauses are this box's: the device copy of br.js not
# holding this run's lines is a failed push, and land=0 is a wm size the emulator did not take - neither measured the
# product, so both are NO-SIGNAL. The third, the keyboard not coming up on a landscape screen whose copy DID match, is the
# app failing at something this row names, and it stays a FAIL. Erring toward FAIL is deliberate: a false red costs a
# reader a look, a false green costs the feature.
BRHARNESS=""
[ -z "$BRTAP" ] || BRHARNESS="$BRTAP"
[ "${PRE:-0}" = 1 ] || BRHARNESS="the device copy of br.js did not hold this run's unique lines (matches: ${PRE:-0}), so the push never landed and no row below could measure the feature"
[ -n "$BRHARNESS" ] || echo "$RS" | grep -q 'land=1' || BRHARNESS="the device never reported landscape ($RS), so the screen below was not the one these rows are about"
if [ -n "$BRHARNESS" ]; then
  precondition_row "BRACKET-FIXTURE" "fixture open in landscape with the keyboard up, the device copy of br.js holding this run's unique lines" "$BRHARNESS. This is a harness fact, not a product finding"
else
res BRACKET-FIXTURE "fixture open in landscape with the keyboard up ($RS; land=1 and ime=up required), the device copy of br.js holds this run's unique lines (i$U line: $PRE match, expect 1)" $(echo "$RS" | grep -q 'land=1' && echo "$RS" | grep -q 'ime=up' && [ "$PRE" = 1 ] && echo 1 || echo 0) "geo.txt (dumpsys input_method and wm size, appended by the row), brgeo.xml and dev-br.js (the device copy of br.js, pulled to the host and grepped); $GEOCELL"
fi

# F18-BRACKET, MOVED HERE FROM run_f01_f22.sh AND PLACED AHEAD OF THE FAIL-FAST BELOW. It types its own buffer and
# reads three status strings, so it does not need the landscape fixture - and the fail-fast that skips the twelve rows
# behind it would otherwise skip this one too, for a fixture it never uses. Id, claim and verdict are unchanged.
# F18 bracket jump
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "x(ab)"; sleep 1
# The bracket has to be in the buffer before the chord means anything: with an empty buffer every status reads
# "Ln 1, Col 1", the three statuses are equal, and the row reports FAIL about a jump it never had a target for.
BJ=$(texts s91pre | grep -c 'x(ab)')
# THE THREE KEYS THIS ROW SENDS ARE NAMED, NOT NUMBERED. A bare 122 / 22 / 73 is a second copy of lib/keycodes.inc.sh
# that nothing checks: the map can be corrected and these lines keep pressing whatever those numbers happen to mean. And
# the numbers were one reading away from being wrong - 122 is KEYCODE_MOVE_HOME, so the chord is Ctrl+Home and the caret
# goes to the top of the buffer; KEYCODE_MOVE_END is 123 and would leave the caret after ')' where the jump has no
# bracket ahead of it. A number loses exactly that distinction, a name keeps it.
BJK_HOME=$(keycode_checked home)    # Ctrl+Home: the caret to the top of the buffer, before 'x('
BJK_RIGHT=$(keycode_checked right)  # two steps right: the caret between 'x' and '(', the bracket ahead of it
BJK_BSL=$(keycode_checked bsl)      # the chord's own key: Ctrl+Shift+\ jumps to the match
adb shell input keycombination $CTRL "$BJK_HOME"; adb shell input keyevent "$BJK_RIGHT"; adb shell input keyevent "$BJK_RIGHT"; sleep 1; S0=$(status s91a)
adb shell input keycombination $CTRL $SHIFT "$BJK_BSL"; sleep 1; S1=$(status s91b)
adb shell input keycombination $CTRL $SHIFT "$BJK_BSL"; sleep 1; S2=$(status s91c); shot 91b-bracket
# THE EVIDENCE CELL HAS TO BE ABLE TO CARRY THE FAILURE. It said "see 91b-bracket.png" while the verdict depended on
# three status strings that lived in the feature column, so a reader could not see why the row was red. The statuses
# are in the evidence now, and a buffer that never received the bracket is a NO-SIGNAL rather than a verdict.
if [ "${BJ:-0}" -eq 0 ]; then
  resn F18-BRACKET "Ctrl+Shift+\\ jumps to the matching bracket and back" "the typed 'x(ab)' is not in the buffer (s91pre), so the chord had no bracket to jump to; statuses ${S0:-none} / ${S1:-none} / ${S2:-none}"
else
  res F18-BRACKET "Ctrl+Shift+\\ jumps to the matching bracket and back: from '$S0' to '$S1' (must differ) and a second jump returns to '$S2' (must equal the start)" $([ -n "$S0" ] && [ "$S1" != "$S0" ] && [ "$S2" = "$S0" ] && echo 1 || echo 0) "from ${S0:-none} to ${S1:-none}, back to ${S2:-none}; see 91b-bracket.png"
fi

# A FIXTURE THAT FAILED ENDS THE SCRIPT. On the box's twelve-script run BRACKET-FIXTURE failed - the app was not in
# landscape with the keyboard up - and the twelve rows behind it ran anyway, ten of them reporting "landscape, keyboard
# down (must be up)" as if that were a fact about the feature. The fixture row stays above as its own FAIL and already
# names which half failed (land=/ime= in the rotation state, and the match count on the device copy of br.js); what it
# must not do is hand the twelve rows behind it a screen they cannot see.
FIXOK=$(echo "$RS" | grep -q 'land=1' && echo "$RS" | grep -q 'ime=up' && [ "$PRE" = 1 ] && echo 1 || echo 0)
if [ "$FIXOK" != 1 ]; then
  _WHY="not run: BRACKET-FIXTURE failed - the fixture was not open in landscape with the keyboard up, or the device copy of br.js did not carry this run's lines, so this row's subject was not on screen"
  precondition_row "BRACKET-JUMP-CHANNEL" "F18 PRECONDITION: the build writes the structured op=bracket line the four cases judge with" "$_WHY"
  precondition_row "BRACKET-JUMP-SAME" "F18 case 1 of 4, a pair on the same line: Ctrl+Shift+backslash jumps past the closing bracket" "$_WHY"
  precondition_row "BRACKET-JUMP-STRING" "F18 case 2 of 4, a bracket inside a string: the chord does not jump" "$_WHY"
  precondition_row "BRACKET-JUMP-COMMENT" "F18 case 3 of 4, a bracket inside a comment: the chord does not jump" "$_WHY"
  precondition_row "BRACKET-JUMP-NONE" "F18 case 4 of 4, no bracket at the caret: the chord does not jump" "$_WHY"
  precondition_row "BRACKET-AUTOCLOSE" "typing an opener then Z saves a closed pair with the caret inside it, and a typed closer goes over the closer" "$_WHY"
  precondition_row "BRACKET-ENTER" "Enter between the braces of a typed opener gives three lines with an indented body" "$_WHY"
  precondition_row "BRACKET-SURROUND" "a selection wrapped by an opener keeps the selection on the inner text" "$_WHY"
  precondition_row "BRACKET-ENCLOSE" "Ctrl+Alt+] selects the innermost pair's contents and widens with each press" "$_WHY"
  precondition_row "BRACKET-NOSTRING" "an opener typed inside a string or a comment is not auto-closed" "$_WHY"
  precondition_row "BRACKET-ONECHAR" "one character selected and a hardware Q replaces it, with no NUL byte in the saved file" "$_WHY"
  precondition_row "BRACKET-PLAINCLOSE" "a plain hardware close bracket types a character instead of running Select Enclosing Brackets" "$_WHY"
  exit 0
fi

# ---- F18: Go to Matching Bracket, four cases, each labelled in its own row -------------------------------
# PRECONDITION first: a build with no op= line at all would make all four cases fail for one reason that is not
# the feature, so say which of the two it is before judging any of them.
# THE PRECONDITION'S OWN COUNT IS A READING OR IT IS NOT A PRECONDITION: a capture that could not be read answered "this build
# is not logging" for a reason that is the instrument, not the app.
CH=0; CH_WHY=""
if ! logcount_capture 'channel=ready' -; then CH_WHY="$LC_WHY"; else CH=$LC_N; fi
# This row wrote a bare "NO-SIGNAL:" on every run - including the runs where the precondition held and the four cases
# below were judged on a build that was logging. Not because of the flag: both calls below were one argument short, so
# the evidence landed in the ok slot and the slot the emitters print was empty. A marker that is always on says
# nothing, and the aggregate counted it as a NO-CONTROL row because the column was derived from the word.
# THE OK FLAG GOES IN THE THIRD SLOT, NOT THE SECOND: resm and resn print the feature from $2 and the evidence from $4,
# so (id, feature, 1, evidence) is the shape here. Patch 23 as first delivered put the 1 second, which passed the arity
# check - it counts arguments, not positions - and printed "1" in the feature column.
# ONE ROW, ONE ok, AND THE REASON LIVES IN THE EVIDENCE. The two-branch shape printed a different feature string per branch,
# so the aggregate counted the row as NO-CONTROL while it was already computing a number - the marker was read off the word,
# not off the verdict. The count is the verdict now, and what 0 means is in the evidence where a reader looks for it.
CH_OK=$([ "${CH:-0}" -ge 1 ] && echo 1 || echo 0)
# A PRECONDITION ROW IS THE ONE THAT MUST NOT GUESS: this row exists to say whether the build is logging at all, and a
# count taken from a capture that wrote nothing answers "no" for a reason that is not the app. logcap_why prints the
# sentence for that case (lib/row_cells.inc.sh:308) and nothing when the capture has lines.
cap_why=$(logcap_why)
[ -n "$CH_WHY" ] && cap_why="$CH_WHY"
if [ -n "$cap_why" ]; then
  resn BRACKET-JUMP-CHANNEL "$cap_why" 0 "logcat-full.txt in this run"
else
  res BRACKET-JUMP-CHANNEL "F18 PRECONDITION (not a verdict): this build writes the structured line the four cases judge with ('channel=ready' in logcat: $CH, expect at least 1). At 0 the app is not logging, so the four cases below cannot measure it" "$CH_OK" "logcat-full.txt (this run's window): channel=ready count $CH"
fi
# Every case asserts the app's own op=bracket line, and case 1 must jump while 2, 3 and 4 must not: the positive
# and the negative in one run, so the four rows cannot all pass on a build where the chord does nothing.
# The cases locate their own lines by content, so the fixture can gain or lose a line without any of them
# quietly measuring the wrong one; each case also asserts the caret the app reports, which is what a press that
# landed elsewhere reds on.
f18_case "^s$U(p\[q\]r)\$" $(( ${#U} + 4 )) jumped $(( ${#U} + 7 )); L1=$FC_L; V1=$FC_V; K1=$FC_OK; G1=$FC_GOTD
IME7=$(imeup && echo up || echo down); dump f18a >/dev/null 2>&1; ST1=$(status f18a); shot br-f18-same
res BRACKET-JUMP-SAME "F18 case 1 of 4, a pair on the same line: landscape, keyboard $IME7 (must be up). Pressed line ${L1:-none} of the fixture, 's$U(p[q]r)', with the caret just after the '[' - inside the pair, on the side the press came from - so Ctrl+Shift+\\ jumps to just past the ']'" $([ "$K1" = 1 ] && [ "$IME7" = up ] && echo 1 || echo 0) "the op=bracket line in logcat-full.txt, read before and after the chord: pressed caret0=$(( ${L1:-1} - 1 )):$(( ${#U} + 4 )), want result=jumped with detail=at=${L1:-none}:$(( ${#U} + 7 )), got ${G1:-no detail= field}${V1:+ (verdict: $V1)}; status after '$ST1'; br-f18-same.png"

f18_case "^t$U = \"a(b\"\$" $(( ${#U} + 6 )) none -; L2=$FC_L; V2=$FC_V; K2=$FC_OK; G2=$FC_GOTD
IME8=$(imeup && echo up || echo down); dump f18b >/dev/null 2>&1; ST2=$(status f18b); shot br-f18-string
res BRACKET-JUMP-STRING "F18 case 2 of 4, a bracket inside a string: landscape, keyboard $IME8 (must be up). Pressed line ${L2:-none} of the fixture, 't$U = \"a(b\"', with the caret on the '(' inside the string; Ctrl+Shift+\\ does not jump, and the status must still read Ln $L2. A build that jumps here writes result=jumped and fails this row while passing case 1" $([ "$K2" = 1 ] && [ "$IME8" = up ] && echo 1 || echo 0) "the op=bracket line in logcat-full.txt, read before and after the chord: pressed caret0=$(( ${L2:-1} - 1 )):$(( ${#U} + 6 )), want result=none and no detail= field, got ${G2:-no detail= field}${V2:+ (verdict: $V2)}; status after '$ST2', which must still read Ln $L2; br-f18-string.png"

f18_case "^// u$U (v\$" $(( ${#U} + 5 )) none -; L3=$FC_L; V3=$FC_V; K3=$FC_OK; G3=$FC_GOTD
IME9=$(imeup && echo up || echo down); dump f18c >/dev/null 2>&1; ST3=$(status f18c); shot br-f18-comment
res BRACKET-JUMP-COMMENT "F18 case 3 of 4, a bracket inside a comment: landscape, keyboard $IME9 (must be up). Pressed line ${L3:-none} of the fixture, '// u$U (v', with the caret on the '(' inside the comment; Ctrl+Shift+\\ does not jump, and the status must still read Ln $L3" $([ "$K3" = 1 ] && [ "$IME9" = up ] && echo 1 || echo 0) "the op=bracket line in logcat-full.txt, read before and after the chord: pressed caret0=$(( ${L3:-1} - 1 )):$(( ${#U} + 5 )), want result=none and no detail= field, got ${G3:-no detail= field}${V3:+ (verdict: $V3)}; status after '$ST3', which must still read Ln $L3; br-f18-comment.png"

f18_case "^s$U(p\[q\]r)\$" 0 none -; L4=$FC_L; V4=$FC_V; K4=$FC_OK; G4=$FC_GOTD
IME10=$(imeup && echo up || echo down); dump f18d >/dev/null 2>&1; ST4=$(status f18d); shot br-f18-none
res BRACKET-JUMP-NONE "F18 case 4 of 4, no bracket at the caret: landscape, keyboard $IME10 (must be up). Pressed line ${L4:-none} of the fixture, 's$U(p[q]r)', with the caret on the 's' at the start of the line; Ctrl+Shift+\\ does not jump, and the status must still read Ln $L4, Col 1" $([ "$K4" = 1 ] && [ "$IME10" = up ] && echo 1 || echo 0) "the op=bracket line in logcat-full.txt, read before and after the chord: pressed caret0=$(( ${L4:-1} - 1 )):0, want result=none and no detail= field, got ${G4:-no detail= field}${V4:+ (verdict: $V4)}; status after '$ST4', which must still read Ln $L4, Col 1; br-f18-none.png"

# ---- AUTOCLOSE: '(' gives '()' with the caret inside, ')' types over the closer ---------------------------
AL=1; AV=; aland 6 empty
at 6 0; txt "f$U("; txt "Z"; ctrl s; sleep 2; devfile
AC1=$(grep -c "^f$U(Z)\$" "$OUT/dev-br.js"); IME1=$(imeup && echo up || echo down)
txt ")"; txt "Q"; ctrl s; sleep 2; devfile
AC2=$(grep -c "^f$U(Z)Q\$" "$OUT/dev-br.js"); AC3=$(grep -c "^f$U(Z))" "$OUT/dev-br.js")
shot br-autoclose
res BRACKET-AUTOCLOSE "landscape, keyboard $IME1 (must be up): typing 'f$U(' then Z saves 'f$U(Z)' - the closer was added and the caret sat inside it ($AC1, expect 1); then typing ')' and Q saves 'f$U(Z)Q' - the typed ')' went over the closer ($AC2 expect 1; a doubled closer 'f$U(Z))' would be $AC3, expect 0). Both lines carry a per-run token; an editor that never auto-closes saves 'f$U(Z' at the first read and fails Pre-check: $AV." $([ "$AL" = 1 ] && [ "$AC1" = 1 ] && [ "$AC2" = 1 ] && [ "$AC3" = 0 ] && [ "$IME1" = up ] && echo 1 || echo 0) "host grep of the saved file after each step; br-autoclose.png"

# ---- ENTER between {} -------------------------------------------------------------------------------------
AL=1; AV=; aland 7 empty
at 7 0; txt "g$U{"; key enter; txt "Z"; ctrl s; sleep 2; devfile
python3 - "$OUT/dev-br.js" "g$U{" > "$OUT/enter.txt" <<'PYX'
import sys
L=open(sys.argv[1],errors='ignore').read().split('\n'); k=sys.argv[2]
i=[n for n,l in enumerate(L) if l==k]
if not i: print('noline'); sys.exit()
i=i[0]; a,b,c=(L[i+1:i+4]+['','',''])[:3]
print('three' if a.strip()=='Z' and b=='}' and a[:1] in ' \t' else 'bad:%r|%r' % (a,b))
PYX
EN=$(cat "$OUT/enter.txt"); IME2=$(imeup && echo up || echo down); shot br-enter
res BRACKET-ENTER "landscape, keyboard $IME2 (must be up): 'g$U{' auto-closes, Enter between the braces gives three lines - the opener line, an indented line holding the typed Z, and the lone '}' ('$EN', expect three) Pre-check: $AV." $([ "$AL" = 1 ] && [ "$EN" = three ] && [ "$IME2" = up ] && echo 1 || echo 0) "host parse of the saved file; br-enter.png"

# ---- SURROUND: selected text plus '(' wraps and the selection stays on the inner text ---------------------
AL=1; AV=; aland 5 "^h${U} word end\$"
at 5 $((${#U}+2));
for i in 1 2 3 4; do adb shell input keycombination $SHIFT 22; sleep 0.25; done
txt "("; txt "Z"; ctrl s; sleep 2; devfile
SU=$(grep -c "^h$U (Z) end\$" "$OUT/dev-br.js"); SUB=$(grep -c "^h$U (word)Z end" "$OUT/dev-br.js"); IME3=$(imeup && echo up || echo down); shot br-surround
res BRACKET-SURROUND "landscape, keyboard $IME3 (must be up): the word 'word' selected on the 'h$U' line and '(' typed wraps it, and the selection stays on the inner text, so the next typed Z REPLACES the word: saved line 'h$U (Z) end' ($SU expect 1; a caret left after the wrap would give 'h$U (word)Z end' = $SUB, expect 0) Pre-check: $AV." $([ "$AL" = 1 ] && [ "$SU" = 1 ] && [ "$SUB" = 0 ] && [ "$IME3" = up ] && echo 1 || echo 0) "host grep of the saved file; br-surround.png"

# ---- ENCLOSE: Ctrl+Alt+] selects the innermost pair, repeating grows ---------------------------------------
AL=1; AV=; aland 4 "^i${U}\(a\[b\]c\)\$"
at 4 $((${#U}+4))
adb shell input keycombination $CTRL $ALT 72; sleep 1
key z; ctrl s; sleep 2; devfile
EN1=$(grep -c "^i$U(a\[z\]c)\$" "$OUT/dev-br.js"); EL1=$(grep "^i$U" "$OUT/dev-br.js" | head -1)
for i in 1 2 3; do adb shell input keycombination $CTRL $ALT 72; sleep 1; done
key y; ctrl s; sleep 2; devfile
EN2=$(grep -c "^i$U(y)\$" "$OUT/dev-br.js"); EL2=$(grep "^i$U" "$OUT/dev-br.js" | head -1); IME4=$(imeup && echo up || echo down); shot br-enclose
res BRACKET-ENCLOSE "landscape, keyboard $IME4 (must be up): on 'i$U(a[b]c)' with the caret inside the square pair, Ctrl+Alt+] selects the innermost pair's contents, so typing z gives 'i$U(a[z]c)' ($EN1 expect 1; saved line '$EL1'); three more presses select z, then '[z]', then 'a[z]c', so typing y gives 'i$U(y)' ($EN2 expect 1; saved line '$EL2') Pre-check: $AV." $([ "$AL" = 1 ] && [ "$EN1" = 1 ] && [ "$EN2" = 1 ] && [ "$IME4" = up ] && echo 1 || echo 0) "host grep of the saved file; br-enclose.png"

# ---- NOSTRING: a bracket inside a string or a comment opens no pair ----------------------------------------
AL=1; AV=; aland 2 "^var j${U} = \"x\";\$"
at 2 $((${#U}+10)); txt "("; ctrl s; sleep 2; devfile
NS1=$(grep -c "^var j$U = \"x(\";\$" "$OUT/dev-br.js")
aland 3 "^// k${U} ?\$"
at 3 0; adb shell input keyevent 123; sleep 0.3; txt "("; ctrl s; sleep 2; devfile
NS2=$(grep -c -E "^// k$U( \(|\( ?)\$" "$OUT/dev-br.js"); NSL=$(grep "^// k$U" "$OUT/dev-br.js" | head -1); IME5=$(imeup && echo up || echo down)
res BRACKET-NOSTRING "landscape, keyboard $IME5 (must be up): '(' typed inside the string on the 'j$U' line leaves 'var j$U = \"x(\";' with no closer ($NS1 expect 1), and '(' typed at the end of the comment line 'k$U' leaves '// k$U (' (the editor may keep the fixture's trailing space after the bracket; the saved line is '$NSL') with no closer ($NS2 expect 1). The same two lines would end ')' on an editor that paired inside strings and comments Pre-check: $AV." $([ "$AL" = 1 ] && [ "$NS1" = 1 ] && [ "$NS2" = 1 ] && [ "$IME5" = up ] && echo 1 || echo 0) "dev-br.js (the saved file, pulled off the device and grepped)"

# ---- ONECHAR: a hardware letter typed over a ONE-character selection replaces it (Sora once committed a NUL here) ----
AL=1; AV=; aland 1 "^// bracket fixture ${U}\$"
at 1 0; adb shell input keycombination $SHIFT 22; sleep 0.4
adb shell input keyevent 45; sleep 0.6; ctrl s; sleep 2; devfile
OC1=$(grep -c "^q/ bracket fixture $U\$" "$OUT/dev-br.js"); OCL=$(head -1 "$OUT/dev-br.js"); NULS=$(tr -cd '\000' < "$OUT/dev-br.js" | wc -c); IME6=$(imeup && echo up || echo down)
res BRACKET-ONECHAR "landscape, keyboard $IME6 (must be up): line 1 '// bracket fixture $U', one character selected with Shift+Right, hardware key Q: the saved first line is 'q/ bracket fixture $U' ($OC1 expect 1; saved line '$OCL') and the whole saved file holds no NUL byte ($NULS expect 0). Before the Sora fix the Q was committed as a NUL and lost Pre-check: $AV." $([ "$AL" = 1 ] && [ "$OC1" = 1 ] && [ "$NULS" = 0 ] && [ "$IME6" = up ] && echo 1 || echo 0) "dev-br.js (the saved file, pulled off the device: grepped and byte-counted)"

# ---- PLAINCLOSE: a plain hardware ']' alone (no Ctrl, no Alt) types a ']' and leaves the selection and the text alone ----
AL=1; AV=; aland 6 "^f${U}\(Z\)Q"
at 6 0; txt "m$U"; adb shell input keyevent 72; sleep 0.6; txt "Y"; ctrl s; sleep 2; devfile
PC1=$(grep -c "^m$U]Y" "$OUT/dev-br.js"); PCL=$(grep "^m$U" "$OUT/dev-br.js" | head -1); IME7=$(imeup && echo up || echo down)
res BRACKET-PLAINCLOSE "landscape, keyboard $IME7 (must be up): on line 6 (it already holds the AUTOCLOSE text after the caret), typing 'm$U', a plain hardware ']' (keycode 72, no modifiers) and then Y saves a line that STARTS with 'm$U]Y' ($PC1 expect 1; saved line '$PCL'): the ordinary ']' key still types a character and does not run Select Enclosing Brackets Pre-check: $AV." $([ "$AL" = 1 ] && [ "$PC1" = 1 ] && [ "$IME7" = up ] && echo 1 || echo 0) "dev-br.js (the saved file, pulled off the device and grepped)"

resm BRACKET-SOFTKEY-HAND "THE SOFT-KEYBOARD PATH, HIS HAND TEST: with Gboard in landscape, '(' gives '()' with the caret inside, ')' types over, Backspace between the pair removes both, Enter between {} gives three lines. The soft path is asserted in BracketImeTest through the real InputConnection, but the runner cannot press Gboard keys, so this row records his verdict" 1 "his hand test on his own device, no artifact kept: this verdict is a judgment taken off-runner and cannot be checked from this archive, so it is a dated allowance (2026-12-17) and not a measurement"
echo "geo end: $(rotstate)" >> "$OUT/geo.txt"
restorewm; echo "geometry restored: $(adb shell wm size | tr -d '\r' | tr '\n' ' ')"
N=$(grep -c '^| BRACKET' "$OUT/results.md"); P=$(grep -c '| PASS |' "$OUT/results.md"); M=$(grep -c '| MANUAL |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "bracket_rows: $((P+M+F)) rows, $P PASS / $M MANUAL / $F FAIL" | tee -a "$OUT/results.md"
kill $LCPID 2>/dev/null
# A FAIL ROW IS A RESULT, NOT THIS SCRIPT'S EXIT. The ledger carries it and the workflow's own row gate reds the job on it;
# a script that exits 1 on its own FAIL cannot serve a mutation leg, because control_assert asks for a red row and reads the
# ledger, and a member that kills its job before the assert runs rules on nothing. One of seven scripts that carried their
# own FAIL test; the rule is lib/exit_tail.inc.sh's.
exit 0
