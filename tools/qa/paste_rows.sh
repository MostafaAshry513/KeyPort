#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort F01 paste row: the clipboard with the last tab closed. Usage: paste_rows.sh app-debug.apk outdir
#
# WHY THIS IS ITS OWN SCRIPT. The row lived in run_f01_f22.sh, which has no row filter, so every arm of its red/green
# control cost a full ~59 minute run to ask four keystrokes' worth of question. Here both arms cost minutes, and the
# dispatch is the named group 'paste' in qa-multi.yml.
#
# IT INSTALLS THE APK IT IS GIVEN. The first version of this script kept the rows and lost the install run_f01_f22.sh
# does before its first row, so group=paste run 48418797230 opened a package that was not on the device: logcat
# "Invalid packageName: app.keyport.ide", am start result code=-92, and the row reported NO-SIGNAL for a device that had
# nothing to run. The install row below is the one every other driver writes, with the same id and the same evidence.
#
# THE PRODUCT CLAIM. With no tab open the editor refuses input at the door (isEditable=false, no InputConnection), so a
# paste used to go nowhere and say nothing. kp-f20-paste 05a37b1 (MainActivity.pasteIntoEditor) makes Ctrl+V, the
# palette's Edit: Paste and edit.paste each open an untitled tab holding the clipboard, caret at the end of it.
#
# THE ROW MAKES ITS OWN TAB, because the build's start-tab behaviour is exactly what differs between the arms: on a
# build without the fix closeWelcomeTabs leaves a doc-less editor, so a row that required one untitled tab at start
# could not go red on the bug it exists to catch (run 48393124246). Ctrl+W closes the start document and Ctrl+N opens
# the tab the row types into, on either build.
#
# A DIRTY TAB TAKES TWO Ctrl+W, NOT ONE. MainActivity.closeActive (4529-4535) arms the first close of a dirty document and
# returns with a toast; Doc.kt:84/88 reset the arm on any edit. Run 48405136806 caught a single-press row on exactly this:
# "Ctrl+W left 1 untitled tab node(s) and the buffer kpPaste7kpPaste7". Every close here presses again and re-reads the strip.
#
# THE CLIPBOARD IS PROVED WITH A DELETION, NOT WITH AN APPEND. Type the token, Ctrl+A, Ctrl+C, Backspace: an empty buffer
# proves the selection was deleted, and the paste that follows must put the token back exactly. An append needed a caret
# move to work, and a selection left in place pastes over itself, so both routes could leave the buffer reading the token
# while the paste did nothing - the same reading a dead clipboard gives.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-paste-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
# THE COLD START IS THE LIBRARY'S NOW (kp-203), AND THREE THINGS CHANGED WITH IT. This file's own fresh() had no
# storage_grant step (it never sourced lib/storage.inc.sh, and the library only calls the grant when the name exists,
# so nothing is gained or lost here), no ANR dismissal (gained: a stalled dialog no longer eats the whole wait), and
# accepted only the editor status line as readiness, where the library also accepts the Welcome panel. The wait is
# bounded by the clock at FRESH_TIMEOUT (90s) instead of thirty one-second iterations, so a cold start that used to
# give up at ~30s can now take up to 90s; the two NO-SIGNAL reasons below read FRESH_FAILED, which states the
# seconds and the dump count actually spent, rather than the "30 s" they used to hard-code.
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
trap 'kill $LCPID 2>/dev/null || true' EXIT
. "$(dirname "$0")/lib/env_precondition.inc.sh"
env_precondition kvm adb || exit 2
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tabs_in() { # $1 = dump name already on disk : how many tab-title nodes say untitled, or UNREAD
  # A DUMP THAT WAS NOT TAKEN IS NOT A STRIP WITH NO TABS. `grep -ci` over a missing file reads empty input and prints 0,
  # and 0 untitled tabs is the state this row is trying to reach - so the caller was told it had arrived when nothing had
  # been photographed. The two are separated here: UNREAD is the capture failing, 0 is the capture agreeing.
  if [ ! -s "$OUT/$1.xml" ]; then printf 'UNREAD'; return 2; fi
  grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -ci untitled; }
close_all_tabs() { # $1 = dump name to leave behind : press Ctrl+W until the strip is empty, print the count it last read
  # THE FIRST CLOSE OF A DIRTY TAB IS ARMED, NOT DONE. MainActivity.closeActive (4529-4535) finds the document dirty with
  # closeArmed false, sets the arm, toasts "Unsaved changes. Save, or close again to discard." and RETURNS without closing;
  # Doc.kt:84/88 reset the arm on any edit. So one Ctrl+W on a tab holding typed text leaves the tab exactly where it was,
  # which is what run 48405136806 measured on the single-press row: "Ctrl+W left 1 untitled tab node(s) and the buffer
  # kpPaste7kpPaste7", and the doc-less state was never reached. Three presses are safe: with no tab open closeActive
  # returns on its first line, so an empty strip costs nothing but a dump.
  local tag=$1 n=99 i
  for i in 1 2 3; do
    ctrl w; sleep 2
    dump_to "$tag" || { printf '?'; return; }
    n=$(tabs_in "$tag")
    case "$n" in ''|UNREAD) printf '?'; return ;; esac   # '?' is this function's own "no reading", already used for a failed dump
    [ "$n" -eq 0 ] && break
  done
  printf '%s' "$n"; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
ime_phrase() { # $1 = the device timestamp the window starts at, taken before the tap; $2 = the per-arm file's line count at the same moment
  # THE ROW NAMES ITS OWN CAUSE, AND THE WINDOW HAS TO PROVE IT COVERS THE INTERVAL. Run 48436154684 printed "no
  # settings-ime or ImeTracker line in the window" while that same arm's logcat carried, inside the interval, "ImeTracker:
  # app.keyport.ide: onRequestShow at ORIGIN_CLIENT_SHOW_SOFT_INPUT", "KeyPort: settings-ime dispatch imeShown=true" and
  # "onShown": the keyboard went up on the tap, the chord died in it, and the row told the reader the opposite. The cause
  # was the window, not the app: `adb logcat` writing into a redirected file goes through a block buffer, so the file lags
  # the device, and a window read in the same breath as the key is missing lines that arrived a moment before. So the
  # window is cut from the DEVICE's own buffer by timestamp (ime-device-window.txt, written into the artifact beside this
  # sentence), and the per-arm file is read only to say when the two disagree.
  local devfile="$OUT/ime-device-window.txt" dev f disp shown hidden kp last dl fd fdisp trunc
  if [ -z "${1:-}" ]; then
    printf 'no timestamp could be taken from the device log before the tap, so this row cannot say what the keyboard was doing'
    return
  fi
  # AND THE WINDOW SAYS WHETHER IT COVERS THE INTERVAL AT ALL. The dump is the buffer's tail, so if its first line is already
  # later than the mark, the tap is outside it and the sentence must not read as a complete window.
  trunc=$(awk -v t="$1" 'NR==1{print (substr($0,1,18) > t) ? "truncated" : "full"; exit}' "$devfile" 2>/dev/null)
  [ "$trunc" = truncated ] && trunc="the device buffer tail begins after the mark, so this window may be truncated; " || trunc=""
  dev=$(awk -v t="$1" 'substr($0,1,18) > t' "$devfile" 2>/dev/null)
  f=$(tail -n +$(( ${2:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null)
  disp=$(printf '%s\n' "$dev" | grep -o 'settings-ime dispatch imeShown=[a-z]*' | tail -1 | sed 's/.*imeShown=//')
  # ONLY THIS APP'S KEYBOARD LINES COUNT. The device buffer is the whole device's, so a launcher ImeTracker line inside
  # the window is somebody else's keyboard; counting it would credit the app with a show it never asked for.
  shown=$(printf '%s\n' "$dev" | grep -c "ImeTracker: $PKG.*onShown" || true)
  hidden=$(printf '%s\n' "$dev" | grep -c "ImeTracker: $PKG.*onHide" || true)
  kp=$(printf '%s\n' "$dev" | grep -c 'KeyPort *:' || true)
  kplast=$(printf '%s\n' "$dev" | grep 'KeyPort *:' | tail -1 | tr -s ' ' | cut -c1-110)
  # THE LAST IME LINE, NOT THE LAST LINE MENTIONING THE APP: the witness is what the keyboard did, so a later ordinary
  # KeyPort line (a paste note, a lint tick) must not stand in for it.
  last=$(printf '%s\n' "$dev" | grep -E "settings-ime|ImeTracker: $PKG" | tail -1 | tr -s ' ' | cut -c1-150)
  dl=$(printf '%s\n' "$dev" | grep -c . || true)
  fd=$(printf '%s\n' "$f" | grep -cE "ImeTracker: $PKG|settings-ime" || true)
  fdisp=$(printf '%s\n' "$f" | grep -o 'settings-ime dispatch imeShown=[a-z]*' | tail -1 | sed 's/.*imeShown=//')
  if [ -n "$disp" ] || [ "${shown:-0}" -gt 0 ] || [ "${hidden:-0}" -gt 0 ]; then
    printf '%sthe device log from the tap to the key carries imeShown=%s, ImeTracker onShown x%s onHide x%s, KeyPort lines x%s, last IME line %s' "$trunc" "${disp:-unlogged}" "${shown:-0}" "${hidden:-0}" "${kp:-0}" "'${last:-none}'"
    [ "${fd:-0}" -eq 0 ] && printf ' (the per-arm logcat file had not flushed these lines when the row read it - it is the same stream written through a buffer - so this reading is the device window in ime-device-window.txt)'
  elif [ "${fd:-0}" -gt 0 ]; then
    # THE WINDOW IS INCOMPLETE, AND THE ROW SAYS SO INSTEAD OF ASSERTING QUIET. The device window is empty of IME lines
    # while the file has some in the same interval: the two readings disagree, so neither is a statement about the
    # keyboard and the row must not turn it into one.
    printf '%sthe window is incomplete and this row cannot say what the keyboard was doing: the device window holds no settings-ime line and no ImeTracker line for %s after %s (%s line(s)%s, last %s) while the per-arm logcat file holds %s IME line(s) in the same interval (its last imeShown=%s)' "$trunc" "$PKG" "$1" "${dl:-0}" "${kp:+; it does carry $kp KeyPort line(s), none of them a keyboard line}" "'$(printf '%s\n' "$dev" | grep . | tail -1 | tr -s ' ' | cut -c1-120)'" "$fd" "${fdisp:-unlogged}"
  else
    # WHAT IS ABSENT IS A KEYBOARD LINE, NOT A LINE FROM THE APP. Run 48439700658's window held "fold-gutter down" and
    # "editor-tap focus=EDITOR docs=0 active=0 doc=none editable=false" - the app talking, about the very tap this row
    # makes - and the sentence still said the window held no KeyPort line at all. The count was already computed and then
    # thrown away. So the cell names the two line kinds it searched, prints how many KeyPort lines the window does carry
    # and which one is last, and keeps the absence claim to the keyboard.
    kpnote=""
    [ "${kp:-0}" -gt 0 ] && kpnote="; the window does carry $kp KeyPort line(s), the last '$kplast', none of them a keyboard line"
    printf '%sno settings-ime line and no ImeTracker line for %s in the device window between the tap and the key (%s line(s) after %s%s, last %s), and the per-arm file has no IME line in the same interval either, so the keyboard neither changed nor was tracked' "$trunc" "$PKG" "${dl:-0}" "$1" "$kpnote" "'$(printf '%s\n' "$dev" | grep . | tail -1 | tr -s ' ' | cut -c1-120)'"
  fi
}
editor_text() { # $1 = dump name : the text of every CodeEditor node on that screen, nodes separated by " ||| "
  # THE BUFFER ITSELF, NOT A SUBSTRING OF THE SCREEN: a precondition written as `texts | grep -c word` is satisfied by
  # the word inside any longer buffer, and the row below reads what it typed out of the editor node's own attribute.
  python3 - "$OUT/$1.xml" <<'PYX'
import html, re, sys
try:
    x = open(sys.argv[1], errors="ignore").read()
except OSError:
    print(""); raise SystemExit(0)
t = []
for m in re.finditer(r'<node\b[^>]*>', x):
    n = m.group(0)
    if 'CodeEditor' not in n:
        continue
    mt = re.search(r' text="([^"]*)"', n)
    t.append(html.unescape(mt.group(1)) if mt else '')
print(' ||| '.join(v.replace('\n', '\u23ce') for v in t))
PYX
}
alive() { adb shell pidof $PKG >/dev/null || { sleep 2; adb shell pidof $PKG >/dev/null; }; }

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
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# resn IS NOT DEFINED HERE. lib/rows.inc.sh provides it, and it does what this body did and one thing more: it
# writes the app's state at the row's end and any crash in the row's window into the evidence, which is the reading
# this body left to the reader to infer. The verdict is unchanged - this file's rows were MANUAL on every path and
# stay MANUAL - and the only difference on the four paths is that clause.


# THE APK HAS TO BE ON THE DEVICE BEFORE THE ROW OPENS IT. A leg whose APK did not install has measured nothing, and the
# row below would be reading the previous build's screen or no screen at all, so the failure is a row of its own here and
# the row reports NO-SIGNAL rather than a verdict. The exit stays with lib/exit_tail.inc.sh: a FAIL row is a result, not
# an exit code, and that tail exits 2 on the NO-SIGNAL this leaves.
INSTALLED=1
adb install -r -t "$APK" >/dev/null || { INSTALLED=0; echo '| install | APK install | FAIL | adb install failed: the APK was never on the device, so no row below could open it |' >> "$OUT/results.md"; }
PKGPATH=$(adb shell pm path $PKG 2>&1 | tr -d '\r' | head -1)

F01P="a paste with the last tab closed opens an untitled tab holding the clipboard"
f01_paste_ok() { [ "${1:-0}" -eq 1 ] && printf '%s' "${2:-}" | grep -qF "${3:-}" && echo 1 || echo 0; }   # $1 untitled tab nodes, $2 the buffer, $3 the token
FTOK="kpPaste7"
# ONE EMISSION PATH, AND THE INSTALL IS PART OF IT. The row has a single resn call site: the reasons below are the
# states in which it has no app to judge, and each one names what the device said rather than reporting a verdict.
ROWWHY=""
if [ "$INSTALLED" != 1 ]; then
  ROWWHY="adb install of '$APK' failed, so the package was never on the device and this row had no app to open"
elif ! printf '%s' "$PKGPATH" | grep -q '^package:'; then
  ROWWHY="adb install returned success but the device does not carry $PKG (pm path answered '${PKGPATH:-nothing}'), so there was no app to open"
elif ! fresh clear; then
  ROWWHY="${FRESH_FAILED:-fresh clear never reached the editor}, so no tab was ever opened"
fi
if [ -n "$ROWWHY" ]; then
  resn F01-LASTTAB-PASTE "$F01P" "$ROWWHY"
else
  # the start document is a tab; closing it is what leaves the editor doc-less. It may be clean or dirty depending on what
  # ran before this row, so the close presses until the strip is empty and says how many tabs it last saw.
  S0=$(close_all_tabs s01pre0)
  ctrl n; sleep 2; adb shell input tap 400 600; sleep 1; dump s01n >/dev/null
  NT9=$(texts s01n | grep -ci untitled); BUF9=$(editor_text s01n)
  if [ "${NT9:-0}" -ne 1 ]; then
    resn F01-LASTTAB-PASTE "$F01P" "Ctrl+N did not leave one untitled tab to type into (untitled tab nodes ${NT9:-?} in s01n, buffer '$BUF9', and $S0 tab(s) were left after closing the start document), so the row never had a document and the clipboard was never set"
  else
    txt "$FTOK"; sleep 1; dump s01t >/dev/null; BUFT=$(editor_text s01t)
    ctrl a; ctrl c; adb shell input keyevent 67; sleep 1; dump s01d >/dev/null; BUFD=$(editor_text s01d)
    ctrl v; sleep 1; dump s01c >/dev/null; BUFCLIP=$(editor_text s01c); shot 01-paste-clipboard
    if ! printf '%s' "$BUFT" | grep -qF "$FTOK"; then
      resn F01-LASTTAB-PASTE "$F01P" "the token never reached the buffer ('$BUFT' in s01t), so the keystrokes did not land in the tab the row opened and this row cannot say what a paste would carry"
    elif [ -n "$BUFD" ]; then
      resn F01-LASTTAB-PASTE "$F01P" "Ctrl+A and Backspace did not clear the buffer ('$BUFD' in s01d), so the selection the copy took is unproven and the paste that follows would not say what the clipboard held"
    elif [ "$BUFCLIP" != "$FTOK" ]; then
      resn F01-LASTTAB-PASTE "$F01P" "after Ctrl+A, Ctrl+C and Backspace emptied the buffer ('$BUFT' -> ''), Ctrl+V left '$BUFCLIP' (s01c) instead of '$FTOK', so the clipboard was never proved to hold the token"
    else
      NTP=$(close_all_tabs s01pre); BUFP=$(editor_text s01pre); shot 01-docless
      if [ "${NTP:-0}" -ne 0 ] || [ -n "$BUFP" ]; then
        resn F01-LASTTAB-PASTE "$F01P" "Ctrl+W pressed up to three times left ${NTP:-?} untitled tab node(s) and the buffer '$BUFP' (s01pre), so the doc-less state was never reached and no paste was attempted; the app arms the first close of a dirty tab (MainActivity.kt:4529) and discards on the second, so a tab still standing here is a close that never ran"
      else
        # The fix takes its doc-less branch only while the editor holds focus, so the row puts focus there and then
        # re-reads the tab strip: a tap that opened a tab would make the paste an ordinary one.
        # THE MARK IS TAKEN BEFORE THE TAP, IN BOTH STREAMS. The tap is what raises the keyboard and the chord that dies in
        # it comes a second later, so the window has to start before the tap, not at it: the device's own last timestamp is
        # the mark the window is cut by, and the per-arm file's line count is kept beside it only so the two readings can be
        # reconciled when they disagree.
        IMEMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
        IMETS=$(adb logcat -d -v threadtime -t 1 2>/dev/null | tail -1 | cut -c1-18)
        adb shell input tap 400 600; sleep 1; dump s01f >/dev/null; NTF=$(texts s01f | grep -ci untitled)
        if [ "${NTF:-0}" -ne 0 ]; then
          resn F01-LASTTAB-PASTE "$F01P" "the focus tap opened ${NTF:-?} untitled tab node(s) (s01f), so the paste would not have been made in a doc-less editor"
        else
          ctrl v; sleep 2; dump s01 >/dev/null; NT9C=$(texts s01 | grep -ci untitled); BUF9C=$(editor_text s01); shot 01-paste-after
          adb logcat -d -v threadtime -t 3000 > "$OUT/ime-device-window.txt" 2>/dev/null || true
          IMEW=$(ime_phrase "$IMETS" "$IMEMARK")
          res F01-LASTTAB-PASTE "$F01P" $(f01_paste_ok "$NT9C" "$BUF9C" "$FTOK") "clipboard proved by a delete-then-paste in the tab (Ctrl+A, Ctrl+C, Backspace left the buffer empty and Ctrl+V put '$BUFCLIP' back, s01c); Ctrl+W then left 0 untitled tabs and an empty buffer (s01pre); the focus tap left 0 (s01f); keyboard at the Ctrl+V: $IMEW; Ctrl+V then left untitled tab nodes ${NT9C:-?} and the buffer '$BUF9C' (s01, token '$FTOK'); status '$(status s01)'"
        fi
      fi
    fi
  fi
fi
res F01-LASTTAB-PASTE-CTL "the F01-LASTTAB-PASTE verdict accepts one tab holding the token and refuses no tab, an empty buffer and two tabs" $([ "$(f01_paste_ok 1 "$FTOK" "$FTOK")" = 1 ] && [ "$(f01_paste_ok 0 '' "$FTOK")" = 0 ] && [ "$(f01_paste_ok 1 '' "$FTOK")" = 0 ] && [ "$(f01_paste_ok 2 "$FTOK" "$FTOK")" = 0 ] && echo 1 || echo 0) "the verdict function on (1 tab, buffer holding the token) -> 1, (0 tabs, empty) -> 0, (1 tab, empty) -> 0, (2 tabs, token) -> 0"
# F01: closing the LAST tab leaves an empty editor - the closed tab's text must not stay on the screen
# THE SUBJECT IS THE BUFFER, NOT THE STRIP. Run 48426146561's paste arm closed the last tab and read 0 untitled tab nodes
# with the CodeEditor node still holding 'kpPaste7'; the older wire2 build 48424333018 read the same close as an empty
# buffer with a stale 'Ln 1, Col 9'. Both are one defect: the doc-less editor is emptied only by the pane update
# (MainActivity.kt:1528-1533), whose condition is tag != null || isEditable, and closeActive (:4590-4595) clears both in
# the same pass, so whether the last document's text was wiped depended on which side of a recomposition the close
# landed. 6d060991 empties the editor inside closeActive. This row puts the token in the tab it closes, closes the last
# tab, and reads the buffer: the token has to be gone.
# THE LAST EDIT BEFORE THE CLOSE IS A PASTE, NOT THE TYPING. Run 48434560629 read this row PASS on a build without the
# close fix: a typing burst and Ctrl+W left an empty editor there, so that path does not reach the state the defect was
# seen in. 48426146561 reached it through the paste row - strip empty, editor still drawing kpPaste7 - and the last edit
# before that close was a Ctrl+V. So the row deletes the buffer, pastes the token back, and only then closes: the state it
# reads is the one the bug was measured in, and a row that cannot red on the bug it names is not a control for the fix.
# IT LIVES HERE, NOT IN run_f01_f22.sh, for the reason the paste row above does: this group arm costs minutes, so the
# close fix's red and green are two short arms instead of two 59-minute solos of the full driver.
# THE STATUS LINE IS READ AND NOT JUDGED. It goes in the evidence cell, never in the verdict. Emptying the editor calls
# setText(""), and the selection change that call raises rewrites cursorText through MainActivity.kt:1486, so a doc-less
# status line can carry a stale 'Ln 1, Col 9' on a build that emptied the editor correctly - 48424333018 read exactly
# that. A row that demanded no Ln/Col would be red on the fix.
F01E="closing the last tab leaves an empty editor (the closed tab's text is gone)"
f01_lasttab_empty_ok() { [ "${1:-1}" = 0 ] && [ -z "${2:-}" ] && echo 1 || echo 0; }   # $1 untitled tab nodes, $2 the buffer
ETOK="kpLeak9"
if [ "$INSTALLED" != 1 ]; then
  resn F01-LASTTAB-EMPTY "$F01E" "adb install of '$APK' failed, so the package was never on the device and no tab was opened to close"
elif ! fresh clear; then
  resn F01-LASTTAB-EMPTY "$F01E" "${FRESH_FAILED:-fresh clear never reached the editor}, so no tab was opened to close"
else
  S02=$(close_all_tabs s02pre0)
  ctrl n; sleep 2; adb shell input tap 400 600; sleep 1; dump s02n >/dev/null
  NE=$(tabs_in s02n); BUFN=$(editor_text s02n)
  if [ "${NE:-0}" -ne 1 ]; then
    resn F01-LASTTAB-EMPTY "$F01E" "Ctrl+N did not leave one untitled tab to type into (untitled tab nodes ${NE:-?} in s02n, buffer '$BUFN', and $S02 tab(s) were left after closing the start document), so the close this row reads was never set up"
  else
    txt "$ETOK"; sleep 1; dump s02t >/dev/null; BUFT2=$(editor_text s02t)
    if ! printf '%s' "$BUFT2" | grep -qF "$ETOK"; then
      resn F01-LASTTAB-EMPTY "$F01E" "the token never reached the tab this row closes (buffer '$BUFT2' in s02t), so an empty buffer after the close would not be this row's close emptying it"
    else
      # THE PASTE IS THE LAST EDIT. Ctrl+A, Ctrl+C and Backspace empty the buffer, Ctrl+V puts the token back through the
      # same route the paste row uses, and both ends are read: an empty buffer before the paste and exactly the token
      # after it, or the close below would not be closing a tab whose last edit was a paste.
      ctrl a; ctrl c; adb shell input keyevent 67; sleep 1; dump s02d >/dev/null; BUFED=$(editor_text s02d)
      ctrl v; sleep 1; dump s02p >/dev/null; BUFP2=$(editor_text s02p); shot 02-pasted
      if [ -n "$BUFED" ]; then
        resn F01-LASTTAB-EMPTY "$F01E" "Ctrl+A and Backspace did not empty the buffer ('$BUFED' in s02d), so the paste that has to be the last edit before the close was never made"
      elif [ "$BUFP2" != "$ETOK" ]; then
        resn F01-LASTTAB-EMPTY "$F01E" "after the delete-then-paste the buffer read '$BUFP2' (s02p) instead of '$ETOK', so the last edit before the close was not the paste this row needs"
      else
        NEC=$(close_all_tabs s02); BUFC=$(editor_text s02); SE=$(status s02); shot 02-lasttab-empty
        # AND IT IS READ TWICE, THREE SECONDS APART. The wipe depended on which side of a recomposition the close landed
        # (:1528), so a reading taken in the same breath as the close can miss text that is still on its way back. The
        # later dump costs one call and widens the window without weakening the verdict: the row reds when either read
        # holds text or either strip holds a tab, and the evidence names both readings.
        sleep 3; dump s02b >/dev/null; BUFB2=$(editor_text s02b); NEB=$(tabs_in s02b)
        case "$NEB" in ''|UNREAD) NEB=0; NEB_WHY="the second dump (s02b) was not written, so the tab count it reports is not a reading";; *) NEB_WHY="";; esac
        BUFCW="$BUFC$BUFB2"; NECW=$NEC; [ "$NEB" -gt "${NEC:-0}" ] && NECW=$NEB
        if [ "${NEC:-0}" -ne 0 ]; then
          resn F01-LASTTAB-EMPTY "$F01E" "Ctrl+W pressed up to three times left ${NEC:-?} untitled tab node(s) (s02), so the last tab was never closed and the doc-less editor was never reached; the app arms the first close of a dirty tab (MainActivity.kt:4529) and discards on the second, so a tab still standing here is a close that never ran"
        else
          res F01-LASTTAB-EMPTY "$F01E" $(f01_lasttab_empty_ok "$NECW" "$BUFCW") "the tab's last edit was a paste: Ctrl+A, Ctrl+C and Backspace left the buffer empty (s02d) and Ctrl+V put '$BUFP2' back (s02p); after the closes the strip carries ${NEC:-?} untitled tab node(s) and the CodeEditor node holds '${BUFC}' (s02), and 3 s later the strip carries ${NEB:-?} and the editor holds '${BUFB2}' (s02b), status line '${SE:-none}'"
        fi
      fi
    fi
  fi
fi
res F01-LASTTAB-EMPTY-CTL "the F01-LASTTAB-EMPTY verdict refuses a buffer that kept the closed tab's text and a strip that still has a tab" $([ "$(f01_lasttab_empty_ok 0 'kpLeak9')" = 0 ] && [ "$(f01_lasttab_empty_ok 1 '')" = 0 ] && [ "$(f01_lasttab_empty_ok '' '')" = 0 ] && [ "$(f01_lasttab_empty_ok 0 '')" = 1 ] && echo 1 || echo 0) "0 tabs with 'kpLeak9' -> 0, 1 tab with an empty buffer -> 0, no count -> 0, 0 tabs and an empty buffer -> 1"

. "$(dirname "$0")/lib/exit_tail.inc.sh"
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
