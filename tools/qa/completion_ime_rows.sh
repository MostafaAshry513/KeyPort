#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort completion-popup contrast frames: one popup frame per theme (selected + unselected rows) for QA
# to judge the selected-row contrast (kp-popup-contrast). Usage: popup_themes.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
UNRUN_WHY="the script exited before this row ran"
# EVERY DECLARED ID GETS A ROW, EVEN WHEN THE SCRIPT STOPS. The document stop below flushes with its own sentence;
# this catches every other way out, including a shell that dies before that code.
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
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
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the picker, driven once, with its remembered folder cleared first   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
. "$(cd "$(dirname "$0")" && pwd)/lib/popup_items.inc.sh"   # popup_items_probe(): the precondition every commit row below stands on
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"   # resn(): the shared no-signal writer, not a copy
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
. "$(dirname "$0")/lib/provenance.inc.sh"
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
. "$(dirname "$0")/lib/ime.inc.sh"   # ime_ensure_up(): raise the soft keyboard and say whether it came up
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL a row writes when its subject never appeared
. "$(dirname "$0")/lib/doc_sts.inc.sh"   # doc_sts_line/pos/verdict: the status line carries the language, status() carries only the position
. "$(dirname "$0")/lib/count.inc.sh"   # dev_count(): a count the device did not give is not a zero
. "$(dirname "$0")/lib/unrun_rows.inc.sh"   # unrun_rows_flush(): every declared id the ledger is missing, when a stop ends the script
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
trap 'unrun_rows_on_exit "$?" "row_evidence_sweep"' EXIT

# resn IS NOT IN lib/row_cells.inc.sh - it is defined per script, because "the subject was not in this run" is written
# differently by each file. This one was calling it with no definition anywhere in its closure, so bash printed
# "resn: command not found" and the block ended instead of writing its NO-SIGNAL rows: helper_defs_check named it on
# 2026-12-20. The shape is bigfile_rows.sh's: MANUAL with NO-SIGNAL: in front of the evidence, and a crash or a dead
# app still makes it FAIL rather than an allowance.
   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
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
# THE PICKER IS DRIVEN BY THE LIBRARY, NOT BY A PRIVATE COPY. This block used to open the chord, tap Documents, tap
# kpproj and tap USE THIS FOLDER itself, three times, and then read the log to explain a failure. lib/saf_folder.inc.sh
# does the same steps through the bar guard and adds the one thing the private copy lacked: it clears the picker's
# remembered folder first, so a grant cannot inherit the tree the previous script left selected. That inheritance is
# exactly how kp_saf_split was granted on a run that meant kpproj, and no amount of retrying fixes it.
#
# THE BEHAVIOUR CHANGE, NAMED: saf_open_folder clears the picker state (pm clear) where this copy did not. On a device
# whose picker already remembers the right folder that is a no-op; where it remembers a different one, the old copy
# granted the wrong folder and this one grants the right one. That is the difference the conversion was for, not a
# side effect of it.
if saf_open_folder kpproj openchk; then OPEN_OK=1; OPEN_WHY=""; else OPEN_OK=0; OPEN_WHY="$SAF_WHY"; fi
OPEN_RET="$SAF_RET"
  # A PROMPT THAT IS UP IS A SCREEN THE ROW IS NOT MEASURING. The app raises "Allow all files access?" right after a
  # grant, and on 19811d65 nothing dismissed it, so the tree read and the two later picker launches were all that one
  # dialog - three rows reading one screen. lib/skipaf.inc.sh was written for exactly this and was called from nowhere.
  # A row that reads a dialog as a tree is the worst kind of green: it reports a tree it never saw, and the next two
  # launches inherit the same dialog, so one missed prompt becomes three passes.
  if ! skipaf; then
    # THE PROMPT IS A NO-SIGNAL, NOT A SHRUG. Falling through here left every row below measuring a dialog: the palette
    # opened behind it, the status line carried whatever the dialog left, and the rows read that as the document. The stop
    # below now tests OPEN_OK and did not before this change - that is the whole point of setting it here - and OPEN_WHY
    # keeps the grant's own words when the grant also failed: a prompt that stayed up after a grant that failed is two
    # facts, not one.
    OPEN_OK=0
    OPEN_WHY="${OPEN_WHY:+$OPEN_WHY; }the app's all-files prompt stayed up after the folder grant - ${SKIPAF_WHY:-the all-files prompt was not dismissed}"
    echo "skipaf: ${SKIPAF_WHY:-the all-files prompt was not dismissed}" >&2
  fi
# completion_ime_rows: permanent completion rows with the soft keyboard UP (QA permanent set).
# The popup must work with the IME visible: mid-file (room below), at EOF (flips above the caret when the
# editor cannot scroll), landscape EOF, the undefined-name negative, and Enter/Esc/Tab through the flipped
# popup. Verdicts come from committed-text status; frames are the visual proof for QA.
# THE DOCUMENT IS OPENED BY THE PROJECT'S OWN PALETTE, NOT BY A TAP AND NOT BY A CONTENT URI. The tap this replaces landed on
# whatever was at that position while the list was still filling - the shape that put TV1d's taps in the Files toolbar.
# A VIEW on a Download content URI was measured on dc796334 at 21:00 today and does not work either: the system chooser comes
# up first, the app then refuses with "Cannot open file - No permission to read this file. The app that sent it did not grant
# read access." and (SecurityException), because the shell cannot grant read access to a provider it does not own ("UID 2000
# does not have permission") and a file:// uri does not resolve at all. The app is right in that case and the shell is the
# side that cannot grant - and for a guard it is worse than useless, because the status line then reads "Plain text Ln 1, Col
# 1", which a status-line guard would call the no-language case and point fifteen NO-SIGNALs at the wrong cause. The palette
# needs no grant at all: the project is open above, Ctrl+P lists its files, and it was measured working on this device today.
ctrl p; sleep 2; txt "sp.py"; sleep 1; key enter; sleep 4
DOC_OK=0; DOC_BLOCK=""
# AND IT HAS TO BE A PYTHON DOCUMENT, which the status line is the app's own answer to. Four cases, told apart by name rather
# than guessed from one sentence - a language named in front of the position is that language, and a position with nothing in
# front of it is the no-language shape dev E described on 2026-12-24: the Welcome document, whose scope is null, so
# Syntax.language returns EmptyLanguage and textStyles stays null.
# THE GUARD ASKS FOR WHAT THE STATUS LINE CARRIES. It used to read `status stsopen` - which returns "Ln 1, Col 1" and
# nothing else - and match it against `*Python*Ln*`, a pattern that string can never satisfy. On build 51987075198 the
# status line read "Python  Ln 1, Col 1  1 problems  UTF-8  LF" and 25 rows were written saying the document was not open.
# lib/doc_sts.inc.sh reads the whole line and tells the four answers apart, so the message names what was found.
DOC_LINE=$(doc_sts_line stsopen)
DOC_STS=$(doc_sts_pos "$DOC_LINE")
DOC_STATE=$(doc_sts_verdict "$DOC_LINE")
case "$DOC_STATE" in
  python) DOC_OK=1 ;;
  nopos) DOC_BLOCK="the status bar carries no position at all (line='${DOC_LINE:-empty}'), so the editor is not showing a document" ;;
  nolang) DOC_BLOCK="the status bar shows '${DOC_STS}' with no language in front of it (line='$DOC_LINE'), which is the Welcome-document shape dev E described on 2026-12-24: the scope is null, so the styler has nothing and completion cannot be measured - not a product failure" ;;
  other:*) DOC_BLOCK="the document opened as '${DOC_STATE#other:}', not Python (line='$DOC_LINE'), so these rows would be judging another language's engine - the language comes from the file the palette resolved, not from the product" ;;
esac
# OPEN_OK IS WRITTEN AT THE GRANT AND WAS READ NOWHERE. A prompt that stayed up is the same class as a document that did
# not open: every row below stands on a screen that was never obtained, so the stop has to fire on it too, and its
# sentence has to name the prompt rather than say the document was not open - those send a reader to different places.
if [ "$DOC_OK" != 1 ] || [ "${OPEN_OK:-1}" != 1 ]; then
  # EIGHTEEN ROWS STAND ON THIS DOCUMENT. A row that judges completion in a document that is not open, or not Python, reports
  # something that is not the product, so every one of them says the same sentence once with the reason and the script stops.
  # EVERY ROW THAT STANDS ON THIS DOCUMENT, READ FROM THE SCRIPT'S OWN DECLARATIONS. This list named eighteen and the
  # script declares twenty-four: six ids (ACCEPT-DOTENV-SCOPE, ACCEPT-PALETTE-RANK, ACCEPT-PALETTE-RANK-CTRL,
  # ACCEPT-PY-SIG-CTRL, ACCEPT-PY-SIG-PATH, ACCEPT-PY-SIG-ROOT) never reached the ledger at all, so run 51894428011
  # counted them as declared and never emitted. The stop now writes whatever the script declares and has not written,
  # with each row's own feature text where that text is a literal, so the list cannot fall behind the script again.
  if [ "${OPEN_OK:-1}" != 1 ]; then
    _STOP_WHY="${DOC_BLOCK:+$DOC_BLOCK; }${OPEN_WHY:-the folder grant did not put the project on screen}"
  else
    _STOP_WHY="the document was not sp.py in Python: $DOC_BLOCK${OPEN_WHY:+; the open: $OPEN_WHY}"
  fi
  unrun_rows_flush "$_STOP_WHY" "$_STOP_WHY"
  printf '\n' >> "$OUT/results.md"
  kill $LCPID 2>/dev/null
  exit 2
fi
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; }
port() { adb shell settings put system user_rotation 0; sleep 3; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
tapup() { adb shell input tap 400 600; sleep 2; }
adot()  { adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }   # "A." (capital: class A is defined)

# ---- ACCEPT-POPUP-ITEMS: THE POPUP EVERY COMMIT ROW BELOW STANDS ON ----
# A commit row that reads the caret after Enter cannot tell "the popup was there and the key committed" from "the popup was
# never there": a key landing on no popup leaves a new line at column 1, and so does an Enter that committed nothing. IM-OVERLAY
# spent weeks red on a subject it had never established, because its own "it opened" check was satisfied by a log prefix seven
# writers share. So the popup is established once, here, before any commit row, and the rows below report NO-SIGNAL naming this
# one when it is not there. The predicate is in lib/popup_items.inc.sh: provider published members AND a window reporting
# showing=true with h>0 AND items>=1 - items alone is not enough (run 50899229527 read items=1 with h=0).
PIW0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
# 123 is KEYCODE_MOVE_END (Ctrl+End) and carries no entry in lib/keycodes.inc.sh, so it stays a literal here - said out loud
# because every other key in this block goes through keycode_of and an unexplained number reads as an oversight.
goto 15; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot
POPUP_OK=0
for i in $(seq 1 12); do
  popup_items_probe "$OUT/logcat-full.txt" "$PIW0" && { POPUP_OK=1; break; }
  sleep 0.5
done
shot accept-popup-items
PIR=$(texts pip 2>/dev/null | grep -c -E '^(mro|one|two)$')
adb shell input keyevent $(keycode_of escape); sleep 1   # Esc: dismiss without committing, so this row leaves no text behind for the next
if [ "$POPUP_OK" = 1 ]; then
  res ACCEPT-POPUP-ITEMS "after A. is typed in sp.py a completion popup with members is showing: items>0, a window reporting showing=true with h>0, and the provider's own publish line (the dump is reported only - the popup is its own window, so 0 rows there is not evidence of absence)" 1 "$PI_EV; dump member rows=$PIR; accept-popup-items.png"
else
  resn ACCEPT-POPUP-ITEMS "after A. is typed in sp.py a completion popup with members is showing: items>0, a window reporting showing=true with h>0, and the provider's own publish line" "no popup with items was established in the window opened since A. was typed - $PI_EV; dump member rows=$PIR; accept-popup-items.png. Every commit row below reports NO-SIGNAL naming this row instead of judging a commit it could not see, so a build with no popup and a build whose commit keys drop the key are told apart here rather than in six rows at once"
fi

# ACCEPT-IME-MID: IME up, mid-file line with room below: popup appears below the caret, Enter commits a member.
# THE KEYBOARD IS RAISED HERE, NOT ASSUMED. This row's whole subject is the completion popup, which exists only while
# the soft IME is up, and on the box's twelve-script run this script's first cell read "IME up (no, expect yes)" and
# eight rows failed behind it. fold_mc_rows.sh already sets show_ime_with_hard_keyboard 1 before the blocks that need it;
# that shape is lib/ime.inc.sh now, so the next script that needs the IME calls one line instead of copying three.
IME_WHY=$(ime_ensure_up tapup) || true
IME0=$(imeup && echo yes || echo no)
goto 15; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3; shot ime-mid-before; LB=$(stlnr imb)
adb shell input keyevent 66; sleep 1.2; shot ime-mid-after; LA=$(status ima)
# TWO PRECONDITIONS ON ONE ROW, IN ORDER, AND EACH KEEPS ITS OWN LABEL. The IME branch is mine: a keyboard that will not
# come up is the harness or the product depending on which fact is missing (lib/ime.inc.sh). The POPUP_OK branch is main's
# (ACCEPT-POPUP-ITEMS): a popup that was never established means Enter's effect on the caret cannot be told from a key that
# landed on nothing. Neither subsumes the other - a keyboard can be up with no popup, and a popup cannot exist without one.
if [ -n "$IME_WHY" ]; then
  if ime_setting_ok; then
    texts ime-focus >/dev/null 2>&1
    if ime_focus_present "$OUT/ime-focus.xml"; then
      res ACCEPT-IME-MID "IME up, mid-file new line, A. -> popup below the caret -> Enter commits a member" 0 "the soft IME never came up although show_ime_with_hard_keyboard reads 1 and a view on screen holds focus (ime-focus.xml): the editor had focus and the window did not take the keyboard, so there was no popup on screen to measure"
    else
      precondition_row "ACCEPT-IME-MID" "IME up, mid-file new line, A. -> popup below the caret -> Enter commits a member" "no view on screen held focus when the keyboard was asked for (ime-focus.xml), so there was nothing for the IME to attach to; $IME_WHY"
    fi
  else
    precondition_row "ACCEPT-IME-MID" "IME up, mid-file new line, A. -> popup below the caret -> Enter commits a member" "$IME_WHY, and show_ime_with_hard_keyboard did not read back as 1, so the harness could not set the condition"
  fi
elif [ "${POPUP_OK:-0}" = 1 ]; then
  res ACCEPT-IME-MID "IME up ($IME0, expect yes), mid-file new line, A. -> popup below the caret (ime-mid-before.png) -> Enter commits a member (status '$LA', expect Ln $LB, Col 7)" $([ "$IME0" = yes ] && echo "$LA" | grep -q "Ln $LB, Col 7" && echo 1 || echo 0) "see ime-mid-before.png ime-mid-after.png"
else
  resn ACCEPT-IME-MID "IME up, mid-file new line, A. -> popup below the caret -> Enter commits a member" "the popup was not established before this row ran (ACCEPT-POPUP-ITEMS: $PI_EV), so Enter's effect on the caret cannot be told from a key that landed on no popup"
fi

# ACCEPT-IME-EOF: IME up at end of file, no scroll headroom: the popup must flip above the caret and commit.
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 3; shot ime-eof-before; LB=$(stlnr ieb)
adb shell input keyevent 66; sleep 1.2; shot ime-eof-after; LA=$(status iea)
if [ "${POPUP_OK:-0}" = 1 ]; then
  res ACCEPT-IME-EOF "IME up, EOF new line, A. -> popup FLIPPED above the caret (ime-eof-before.png; fails before the flip fix) -> Enter commits a member (status '$LA', expect Ln $LB, Col 7)" $(echo "$LA" | grep -q "Ln $LB, Col 7" && echo 1 || echo 0) "see ime-eof-before.png ime-eof-after.png"
else
  resn ACCEPT-IME-EOF "IME up at EOF -> popup flips above the caret -> Enter commits a member" "the popup was not established before this row ran (ACCEPT-POPUP-ITEMS: $PI_EV), so the flipped popup and the commit cannot be told from a key that landed on no popup"
fi

# ACCEPT-NEG: undefined name with IME up at EOF: no popup, Enter is a plain newline, the a. line is untouched.
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; key a; adb shell input keyevent 56; sleep 2; shot ime-neg-before; LB=$(stlnr inb)
adb shell input keyevent 66; sleep 1.2; shot ime-neg-after; LA=$(status ina)
res ACCEPT-NEG "IME up, EOF, a. (undefined: nothing to complete) -> Enter is a plain newline (status '$LA', expect Ln $((LB+1)), Col 1) and the a. line is intact. WHETHER A POPUP WAS ON SCREEN IS NOT ASSERTED HERE: the completion list is in NO accessibility window at all (CompletionA11yProbeTest walks UiAutomation.getWindows() and finds its label in none of them, 25 Dec), so no dump can read it; ime-neg-before.png is the frame a person reads and the row does not claim the absence" $(echo "$LA" | grep -qE "Ln $((LB+1)), Col 1([^0-9]|\$)" && echo 1 || echo 0) "see ime-neg-before.png ime-neg-after.png"

# ACCEPT-FLIP-KEYS: Enter/Esc/Tab once each through the flipped popup at EOF with the IME up.
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 3; key down; sleep 0.6; shot ime-flip-down; LB=$(stlnr ifd)
adb shell input keyevent 66; sleep 1.2; LD=$(status ifda)
R1=$(echo "$LD" | grep -qE "Ln $LB, Col 7([^0-9]|\$)" && echo 1 || echo 0)
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 3; shot ime-flip-esc-before
adb shell input keyevent 111; sleep 1; SM=$(status ifem); adb shell input keyevent 66; sleep 1.2; LE=$(status ifea)
R2=$(echo "$SM" | grep -qE 'Col 3([^0-9]|$)' && ! echo "$SM" | grep -q 'selected' && echo "$LE" | grep -qE 'Col 1([^0-9]|$)' && echo 1 || echo 0)
if [ "${POPUP_OK:-0}" = 1 ]; then
  res ACCEPT-FLIP-KEYS "flipped popup at EOF, IME up: Down+Enter commits the second member ($R1; status '$LD', expect Col 7) - Esc closes the popup, A. line untouched ($R2; mid '$SM' expect Col 3, after '$LE' expect Col 1)" $([ "$R1" = 1 ] && [ "$R2" = 1 ] && echo 1 || echo 0) "see ime-flip-down.png ime-flip-esc-before.png"
else
  resn ACCEPT-FLIP-KEYS "flipped popup at EOF, IME up: Down+Enter commits the second member, Esc closes the popup" "the popup was not established before this row ran (ACCEPT-POPUP-ITEMS: $PI_EV), so Down+Enter and Esc cannot be told from keys that landed on no popup"
fi

# ACCEPT-TAB-LIVE (QA): Tab on a LIVE matching flipped popup COMMITS the selected item, like Enter
# (intended: standard IDE, sora default; the guard only stops stale/non-matching lists so the key does
# its normal job - that path is ACCEPT-TAB-FLIP).
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 3; shot ime-flip-tab-before; LB=$(stlnr iftb)
adb shell input keyevent 61; sleep 1.2; shot ime-flip-tab-after; LT=$(status ifta)
if [ "${POPUP_OK:-0}" = 1 ]; then
  res ACCEPT-TAB-LIVE "IME up, EOF, A. -> live flipped popup (ime-flip-tab-before.png) -> Tab: COMMITS the selected member (status '$LT', expect Ln $LB, Col 7, the A.mro() line)" $(echo "$LT" | grep -q "Ln $LB, Col 7" && echo 1 || echo 0) "see ime-flip-tab-before.png ime-flip-tab-after.png"
else
  resn ACCEPT-TAB-LIVE "IME up, EOF, live flipped popup -> Tab commits the selected member" "the popup was not established before this row ran (ACCEPT-POPUP-ITEMS: $PI_EV), so Tab's commit cannot be told from a Tab that landed on no popup"
fi

# ACCEPT-FLIP-ONE: the single-item case (QA: the most common one). Narrow A. -> A.o -> A.on at EOF with the
# IME up: the popup must STAY flipped through 3 -> 1 items (the re-anchor must not un-flip a short list),
# the one row flush above the caret, and Enter commits "one".
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 2; shot ime-narrow-3
key o; sleep 2; shot ime-narrow-2
key n; sleep 2; shot ime-narrow-1; LB=$(stlnr ion)
adb shell input keyevent 66; sleep 1.2; shot ime-flip-one-after; LA=$(status ioa)
if [ "${POPUP_OK:-0}" = 1 ]; then
  res ACCEPT-FLIP-ONE "IME up, EOF: narrow A. -> A.o -> A.on, popup stays flipped through 3 -> 1 items (ime-narrow-3/2/1.png: one row visible, flush above the caret, judged) -> Enter commits one (status '$LA', expect Ln $LB, Col 7)" $([ -n "$LB" ] && echo "$LA" | grep -q "Ln $LB, Col 7" && echo 1 || echo 0) "see ime-narrow-3.png ime-narrow-2.png ime-narrow-1.png ime-flip-one-after.png"
else
  resn ACCEPT-FLIP-ONE "IME up, EOF: the single-item flipped popup stays flipped and Enter commits it" "the popup was not established before this row ran (ACCEPT-POPUP-ITEMS: $PI_EV), so the one-item list and its commit cannot be told from a key that landed on no popup"
fi

# ACCEPT-IME-FLUSH: the flipped window's bottom edge must sit flush above the caret row for a SHORT
# filtered list and for the LONG list (QA review: stale-height placement leaves a gap or overlap).
# THE PREDICATE IS THE popup-pos LINE, GATED ON posSrc=view. When the list view is laid out, y/h come from its
# getLocationOnScreen and are authoritative (posSrc=view); on the first placement it is not laid out and the line
# carries anchor arithmetic instead (posSrc=anchor). The flush assertion compares the popup's bottom edge (y+h)
# against the caret row's top (caretTop): flush means y+h <= caretTop and the gap is the caret row's own height or
# less; the caret row covered is y+h > caretTop. When the only line in the window is posSrc=anchor the row reports
# NO-SIGNAL naming that, rather than comparing an estimate against a measurement.
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; key o; key n; sleep 3; shot ime-flush-short; LB=$(stlnr ifs)
# THE FIX PUBLISHES THE LINE AFTER THE PLACEMENT IS LAID OUT, so the settled line can land a frame or two after the
# key. Sampling once with tail -1 caught the posSrc=anchor estimate and read NO-SIGNAL on a build that does publish a
# measurement. The window now waits up to 4s for a settled line (posSrc=view or view-unsettled) and falls back to the
# last line it saw, so an estimate is still an estimate and a missing line is still missing.
imepos(){ local i l; for i in 1 2 3 4 5 6 7 8; do l=$(grep -o 'popup-pos .*' "$OUT/logcat-full.txt" 2>/dev/null | grep -E 'posSrc=(view|view-unsettled|anchor-unsettled)' | tail -1); [ -n "$l" ] && { echo "$l"; return 0; }; sleep 0.5; done; grep -o 'popup-pos .*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
IMEF_S=$(imepos)
adb shell input keyevent 111; sleep 1
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 3; shot ime-flush-long
IMEF_L=$(imepos)
IMEF_OK=$(python3 - "$IMEF_S" "$IMEF_L" <<'PYX'
import re, sys
def check(line):
    # [a-z-]+ NOT [a-z]+: 'anchor-unsettled' was captured as 'anchor' because the hyphen ended the class, so the row
    # refused the placement's own line as an estimate even after it learned to accept it. Run 50583973977 read NO-SIGNAL
    # on a line that says posSrc=anchor-unsettled.
    m = re.search(r'y=(-?\d+) h=(-?\d+) posSrc=([a-z-]+)', line)
    if not m: return ('none', 0)
    y, h, src = int(m.group(1)), int(m.group(2)), m.group(3)
    if src not in ('view', 'view-unsettled', 'anchor-unsettled'): return (src, 0)
    c = re.search(r'caretTop=(-?\d+)', line)
    if not c: return ('nocaret', 0)
    ct = int(c.group(1))
    return ('view', 1 if y + h <= ct and y + h >= ct - 200 else 0)
s = check(sys.argv[1]); l = check(sys.argv[2])
if s[0] == 'anchor' or l[0] == 'anchor': print('anchor')
elif s[0] not in ('view', 'view-unsettled', 'anchor-unsettled') or l[0] not in ('view', 'view-unsettled', 'anchor-unsettled'): print('none')
else: print(1 if s[1] and l[1] else 0)
PYX
)
if [ "$IMEF_OK" = anchor ]; then
  resn ACCEPT-IME-FLUSH "IME up, EOF: flipped popup bottom edge flush above the caret row (SHORT and LONG list)" "the only popup-pos line in the window is posSrc=anchor (the list view is not laid out yet, so y/h are anchor arithmetic, not a measurement) - the row cannot compare an estimate against the caret row; short='$IMEF_S' long='$IMEF_L'"
elif [ "$IMEF_OK" = none ]; then
  resn ACCEPT-IME-FLUSH "IME up, EOF: flipped popup bottom edge flush above the caret row (SHORT and LONG list)" "no popup-pos line with posSrc/caretTop in this window (short='$IMEF_S' long='$IMEF_L') - the build does not carry the placement line"
else
  res ACCEPT-IME-FLUSH "IME up, EOF: flipped popup bottom edge flush above the caret row with a SHORT list (A.on filter) and with the LONG list (A.), posSrc=view or view-unsettled or anchor-unsettled (the placement's own numbers when the child will not settle, with the child's disagreement kept on the line as childY=/childH=): popup bottom (y+h) <= caretTop and within one row of it" "$([ "$IMEF_OK" = 1 ] && echo 1 || echo 0)" "short: $IMEF_S; long: $IMEF_L; ime-flush-short.png ime-flush-long.png"
fi

# ACCEPT-IME-EOF-LAND: landscape, IME up, EOF: popup readable above the caret, not clipped by the IME/tab strip.
land; sleep 2; adb shell input tap 800 300; sleep 2; IME1=$(imeup && echo yes || echo no)
adb shell input keycombination $CTRL $(keycode_of end); sleep 1; key enter; adot; sleep 3; shot ime-eof-land-before; LB=$(stlnr ilb)
adb shell input keyevent 66; sleep 1.2; shot ime-eof-land-after
port; sleep 2; LA=$(status ila)
res ACCEPT-IME-EOF-LAND "landscape, IME up ($IME1, expect yes), EOF, A. -> popup above the caret -> Enter commits (status '$LA' read after rotating back - the landscape dump with the IME up carries no status text - expect Col 7)" $([ "$IME1" = yes ] && echo "$LA" | grep -q "Col 7" && echo 1 || echo 0) "see ime-eof-land-before.png ime-eof-land-after.png (the frame is judged in ACCEPT-IME-EOF-LAND-VIS)"
# ACCEPT-IME-EOF-LAND-VIS: the frame half of ACCEPT-IME-EOF-LAND, split out so the commit row's PASS rests only
# on the status read; the placement judgement is now a predicate over the popup-pos line, GATED ON posSrc=view:
# the flipped popup sits above the caret (y+h <= caretTop), >= 2 items, and is not clipped by the IME (y+h <= imeTop)
# or the tab strip (y >= editorTop). When the only line is posSrc=anchor the row reports NO-SIGNAL naming that.
IMEV=$(grep -o 'popup-pos .*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
# chromeAbove: the editor's top edge minus the window's top edge - the chrome the flip is allowed to cross into.
# editorTop comes from the popup-pos line; the window top from the dump root (the landscape dump with the IME up).
IMEV_WINTOP=$(python3 - "$OUT/ime-eof-land-before.xml" <<'PYX'
import re, sys
try: x = open(sys.argv[1], errors='ignore').read()
except OSError: print(0); sys.exit(0)
m = re.search(r'<node [^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)
print(int(m.group(2)) if m else 0)
PYX
)
IMEV_OK=$(python3 - "$IMEV" "${IMEV_WINTOP:-0}" <<'PYX'
import re, sys
line = sys.argv[1]
win_top = int(sys.argv[2]) if len(sys.argv) > 2 else 0
m = re.search(r'y=(-?\d+) h=(-?\d+) posSrc=([a-z]+)', line)
if not m: print('none'); sys.exit(0)
y, h, src = int(m.group(1)), int(m.group(2)), m.group(3)
if src != 'view': print('anchor'); sys.exit(0)
c = re.search(r'caretTop=(-?\d+) caretBottom=(-?\d+) editorTop=(-?\d+) imeTop=(-?\d+)', line)
it = re.search(r'items=(\d+)', line)
if not c or not it: print('none'); sys.exit(0)
ct, cb, et, ime = map(int, c.groups())
n = int(it.group(1))
chrome_above = et - win_top
print(1 if y + h <= ct and y >= et - chrome_above and (ime < 0 or y + h <= ime) and n >= 2 else 0)
PYX
)
if [ "$IMEV_OK" = anchor ]; then
  resn ACCEPT-IME-EOF-LAND-VIS "landscape, IME up, EOF: the flipped popup sits above the caret with >= 2 items, not clipped by the IME or the tab strip" "the only popup-pos line in the window is posSrc=anchor (the list view is not laid out yet, so y/h are anchor arithmetic, not a measurement) - the row cannot compare an estimate against the caret/IME; line='$IMEV'"
elif [ "$IMEV_OK" = none ]; then
  resn ACCEPT-IME-EOF-LAND-VIS "landscape, IME up, EOF: the flipped popup sits above the caret with >= 2 items, not clipped by the IME or the tab strip" "no popup-pos line with posSrc/caretTop/imeTop/items in this window (line='$IMEV') - the build does not carry the placement line"
else
  res ACCEPT-IME-EOF-LAND-VIS "landscape, IME up, EOF: the flipped popup sits above the caret (y+h <= caretTop), >= 2 items, not clipped by the IME (y+h <= imeTop), and its top is at or below editorTop - chromeAbove (chromeAbove = editorTop - windowTop, from the popup-pos line and the dump root; the flip may cross the editor top into the chrome but not off the window), posSrc=view" "$([ "$IMEV_OK" = 1 ] && echo 1 || echo 0)" "popup-pos: $IMEV; window top: ${IMEV_WINTOP:-0}; ime-eof-land-before.png"
fi

# saved-file proof: Ctrl+S, then count the committed member lines on the device copy (basic greps summed - ERE alternation is unreliable in toybox)
ctrl s; sleep 3
# THE COUNT IS A READING, AND A FAILED READING IS NOT A ZERO. These three counts used to be
#   G1=$(adb shell grep -c '^A\.mro()$' /sdcard/...)
# and the local shell strips the quotes, so the DEVICE shell received the parentheses bare: "syntax error: unexpected (",
# an empty count, ${G1:-0} making it 0, and a FAIL that pointed at the product. lib/count.inc.sh's dev_count reads the
# file here instead, so the pattern never reaches the device's shell, and it refuses to turn a silence into a number.
# lib/count.inc.sh's dev_count pulls the file off the device with `adb exec-out cat` and counts it HERE, so no pattern is
# ever handed to the device's shell - and it refuses an empty or failed read instead of setting the variable to 0.
SPDEV=/sdcard/Documents/kpproj/sp.py
GWHY=""; G1=""; G2=""; G3=""; NM=""
dev_count G1 '^A\.mro\(\)$' "$SPDEV" || GWHY="$COUNT_WHY"
[ -z "$GWHY" ] && { dev_count G2 '^A\.one\(\)$' "$SPDEV" || GWHY="$COUNT_WHY"; }
[ -z "$GWHY" ] && { dev_count G3 '^A\.two\(\)$' "$SPDEV" || GWHY="$COUNT_WHY"; }
[ -z "$GWHY" ] && NM=$(( G1 + G2 + G3 ))
adb shell tail -14 /sdcard/Documents/kpproj/sp.py | tr -d '\r' > "$OUT/accept-ime-file.txt" 2>/dev/null || true   # the reading the cell cites, kept in the archive
if [ -n "$GWHY" ]; then
  # A ROW THAT COULD NOT COUNT ITS SUBJECT ABSTAINS AND SAYS WHY. The reason is the device's own answer, not a verdict.
  precondition_row ACCEPT-IME-FILE "saved sp.py holds the committed member lines" "not measured: $GWHY"
else
  res ACCEPT-IME-FILE "saved sp.py holds the committed member lines (A.mro()=$G1 A.one()=$G2 A.two()=$G3 total=$NM, expect 6: IME-MID + IME-EOF + FLIP-KEYS Down+Enter + FLIP-KEYS Tab-commit + FLIP-ONE + LAND)" $([ "$NM" = 6 ] && echo 1 || echo 0) "accept-ime-file.txt (the last 14 lines of the saved sp.py, pulled off the device): $(tr '\n' '|' < "$OUT/accept-ime-file.txt" 2>/dev/null)"
fi

# ---- THE TRANSPORT ITSELF: A KNOWN STRING IN, THE SAME STRING OUT ----
# A RUN TYPED `pr` AND THE BUFFER HELD `ph`. Run 51879594007's accept-py-throttle.png shows line 42 as `pr` with no
# caret and line 43 as `ph` with the caret after it, and the status line there reads Ln 43, Col 7 - four spaces of
# auto-indent and two characters. The row that took that frame sends its burst as ONE `adb shell input text 'pr'`
# (:438, txt() at :26), so nothing in the row put an `h` in the text. No row in this script could have noticed one
# either: every row here reads a column, an item count or a popup, and a substituted character keeps all three.
#
# WHY THE READ IS THE FILE AND NOT THE FRAME. A screenshot is a picture of a glyph, and the question here is whether the
# character in the buffer is the character that was typed - so the string is counted after Ctrl+S on the device copy,
# the same reading ACCEPT-IME-FILE takes one row above.
#
# WHY THE STRING IS TYPED TWICE, AND WHY THE SECOND ONE IS `pr`. `abcdef` puts the keyboard's own text path under a
# string with no member in front of it. `pr` is the pair that came out wrong, and it types into a list that IS up (`p`
# answers members), so the two halves separate the plain transport from the popup path: a red on the first says nothing
# arrived as typed, a red on the second says only that the popup path changed a character.
#
# WHY Esc BEFORE EVERY Enter. A popup that is up eats Enter as a commit, so a rep would land on the previous line and
# the count would read as a character fault when it was a line fault. Esc closes the popup (ACCEPT-ESC) and leaves the
# line alone.
INF_STR="abcdef"
INF_WHY=$(ime_ensure_up tapup) || true
if [ -n "$INF_WHY" ]; then
  precondition_row "ACCEPT-IN-FIDELITY" "a known string typed with the soft IME up reaches the editor unchanged: 5 lines of 'abcdef' and 5 of 'pr', read back line for line from the saved copy" "the soft IME would not come up before the probe: $INF_WHY"
else
  INF0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  for i in 1 2 3 4 5; do key esc; key enter; txt "$INF_STR"; done
  for i in 1 2 3 4 5; do key esc; key enter; txt "pr"; done
  ctrl s; sleep 3
  adb shell tail -10 /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' > "$OUT/accept-in-fidelity.txt" 2>/dev/null || : > "$OUT/accept-in-fidelity.txt"
  INF_N=0; INF_OK=0; INF_BAD=""
  while IFS= read -r inf_ln; do
    INF_N=$((INF_N + 1))
    inf_want="$INF_STR"; [ "$INF_N" -gt 5 ] && inf_want="pr"
    if [ "$inf_ln" = "$inf_want" ]; then INF_OK=$((INF_OK + 1)); else INF_BAD="$INF_BAD [$INF_N]'${inf_ln}'"; fi
  done < "$OUT/accept-in-fidelity.txt"
  # THE APP'S OWN STATEMENT OF WHAT IT RECEIVED, for the case where the buffer and the keystrokes disagree: every
  # completion request logs the prefix it computed from the text it already holds, so these say whether the wrong
  # character was in the text before any of the app's own completion code ran.
  # THE WINDOW IS TESTED BEFORE IT IS READ, AND A FAILED READ IS NAMED RATHER THAN COUNTED AS ZERO. This row exists to stop
  # rows standing on evidence they never produced, so it may not stand on a window it never wrote: the capture is asked
  # first (logcap_why is the tree's own sentence for a capture that wrote nothing), then the bounded window's own existence,
  # and every count keeps grep's exit status. `grep -c` exits 1 when it selected no line, which is a successful read of
  # zero, and anything above that is a read that failed - the two are told apart here instead of both becoming 0.
  INFW="$OUT/accept-in-fidelity-window.txt"
  INF_WHY=$(logcap_why)
  if [ -z "$INF_WHY" ]; then
    tail -n +$((INF0 + 1)) "$OUT/logcat-full.txt" > "$INFW" 2>/dev/null || : > "$INFW"
    [ -s "$INFW" ] || INF_WHY="the bounded window $INFW was not written, or is empty, so the prefixes this row reports were never read"
  fi
  INF_EV=''; INF_KP=0; INF_PFX=''
  if [ -z "$INF_WHY" ]; then
    INF_EV=$(grep -o "prefix='[^']*'" "$INFW" 2>/dev/null | tail -6 | tr '\n' ' ')
    inf_rc=0; INF_KP=$(grep -c -w 'KeyPort' "$INFW" 2>/dev/null) || inf_rc=$?
    [ "$inf_rc" -le 1 ] || INF_WHY="counting the KeyPort lines in $INFW failed (grep exit $inf_rc)"
  fi
  if [ -z "$INF_WHY" ]; then
    inf_rc=0; INF_PFX=$(grep -c "prefix='" "$INFW" 2>/dev/null) || inf_rc=$?
    [ "$inf_rc" -le 1 ] || INF_WHY="counting the request prefixes in $INFW failed (grep exit $inf_rc)"
  fi
  INF_KP=${INF_KP:-0}
  # NO LINE IS NOT AGREEMENT. The verdict rests on the file, so an empty log does not change it - but a reader of this
  # cell would otherwise read "prefixes: none" as "the app agreed", and those are different facts: with no request
  # prefix, nothing here says which characters the app received, and the saved copy is the whole of the evidence.
  # THE COMPARISON RUNS ONLY ON A READ THAT SUCCEEDED. When it did not, the cell says the window was unread - it does not
  # say "none", because none is a reading and this is the absence of one.
  if [ -z "$INF_WHY" ] && [ "${INF_PFX:-0}" -eq 0 ]; then
    INF_EV="none - the window carried $INF_KP KeyPort line(s) and not one request prefix, so no line here says which characters the app received and the saved copy is the only evidence this row has"
  fi
  if [ -n "$INF_WHY" ]; then
    INF_EV="unread - $INF_WHY"
  fi
  if [ "$INF_N" -eq 0 ]; then
    resn ACCEPT-IN-FIDELITY "a known string typed with the soft IME up reaches the editor unchanged" "the device copy could not be read back after Ctrl+S (accept-in-fidelity.txt is empty), so there is no buffer to compare the typed string against; the window carried $INF_KP KeyPort line(s)"
  else
    res ACCEPT-IN-FIDELITY "a known string typed with the soft IME up reaches the editor unchanged: 5 lines of 'abcdef' then 5 of 'pr', each typed through one input text, read back line for line from the saved copy" "$([ "$INF_OK" -eq 10 ] && echo 1 || echo 0)" "lines exactly as typed: $INF_OK of 10 (expect 10); lines read: $INF_N; lines that differ: ${INF_BAD:-none}; last request prefixes the app logged: ${INF_EV:-none}; accept-in-fidelity.txt accept-in-fidelity-window.txt"
  fi
fi

# ---- THE PROVIDER'S OWN PUBLISH, AND THE ADAPTER'S COUNT, EACH READ IN A BOUNDED WINDOW ----
# A popup being up says nothing about what it holds, and its item count says nothing about whether those items are
# members. Two lines say it: the provider's own publish line (py-complete published jedi=N snippets=M) and the one
# number the commit path reads (commit-key ... count=C). Neither was asserted anywhere, which is why a popup full of
# the editor's own identifiers could pass for a member list for weeks.
# A ROW THAT CAN PASS ON A LINE FROM AN EARLIER ROW IS NOT A MEASUREMENT, so the window is bounded by line count
# rather than by grepping the whole cumulative log.
# THE PY ROWS TYPE, SO THEY OWN THE TWO FACTS THAT DECIDE WHERE THE TYPING LANDS. The keyboard is raised once in this
# script, at :135, and never again: two ESC presses and a Ctrl+S sit between that raise and this block. On build 2115 the
# app's own line at 07:18:30 said `keyboardUp=false`, and then not one KeyPort line appeared for nine seconds while this
# block typed - so the rows measured an input that never reached the app and reported it as a product that never
# answered. A keyboard that went down and an app that is not in front are the row's preconditions, not the product's
# defects, and each says which fact was missing instead of leaving a window with nothing in it.
PYT_SUBJ="a burst is deferred, not dropped: p and r sent inside cancelCompletionNs still start a request after both keys are in the text, and it puts up a member list (jedi members, snippets=0) with no key in between"
PY_FG=$(fgsnap focus | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
PY_IME_WHY=$(ime_ensure_up tapup) || true
PY_PRE=""
case "$PY_FG" in *app.keyport.ide*) : ;; *) PY_PRE="the app is not the resumed activity (${PY_FG:-nothing readable from dumpsys activity activities}), so the typing below would land somewhere else" ;; esac
if [ -z "$PY_PRE" ] && [ -n "$PY_IME_WHY" ]; then PY_PRE="the soft IME would not come up before typing: $PY_IME_WHY"; fi
if [ -n "$PY_PRE" ]; then
  precondition_row "ACCEPT-PY-PUBLISHED" "after typing A. in a python tab, the provider publishes its members (published jedi=N with N > 0)" "$PY_PRE"
  precondition_row "ACCEPT-PY-COUNT" "with the member list up, Tab commits from a list the adapter is holding (commit-key ... count=C with C > 0)" "$PY_PRE"
  precondition_row "ACCEPT-PY-THROTTLE" "$PYT_SUBJ" "$PY_PRE"
  precondition_row "ACCEPT-PY-THROTTLE-COMMIT" "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "$PY_PRE"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0
fi
PYW0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
txt "A"; sleep 1; key period
# WAIT FOR THE POPUP, DO NOT SLEEP THROUGH IT. Measured on the device: the popup arrived about 120 ms after the key and
# was gone again within seconds, so a fixed sleep pressed Tab into a window that was not there. showing=false count=0
# is a key landing on a dismissed popup, not a commit that failed, and a row that reds on its own sleep is read as a
# product failure by whoever sees it next. The row presses Tab when the popup is up, and when it never comes up it
# says so instead of judging a commit it never observed.
# THE KEY IS PRESSED ONLY INTO A POPUP THAT SAYS IT IS UP AND HAS A ROW SELECTED. On 2026-12-26 the app logged
# `showing=false inProgress=false sel=-1 thread=false count=41` at the moment this row pressed Tab, and a popup-show with
# showing=true followed 150ms later: the row pressed the commit key before the thing it was testing existed, then read the
# `hide=` field as if it were that key's outcome. A popup-pos line with items >= 1 says a list was drawn; it does not say
# the adapter is showing one with a selection, so the state is read from the app's own fields and the row abstains naming
# them when it cannot see them.
PYPOP=""; PI_STATE=""
for i in $(seq 1 12); do
  if popup_commit_state "$OUT/logcat-full.txt" "$PYW0"; then PYPOP=1; break; fi
  sleep 0.5
done
PY_UP=$PI_STATE
shot accept-py-before
if [ -n "$PYPOP" ]; then adb shell input keyevent 61; sleep 2; fi
shot accept-py-after
tail -n +$((PYW0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-window.txt" 2>/dev/null || : > "$OUT/accept-py-window.txt"
PY_PUB=$(grep -o 'py-complete published jedi=[0-9]* snippets=[0-9]*' "$OUT/accept-py-window.txt" 2>/dev/null | tail -1)
PY_J=$(printf '%s' "$PY_PUB" | sed -n 's/.*jedi=\([0-9]*\).*/\1/p')
PY_S=$(printf '%s' "$PY_PUB" | sed -n 's/.*snippets=\([0-9]*\).*/\1/p')
if [ -z "$PY_PUB" ]; then
  resn ACCEPT-PY-PUBLISHED "after typing A. in a python tab, the provider publishes its members (published jedi=N with N > 0)" "no 'py-complete published' line in the bounded window ($OUT/accept-py-window.txt); that window carried $(grep -c 'py-complete' "$OUT/accept-py-window.txt" 2>/dev/null || echo 0) py-complete line(s). A request that threw before publishing and a build without the line read the same here, and both mean the members never reached the publisher"
else
  res ACCEPT-PY-PUBLISHED "after typing A. in a python tab, jedi's members reach the publisher: jedi=$PY_J asserted > 0, snippets=$PY_S reported only (a snippet row is not a member and must never satisfy this row)" "$([ "${PY_J:-0}" -gt 0 ] && echo 1 || echo 0)" "published line: $PY_PUB; accept-py-before.png"
fi
CK=$(grep -o 'commit-key k=61.*' "$OUT/accept-py-window.txt" 2>/dev/null | tail -1)
CKC=$(printf '%s' "$CK" | sed -n 's/.*count=\([0-9]*\).*/\1/p')
if [ -z "$PYPOP" ]; then
  resn ACCEPT-PY-COUNT "with the member list up, Tab commits from a list the adapter is holding (commit-key ... count=C with C > 0)" "the adapter never reported a popup that was showing with a row selected before Tab (the last state line said '${PY_UP:-no line carrying sel=}'), so the key was not pressed and there is no commit to judge - a key pressed into a popup that is not up reads its own absence as the product's answer. The popup never came up within six seconds of typing A. (no popup-pos line with items >= 1 in the bounded window), so Tab was never pressed and there is no commit to judge; the same window carried $(grep -c 'py-complete' "$OUT/accept-py-window.txt" 2>/dev/null || echo 0) py-complete line(s), which is what the provider said while it was not showing"
elif [ -z "$CK" ]; then
  resn ACCEPT-PY-COUNT "with the member list up, Tab commits from a list the adapter is holding (commit-key ... count=C with C > 0)" "no commit-key line for Tab (k=61) in the bounded window, so the adapter's count cannot be read at the key - the build does not carry the commit-key instrument"
else
  if [ "${POPUP_OK:-0}" = 1 ]; then
    res ACCEPT-PY-COUNT "with the member list up, the adapter holds the published rows at the moment Tab is pressed: count=$CKC asserted > 0" "$([ "${CKC:-0}" -gt 0 ] && echo 1 || echo 0)" "commit-key line: $CK; accept-py-after.png"
  else
    resn ACCEPT-PY-COUNT "with the member list up, Tab commits from a list the adapter is holding" "the popup was not established before this row ran (ACCEPT-POPUP-ITEMS: $PI_EV), so the adapter count at the key cannot be read without a list on screen"
  fi
fi

# A COMPLETION THAT ONLY WORKS IF YOU TYPE SLOWLY IS BROKEN IN A WAY THE USER CANNOT SEE. cancelCompletionNs is 70 ms
# (DirectAccessProps:180), and the throttle branch used to hide the list, move the clock to now and start nothing - so the
# LAST key of a burst was dropped rather than deferred, and the popup appeared only when some later key did.
#
# THE WINDOW IS CHECKED BEFORE ANYTHING IS READ FROM IT. On build 2115 this row's window held seven lines from
# 07:18:43.526 to 07:18:53.010 and not one of them was a KeyPort line: EGL_emulation, StatusBarIconController, BpBinder,
# ProcessState, hwservicemanager, Gralloc4, servicemanager. The row read that as "the throttle never ran" and said the
# product had not done something nobody had asked it to do. A window with no app line in it is a reading failure, and it
# is now its own verdict, named with the lines and the span it covers - the same rule the certified dump got in 63381b39:
# the tool that reads is the subject, not the thing being read.
#
# THE BURST IS THE ROW'S OTHER PRECONDITION. Both characters go through ONE `input text` process, which is the closest this
# harness gets to a burst: a second `adb shell` call between them is milliseconds by construction, and two `input keyevent`
# calls are two processes on the device - and plain letters do not type through keyevents at all (isKeyBindingEvent needs
# ctrl, alt or shift; the characters come from the IME). Three attempts, then an input failure that says so.
PYT0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
PYT_THR=""; PYT_TRY=0
for pyt_try in 1 2 3; do
  PYT_TRY=$pyt_try
  # THE CARET IS NOT ON A CLEAN LINE HERE. ACCEPT-PY-COUNT's Tab committed a callable and left the caret BETWEEN its
  # brackets ("A.mro(|)"), and Enter there splits the call: the next line starts with ')' and the burst would land as
  # "pr)". jedi answers 0 items for that prefix at that position, so the row read the product's zero as the throttle
  # dropping the burst (run ci4-6bb9: published jedi=0 snippets=0 prefix='pr', the only FAIL in a run whose throttle
  # line and deferred request both fired). Ctrl+End first puts the burst on a fresh line at the end of the document.
  # Proven by throttle_burst_line_selftest.sh, which replays this block's input sequence on the caret Tab leaves.
  adb shell input keycombination $CTRL $(keycode_of end); sleep 0.6
  key enter                                 # a clean line, and a hide reason that is not the one the throttle will name
  txt "pr"
  for i in $(seq 1 12); do
    if tail -n +$((PYT0 + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -q 'reason=require-throttle'; then PYT_THR=1; break; fi
    sleep 0.25
  done
  [ -n "$PYT_THR" ] && break
done
# THE WAIT ASKS THE LIBRARY, NOT A PRIVATE GREP. This line used to wait on `grep -q 'popup-pos .*items=[1-9]'`, which
# is a local copy of one third of the question popup_items_probe() answers: items alone says a list existed in the adapter,
# and run 50899229527 read items=1 with h=0 - a list that never reached the screen. A pre-filter that says "no popup" here
# makes the row abstain on something the library would have seen, which is the row going blind in its own copy rather than
# in the product. Same 16 x 0.25 s, same place, one source.
PYT_POP=""
for i in $(seq 1 16); do
  if popup_items_probe "$OUT/logcat-full.txt" "$PYT0"; then PYT_POP=1; break; fi
  sleep 0.25
done
shot accept-py-throttle
# THE SAME RULE ON THE THROTTLED BURST: a drawn list is not a showing popup with a selection, and the commit key is
# pressed only when the app's own fields say it is.
PYT_UP=""
if [ -n "$PYT_POP" ]; then
  PYT_OK=0
  for i in $(seq 1 12); do
    if popup_commit_state "$OUT/logcat-full.txt" "$PYT0"; then PYT_OK=1; break; fi
    sleep 0.25
  done
  PYT_UP=$PI_STATE
  if [ "$PYT_OK" = 1 ]; then adb shell input keyevent 61; sleep 2; else PYT_POP=""; fi
fi
tail -n +$((PYT0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-throttle-window.txt" 2>/dev/null || : > "$OUT/accept-py-throttle-window.txt"
# A ZERO FROM A FAILED READ IS NOT A ZERO. These two counts used to end in ${X:-0}, so a window that could not be read
# became 0 KeyPort lines and the row below reported "no KeyPort line in the window" - a verdict on the product produced
# by a failure of the instrument. It is loud and it points the wrong way, which is worse than silence: the reader of a
# FAIL goes looking in the product. A failed read is named here and the rows abstain on it; a read that succeeded and
# found nothing is still a statement about the product and still reds.
PYT_KP_WHY=""
if [ ! -s "$OUT/accept-py-throttle-window.txt" ]; then
  PYT_KP_WHY="the throttle window $OUT/accept-py-throttle-window.txt is empty or absent, so the KeyPort lines in it were never counted"
  PYT_N=""; PYT_KP=""
else
  PYT_N=$(wc -l < "$OUT/accept-py-throttle-window.txt" 2>/dev/null)
  case "${PYT_N:-}" in
    ''|*[!0-9]*) PYT_KP_WHY="the line count of the throttle window came back as '${PYT_N:-nothing}', so it was not read" ;;
  esac
  if [ -z "$PYT_KP_WHY" ]; then
    PYT_KP=$(grep -c 'KeyPort *:' "$OUT/accept-py-throttle-window.txt" 2>/dev/null)
    case "${PYT_KP:-}" in
      ''|*[!0-9]*) PYT_KP_WHY="the count of KeyPort lines came back as '${PYT_KP:-nothing}', so the window was not read" ;;
    esac
  fi
fi
PYT_FIRST=$(head -1 "$OUT/accept-py-throttle-window.txt" 2>/dev/null | cut -c1-18)
PYT_LAST=$(tail -1 "$OUT/accept-py-throttle-window.txt" 2>/dev/null | cut -c1-18)
TK=$(grep -o 'commit-key k=61.*' "$OUT/accept-py-throttle-window.txt" 2>/dev/null | tail -1)
TKN=$(printf '%s' "$TK" | sed -n 's/.*count=\([0-9]*\).*/\1/p')
# THE HIDE THAT COUNTS IS THIS KEY'S, AND THE LINE ALREADY SAYS WHICH ONE THAT IS. `hide=` on a commit-key line is the
# LAST hide before the key, carried forward - this row used to grep `reason=commit` over the whole burst window, which
# counts a hide from anywhere in the setup and cannot say whether the Tab it just pressed put the list away. The
# attribution is on the line: hideN is how many showing-hides there had been when that last hide happened, and the
# window's own popup-hide line carries the same counter (EditorAutoCompletion.hide writes `popup-hide n=<hideCount>`).
# So the key's own hide is the FIRST popup-hide line after it, and it is this key's work only when its n is greater than
# the hideN the key carried forward - a number compared against a number, not a word read off a stale field.
TKL=$(grep -n 'commit-key k=61' "$OUT/accept-py-throttle-window.txt" 2>/dev/null | tail -1 | cut -d: -f1)
TK_HIDE=""; TK_HIDE_N=""; TK_HIDE_R=""
if [ -n "${TKL:-}" ]; then
  TK_HIDE=$(tail -n +$((TKL + 1)) "$OUT/accept-py-throttle-window.txt" 2>/dev/null | grep -m1 'popup-hide n=')
  TK_HIDE_N=$(printf '%s' "$TK_HIDE" | sed -n 's/.*popup-hide n=\([0-9]*\).*/\1/p')
  TK_HIDE_R=$(printf '%s' "$TK_HIDE" | sed -n 's/.*reason=\([a-zA-Z-]*\).*/\1/p')
fi
TK_HN=$(printf '%s' "$TK" | sed -n 's/.*hideN=\([0-9]*\).*/\1/p')
TK_SHOW=$(printf '%s' "$TK" | sed -n 's/.*showing=\([a-z]*\).*/\1/p')
# THE DEFERRED REQUEST IS THE SUBJECT, AND ITS OWN LINE IS THE PROOF IT RAN. `items >= 1` alone is satisfied by the
# THE BURST IS A PREFIX WITH MEMBERS, NOT A DOT. The row used to send 'A.' and read `prefix=''`, because
# CompletionHelper.computePrefix stops at the dot (MyCharacter.java:90) and an empty prefix makes the snippet plan publish
# the whole pack - twelve snippet rows that the row then counted as a member list, which its own comment says must never
# satisfy it. dev E's 0062 made the after-dot request publish members instead, and a deferred request after a dot then
# publishes nothing at all: the popup closes, the commit count is 0, and the row would red correctly for the wrong reason -
# measuring the dot path, not the throttle. So the burst is 'p' then 'r', two characters inside cancelCompletionNs, and the
# publish line it reads carries `prefix='pr'` with jedi members and NO snippets. That is the same deferral claim and it
# cannot be satisfied by the pack: `snippets=0` is asserted in the cell, not just the item count.
TPUB=$(grep -o "py-complete published jedi=[0-9]* snippets=[0-9]* prefix='pr'" "$OUT/accept-py-throttle-window.txt" 2>/dev/null | tail -1)
TPUB_J=$(printf '%s' "$TPUB" | sed -n 's/.*jedi=\([0-9]*\).*/\1/p'); TPUB_S=$(printf '%s' "$TPUB" | sed -n 's/.*snippets=\([0-9]*\).*/\1/p')
PYT_EV=$(grep -E 'py-complete (jedi items|published)' "$OUT/accept-py-throttle-window.txt" 2>/dev/null | tail -3 | cut -c1-18 | tr '\n' ' ')
# HOW FAR APART THE KEYSTROKES ACTUALLY WERE. The throttle compares request starts against cancelCompletionNs, and the
# publish line now carries gapMs, which is that same interval. Without it the "could not make a burst" verdict could
# only say the characters arrived "further apart", which is an inference from logcat timestamps - emission times, not
# request starts. PYT_WIN is the window the app compares against (DirectAccessProps.java:180, 70 ms) and is written
# here rather than read, because the row's job is to say which window it was measuring against.
PYT_WIN=70
PYT_GAPS=$(grep -o 'gapMs=[0-9-]*' "$OUT/accept-py-throttle-window.txt" 2>/dev/null | tail -3 | tr '\n' ' ')
PYT_GAPS=${PYT_GAPS:-none}
if [ -n "$PYT_KP_WHY" ]; then
  # THE WINDOW WAS NOT READ, SO NOTHING IN IT WAS MEASURED. This arm exists so the two failures never share a sentence:
  # "the window was read and held no KeyPort line" is a verdict on the product, and "the window was not read" is not.
  resn ACCEPT-PY-THROTTLE "$PYT_SUBJ" "not measured: $PYT_KP_WHY"
  resn ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "not measured: $PYT_KP_WHY"
elif [ "${PYT_KP:-0}" -eq 0 ]; then
  res ACCEPT-PY-THROTTLE "$PYT_SUBJ" 0 "THE WINDOW IS THE FAILURE, NOT THE BURST: $OUT/accept-py-throttle-window.txt carries $PYT_N line(s) from ${PYT_FIRST:-?} to ${PYT_LAST:-?} and not one of them is a KeyPort line, so nothing in it is the app's own statement about anything. The row typed into a window the app never logged into - the app was not running or not in front, or the capture was not the app's - and no verdict about the completion can be read from it"
  resn ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "the window carried no app line at all ($PYT_N line(s), ${PYT_FIRST:-?} to ${PYT_LAST:-?}), so there was no deferred popup to commit from"
elif [ -z "$PYT_THR" ]; then
  res ACCEPT-PY-THROTTLE "$PYT_SUBJ" 0 "THE ROW COULD NOT MAKE A BURST, so the product path it names was never measured: $PYT_TRY attempt(s) of one 'input text pr' produced no 'reason=require-throttle' line, while the window does carry $PYT_KP KeyPort line(s) from ${PYT_FIRST:-?} to ${PYT_LAST:-?} - so the app was logging and the two characters reached it further apart than cancelCompletionNs. The last three py-complete timestamps in that window are ${PYT_EV:-none}, and the gaps the publish lines report are ${PYT_GAPS} against a throttle window of ${PYT_WIN} ms - so the two keys of the burst were that far apart when the app measured them, and no verdict about the completion can be read from a burst that never happened. This is a failure of the input, not a verdict about the completion"
  resn ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "the row could not make a burst in $PYT_TRY attempt(s), so there was no deferred popup to commit from"
elif [ -z "$PYT_POP" ]; then
  # NO LIST REACHED THE SCREEN, AND THREE DIFFERENT FACTS READ THAT WAY. PYT_POP is set only by popup_items_probe, which
  # wants the list drawn (h>0 and showing), so an empty PYT_POP says the list never reached the screen - it does not say
  # the keystroke was dropped, and this arm used to name that cause as if it had measured it. The line that separates the
  # three is already in the window and is read above: the deferred request's own publish line. Present with members is a
  # display defect, present with nothing is an empty answer, absent is a request that never ran - and only the last of
  # those is the dropped keystroke this row exists for. No new field, and the window's best evidence is in hand at the
  # moment the verdict is written.
  if [ -n "$TPUB" ]; then
    if [ "${TPUB_J:-0}" -ge 1 ]; then
      res ACCEPT-PY-THROTTLE "$PYT_SUBJ" 0 "the deferred request answered ${TPUB_J} member(s) ('$TPUB') and no popup-pos line with items >= 1 followed it: the request ran and the list did not reach the screen, which is a display defect and not a dropped keystroke; accept-py-throttle.png"
    else
      resn ACCEPT-PY-THROTTLE "$PYT_SUBJ" "the deferred request ran and answered nothing ('$TPUB'), so there was no member list for the burst to show: that is this row's fixture and position, not the throttle - an empty answer and a dropped keystroke read the same on the screen and are not the same fact"
    fi
  else
    res ACCEPT-PY-THROTTLE "$PYT_SUBJ" 0 "the throttle ran and no publish line naming prefix='pr' followed it ($OUT/accept-py-throttle-window.txt): the deferred request never ran, so the keystroke was dropped, which is the defect this row exists for; accept-py-throttle.png"
  fi
  resn ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "no list reached the screen after the throttled burst (the last state line said '${PYT_UP:-no line carrying sel=}'), so Tab was not pressed and there is no commit to judge - and a popup that was never drawn cannot say whether a key would have committed from it"
else
  if [ -z "$TPUB" ]; then
    res ACCEPT-PY-THROTTLE "$PYT_SUBJ" 0 "the throttle ran and a list came up, but no publish line in the window names prefix='pr' ($OUT/accept-py-throttle-window.txt): the list that appeared was not the request this burst started (the publish line names the prefix it answered, and neither key of the burst ran one), so the keystroke may have been served by the earlier request"
  else
    res ACCEPT-PY-THROTTLE "$PYT_SUBJ" $([ "${TPUB_J:-0}" -ge 1 ] && [ "${TPUB_S:-1}" = 0 ] && echo 1 || echo 0) "a throttle line, a popup-pos with items >= 1, and '$TPUB' are all in $OUT/accept-py-throttle-window.txt after $PYT_TRY attempt(s): the deferred request published ${TPUB_J:-no} member(s) and ${TPUB_S:-an unread number of} snippet(s), and snippets must be 0 for this to be a member list rather than the pack; accept-py-throttle.png"
  fi
  if [ -z "$TK" ]; then
    resn ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "no commit-key line for Tab (k=61) in the bounded window, so the adapter's count cannot be read at the key"
  elif [ -z "$TK_HN" ]; then
    # NO-SIGNAL, NOT A VERDICT. Without hideN the key line cannot say whether this Tab hid anything, and a build that
    # predates the field reads exactly like a commit that hid nothing - which is the confusion the fields were added to
    # remove, so it is named here instead of being reported as the product's answer.
    resn ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member (commit-key ... count=C with C > 0, and the first popup-hide line after it names commit with an n greater than the hideN the key carried forward)" "the commit-key line carries no hideN= field ('$TK'), so it cannot say whether this Tab was the thing that put the list away: this build predates the attribution fields, and its silence is the same reading as a key that hid nothing"
  else
    TKCK=0
    [ "${TKN:-0}" -gt 0 ] && [ "$TK_HIDE_R" = commit ] && [ -n "$TK_HIDE_N" ] && [ "$TK_HIDE_N" -gt "${TK_HN:-0}" ] && TKCK=1
    res ACCEPT-PY-THROTTLE-COMMIT "after a throttled burst the first Tab commits a member: count=${TKN:-unread} asserted > 0, and the first popup-hide line after the key names reason=${TK_HIDE_R:-none} with n=${TK_HIDE_N:-none}, against the hideN=${TK_HN:-none} the key carried forward (asserted: count>0, reason=commit, n>hideN)" "$TKCK" "commit-key line: $TK; first popup-hide line after it: ${TK_HIDE:-none}; showing at the key: ${TK_SHOW:-unread}"
  fi
fi

# ---- ACCEPT-PY-MEMBER-DOT: A DOT IS NOT A STATEMENT START, AND THE PAIR IS THE PROOF ----
# A member dot used to publish the whole snippet pack: `A.` produced `jedi items=0 prefix=''` and then
# `published jedi=0 snippets=12`, so the popup that appeared for a dot was twelve keyword rows, and because a visible
# popup commits on Enter, Enter there inserted a snippet body instead of a newline. The pack no longer answers a dot.
#
# ONE PUBLISH LINE CANNOT PROVE THAT, and this is the whole reason the row reads two windows. `jedi=0 snippets=0
# prefix=''` is also what a build that publishes nothing at all logs, and a build that still offered the pack would log
# snippets=12 - so the dot line alone separates neither of those from the fix. The member prefix is the other half: in
# the same document, `A` publishes jedi>=1 and puts a list up. A row that saw only the first half would pass on a build
# where completion had stopped working altogether.
MDT_SUBJ="a member dot offers members and not the snippet pack: the dot request publishes snippets=0 and puts no list up, and a member prefix in the same document publishes jedi>=1 and does"
MDT_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
key enter; sleep 1
txt "A"; sleep 1; key period; sleep 3
tail -n +$((MDT_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-dot-window.txt" 2>/dev/null || : > "$OUT/accept-py-dot-window.txt"
MDT_KP=$(grep -c -w 'KeyPort' "$OUT/accept-py-dot-window.txt" 2>/dev/null || true)
[ -n "$MDT_KP" ] || MDT_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
MDT_PUB=$(grep -o "py-complete published jedi=[0-9]* snippets=[0-9]* prefix=''" "$OUT/accept-py-dot-window.txt" 2>/dev/null | tail -1)
# THE POSITION AND THE SOURCE, BECAUSE A COUNT ALONE CANNOT NAME ITS INPUT. jedi 0.19.2 answers 41 members for this
# row's fixture at line 13 col 2 and 11 globals at col 1 (measured in the sandbox on 2026-12-28), so "jedi=0" names a
# position only when the line, the column, the source's line count and the character at the caret are beside it.
MDT_FULL=$(grep -o "py-complete published jedi=[0-9]* snippets=[0-9]* prefix=''.*line=[0-9]* col=[0-9]* lines=[0-9]* at='[^']*' member=[a-z]*" "$OUT/accept-py-dot-window.txt" 2>/dev/null | tail -1)
MDT_POS=$(printf '%s' "$MDT_FULL" | sed -n 's/.*\(line=[0-9]* col=[0-9]* lines=[0-9]* at=.\{0,6\}.*\)/\1/p')
MDT_S=$(printf '%s' "$MDT_PUB" | sed -n 's/.*snippets=\([0-9]*\).*/\1/p')
MDT_J0=$(printf '%s' "$MDT_PUB" | sed -n 's/.*jedi=\([0-9]*\).*/\1/p')
# THE LIST HAS TO CLOSE, AND THE ROW HAS TO BE ABLE TO SEE IT CLOSE. An answer of nothing used to leave the previous
# keystroke's list on screen - 11 globals still up after a dot - so "no items" is not the same reading as "no list".
# The app writes popup-empty when it dismisses a list because the request answered nothing; a build that predates that
# line is NO-SIGNAL here, not a pass, because a popup that closed for some other reason reads the same without it.
# THE WINDOW IS NOT THE REQUEST, AND THIS ROW WAS FAILING ON ITS OWN SETUP. The window opens before the row types: it
# holds `key enter`, then `txt "A"`, then `key period` (the three lines above), so the member keystroke is inside it.
# `A` is a member prefix that answers, so on any build where completion works at all that window carries popup-pos lines
# with items>=1 before the dot is ever sent, and a count over the whole window can never be 0 - the dot half was red on
# a clause its own input guarantees (device row: "the dot publishes snippets=0 (asserted 0) with 5 popup-pos line(s)
# carrying items>=1"). The dot request's own publish line is inside the same window, so the split needs no new log field:
# everything from the LAST `prefix=''` publish line on is the dot's, and everything before it belongs to the keystrokes
# that set the row up. The publish line itself STAYS in the slice: this file is the one the row counts in and the one the
# route reader will be handed, so both walk the same bytes and a disagreement between them is about the product rather
# than about where a slice was cut. It costs the count nothing - a publish line is not a popup-pos line. The whole-window
# count still travels, because the difference between the two is the evidence.
MDT_REQ=$OUT/accept-py-dot-request.txt
: > "$MDT_REQ" 2>/dev/null || true
if [ -n "$MDT_PUB" ]; then
  awk -v want="$MDT_PUB" '{ line[NR] = $0 } index($0, want) { last = NR } END { for (i = last; i <= NR; i++) print line[i] }' \
    "$OUT/accept-py-dot-window.txt" > "$MDT_REQ" 2>/dev/null
fi
MDT_POP_ALL=$(popup_items_lines "$OUT/accept-py-dot-window.txt"); MDT_POP_ALL_RC=$?
MDT_EMPTY=$(grep -c 'popup-empty' "$MDT_REQ" 2>/dev/null || true)
[ -n "$MDT_EMPTY" ] || MDT_EMPTY=0
MDT_POP=$(popup_items_lines "$MDT_REQ"); MDT_POP_RC=$?   # the count from the reader that answers the boolean, over the dot's own lines
# the other half, from a fresh line so the prefix is the member name and not the dot line's tail
MDT_W1=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
key enter; sleep 1
txt "A"; sleep 3
tail -n +$((MDT_W1 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-member-window.txt" 2>/dev/null || : > "$OUT/accept-py-member-window.txt"
MDT_KP1=$(grep -c -w 'KeyPort' "$OUT/accept-py-member-window.txt" 2>/dev/null || true)
[ -n "$MDT_KP1" ] || MDT_KP1=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
MDT_PUB1=$(grep -o "py-complete published jedi=[0-9]* snippets=[0-9]* prefix='A'" "$OUT/accept-py-member-window.txt" 2>/dev/null | tail -1)
MDT_FULL1=$(grep -o "py-complete published jedi=[0-9]* snippets=[0-9]* prefix='A'.*line=[0-9]* col=[0-9]* lines=[0-9]* at='[^']*' member=[a-z]*" "$OUT/accept-py-member-window.txt" 2>/dev/null | tail -1)
MDT_POS1=$(printf '%s' "$MDT_FULL1" | sed -n 's/.*\(line=[0-9]* col=[0-9]* lines=[0-9]* at=.\{0,6\}.*\)/\1/p')
MDT_J1=$(printf '%s' "$MDT_PUB1" | sed -n 's/.*jedi=\([0-9]*\).*/\1/p')
MDT_POP1=$(popup_items_lines "$OUT/accept-py-member-window.txt"); MDT_POP1_RC=$?
shot accept-py-member-dot
if [ "$MDT_KP" -eq 0 ] || [ ! -s "$OUT/accept-py-dot-window.txt" ] || [ "$MDT_KP1" -eq 0 ] || [ ! -s "$OUT/accept-py-member-window.txt" ] || [ "${MDT_POP_RC:-0}" != 0 ] || [ "${MDT_POP1_RC:-0}" != 0 ]; then
  resn ACCEPT-PY-MEMBER-DOT "$MDT_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE DOT: accept-py-dot-window.txt carries $MDT_KP KeyPort line(s) and accept-py-member-window.txt carries $MDT_KP1, so one of the two windows holds no statement by the app at all - the typing did not reach it, or the capture was not the app's, and nothing about the dot can be read from here (dot window: $(wc -l < "$OUT/accept-py-dot-window.txt" 2>/dev/null || echo 0) line(s); member window: $(wc -l < "$OUT/accept-py-member-window.txt" 2>/dev/null || echo 0) line(s))"
elif [ -z "$MDT_POS" ] || [ -z "$MDT_POS1" ]; then
  # A COUNT THAT CANNOT NAME ITS INPUT IS NOT A VERDICT ABOUT THE DOT. Both publish lines are here and neither carries
  # the position the request was made at, so "jedi=0" could be a wrong column, a source that lost the class, or a
  # query jedi does not answer - and this row would be reporting one of the three as if it were the other two.
  resn ACCEPT-PY-MEMBER-DOT "$MDT_SUBJ" "the publish lines carry no position, so a count cannot be attributed to an input: the dot line is '${MDT_PUB:-none}' and the member line is '${MDT_PUB1:-none}'. This build predates the position fields (line= col= lines= at= member=), and a count of 0 without them is the same reading as a request that never ran (accept-py-dot-window.txt, accept-py-member-window.txt)"
elif [ -z "$MDT_PUB" ] || [ -z "$MDT_PUB1" ]; then
  resn ACCEPT-PY-MEMBER-DOT "$MDT_SUBJ" "no publish line for one of the two requests: the dot window's prefix='' line is '${MDT_PUB:-none}' and the member window's prefix='A' line is '${MDT_PUB1:-none}'. A build without the publish line and a request that never ran read the same here, so this is NO-SIGNAL and not a verdict about what a dot offers (accept-py-dot-window.txt, accept-py-member-window.txt)"
else
  MDT_OK=0
  [ "$MDT_S" = 0 ] && [ "$MDT_POP" = 0 ] && [ "${MDT_J1:-0}" -gt 0 ] && [ "$MDT_POP1" -ge 1 ] && MDT_OK=1
  # AN EMPTY ANSWER MUST BE A CLOSED LIST, not a stale one. Only required when the dot request really answered nothing;
  # a build whose dot request answers members does not need this line at all.
  if [ "${MDT_J0:-1}" = 0 ] && [ "$MDT_EMPTY" -lt 1 ]; then MDT_OK=0; MDT_NOEMPTY=1; fi
  res ACCEPT-PY-MEMBER-DOT "$MDT_SUBJ: the dot publishes snippets=$MDT_S (asserted 0) with $MDT_POP popup-pos line(s) carrying items>=1 after the dot's own publish line (asserted 0; the whole window carries $MDT_POP_ALL, and the difference is the 'A' keystroke's list, which sits in the window because the window opens before the dot), and the member prefix publishes jedi=$MDT_J1 (asserted > 0) with $MDT_POP1 such line(s) (asserted >= 1), both in the same document" "$MDT_OK" "dot: $MDT_FULL (popup-empty lines: $MDT_EMPTY); member: $MDT_FULL1;${MDT_NOEMPTY:+ the dot request answered nothing and no popup-empty line says the list closed, so the previous keystroke list may still be up;} accept-py-dot-window.txt accept-py-dot-request.txt accept-py-member-window.txt accept-py-member-dot.png"
fi

# ---- ACCEPT-PY-OVER-CAP: THE ONE FALLBACK THAT USED TO SAY NOTHING ----
# PythonLanguage has three paths where jedi is not asked: no runtime, a caret past the 500 KB cap, and an exception.
# Two of them log the fallback they took; the cap returned to the base language silently, so a Python file past the cap
# produced a popup of the buffer's own identifiers with no line anywhere saying jedi had not been asked - the same shape
# on screen as a provider that failed. This row is what makes that path measurable, and its fixture is generated here
# rather than pushed by hand: a file over the cap, opened through the project's own palette, with the caret moved to the
# end so the offset the cap is compared against is past it.
OCT_SUBJ="a Python source past the 500 KB jedi cap says it fell back to the base language instead of going quiet: the file is opened, the caret is moved past the cap, a keystroke lands, and py-complete logs fallback=over-cap"
python3 - "$OUT/over-cap.py" <<'PYX'
import sys
path = sys.argv[1]
line = "x = 1  # a line of ordinary python, repeated until the file is past the 500 KB jedi cap\n"
n = 0
with open(path, "w") as f:
    while n < 600_000:
        f.write(line); n += len(line)
print(n)
PYX
OCT_BYTES=$(wc -c < "$OUT/over-cap.py" 2>/dev/null | tr -d ' ')
adb push "$OUT/over-cap.py" /sdcard/Documents/kpproj/over_cap.py >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/over_cap.py >/dev/null 2>&1
ctrl p; sleep 2; txt "over_cap.py"; sleep 1; key enter; sleep 6
OCT_LINE=$(doc_sts_line stsbig); OCT_STS=$(doc_sts_pos "$OCT_LINE")
OCT_OPEN=0
case "$(doc_sts_verdict "$OCT_LINE")" in python) OCT_OPEN=1 ;; esac
OCT_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
adb shell input keycombination $CTRL $(keycode_of end); sleep 1
txt "A"; sleep 3
tail -n +$((OCT_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-over-cap-window.txt" 2>/dev/null || : > "$OUT/accept-py-over-cap-window.txt"
OCT_KP=$(grep -c -w 'KeyPort' "$OUT/accept-py-over-cap-window.txt" 2>/dev/null || true)
[ -n "$OCT_KP" ] || OCT_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
OCT_LINE=$(grep -o 'py-complete fallback=over-cap end=[0-9]* cap=[0-9]*' "$OUT/accept-py-over-cap-window.txt" 2>/dev/null | tail -1)
OCT_END=$(printf '%s' "$OCT_LINE" | sed -n 's/.*end=\([0-9]*\).*/\1/p')
OCT_CAP=$(printf '%s' "$OCT_LINE" | sed -n 's/.*cap=\([0-9]*\).*/\1/p')
shot accept-py-over-cap
if [ "$OCT_OPEN" != 1 ]; then
  resn ACCEPT-PY-OVER-CAP "$OCT_SUBJ" "the generated ${OCT_BYTES:-?}-byte fixture did not open as a Python document: status line '${OCT_STS:-none}', so nothing about the cap was measured (the file is at /sdcard/Documents/kpproj/over_cap.py, opened through Ctrl+P)"
elif [ "$OCT_KP" -eq 0 ] || [ ! -s "$OUT/accept-py-over-cap-window.txt" ] || [ ! -s "$OUT/over-cap.py" ]; then
  resn ACCEPT-PY-OVER-CAP "$OCT_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE CAP: accept-py-over-cap-window.txt carries no KeyPort line, so the keystroke did not reach the app or the capture was not the app's - nothing about the fallback can be read from here"
elif [ -z "$OCT_LINE" ]; then
  resn ACCEPT-PY-OVER-CAP "$OCT_SUBJ" "no 'fallback=over-cap' line in the window after the caret was moved past the cap: the window carries $(grep -c 'py-complete' "$OUT/accept-py-over-cap-window.txt" 2>/dev/null || echo 0) py-complete line(s). A build without the line and a caret that never went past the cap read the same here, so this is NO-SIGNAL and not a verdict (status '${OCT_STS:-none}', file ${OCT_BYTES:-?} bytes)"
else
  res ACCEPT-PY-OVER-CAP "$OCT_SUBJ: the line names end=$OCT_END against cap=$OCT_CAP, and the file is ${OCT_BYTES:-?} bytes" "$([ "${OCT_END:-0}" -gt "${OCT_CAP:-500000}" ] && echo 1 || echo 0)" "over-cap line: $OCT_LINE; accept-py-over-cap-window.txt; accept-py-over-cap.png"
fi

# ---- ACCEPT-PY-FUZZY: A SKIPPED LETTER, AND THE PAIR THAT PROVES THE RETRY RAN ----
# `os.pth` is one letter short of `path`, and jedi's exact call answers it with nothing - so before the retry the popup
# was empty for a name that is two rows down on the same screen. The retry asks jedi again with its own subsequence
# matching, but only after an empty exact answer, so the row reads the PAIR: the exact request has to be in the window
# with items=0, and the fuzzy request has to be in the same window with items>=1. The exact line alone would pass on a
# build that never asked again; the fuzzy line alone would pass on a build that asked fuzzy first and never exactly.
PFZ_SUBJ="a skipped letter in a member name is asked again with fuzzy matching: os.pth publishes jedi=0 exactly and then a fuzzy request that publishes members, in the same window"
PFZ_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
key enter; sleep 1
txt "os.pth"; sleep 4
tail -n +$((PFZ_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-fuzzy-window.txt" 2>/dev/null || : > "$OUT/accept-py-fuzzy-window.txt"
PFZ_KP=$(grep -c -w 'KeyPort' "$OUT/accept-py-fuzzy-window.txt" 2>/dev/null || true)
[ -n "$PFZ_KP" ] || PFZ_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
PFZ_EX=$(grep -o "py-complete jedi items=[0-9]* prefix='pth'" "$OUT/accept-py-fuzzy-window.txt" 2>/dev/null | tail -1)
PFZ_EXN=$(printf '%s' "$PFZ_EX" | sed -n 's/.*items=\([0-9]*\).*/\1/p')
PFZ_FZ=$(grep -o "py-complete jedi fuzzy items=[0-9]* prefix='pth'" "$OUT/accept-py-fuzzy-window.txt" 2>/dev/null | tail -1)
PFZ_FZN=$(printf '%s' "$PFZ_FZ" | sed -n 's/.*items=\([0-9]*\).*/\1/p')
shot accept-py-fuzzy
if [ "$PFZ_KP" -eq 0 ] || [ ! -s "$OUT/accept-py-fuzzy-window.txt" ]; then
  resn ACCEPT-PY-FUZZY "$PFZ_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE FUZZY RETRY: accept-py-fuzzy-window.txt carries no KeyPort line, so the typing did not reach the app or the capture was not the app's, and nothing about the retry can be read from here"
elif [ -z "$PFZ_EX" ]; then
  resn ACCEPT-PY-FUZZY "$PFZ_SUBJ" "no exact request for prefix='pth' in the window (the window carries $(grep -c 'py-complete' "$OUT/accept-py-fuzzy-window.txt" 2>/dev/null || echo 0) py-complete line(s)), so the row cannot tell a retry that did not run from a request that never happened - NO-SIGNAL rather than a verdict"
elif [ "${PFZ_EXN:-1}" -ne 0 ]; then
  res ACCEPT-PY-FUZZY "$PFZ_SUBJ: the exact request for 'pth' returned items=$PFZ_EXN, so there was nothing to retry and this row cannot say anything about the retry" 0 "exact line: $PFZ_EX; accept-py-fuzzy-window.txt"
elif [ -z "$PFZ_FZ" ]; then
  res ACCEPT-PY-FUZZY "$PFZ_SUBJ: the exact request for 'pth' returned 0 items and no fuzzy request followed it, so a skipped letter still opens no popup" 0 "exact line: $PFZ_EX; no 'jedi fuzzy' line in the window; accept-py-fuzzy-window.txt accept-py-fuzzy.png"
else
  res ACCEPT-PY-FUZZY "$PFZ_SUBJ: the exact request returned items=0 and the fuzzy request that followed returned items=$PFZ_FZN (asserted > 0)" "$([ "${PFZ_FZN:-0}" -gt 0 ] && echo 1 || echo 0)" "exact line: $PFZ_EX; fuzzy line: $PFZ_FZ; accept-py-fuzzy-window.txt accept-py-fuzzy.png"
fi

# ---- ACCEPT-PY-SIG-ROOT: THE BAR IS ASKED IN THE PROJECT THE FILE LIVES IN ----
# The bar's jedi fallback was called with the tab's NAME and no project root, while the popup's completion call was
# given the root: `import sib` with sib.py at the project root answered nothing there and five members here, in the same
# document - so a call into a module of the project showed no signature at all, and an empty bar reads as "the caret is
# not inside a call", which is why nothing caught it. Measured on jedi 0.19.2 in the shape the app uses -
# Script(path="caller.py"), the tab's name, from a working directory that holds no such file - get_signatures answers ''
# without the root and 'greet(name, punct="!")' with it. The row therefore fails on a build that does not pass the root
# and passes on one that does, and it reads the app's own line rather than the bar's pixels because the two failures a
# reader would confuse - a server that answered and a caret outside a call - both leave the bar empty.
SIG_SUBJ="a call into a module at the project root shows its signature in the bar, the one jedi question that used to be asked without the project"
printf 'def greet(name, punct="!"):\n    return "hi " + name\n' > "$OUT/sib.py"
printf 'import sib\nsib.greet(' > "$OUT/caller.py"
adb push "$OUT/sib.py" /sdcard/Documents/kpproj/sib.py >/dev/null 2>&1
adb push "$OUT/caller.py" /sdcard/Documents/kpproj/caller.py >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sib.py >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/caller.py >/dev/null 2>&1
ctrl p; sleep 2; txt "caller.py"; sleep 1; key enter; sleep 6
SIG_LINE=$(doc_sts_line sigopen); SIG_STS=$(doc_sts_pos "$SIG_LINE")
SIG_OPEN=0
case "$(doc_sts_verdict "$SIG_LINE")" in python) SIG_OPEN=1 ;; esac
SIG_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
# THE CARET HAS TO END INSIDE THE CALL AND A KEYSTROKE HAS TO PUT IT THERE: scheduleSignature runs off the change, so the
# digit typed inside the parens is what asks the question, and the call is still open when the bar is asked.
adb shell input keycombination $CTRL $(keycode_of end); sleep 1
txt "1"; sleep 4
tail -n +$((SIG_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-sig-window.txt" 2>/dev/null || : > "$OUT/accept-py-sig-window.txt"
SIG_KP=$(grep -c -w 'KeyPort' "$OUT/accept-py-sig-window.txt" 2>/dev/null || true)
[ -n "$SIG_KP" ] || SIG_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
SIG_CTX=$(grep -o 'sig: line=[0-9]* col=[0-9]* ctx=.*' "$OUT/accept-py-sig-window.txt" 2>/dev/null | tail -1)
SIG_LINE=$(grep -o "sig: jedi fallback sigs='[^']*'" "$OUT/accept-py-sig-window.txt" 2>/dev/null | tail -1)
shot accept-py-sig-root
if [ "$SIG_OPEN" = 0 ]; then
  resn ACCEPT-PY-SIG-ROOT "$SIG_SUBJ" "caller.py did not open as a Python document: status line '${SIG_STS:-none}', so nothing about the bar was measured (the file is at /sdcard/Documents/kpproj/caller.py, opened through Ctrl+P)"
elif [ "$SIG_KP" -eq 0 ] || [ ! -s "$OUT/accept-py-sig-window.txt" ]; then
  resn ACCEPT-PY-SIG-ROOT "$SIG_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE BAR: accept-py-sig-window.txt carries no KeyPort line, so the keystroke did not reach the app or the capture was not the app's, and nothing about the bar can be read from here"
elif [ -z "$SIG_LINE" ]; then
  resn ACCEPT-PY-SIG-ROOT "$SIG_SUBJ" "no 'sig: jedi fallback' line in the window, so the bar was answered by a language server or never asked: the last context line reads '${SIG_CTX:-none}', and a server's answer and a caret outside a call both leave the bar empty, so this is NO-SIGNAL and not a verdict"
else
  SIG_OK=$(printf '%s' "$SIG_LINE" | grep -q 'greet(name' && echo 1 || echo 0)
  res ACCEPT-PY-SIG-ROOT "$SIG_SUBJ: the fallback line carries the signature of the project's own module - greet(name, punct=\"!\") - which jedi answers only when it is told the root" "$SIG_OK" "fallback line: $SIG_LINE; context: ${SIG_CTX:-none}; accept-py-sig-window.txt accept-py-sig-root.png"
fi

# ---- ACCEPT-PY-SIG-PATH: A MODULE BESIDE THE FILE, WHICH THE ROOT CANNOT REACH ----
# ACCEPT-PY-SIG-ROOT above and this row differ in one thing only: where the imported module lives. There it is at the
# workspace root, and the project root is enough - measured on jedi 0.19.2, path=<tab name> + root answers
# rootfn(x, y). Here it is beside the file in a SUBFOLDER, and the root is not enough: the same call answers '' with the
# root and 'helper(a, b=2)' only when jedi is told the file's real path, because the path sets the file's directory and
# the project adds a sys.path root - two mechanisms, neither one a substitute for the other. So this row fails on a
# build that passes only the root and on a build that passes only the path it passes today (a tab name), which is why it
# is a second id and not a second sentence in the first one.
SGP_SUBJ="a call into a module beside the file, in a subfolder of the project, shows its signature: the case the project root cannot cover and the file's real path can"
printf 'def helper(a, b=2):\n    return a + b\n' > "$OUT/helper.py"
printf 'import helper\nhelper.helper(' > "$OUT/pathcase.py"
adb shell mkdir -p /sdcard/Documents/kpproj/sub >/dev/null 2>&1
adb push "$OUT/helper.py" /sdcard/Documents/kpproj/sub/helper.py >/dev/null 2>&1
adb push "$OUT/pathcase.py" /sdcard/Documents/kpproj/sub/pathcase.py >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sub >/dev/null 2>&1
ctrl p; sleep 2; txt "pathcase.py"; sleep 1; key enter; sleep 6
SGP_LINE=$(doc_sts_line sgpopen); SGP_STS=$(doc_sts_pos "$SGP_LINE")
SGP_OPEN=0
case "$(doc_sts_verdict "$SGP_LINE")" in python) SGP_OPEN=1 ;; esac
SGP_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
adb shell input keycombination $CTRL $(keycode_of end); sleep 1
txt "1"; sleep 4
tail -n +$((SGP_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-py-sig-path-window.txt" 2>/dev/null || : > "$OUT/accept-py-sig-path-window.txt"
SGP_KP=$(grep -c -w 'KeyPort' "$OUT/accept-py-sig-path-window.txt" 2>/dev/null || true)
[ -n "$SGP_KP" ] || SGP_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
SGP_CTX=$(grep -o 'sig: line=[0-9]* col=[0-9]* ctx=.*' "$OUT/accept-py-sig-path-window.txt" 2>/dev/null | tail -1)
SGP_LINE=$(grep -o "sig: jedi fallback sigs='[^']*'" "$OUT/accept-py-sig-path-window.txt" 2>/dev/null | tail -1)
shot accept-py-sig-path
if [ "$SGP_OPEN" = 0 ]; then
  resn ACCEPT-PY-SIG-PATH "$SGP_SUBJ" "sub/pathcase.py did not open as a Python document: status line '${SGP_STS:-none}', so nothing about the bar was measured (the file is at /sdcard/Documents/kpproj/sub/pathcase.py, opened through Ctrl+P by name)"
elif [ "$SGP_KP" -eq 0 ] || [ ! -s "$OUT/accept-py-sig-path-window.txt" ]; then
  resn ACCEPT-PY-SIG-PATH "$SGP_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE BAR: accept-py-sig-path-window.txt carries no KeyPort line, so the keystroke did not reach the app or the capture was not the app's"
elif [ -z "$SGP_LINE" ]; then
  resn ACCEPT-PY-SIG-PATH "$SGP_SUBJ" "no 'sig: jedi fallback' line in the window, so the bar was answered by a language server or never asked: the last context line reads '${SGP_CTX:-none}', and a server's answer and a caret outside a call both leave the bar empty"
else
  res ACCEPT-PY-SIG-PATH "$SGP_SUBJ: the fallback line carries helper(a, b=2), which jedi answers here only when it is told the file's real path - the project root alone answers nothing in this shape" "$(printf '%s' "$SGP_LINE" | grep -q 'helper(a, b=2)' && echo 1 || echo 0)" "fallback line: $SGP_LINE; context: ${SGP_CTX:-none}; accept-py-sig-path-window.txt accept-py-sig-path.png"
fi

# ---- ACCEPT-PY-SIG-CTRL: THE CONTROL BUILD NAMES WHAT THE MUTATION WAS AIMED AT ----
# jedi-path-off.patch puts pathForJedi back to the tab's name and leaves the project root alone, so it is the build that
# shipped between the root patch and the real-path patch - a regression, not a sabotage. On that build exactly one of the
# two signature rows must go red and the other must stay green, and that pair is what says the mutation is narrow: if
# both red the mutation reached the root's row too and proves nothing about either, and if neither reds it missed.
# The two rows keep their own verdicts above; this cell only states the pair, so a control run reads as one sentence
# about the mutation instead of leaving the reader to compare two cells from different parts of the file.
if [ "${JEDI_PATH_OFF:-0}" = 1 ]; then
  C_PATH=$(grep -c '^| ACCEPT-PY-SIG-PATH | .*| FAIL |' "$OUT/results.md" 2>/dev/null || true)
  C_ROOT=$(grep -c '^| ACCEPT-PY-SIG-ROOT | .*| PASS |' "$OUT/results.md" 2>/dev/null || true)
  # A ROW THAT COULD NOT MEASURE IS NOT A MUTATION THAT MISSED. If the aimed row abstained - the file never opened, the
  # window carried no KeyPort line - this cell has no reading of the mutation either, and a FAIL here would blame
  # comment-off.patch's sibling for the harness. It abstains naming the reason instead, which is the difference between
  # "the mutation did not red its row" and "nobody looked".
  C_NS=$(grep -c '^| ACCEPT-PY-SIG-PATH | .*| NO-SIGNAL |' "$OUT/results.md" 2>/dev/null || true)
  if [ ! -s "$OUT/results.md" ] || [ -z "$C_PATH" ] || [ -z "$C_ROOT" ] || [ -z "$C_NS" ] || [ "${C_NS:-0}" -ge 1 ]; then
    resn ACCEPT-PY-SIG-CTRL "control build (the file's real path is not passed, the root still is): the row aimed at by jedi-path-off.patch goes red and the root's row stays green" "the aimed row ABSTAINED on this build, or a count in results.md could not be read (${C_NS:-none} NO-SIGNAL cell(s)), so the mutation has no reading here: see ACCEPT-PY-SIG-PATH's own cell for what could not be established"
  else
    res ACCEPT-PY-SIG-CTRL "control build (the file's real path is not passed, the root still is): the row aimed at by jedi-path-off.patch goes red and the root's row stays green, which is what makes the mutation narrow enough to mean something" "$([ "${C_PATH:-0}" -ge 1 ] && [ "${C_ROOT:-0}" -ge 1 ] && echo 1 || echo 0)" "ACCEPT-PY-SIG-PATH FAIL cells: ${C_PATH:-0} (expect >= 1); ACCEPT-PY-SIG-ROOT PASS cells: ${C_ROOT:-0} (expect >= 1); a NO-SIGNAL in either row is not counted here and is the row's own cell's business"
  fi
else
  # A ROW THAT ONLY EXISTS ON A CONTROL BUILD STILL HAS TO SAY SO ON EVERY OTHER BUILD. This cell used to be emitted only
  # when JEDI_PATH_OFF was set, so on a normal run the id never reached the ledger and the row gate counted it as NOT
  # MEASURED - "2 of 25 rows were NOT MEASURED - the script exited 0 before they ran" - which is a red about the harness
  # that reads like a hole in the product. The row is real and its subject is absent here; that is a NO-SIGNAL with the
  # reason, not silence.
  resn ACCEPT-PY-SIG-CTRL "control build (the file's real path is not passed, the root still is): the row aimed at by jedi-path-off.patch goes red and the root's row stays green" "NOT MEASURED: this is not the control build (JEDI_PATH_OFF is unset), so the pair this row states cannot exist here - the two rows it compares ran above on their own and their own cells are the reading"
fi

# ---- ACCEPT-DOTENV-SCOPE: A DOTENV FILE NAMED FOR ITS ENVIRONMENT IS COLOURED AS SHELL ----
# THE ROUTE IS THE WORKSPACE, NOT THE SYSTEM PICKER. DocumentsUI hides dotfiles by default, so an openfile through the
# picker cannot reach `.env.production.local` at all - the row would report NO-SIGNAL on every run and look like an
# unproven build. The app's own palette reads the granted workspace tree through SAF, which does list dotfiles, so this
# row pushes the file into the project the run already has open and opens it by name. The shape is the folder lane's:
# the workspace is granted and named before this row runs (the tree_open check at the top of this script), so nothing
# here re-opens a folder.
# WHAT TURNS IT RED: before the dotenv rule, `.env.production.local` had no scope - the extension is ".local" - so the
# status line said "Plain text, no grammar for .local" and no grammar line was logged. The row asserts BOTH the status
# line naming Shell and the app's own resolved line for source.shell, because the status line alone is a label and the
# tm: line is the grammar actually loaded.
DOT_SUBJ="a dotenv file named for its environment is coloured as shell: .env.production.local opens from the workspace and the app resolves source.shell for it"
printf 'DATABASE_URL=postgres://localhost/x\nPORT=8080\n' > "$OUT/envprod"
adb push "$OUT/envprod" /sdcard/Documents/kpproj/.env.production.local >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/.env.production.local >/dev/null 2>&1
DOT_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
ctrl p; sleep 2; txt ".env.production.local"; sleep 1; key enter; sleep 5
DOT_STS=$(status dotopen)
DOT_OPEN=0
case "$DOT_STS" in *Shell*Ln*) DOT_OPEN=1 ;; esac
tail -n +$((DOT_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-dotenv-window.txt" 2>/dev/null || : > "$OUT/accept-dotenv-window.txt"
DOT_KP=$(grep -c -w 'KeyPort' "$OUT/accept-dotenv-window.txt" 2>/dev/null || true)
[ -n "$DOT_KP" ] || DOT_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
DOT_TM=$(grep -o 'tm: source.shell -> [a-z ]*' "$OUT/accept-dotenv-window.txt" 2>/dev/null | tail -1)
shot accept-dotenv-scope
if [ "$DOT_OPEN" = 0 ]; then
  resn ACCEPT-DOTENV-SCOPE "$DOT_SUBJ" "the file did not open as a Shell document: status line '${DOT_STS:-none}'. Either the palette did not find a dotfile in the granted workspace, or the scope is still null - the two are told apart by the tm: line, which reads '${DOT_TM:-none}' (a null scope logs no grammar line at all, and this row does not judge which of the two it is)"
elif [ "$DOT_KP" -eq 0 ] || [ ! -s "$OUT/accept-dotenv-window.txt" ]; then
  resn ACCEPT-DOTENV-SCOPE "$DOT_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE COLOURING: accept-dotenv-window.txt carries no KeyPort line, so the palette keystroke did not reach the app or the capture was not the app's"
else
  res ACCEPT-DOTENV-SCOPE "$DOT_SUBJ: the status line names Shell and the app logged the grammar it resolved for that scope" "$([ -n "$DOT_TM" ] && echo 1 || echo 0)" "status line: '${DOT_STS:-none}'; grammar line: '${DOT_TM:-none}'; accept-dotenv-window.txt accept-dotenv-scope.png"
fi

# ---- ACCEPT-PALETTE-RANK: THE QUICK-OPEN LIST IS RANKED, NOT FILTERED AND SORTED ----
# FuzzySearch.score decides the order of the Ctrl+P list and until this row NOTHING in the suite asserted it: the only
# fuzzy-named row (ACCEPT-FUZZY) types into a Python buffer and measures jedi's subsequence matching, not this scorer,
# and no script read the scorer's own line. A scorer that ranked by length would have passed every row in the tree.
# THE FIXTURE IS THE PAIR THAT SEPARATES THEM. "ma" is a subsequence of MainActivity.kt only - no other file in the
# project contains an m followed by an a - while alpha.txt is the shortest name in the folder and matches nothing. So a
# ranking scorer puts MainActivity.kt first, and a scorer that returns everything and sorts by length puts alpha.txt
# first. The row asserts BOTH: the expected file is the first row, and the decoy is not in the list at all. Asserting
# only the first would pass on a list that also offered a dozen files that match nothing.
# WHAT A LOST KEYSTROKE LOOKS LIKE: the scorer logs one line per list build (`fuzzy: prepare=.. items=.. prefix='..'`),
# and this row requires that line with prefix='ma' in its own window. No line means the typing never reached the app and
# the row says so instead of judging the order of a list it cannot prove was filtered.
PAL_SUBJ="the quick-open list is ranked by the scorer: the query 'ma' puts MainActivity.kt first and does not offer alpha.txt, which is the shortest name in the folder and matches nothing"
printf 'fun main() {}\n' > "$OUT/MainActivity.kt"
printf 'notes\n' > "$OUT/alpha.txt"
adb push "$OUT/MainActivity.kt" /sdcard/Documents/kpproj/MainActivity.kt >/dev/null 2>&1
adb push "$OUT/alpha.txt" /sdcard/Documents/kpproj/alpha.txt >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/MainActivity.kt >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/alpha.txt >/dev/null 2>&1
PAL_W0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
ctrl p; sleep 2; txt "ma"; sleep 4
texts palrank >/dev/null
tail -n +$((PAL_W0 + 1)) "$OUT/logcat-full.txt" > "$OUT/accept-palette-rank-window.txt" 2>/dev/null || : > "$OUT/accept-palette-rank-window.txt"
PAL_KP=$(grep -c -w 'KeyPort' "$OUT/accept-palette-rank-window.txt" 2>/dev/null || true)
[ -n "$PAL_KP" ] || PAL_KP=0   # a count that could not be read is zero here, and zero is this row's abstention, not a verdict
PAL_LINE=$(grep -o "fuzzy: prepare=[0-9]* items=[0-9]* prefix='ma'" "$OUT/accept-palette-rank-window.txt" 2>/dev/null | tail -1)
# THE ROWS IN DUMP ORDER, filtered to the names this fixture cares about: the palette lists what it is given, and the
# order of the text nodes is the order on screen.
PAL_ORDER=$(grep -o 'text="[^"]*"' "$OUT/palrank.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -nE '^(MainActivity\.kt|alpha\.txt)$' | sed 's/:.*text=//' | head -4)
PAL_FIRST=$(printf '%s\n' "$PAL_ORDER" | head -1)
PAL_DECOY=$(printf '%s\n' "$PAL_ORDER" | grep -c '^alpha\.txt$')
shot accept-palette-rank
if [ "$PAL_KP" -eq 0 ] || [ ! -s "$OUT/accept-palette-rank-window.txt" ]; then
  resn ACCEPT-PALETTE-RANK "$PAL_SUBJ" "THE WINDOW IS THE FAILURE, NOT THE RANKING: accept-palette-rank-window.txt carries no KeyPort line, so the keystroke did not reach the app or the capture was not the app's"
elif [ -z "$PAL_LINE" ]; then
  resn ACCEPT-PALETTE-RANK "$PAL_SUBJ" "no scorer line for prefix='ma' in the window, so the typed query never reached the list build: a lost keystroke and a palette that never opened read the same from here, and neither can judge an order (rows found in the dump: '${PAL_FIRST:-none}')"
elif [ -z "$PAL_FIRST" ]; then
  resn ACCEPT-PALETTE-RANK "$PAL_SUBJ" "the scorer built a list for prefix='ma' but the dump carries neither fixture name, so the list was not read: palrank.xml"
else
  PAL_OK=0
  [ "$PAL_FIRST" = "MainActivity.kt" ] && [ "${PAL_DECOY:-0}" -eq 0 ] && PAL_OK=1
  res ACCEPT-PALETTE-RANK "$PAL_SUBJ: the first row is the file the subsequence matches and the decoy is absent, which a length sort cannot produce" "$PAL_OK" "first row: '${PAL_FIRST:-none}' (expect MainActivity.kt); alpha.txt rows: ${PAL_DECOY:-0} (expect 0); scorer line: $PAL_LINE; accept-palette-rank-window.txt accept-palette-rank.png"
fi
if [ "${FUZZY_RANK_OFF:-0}" = 1 ]; then
  # THE CONTROL BUILD. mutations/fuzzy-rank-by-length.patch replaces the score sort with a length sort, which leaves the
  # palette working and ranks the wrong file first. MEANT TO RED: ACCEPT-PALETTE-RANK. MUST STAY GREEN: ACCEPT-PY-FUZZY,
  # which measures jedi's own subsequence matching in a buffer and never touches this scorer - if that one reds too, the
  # mutation reached a mechanism it was not aimed at.
  PR_RANK=$(grep -c '^| ACCEPT-PALETTE-RANK | .*| FAIL |' "$OUT/results.md" 2>/dev/null || true)
  PR_FUZZY=$(grep -c '^| ACCEPT-PY-FUZZY | .*| PASS |' "$OUT/results.md" 2>/dev/null || true)
  # THE SAME RULE AS THE SIGNATURE CELL ABOVE: an abstaining row leaves the mutation unread.
  PR_NS=$(grep -c '^| ACCEPT-PALETTE-RANK | .*| NO-SIGNAL |' "$OUT/results.md" 2>/dev/null || true)
  if [ ! -s "$OUT/results.md" ] || [ -z "$PR_RANK" ] || [ -z "$PR_FUZZY" ] || [ -z "$PR_NS" ] || [ "${PR_NS:-0}" -ge 1 ]; then
    resn ACCEPT-PALETTE-RANK-CTRL "control build (the scorer ranks by length): the row aimed at by fuzzy-rank-by-length.patch goes red and the jedi fuzzy row stays green" "the aimed row ABSTAINED on this build, or a count in results.md could not be read (${PR_NS:-none} NO-SIGNAL cell(s)) - the palette or the query never landed - so the mutation has no reading here: see ACCEPT-PALETTE-RANK's own cell"
  else
    res ACCEPT-PALETTE-RANK-CTRL "control build (the scorer ranks by length): the row aimed at by fuzzy-rank-by-length.patch goes red and the jedi fuzzy row stays green" "$([ "${PR_RANK:-0}" -ge 1 ] && [ "${PR_FUZZY:-0}" -ge 1 ] && echo 1 || echo 0)" "ACCEPT-PALETTE-RANK FAIL cells: ${PR_RANK:-0} (expect >= 1); ACCEPT-PY-FUZZY PASS cells: ${PR_FUZZY:-0} (expect >= 1)"
  fi
else
  # THE SAME HOLE, THE SAME ANSWER: see ACCEPT-PY-SIG-CTRL above.
  resn ACCEPT-PALETTE-RANK-CTRL "control build (the scorer ranks by length): the row aimed at by fuzzy-rank-by-length.patch goes red and the jedi fuzzy row stays green" "NOT MEASURED: this is not the control build (FUZZY_RANK_OFF is unset), so the pair this row states cannot exist here - the rows it compares ran above on their own and their own cells are the reading"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
