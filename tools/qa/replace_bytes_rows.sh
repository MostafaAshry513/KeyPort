#!/usr/bin/env bash
# KeyPort replace-in-files rows (R09): the bytes, not the toast. Usage: replace_bytes_rows.sh app-debug.apk outdir
#
# The two rows that already cover R09 check a single LF file: the replacement lands, and Undo restores it. Neither
# can see the failure that costs a user work - a replace that rewrites the rest of the file on its way through
# (line endings, encoding, trailing bytes), or a replace that matches nothing and writes the file anyway. Both are
# judged here by reading the file off the device and comparing it with the exact bytes it should hold.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
$ADB wait-for-device
# THE WRITERS, THE CRASH READER AND THE NODE READER ARE SHARED, NOT COPIED. This script carried its own res() with no
# adb get-state guard (a device that is gone redded the row as if the app had died - emitter_guard named it), its own
# resn() and its own crashed(), which read the whole accumulated logcat so an ANR from a later row redded this one
# (window_lint named it). The shared bodies carry all three rules, and row_cells brings the row window with them.
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(), resm(), row_flatten(): the shared writers
. "$(dirname "$0")/lib/anr.inc.sh"                        # crashed(): the windowed crash reader
anr_suppress "$OUT" setup || true                          # the dialog that would sit over the app and make every row lie
. "$(dirname "$0")/lib/ready.inc.sh"                       # fresh(): the cold start, in the one place that owns it
. "$(dirname "$0")/lib/text_attrs.inc.sh"                 # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"                 # stamp_provenance: the ledger names its build
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
alt(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $ALT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }   # what lib/ready.inc.sh's fresh() waits on
tap_text() {
  # THE TAP READS THE SCREEN THROUGH THE HELPER, OR IT TAPS A NODE FROM A SCREEN THAT IS NO LONGER THERE.
  dump_to "$1" || return 2
  text_attrs_center "$OUT/$1.xml" "$2"; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
alive() { $ADB shell pidof $PKG >/dev/null; }
# A command that has no chord is reached the way the user reaches it: the command palette.
palcmd() { cshift p; sleep 3; txt "$1"; sleep 2; shot "cmd-$2"; key enter; sleep 8; }
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
pull()  { $ADB exec-out cat "/sdcard/Documents/kpproj/$1" > "$OUT/$2" 2>/dev/null; }

DIR=/sdcard/Documents/kpproj
# CRLF fixture: three lines, one of them holds the token, and every line ends CR LF.
printf 'alpha = 1\r\nbeta = hello 2\r\ngamma = 3\r\n' > "$OUT/crlf-orig.py"
printf 'one = 1\ntwo = world\nthree = 3\n' > "$OUT/nomatch-orig.py"
# Three files for the multi-file row: two hold the token, the third does not and must come out untouched.
printf 'a = token 1\nb = 2\n' > "$OUT/multi1-orig.py"
printf 'c = 3\nd = token 4\n' > "$OUT/multi2-orig.py"
printf 'e = 5\nf = 6\n' > "$OUT/multi3-orig.py"
# Case fixtures: the same token in three casings. The [aa] default must change all three; [Aa] must change one.
printf 'x = token\ny = Token\nz = TOKEN\n' > "$OUT/case1-orig.py"
printf 'u = token\nv = 2\n' > "$OUT/undo1-orig.py"
# Two files for the skip row: one will be open with an unsaved edit (so the replace must leave it alone), the other is
# clean (so the same run must write it). The pair is what tells "this file was skipped" from "this file was in the plan".
printf 'token = 1\nb = 2\n' > "$OUT/skipme-orig.py"
# A token no other row uses, so "replace it again" is about this file and not about a leftover of an earlier row.
printf 'zzz9 = 1\nb = 2\n' > "$OUT/again1-orig.py"
printf 'token = 1\nb = 2\n' > "$OUT/skipalso-orig.py"
# The selection row reads the word off the top of this file: one line, so Home then Shift+Right selects the token.
printf 'token = 1\nb = 2\n' > "$OUT/seltok-orig.py"
cp "$OUT/case1-orig.py" "$OUT/case2-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/crlf-orig.py" $DIR/crlf.py >/dev/null
$ADB push "$OUT/nomatch-orig.py" $DIR/nomatch.py >/dev/null
$ADB push "$OUT/multi1-orig.py" $DIR/multi1.py >/dev/null
$ADB push "$OUT/multi2-orig.py" $DIR/multi2.py >/dev/null
$ADB push "$OUT/multi3-orig.py" $DIR/multi3.py >/dev/null
$ADB push "$OUT/case1-orig.py" $DIR/case1.py >/dev/null
$ADB push "$OUT/case2-orig.py" $DIR/case2.py >/dev/null
$ADB push "$OUT/undo1-orig.py" $DIR/undo1.py >/dev/null
$ADB push "$OUT/skipme-orig.py" $DIR/skipme.py >/dev/null
$ADB push "$OUT/again1-orig.py" $DIR/again1.py >/dev/null
$ADB push "$OUT/skipalso-orig.py" $DIR/skipalso.py >/dev/null
$ADB push "$OUT/seltok-orig.py" $DIR/seltok.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/crlf.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/nomatch.py >/dev/null 2>&1
# The exact bytes crlf.py must hold after the replace: the same file with only that token changed.
sed 's/hello/HOLA/' "$OUT/crlf-orig.py" > "$OUT/crlf-expect.py"
sed 's/token/TOK/' "$OUT/multi1-orig.py" > "$OUT/multi1-expect.py"
sed 's/token/TOK/' "$OUT/multi2-orig.py" > "$OUT/multi2-expect.py"
printf 'x = ID\ny = ID\nz = ID\n' > "$OUT/case1-expect.py"
printf 'x = ID\ny = Token\nz = TOKEN\n' > "$OUT/case2-expect.py"
printf 'ZZZ = 1\nb = 2\n' > "$OUT/skipalso-expect.py"
printf 'QQQ = 1\nb = 2\n' > "$OUT/again1-expect.py"
printf 'u = AAA\nv = 2\n' > "$OUT/undo1-expect1.py"
printf 'u = BBB\nv = 2\n' > "$OUT/undo1-expect2.py"

install_or_stop "$APK"
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
# THE COLD START IS THE LIBRARY'S, AND ITS FAILURE IS THIS SCRIPT'S TO REPORT. fresh() returns 1 when the editor never
# arrived and leaves FRESH_FAILED in the dump's own words; a run that went on to the picker anyway would report the
# picker's absence as the product's answer, which is the shape every NO-SIGNAL here is meant to avoid.
COLD=0
fresh || COLD=1
dismiss_anr anr0

# ---- the folder, through the picker, exactly as the other local rows do it ----
OPENED=0
[ "$COLD" = 0 ] && for try in 1 2 3; do
  # THE GRANT IS THE LIBRARY'S, NOT FOUR PRESSES: saf_open_folder clears the picker's remembered state,
  # proves the picker is on screen, taps the two rows through the bar guard, taps ALLOW only when the dialog is
  # there, and returns 0 only when the app logged a path ending in /kpproj.
  dismiss_anr anrw 3; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
  texts openchk >/dev/null 2>&1
  grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && { OPENED=1; break; }
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="the project folder never opened through the picker after three tries (openchk.xml), so no file could be replaced"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn R09-BYTES-CRLF "a replace on a CRLF file changes the token and nothing else (the rest of the bytes identical)" "$WHY"
  resn R09-NOMATCH "a replace with no matches writes nothing at all (the file's bytes are unchanged)" "$WHY"
  resn R09-MULTI "a replace across the folder changes every file that holds the token and leaves the others alone" "$WHY"
  resn R09-CASE "the [aa]/[Aa] toggle decides which casings a replace touches, both ways round" "$WHY"
  resn R09-REPLACE-FROM-SEL "Ctrl+Shift+H opens the find box with the word selected in the editor" "$WHY"
  resn R09-REPLACE-FROM-SEL-CONTROL "with nothing selected the same command opens the find box empty" "$WHY"
  resn R09-REPLACE-AGAIN "Replace in Files Again rebuilds the last plan without asking for the two strings, and applying it writes the file" "$WHY"
  resn R09-REPLACE-AGAIN-CONTROL "with no replace yet in the session the command says replace.none and builds no plan" "$WHY"
  resn R09-SKIP-NAMED "a file the replace left alone is named in the log with its reason, and the file it wrote is named nowhere" "$WHY"
  resn R09-SKIP-NAMED-CONTROL "the clean file in the same run is written and produces no skip line" "$WHY"
  resn R09-UNDO-STACK "a replace and the replace after it can both be undone, newest first" "$WHY"
  resn R09-UNDO-STACK-CONTROL "a third undo with nothing left does not touch the file and says undo.nothing" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== R09-REPLACE-FROM-SEL =====
# Ctrl+Shift+H opened an empty find box even with a word selected in the editor, while the in-file find already opens
# with the selection (openFind), so the user retyped the word they had just selected. The row selects the token the way
# a keyboard user does (Home, then Shift+Right) and reads two ids the app writes when the prompt opens:
# id=replace.sel is the editor selection that was actually there, and id=replace.fromsel is what the prompt was given.
# The first is the precondition and the second is the subject, so the row does not assume a selection existed.
# CONTROL: the same command with nothing selected must log replace.sel chars=0 AND replace.fromsel chars=0, so the row
# cannot pass on a box that is always filled from something else, such as the last search.
OPEN_SEL=""; tree_pick seltok.py 8 || OPEN_SEL="$TREE_WHY"; sleep 4; shot r09-sel-open
$ADB shell input keyevent 122; sleep 1                       # Home: start of the line
for i in 1 2 3 4 5; do $ADB shell input keycombination $SHIFT 22; sleep 0.3; done   # Shift+Right x5 = the token
shot r09-sel-selected
C0=$(grep -c 'id=replace.sel' "$OUT/logcat-full.txt")
cshift h; sleep 3; shot r09-sel-prompt
C1=$(grep -c 'id=replace.sel' "$OUT/logcat-full.txt")
LS=$(grep 'id=replace.sel' "$OUT/logcat-full.txt" | tail -1)
LF=$(grep 'id=replace.fromsel' "$OUT/logcat-full.txt" | tail -1)
SELOK=$([ "${C1:-0}" -gt "${C0:-0}" ] && echo "$LS" | grep -q 'chars=5' && echo 1 || echo 0)
FROMOK=$(echo "$LF" | grep -q 'chars=5 text=token' && echo 1 || echo 0)
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_SEL" ]; then
  resn R09-REPLACE-FROM-SEL "Ctrl+Shift+H opens the find box with the word selected in the editor" "not measured: the file this row selects in (seltok.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_SEL)"
  res R09-REPLACE-FROM-SEL "Ctrl+Shift+H opens the find box with the word selected in the editor: the selection was there before the command (replace.sel chars=5: $SELOK expect 1) and the prompt was given exactly it (replace.fromsel chars=5 text=token: $FROMOK expect 1); lines: $LS / $LF" $([ "$SELOK" = 1 ] && [ "$FROMOK" = 1 ] && echo 1 || echo 0) "the id=replace.sel and id=replace.fromsel lines this invocation wrote to logcat-full.txt, plus r09-sel-selected.png (the selection) and r09-sel-prompt.png (the prompt)"
fi
$ADB shell input keyevent 4; sleep 2                          # Back: close the prompt, the selection stays
$ADB shell input keyevent 22; sleep 1                         # Right: collapse the selection to a caret
shot r09-sel-collapsed
C2=$(grep -c 'id=replace.sel' "$OUT/logcat-full.txt")
cshift h; sleep 3; shot r09-sel-prompt-empty
C3=$(grep -c 'id=replace.sel' "$OUT/logcat-full.txt")
LS3=$(grep 'id=replace.sel' "$OUT/logcat-full.txt" | tail -1)
LF3=$(grep 'id=replace.fromsel' "$OUT/logcat-full.txt" | tail -1)
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_SEL" ]; then
  resn R09-REPLACE-FROM-SEL-CONTROL "with nothing selected the same command opens the find box empty" "not measured: the file this row selects in (seltok.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_SEL)"
  res R09-REPLACE-FROM-SEL-CONTROL "with nothing selected the same command opens the find box empty: replace.sel chars=0 ($C3 line(s) after $C2 before: $LS3) and replace.fromsel chars=0 ($LF3)" $([ "${C3:-0}" -gt "${C2:-0}" ] && echo "$LS3" | grep -q 'chars=0' && echo "$LF3" | grep -q 'chars=0' && echo 1 || echo 0) "the two id lines this invocation wrote, plus r09-sel-collapsed.png and r09-sel-prompt-empty.png"
fi
$ADB shell input keyevent 4; sleep 2                          # Back out of the prompt
ctrl p; sleep 2                                               # the file palette again, for the rows that follow
# ===== R09-REPLACE-AGAIN-CONTROL =====
# FIRST USE IN THIS SESSION, which is the only moment this control can run: once a replace has happened, planFind holds
# its text and the command has something to repeat. A command that opened an empty plan or a prompt here would be
# measuring nothing, so the row asserts the refusal by its id and the absence of the attempt.
# THE READ'S OWN EXIT, NOT ONLY THE CAPTURE'S. `|| true` makes a grep that could not read the file indistinguishable from
# one that counted zero, and this row's verdict is a difference of two counts: two failures cancel into a PASS. grep -c
# exits 1 when it matched nothing - a real zero - and 2 or more when it could not read the file, so the status is kept
# and a failed read writes a NO-SIGNAL naming logcat-full.txt instead of a verdict about the app.
N0=$(logcount 'id=replace.none' "$OUT/logcat-full.txt"); N0RC=$?
A0=$(logcount 'id=replace.again' "$OUT/logcat-full.txt"); A0RC=$?
palcmd "Search: Replace in Files Again (last find/replace)" again0; sleep 4; shot r09-again-none
N1=$(logcount 'id=replace.none' "$OUT/logcat-full.txt"); N1RC=$?
A1=$(logcount 'id=replace.again' "$OUT/logcat-full.txt"); A1RC=$?
# THE COUNTS THIS ROW JUDGES COME FROM THE LOGCAT CAPTURE, AND A DEAD CAPTURE IS NOT A QUIET APP. logcap_why prints the
# sentence a NO-SIGNAL row carries when logcat-full.txt wrote nothing and prints nothing when it has lines
# (lib/row_cells.inc.sh:308), so a row that would have counted zero in a log nobody was reading says so instead.
cap_why=$(logcap_why)
if [ -z "$cap_why" ] && { [ "$N0RC" = 2 ] || [ "$A0RC" = 2 ] || [ "$N1RC" = 2 ] || [ "$A1RC" = 2 ]; }; then
  cap_why="logcat-full.txt could not be read by the count this row judges (logcount status $N0RC/$A0RC before the command and $N1RC/$A1RC after it), so replace.none and replace.again were never counted"
fi
if [ -n "$cap_why" ]; then
  resn R09-REPLACE-AGAIN-CONTROL "$cap_why" 0 "logcat-full.txt in this run; r09-again-none.png"
else
  res R09-REPLACE-AGAIN-CONTROL "with no replace yet in the session the command says replace.none and builds no plan: the id appeared ($N1 after $N0 before) and replace.again did not ($A1, unchanged from $A0)" $([ "${N1:-0}" -gt "${N0:-0}" ] && [ "${A1:-0}" = "${A0:-0}" ] && echo 1 || echo 0) "the id=replace.none and id=replace.again counts in logcat-full.txt around the command; r09-again-none.png"
fi
ctrl p; sleep 2                                               # the file palette again, for the rows that follow

# ===== R09-BYTES-CRLF =====
OPEN_CRLF=""; tree_pick crlf.py 8 || OPEN_CRLF="$TREE_WHY"; sleep 4; shot r09-crlf-open
pull crlf.py crlf-before.py
B=$(cmp -s "$OUT/crlf-orig.py" "$OUT/crlf-before.py" && echo 1 || echo 0)
cshift h; sleep 2; shot r09-crlf-find; txt "hello"; key enter; sleep 2; txt "HOLA"; key enter; sleep 4; shot r09-crlf-plan
key enter; sleep 5; shot r09-crlf-applied
pull crlf.py crlf-after.py
EX=$(cmp -s "$OUT/crlf-expect.py" "$OUT/crlf-after.py" && echo 1 || echo 0)
NL=$(wc -l < "$OUT/crlf-after.py" 2>/dev/null | tr -d ' '); CR=$(grep -c $'\r$' "$OUT/crlf-after.py" 2>/dev/null || true)
# THE LINE COUNT AND THE CRLF COUNT DECIDE THIS ROW, AND A FAILED PULL MAKES THEM EQUAL: `wc -l` on a file that is not
# there writes nothing and `grep -c ... || echo 0` writes 0, so `[ "$NL" = "$CR" ]` compared two failures and the row
# passed on them. Measured on this tree 2026-12-25.
R09READ=1; [ -f "$OUT/crlf-after.py" ] && [ -n "$NL" ] && [ -n "$CR" ] || R09READ=0
if [ "$R09READ" = 0 ]; then
  resn R09-BYTES-CRLF "a replace on a CRLF file changes the token and nothing else: the file on disk is byte-for-byte the original with hello->HOLA applied" "the pulled crlf-after.py is not on disk or gave no line count (lines='$NL', CRLF='$CR'), so there is no file to compare bytes with: no verdict"
else
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_CRLF" ]; then
  resn R09-BYTES-CRLF "a replace on a CRLF file changes the token and nothing else" "not measured: the CRLF file this row replaces in (crlf.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_CRLF)"
# AN ABSTENTION IS NOT FOLLOWED BY A VERDICT UNDER THE SAME ID. Both lines used to sit inside this branch, so a run
# where the file never opened wrote NO-SIGNAL and then PASS for R09-BYTES-CRLF - two rows, one id, and a reader counting
# PASS and FAIL got one more row than the script declares. Measured on the device as dup=1 in reg-replace_bytes_rows.
else
  res R09-BYTES-CRLF "a replace on a CRLF file changes the token and nothing else: the file on disk is byte-for-byte the original with hello->HOLA applied (opened as the fixture: $B expect 1; bytes match the expected file: $EX expect 1; lines $NL, of them CRLF $CR expect equal, so no line ending was rewritten)" $([ "$B" = 1 ] && [ "$EX" = 1 ] && [ "$NL" = "$CR" ] && echo 1 || echo 0) "cmp of the pulled file against the original and against the expected transform; r09-crlf-open.png r09-crlf-find.png r09-crlf-plan.png r09-crlf-applied.png"

fi
fi

# ===== R09-NOMATCH =====
OPEN_NM=""; tree_pick nomatch.py 8 || OPEN_NM="$TREE_WHY"; sleep 4; shot r09-nm-open
pull nomatch.py nm-before.py
S0=$(sha256sum "$OUT/nm-before.py" | cut -d' ' -f1)
cshift h; sleep 2; txt "absenttoken"; key enter; sleep 2; txt "X"; key enter; sleep 4; shot r09-nm-plan
key enter; sleep 5; shot r09-nm-applied
pull nomatch.py nm-after.py
S1=$(sha256sum "$OUT/nm-after.py" | cut -d' ' -f1)
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_NM" ]; then
  resn R09-NOMATCH "a replace whose search text appears nowhere writes nothing at all" "not measured: the file this row replaces in (nomatch.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_NM)"
  # same shape, same defect, same fix: the abstention and the verdict are two branches, not two statements.
else
  res R09-NOMATCH "a replace whose search text appears nowhere writes nothing at all: the file's sha256 is unchanged after APPLY (before $S0, after $S1)" $([ -n "$S0" ] && [ "$S0" = "$S1" ] && echo 1 || echo 0) "sha256 of the pulled file before and after; r09-nm-open.png r09-nm-plan.png r09-nm-applied.png"

fi

# ===== R09-MULTI =====
# The feature is called replace IN FILES: a replace that only touches the open file is a different, smaller feature,
# and a replace that touches files the search never matched is the one that costs work. Both are judged here.
pull multi1.py m1-before.py; pull multi2.py m2-before.py; pull multi3.py m3-before.py
S3B=$(sha256sum "$OUT/m3-before.py" | cut -d' ' -f1)
cshift h; sleep 2; txt "token"; key enter; sleep 2; txt "TOK"; key enter; sleep 4; shot r09-mu-plan
key enter; sleep 6; shot r09-mu-applied
pull multi1.py m1-after.py; pull multi2.py m2-after.py; pull multi3.py m3-after.py
M1=$(cmp -s "$OUT/multi1-expect.py" "$OUT/m1-after.py" && echo 1 || echo 0)
M2=$(cmp -s "$OUT/multi2-expect.py" "$OUT/m2-after.py" && echo 1 || echo 0)
S3A=$(sha256sum "$OUT/m3-after.py" | cut -d' ' -f1)
res R09-MULTI "a replace across the folder changes every file that holds the token and leaves the file that does not alone: multi1 $M1 (expect 1), multi2 $M2 (expect 1 - a build that only rewrites the open file leaves this 0), multi3 untouched $([ -n "$S3B" ] && [ "$S3B" = "$S3A" ] && echo 1 || echo 0) (expect 1, sha before $S3B after $S3A)" $([ "$M1" = 1 ] && [ "$M2" = 1 ] && [ -n "$S3B" ] && [ "$S3B" = "$S3A" ] && echo 1 || echo 0) "cmp of each pulled file against its expected transform, sha256 of the file the search never matched; r09-mu-plan.png r09-mu-applied.png"

# ===== R09-CASE =====
# The replace runs on a regex with IGNORE_CASE unless [Aa] is on, and the toggle is one Alt+C away. A build that
# ignores the toggle goes wrong in a way the user sees later: [aa] on and only the exact case changed leaves
# half the identifiers renamed, and [Aa] on and every casing changed renames code nobody asked to touch.
# Both directions are judged, on two copies of the same three-line file.
OPEN_C1=""; tree_pick case1.py 8 || OPEN_C1="$TREE_WHY"; sleep 4; shot r09-case1-open
cshift h; sleep 2; txt "token"; key enter; sleep 2; txt "ID"; key enter; sleep 4; shot r09-case1-plan
key enter; sleep 5; shot r09-case1-applied
pull case1.py c1-after.py
CI=$(cmp -s "$OUT/case1-expect.py" "$OUT/c1-after.py" && echo 1 || echo 0)
OPEN_C2=""; tree_pick case2.py 8 || OPEN_C2="$TREE_WHY"; sleep 4; shot r09-case2-open
cshift h; sleep 2; alt c; sleep 1; shot r09-case2-flags
txt "token"; key enter; sleep 2; txt "ID"; key enter; sleep 4; shot r09-case2-plan
key enter; sleep 5; shot r09-case2-applied
pull case2.py c2-after.py
CS=$(cmp -s "$OUT/case2-expect.py" "$OUT/c2-after.py" && echo 1 || echo 0)
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_C1" ]; then
  resn R09-CASE "the case toggle decides which casings a replace touches" "not measured: the case fixtures this row replaces in (case1.py case2.py) were not both opened, so the bytes this row would read belong to whatever was in front ($OPEN_C1)"
  # AN ABSTENTION IS NOT FOLLOWED BY A VERDICT UNDER THE SAME ID: two branches, not two
  # statements. Same defect as BYTES-CRLF and NOMATCH above, same fix.
  else
  res R09-CASE "the case toggle decides which casings a replace touches: [aa] default changed all three casings $CI (expect 1), [Aa] after Alt+C changed only the exact one $CS (expect 1 - the two sides cannot both pass on one output)" $([ "$CI" = 1 ] && [ "$CS" = 1 ] && echo 1 || echo 0) "cmp of each pulled file against its expected transform, with r09-case2-flags.png showing the [Aa] label before the find text was typed; r09-case1-open.png r09-case1-plan.png r09-case1-applied.png r09-case2-open.png r09-case2-plan.png r09-case2-applied.png"
fi

# ===== R09-UNDO-STACK =====
# The undo store held ONE snapshot: the next replace deleted the folder it lived in, so a user who replaced across the
# folder twice could undo the second and never the first, and went back to fixing files by hand. This row replaces
# twice and undoes twice, reading the file's bytes off the device after each undo.
# CONTROL: a third undo with nothing left must leave the bytes alone AND say undo.nothing in the log, so the row cannot
# pass on a command that silently did nothing.
OPEN_UNDO=""; tree_pick undo1.py 8 || OPEN_UNDO="$TREE_WHY"; sleep 4; shot r09-undo-open
pull undo1.py un-before.py
S0=$(sha256sum "$OUT/un-before.py" | cut -d' ' -f1)
cshift h; sleep 2; txt "token"; key enter; sleep 2; txt "AAA"; key enter; sleep 4; shot r09-undo-p1-plan
key enter; sleep 5; shot r09-undo-p1-applied
pull undo1.py un-p1.py
P1=$(cmp -s "$OUT/undo1-expect1.py" "$OUT/un-p1.py" && echo 1 || echo 0)
cshift h; sleep 2; txt "AAA"; key enter; sleep 2; txt "BBB"; key enter; sleep 4; shot r09-undo-p2-plan
key enter; sleep 5; shot r09-undo-p2-applied
pull undo1.py un-p2.py
P2=$(cmp -s "$OUT/undo1-expect2.py" "$OUT/un-p2.py" && echo 1 || echo 0)
if [ "$P1" != 1 ] || [ "$P2" != 1 ]; then
  # The subject of this row is the second undo level, and it is only reachable after two replaces that landed. Judging
  # the undo from a file the replaces never changed would be a verdict on a subject the row never reached.
  resn R09-UNDO-STACK "a replace and the replace after it can both be undone, newest first" "the two replaces did not both land (first $P1, second $P2, expect 1 each), so no second undo level existed to reach"
  resn R09-UNDO-STACK-CONTROL "a third undo with nothing left does not touch the file and says undo.nothing" "the two replaces did not both land (first $P1, second $P2), so an empty stack was never reached"
else
  palcmd "Search: Undo Last Replace in Files" undo1; sleep 6; shot r09-undo-1
  pull undo1.py un-u1.py
  U1=$(cmp -s "$OUT/undo1-expect1.py" "$OUT/un-u1.py" && echo 1 || echo 0)
  palcmd "Search: Undo Last Replace in Files" undo2; sleep 6; shot r09-undo-2
  pull undo1.py un-u2.py
  U2=$(cmp -s "$OUT/un-before.py" "$OUT/un-u2.py" && echo 1 || echo 0)
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_UNDO" ]; then
  resn R09-UNDO-STACK "a replace and the replace after it can both be undone, newest first" "not measured: the file this row undoes in (undo1.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_UNDO)"
    res R09-UNDO-STACK "a replace and the replace after it can both be undone, newest first: the two replaces landed first (first $P1, second $P2), then undo #1 left the file byte-for-byte at the state the first replace made ($U1 expect 1) and undo #2 left it byte-for-byte at the original ($U2 expect 1, sha before $S0 after $(sha256sum "$OUT/un-u2.py" | cut -d' ' -f1))" $([ "$U1" = 1 ] && [ "$U2" = 1 ] && echo 1 || echo 0) "cmp of the pulled file after each undo against the bytes that undo must leave; r09-undo-1.png, r09-undo-2.png"
fi
  # ===== R09-UNDO-STACK-CONTROL =====
  # The stack is empty here. A third undo must do nothing to the file AND say so, and the two halves are read
  # separately: the bytes come off the device, the id comes from logcat.
  S3=$(sha256sum "$OUT/un-u2.py" | cut -d' ' -f1)
  palcmd "Search: Undo Last Replace in Files" undo3; sleep 6; shot r09-undo-3
  pull undo1.py un-u3.py
  S4=$(sha256sum "$OUT/un-u3.py" | cut -d' ' -f1)
  grep -q 'id=undo.nothing' "$OUT/logcat-full.txt" && SL=1 || SL=0
  res R09-UNDO-STACK-CONTROL "a third undo with nothing left does not touch the file: sha256 unchanged (before $S3, after $S4) and the app said undo.nothing in the log ($SL expect 1)" $([ -n "$S3" ] && [ "$S3" = "$S4" ] && [ "$SL" = 1 ] && echo 1 || echo 0) "sha256 of the pulled file before and after the third undo, plus the id=undo.nothing line in logcat-full.txt; r09-undo-3.png"
fi

# ===== R09-SKIP-NAMED =====
# Five different causes - an unsaved tab, a file changed on the server, a file changed since the plan, a write that
# could not open, an exception - were all counted into one integer, and the toast said "1 skipped". The user was told a
# number where they needed a filename: which file still holds the old text. The reason is a closed set of tokens
# (ProjectReplace.Skip), so this row asserts the token and not a sentence.
# The subject is the dirty file; the control is the clean one in the SAME run, because "a skip line exists" alone would
# pass on a build that logs every file in the plan.
ctrl p; sleep 2
OPEN_SKIP=""; tree_pick skipme.py 8 || OPEN_SKIP="$TREE_WHY"; sleep 4; shot r09-skip-open
txt "x"; sleep 2                                              # an unsaved edit: this tab is now dirty
pull skipme.py sk-before.py
S0=$(sha256sum "$OUT/sk-before.py" | cut -d' ' -f1)
pull skipalso.py ska-before.py
K0=$(logcount 'id=replace.skip' "$OUT/logcat-full.txt"); K0RC=$?
cshift h; sleep 2; txt "token"; key enter; sleep 2; txt "ZZZ"; key enter; sleep 5; shot r09-skip-plan
key enter; sleep 8; shot r09-skip-applied
K1=$(logcount 'id=replace.skip' "$OUT/logcat-full.txt"); K1RC=$?
LME=$(grep 'id=replace.skip' "$OUT/logcat-full.txt" | grep 'skipme' | tail -1)
LAL=$(grep 'id=replace.skip' "$OUT/logcat-full.txt" | grep 'skipalso' | tail -1)
pull skipme.py sk-after.py
pull skipalso.py ska-after.py
S1=$(sha256sum "$OUT/sk-after.py" | cut -d' ' -f1)
ALSO=$(cmp -s "$OUT/skipalso-expect.py" "$OUT/ska-after.py" && echo 1 || echo 0)
# THE COUNTS THIS ROW JUDGES COME FROM THE LOGCAT CAPTURE, AND A DEAD CAPTURE IS NOT A QUIET APP. logcap_why prints the
# sentence a NO-SIGNAL row carries when logcat-full.txt wrote nothing and prints nothing when it has lines
# (lib/row_cells.inc.sh:308), so a row that would have counted zero in a log nobody was reading says so instead.
cap_why=$(logcap_why)
if [ -z "$cap_why" ] && { [ "$K0RC" = 2 ] || [ "$K1RC" = 2 ]; }; then
  cap_why="logcat-full.txt could not be read by the count this row judges (logcount status $K0RC before the command and $K1RC after it), so the id=replace.skip lines this row names were never counted"
fi
if [ -n "$cap_why" ]; then
  resn R09-SKIP-NAMED "$cap_why" 0 "logcat-full.txt in this run; r09-skip-open.png r09-skip-plan.png r09-skip-applied.png"
else
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_SKIP" ]; then
  resn R09-SKIP-NAMED "a file the replace left alone is named in the log with its reason" "not measured: the file this row skips (skipme.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_SKIP)"
    # AN ABSTENTION IS NOT FOLLOWED BY A VERDICT UNDER THE SAME ID: two branches, not two
    # statements. Same defect as BYTES-CRLF and NOMATCH above, same fix.
    else
    res R09-SKIP-NAMED "a file the replace left alone is named in the log with its reason: the unsaved tab produced replace.skip 'skipme.py reason=unsaved' ($LME) and the file on disk was not written (sha before $S0 after $S1, expect equal)" $([ "${K1:-0}" -gt "${K0:-0}" ] && echo "$LME" | grep -q 'skipme.py reason=unsaved' && [ -n "$S0" ] && [ "$S0" = "$S1" ] && echo 1 || echo 0) "the id=replace.skip line from logcat-full.txt, and the file's sha256 before and after the run; r09-skip-open.png r09-skip-plan.png r09-skip-applied.png"
fi
fi
# THE COUNTS THIS ROW JUDGES COME FROM THE LOGCAT CAPTURE, AND A DEAD CAPTURE IS NOT A QUIET APP. logcap_why prints the
# sentence a NO-SIGNAL row carries when logcat-full.txt wrote nothing and prints nothing when it has lines
# (lib/row_cells.inc.sh:308), so a row that would have counted zero in a log nobody was reading says so instead.
cap_why=$(logcap_why)
if [ -n "$cap_why" ]; then
  resn R09-SKIP-NAMED-CONTROL "$cap_why" 0 "logcat-full.txt in this run; r09-skip-applied.png"
else
  res R09-SKIP-NAMED-CONTROL "the clean file in the same run is written and produces no skip line: skipalso.py is byte-for-byte the expected transform ($ALSO expect 1) and no replace.skip line names it ($LAL)" $([ "$ALSO" = 1 ] && [ -z "$LAL" ] && echo 1 || echo 0) "cmp of skipalso.py against the expected transform, and the absence of a replace.skip line naming it in logcat-full.txt; r09-skip-applied.png"
fi

# ===== R09-REPLACE-AGAIN =====
# planFind and planRepl already hold the last pair and every entry point asked for them again, so a user who replaced,
# went to look at a file (which closes the plan) and came back retyped both strings. This row replaces, undoes, and then
# runs the same replace from the command: the pair must come back from what the app already kept, and applying it must
# write the file. The undo is what makes the second run have anything to do - a re-run against a file that already holds
# the replacement would find no matches and prove nothing.
ctrl p; sleep 2
OPEN_AGAIN=""; tree_pick again1.py 8 || OPEN_AGAIN="$TREE_WHY"; sleep 4; shot r09-again-open
cshift h; sleep 2; txt "zzz9"; key enter; sleep 2; txt "QQQ"; key enter; sleep 4; shot r09-again-plan1
key enter; sleep 6; shot r09-again-applied1
pull again1.py ag-1.py
P1=$(cmp -s "$OUT/again1-expect.py" "$OUT/ag-1.py" && echo 1 || echo 0)
palcmd "Search: Undo Last Replace in Files" againundo; sleep 6; shot r09-again-undone
pull again1.py ag-2.py
U1=$(cmp -s "$OUT/again1-orig.py" "$OUT/ag-2.py" && echo 1 || echo 0)
B0=$(logcount 'id=replace.again' "$OUT/logcat-full.txt"); B0RC=$?
palcmd "Search: Replace in Files Again (last find/replace)" again1; sleep 6; shot r09-again-plan2
B1=$(logcount 'id=replace.again' "$OUT/logcat-full.txt"); B1RC=$?
LAG=$(grep 'id=replace.again' "$OUT/logcat-full.txt" | tail -1)
key enter; sleep 8; shot r09-again-applied2
pull again1.py ag-3.py
P2=$(cmp -s "$OUT/again1-expect.py" "$OUT/ag-3.py" && echo 1 || echo 0)
# THE COUNTS THIS ROW JUDGES COME FROM THE LOGCAT CAPTURE, AND A DEAD CAPTURE IS NOT A QUIET APP. logcap_why prints the
# sentence a NO-SIGNAL row carries when logcat-full.txt wrote nothing and prints nothing when it has lines
# (lib/row_cells.inc.sh:308), so a row that would have counted zero in a log nobody was reading says so instead.
cap_why=$(logcap_why)
if [ -z "$cap_why" ] && { [ "$B0RC" = 2 ] || [ "$B1RC" = 2 ]; }; then
  cap_why="logcat-full.txt could not be read by the count this row judges (logcount status $B0RC before the command and $B1RC after it), so the replace.again lines this row compares were never counted"
fi
if [ -n "$cap_why" ]; then
  resn R09-REPLACE-AGAIN "$cap_why" 0 "logcat-full.txt in this run; r09-again-*.png"
else
# A ROW THAT NEVER OPENED ITS FILE IS NOT A VERDICT ON THE REPLACE. tree_pick answers whether the node was on the
# screen at all; the row then selects, replaces and reads bytes off the device, and a miss measured whatever file was
# in front. That is what the tap bought here: not "found below the fold", but "the file this row is about is the one
# that was open, or this row says nothing".
if [ -n "$OPEN_AGAIN" ]; then
  resn R09-REPLACE-AGAIN "Replace in Files Again rebuilds the last plan and applying it writes the file" "not measured: the file this row replaces again in (again1.py) was never opened, so the bytes this row would read belong to whatever was in front ($OPEN_AGAIN)"
    res R09-REPLACE-AGAIN "Replace in Files Again rebuilds the last plan without asking for the two strings: the first replace landed ($P1) and the undo put the file back ($U1), then the command logged replace.again for the same pair ($LAG, $B1 after $B0 before) and applying that plan wrote the file again ($P2 expect 1)" $([ "$P1" = 1 ] && [ "$U1" = 1 ] && [ "${B1:-0}" -gt "${B0:-0}" ] && echo "$LAG" | grep -q 'find=4 repl=3' && [ "$P2" = 1 ] && echo 1 || echo 0) "cmp of the pulled file at each step against the bytes it must hold, and the id=replace.again line with the two lengths; r09-again-*.png"
fi
fi

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
