#!/usr/bin/env bash
# closure_redcheck.sh - the red half of the five closure rows, without a device.
#
# Each row below is fed two observations: the one a correct build produces, and the one the
# matching mutation in tools/qa/mutations/ produces. The row must PASS on the first and FAIL
# on the second. Where the row replaces an older assertion, the old assertion is run on the
# same mutated observation and must PASS, which is why the row had to be rewritten.
#
# What this proves: the assertion can go red, and it goes red on exactly the failure its
# mutation injects. What it does NOT prove: that a device produces either observation. That
# is the arm's job (run_f01_f22.sh on the emulator). The assertion text is copied from
# run_f01_f22.sh and drift-guarded: if a row is edited without editing this file, this fails.
set -u
ROWS=$(cd "$(dirname "$0")" && pwd)/run_f01_f22.sh
fail=0; n=0
drift() { # the row text this leg mirrors, and where in run_f01_f22.sh it still lives
  # THE LINE IS PART OF THE PROOF, AND THIS IS A MITIGATION RATHER THAN A FIX. A leg that greps for a fragment the row no
  # longer carries is caught here, but a leg that greps for a line some OTHER part of the script carries passes and guards
  # nothing: the ANR-REPLAY first leg read 'if [ "$ANRS" -gt 0 ]; then' and matched the sampled pass's own trace pull,
  # forty lines below the row it was written for, for as long as the row has been green. Printing where each leg matched
  # makes that visible to whoever reads the gate log; it does not stop a leg wandering, and a leg that matches the wrong
  # line still reports ok. The fix for that class is to assert WHERE the text sits - the enclosing function, or an anchor
  # the row itself carries - so that a leg matching some other part of the script cannot pass at all. Until then,
  # 'drift ok (line N)' means "found somewhere in the script", and a reader who needs to know whether N is the row's own
  # line has to look at it.
  # $2 NAMES THE FILE WHEN THE ROW MOVED OUT OF THE MONOLITH. The R07 rows left run_f01_f22.sh in e99e586d and this leg kept
  # grepping the monolith, so run 49360027994 redded REDCHECK with "DRIFT: not in run_f01_f22.sh" for a row that was alive and
  # green in r07_rows.sh. The default stays the monolith, so a leg that does not name a file cannot silently follow a row.
  local src=${2:-$ROWS}
  local hits; hits=$(grep -nF -- "$1" "$src" | cut -d: -f1 | head -3 | tr '\n' ' ' | sed 's/ *$//')
  [ -n "$hits" ] || { echo "DRIFT: not in $(basename "$src"): $1"; fail=1; return; }
  printf '  drift ok  %s  (line %s)\n' "$1" "$hits"
}
row() { # label want ok
  local got=PASS; [ "$3" = 1 ] || got=FAIL
  n=$((n+1))
  [ "$got" = "$2" ] || { echo "  !! $1: expected $2, got $got"; fail=1; }
  printf '  %-34s %-4s (want %s)\n' "$1" "$got" "$2"
}

echo "R07 Esc - mutation: drop ed.clearExtras(), so the four carets stay live and all four type the z"
# THE SUBJECT MOVED, THE ROW DID NOT GO AWAY. This leg mirrored a ZONE/ZTWO pair until ccd27c7 ("the rows that could not
# see their subject say so, and the ones that can now read the app's own settings") replaced it with the z-character count
# in R07-ESC: same property - Esc leaves one caret, so one keystroke edits one place - read from the document instead of
# from two status zones. The leg follows the assertion the row makes now. It is not a deleted line: the property is in the
# product and still has a row.
drift '[ "$ZT" = 1 ]' "$(dirname "$ROWS")/r07_rows.sh"
ZT=1; ok=0; [ "$ZT" = 1 ] && ok=1; row "R07 correct build" PASS $ok
ZT=4; ok=0; [ "$ZT" = 1 ] && ok=1; row "R07 mutated build (4 live carets)" FAIL $ok
ZT=2; ok=0; [ "$ZT" = 1 ] && ok=1; row "R07 mutated build (Esc cleared only two of four carets)" FAIL $ok

echo "F04 Ctrl+F - mutation: runSearch(jump = false), the find bar opens and highlights but the caret stays"
drift 'case "$FS" in "Ln 2,"*) echo 1;; *) echo 0;; esac'
FS="Ln 2, Col 15"; ok=$(case "$FS" in "Ln 2,"*) echo 1;; *) echo 0;; esac); row "F04 correct build" PASS $ok
FS="Ln 1, Col 5";  ok=$(case "$FS" in "Ln 2,"*) echo 1;; *) echo 0;; esac); row "F04 mutated build (no jump)" FAIL $ok
echo "  pre-fix row: none existed - Ctrl+F had no row at all"

echo "F18 bracket jump - mutation: BracketTools.jumpTarget returns caret+1, so it jumps one char and back"
drift '[ -n "$S0" ] && [ "$S1" != "$S0" ] && [ "$S2" = "$S0" ]'
S0="Ln 2, Col 5"; S1="Ln 2, Col 9"; S2="Ln 2, Col 5"
ok=0; [ -n "$S0" ] && [ "$S1" != "$S0" ] && [ "$S2" = "$S0" ] && ok=1; row "F18 correct build" PASS $ok
S0="Ln 2, Col 5"; S1="Ln 2, Col 6"; S2="Ln 2, Col 7"
ok=0; [ -n "$S0" ] && [ "$S1" != "$S0" ] && [ "$S2" = "$S0" ] && ok=1; row "F18 mutated build (wrong target)" FAIL $ok
ok=0; [ -n "$S0" ] && [ "$S1" != "$S0" ] && ok=1;                    row "  pre-fix row, same observation" PASS $ok

echo "F21 KeyPort tag - mutation: the logtag rule retags Log.*(\"KeyPort\") to KPort across the tree"
drift 'logwait "KeyPort : python: runtime ready" 60'
L=$(mktemp); printf 'I/KeyPort : python: runtime ready\n' > "$L"
ok=0; grep -q "KeyPort : python: runtime ready" "$L" && ok=1; row "F21 correct build" PASS $ok
printf 'I/KPort : python: runtime ready\n' > "$L"
ok=0; grep -q "KeyPort : python: runtime ready" "$L" && ok=1; row "F21 mutated build (retagged)" FAIL $ok
echo "  (the row asserts through logwait on that exact line, not through the KeyPort count in the evidence column)"

echo "R01b find - mutation: the same find-no-jump.patch; line 9000 never comes into view"
# THE ROW WAS RENAMED AND THE PROPERTY DID NOT MOVE: R01B-FIND became R01B-FIND-ANSWER/FIND-FLOOR when the 12 MB rows
# learned to say which surface they measured, and this leg kept citing the old label - so it reported DRIFT on a tree
# where the row exists, which is the drift guard doing its job on itself. The leg follows the assertion the row makes now.
drift '12 MB file, editor tab: one character typed into the find bar over the loaded window is answered'
VF=3; ok=0; [ "$VF" -gt 0 ] && ok=1; row "R01b find correct build" PASS $ok
VF=0; ok=0; [ "$VF" -gt 0 ] && ok=1; row "R01b find mutated build" FAIL $ok

echo "R01b tail - mutation: ctrl-end-ignored.patch drops ed.move('E', shift) for Ctrl+End"
# SAME RENAME, SAME PROPERTY: the tail row is R01B-TAIL now and its text says which document the window was cut in.
drift '12 MB file, editor tab tail: Ctrl+End reaches the end of the loaded window'
# The band is derived from the codebase's own window constant and the file the row pushes, not from a remembered
# 50000..70000: that band was the 2 MB window, and a control leg pinned to it certifies a formula the row no longer uses
# once the window changes. The last leg is the point - a remembered number reds.
LF_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/app/src/main/kotlin/app/keyport/ide/LargeFileStrategy.kt"
WMB=$(sed -n 's/.*NORMAL_MAX_BYTES *= *\([0-9]*\)L.*/\1/p' "$LF_SRC" 2>/dev/null | head -1)
WLINES=$(python3 -c "
import sys
mb=int(sys.argv[1]); tot=0; n=0
while True:
    ln=len('line of text %d abcdefghijklmnop\n' % n)
    if tot+ln > (mb<<20): break
    tot+=ln; n+=1
print(max(0,n-1))" "${WMB:-0}" 2>/dev/null)
echo "  (window ${WMB:-unread} MB = ${WLINES:-no line count} lines of the 12 MB fixture)"
VTL=$WLINES; VTL9=0; ok=0; [ -n "$VTL" ] && [ "$VTL" -ge $((WLINES-200)) ] && [ "$VTL" -le $((WLINES+200)) ] && [ "$VTL9" = 0 ] && ok=1; row "R01b tail correct build" PASS $ok
VTL=1; VTL9=0; ok=0; [ -n "$VTL" ] && [ "$VTL" -ge $((WLINES-200)) ] && [ "$VTL" -le $((WLINES+200)) ] && [ "$VTL9" = 0 ] && ok=1; row "R01b tail mutated (Ctrl+End ignored)" FAIL $ok
VTL=$WLINES; VTL9=1; ok=0; [ -n "$VTL" ] && [ "$VTL" -ge $((WLINES-200)) ] && [ "$VTL" -le $((WLINES+200)) ] && [ "$VTL9" = 0 ] && ok=1; row "R01b tail mutated (no truncation)" FAIL $ok
VTL=58562; VTL9=0; ok=0; [ -n "$VTL" ] && [ "$VTL" -ge $((WLINES-200)) ] && [ "$VTL" -le $((WLINES+200)) ] && [ "$VTL9" = 0 ] && ok=1; row "R01b tail mutated (a remembered 2 MB window)" FAIL $ok

echo "F09 remote grep - mutation: grep -rIl drops the :line: field, so no row matches the palette regex"
# F09 was split into F09-SERVER-GREP / F09-GREP-ROW / F09-FIND-FILES (ROW_RENAMES.md:28), so the old "res F09 \"Alt+G
# greps the server" prefix names a row id that no longer exists while the assertion does. The drift names the text
# F09-SERVER-GREP carries today.
drift 'Alt+G greps the server:'
RG=1; ok=0; [ "$RG" -gt 0 ] && ok=1; row "F09 listing correct build" PASS $ok
RG=0; ok=0; [ "$RG" -gt 0 ] && ok=1; row "F09 listing mutated build" FAIL $ok
echo "F09 open-at-line - mutation: openRemote(f, 1) ignores the line the grep found"
drift 'expect Ln 3)'
RS="Ln 3, Col 1"; ok=$(case "$RS" in "Ln 3,"*) echo 1;; *) echo 0;; esac); row "F09 open correct build" PASS $ok
RS="Ln 1, Col 1"; ok=$(case "$RS" in "Ln 3,"*) echo 1;; *) echo 0;; esac); row "F09 open mutated build" FAIL $ok

echo "F10 wrap - the row reads the Settings overlay; the view log it once read left the product in 8b6e5c26"
# The Alt+Z leg used to name "Alt+Z toggles word wrap and the app reports it", the logcat reading. No Kotlin source emits
# that line - run_f01_f22.sh says so at its own F10 block - and the rows were redirected to the Settings overlay in
# ccd27c70. The property is unchanged (wrap toggles and the app reports it) and the instrument is the one the row reads,
# so the mutation that breaks it is now the app not flipping the state, and the fixture feeds the two states the overlay
# renders instead of two strings of a log line nothing writes.
drift 'Alt+Z toggles word wrap: Settings shows it flipping'
W1="OFF"; W2="ON"
ok=0; [ -n "$W1" ] && [ -n "$W2" ] && [ "$W1" != "$W2" ] && ok=1; row "F10 wrap correct build" PASS $ok
W1="ON"; W2="ON"
ok=0; [ -n "$W1" ] && [ -n "$W2" ] && [ "$W1" != "$W2" ] && ok=1; row "F10 wrap mutated build" FAIL $ok

echo "F10 zoom - same mutation, plus a build that steps the font by 4 instead of 2"
drift 'Ctrl+= raises the font by 2 per press'
F1=16; F2=18; ok=0; [ -n "$F1" ] && [ -n "$F2" ] && [ "$F2" = "$((F1+2))" ] && ok=1; row "F10 zoom correct build" PASS $ok
F1=""; F2=""; ok=0; [ -n "$F1" ] && [ -n "$F2" ] && [ "$F2" = "$((F1+2))" ] && ok=1; row "F10 zoom mutated (no log)" FAIL $ok
F1=16; F2=22; ok=0; [ -n "$F1" ] && [ -n "$F2" ] && [ "$F2" = "$((F1+2))" ] && ok=1; row "F10 zoom mutated (step 4)" FAIL $ok

echo "F10 indent - mutations: indent-noop does nothing, indent-wrong-unit inserts 8 spaces"
drift 'Ctrl+] indents the line by one unit of 4 spaces'
IN=1; ok=0; [ "$IN" -gt 0 ] && ok=1; row "F10 indent correct build" PASS $ok
IN=0; ok=0; [ "$IN" -gt 0 ] && ok=1; row "F10 indent mutated (noop)" FAIL $ok
IN=0; ok=0; [ "$IN" -gt 0 ] && ok=1; row "F10 indent mutated (8 spaces)" FAIL $ok

echo "F10 outdent - the same two mutations, read from the other side"
drift 'Ctrl+[ outdents it back'
OD=1; OD2=0; ok=0; [ "$OD" -gt 0 ] && [ "$OD2" = 0 ] && ok=1; row "F10 outdent correct build" PASS $ok
OD=0; OD2=1; ok=0; [ "$OD" -gt 0 ] && [ "$OD2" = 0 ] && ok=1; row "F10 outdent mutated (noop)" FAIL $ok
OD=0; OD2=1; ok=0; [ "$OD" -gt 0 ] && [ "$OD2" = 0 ] && ok=1; row "F10 outdent mutated (8 spaces)" FAIL $ok

echo "R01b truncation - the status line must name both numbers; a build without statusNote shows only read-only"
drift 'the truncation is on screen before anyone types'
# The row compares the note's number to NORMAL_MAX_BYTES, so the control leg does too, and the second leg is a note that
# names the wrong number - the shape that shipped as "first 2 of" while the window was 1 MB.
TR="read-only, first ${WMB:-none} of 13 MB"; TRN=$(printf '%s' "$TR" | sed -n 's/read-only, first \([0-9]*\) of [0-9]* MB/\1/p'); ok=0; [ -n "$TRN" ] && [ "$TRN" = "$WMB" ] && ok=1; row "R01b truncation correct build" PASS $ok
TR="read-only, first 2 of 13 MB"; TRN=$(printf '%s' "$TR" | sed -n 's/read-only, first \([0-9]*\) of [0-9]* MB/\1/p'); ok=0; [ -n "$TRN" ] && [ "$TRN" = "$WMB" ] && ok=1; row "R01b truncation mutated (note names a number the codebase does not hold)" FAIL $ok
TR=""; ok=0; [ -n "$TR" ] && ok=1; row "R01b truncation mutated build" FAIL $ok

echo "R01b scroll - no control written: the assertion reads the highest visible line number, and no"
echo "  mutation in this tree makes the editor re-render the same window on a swipe. Declared, not verified."

echo "F11 diagnostics - mutation: the rule diagnostics-dispatch makes check() match a bare language id again, the"
echo "  state the app shipped in, so every real file falls through to emptyList() and no local diagnostic runs."
echo "  Its leg is unit:app.keyport.ide.DiagnosticsDispatchTest (unit_test_rule_leg.py), which runs that class on the"
echo "  clean tree and under the rule and requires PASS then FAIL - this echo used to name DiagnosticsCoverageTest,"
echo "  a class that is not in the tree at all."
drift '[ "$PJ" -gt 0 ]'
drift '[ "$PB" -gt 0 ]'
PJ=1; PB=1; ok=0; [ "$PJ" -gt 0 ] && [ "$PB" -gt 0 ] && ok=1; row "F11 diagnostics correct build" PASS $ok
PJ=0; PB=0; ok=0; [ "$PJ" -gt 0 ] && [ "$PB" -gt 0 ] && ok=1; row "F11 diagnostics mutated (no dispatch)" FAIL $ok
echo "  (DiagnosticsCoverageTest asserts the same property per extension and fails on the same patch:"
echo "   '.py (source.python) never reached the python runner')"

echo "F13 status line - mutation: statusline-off.patch drops the extension, so a grammarless file shows a bare"
echo "  'Plain text' that is indistinguishable from a grammar that loaded and produced nothing"
drift '[ "$NG" -gt 0 ]'
NG=1; ok=0; [ "$NG" -gt 0 ] && ok=1; row "F13 status line correct build" PASS $ok
NG=0; ok=0; [ "$NG" -gt 0 ] && ok=1; row "F13 status line mutated (bare Plain text)" FAIL $ok

echo "ANR-REPLAY - mutation: the block on a key the app does not handle comes back. The observation is the one run"
echo "  48192680555 measured on build 55433e9: an ANR of this app at event 618 of 1000 on seed 1796819447468"
# ONE LEG PER ARM, AND EACH NAMES THE ARM'S OWN TEXT. This block carried a one-clause copy of the second arm
# ('elif [ "${INJS:-0}" -ge "$MONKEY_EVENTS" ]') and a first leg reading 'if [ "$ANRS" -gt 0 ]; then', which is the sampled
# pass's own trace pull, not the row's decision. 0a932ea made green need both passes, the second arm was never re-copied,
# and the first leg had moved to a different line while still passing - so the whole block was green in a file that had
# never been run inside the gate since the step entered it.
drift 'if [ "${ANR_C:-0}" -gt 0 ] || [ "$ANRS" -gt 0 ]; then'
drift 'elif [ "${INJS:-0}" -ge "$MONKEY_EVENTS" ] && [ "${INJC:-0}" -ge "$MONKEY_EVENTS" ]; then'
drift 'resn ANR-REPLAY'
# THE EVENT COUNT IS READ, NOT COPIED. The row judges both passes against MONKEY_EVENTS, so a model carrying its own 1000
# would drift the day that constant moves - the same way the condition text did.
# THE CONSTANT HAS ONE OWNER AND IT MOVED: commit 06ccd829 ("anr stall: one owner for the replay's numbers") put
# MONKEY_EVENTS, MONKEY_THROTTLE, ANR_SEED and the ANR_TRIGGER_* constants in lib/anr_stall_cell.inc.sh, and this reader
# kept looking in the row script - so the gate reded with "run_f01_f22.sh has no MONKEY_EVENTS=<n> assignment" on a tree
# where the assignment exists, one file over. A reader that follows a move is not the same as a reader that tolerates a
# missing value: the drift is still reported, and now it names both places it looked.
EVENTS=$(sed -n 's/^MONKEY_EVENTS=\([0-9][0-9]*\).*/\1/p' "$ROWS" "$(dirname "$ROWS")/lib/anr_stall_cell.inc.sh" 2>/dev/null | head -1)
if [ -z "${EVENTS:-}" ]; then echo "DRIFT: neither run_f01_f22.sh nor lib/anr_stall_cell.inc.sh assigns MONKEY_EVENTS=<n>, so the replay model has no count to judge against"; fail=1; EVENTS=1000; fi
# The row's three arms, in the order the row decides them: an ANR in either pass is red, green needs BOTH passes to have
# injected the whole stream, and a stream that stopped short is NO-SIGNAL. NO-SIGNAL is not a verdict, so the third arm is
# asserted as "the model refuses to pass it" rather than counted as a red - a leg that can only pass would be the very
# defect this file exists to catch. That arm was the one missing: the old model decided PASS on the sampled count alone,
# so a clean pass that stopped at event 618 read PASS on a row that calls it NO-SIGNAL.
replay() { # anr_clean anr_sampled injected_clean injected_sampled
  if [ "$1" -gt 0 ] || [ "$2" -gt 0 ]; then echo FAIL
  elif [ "$3" -ge "$EVENTS" ] && [ "$4" -ge "$EVENTS" ]; then echo PASS
  else echo NOSIGNAL; fi; }
ok=$([ "$(replay 0 0 "$EVENTS" "$EVENTS")" = PASS ] && echo 1 || echo 0); row "ANR-REPLAY correct build (both passes, $EVENTS events)" PASS $ok
ok=$([ "$(replay 1 0 618 "$EVENTS")" = PASS ] && echo 1 || echo 0); row "ANR-REPLAY mutated (ANR at 618, unperturbed pass)" FAIL $ok
ok=$([ "$(replay 0 1 "$EVENTS" 618)" = PASS ] && echo 1 || echo 0); row "ANR-REPLAY mutated (ANR only under the sampler)" FAIL $ok
ok=$([ "$(replay 0 0 618 "$EVENTS")" = NOSIGNAL ] && echo 1 || echo 0); row "ANR-REPLAY short unperturbed pass is not a pass" PASS $ok
ok=$([ "$(replay 0 0 "$EVENTS" 618)" = NOSIGNAL ] && echo 1 || echo 0); row "ANR-REPLAY short sampled pass is not a pass" PASS $ok


echo
if [ "$fail" = 0 ]; then echo "REDCHECK OK: $n assertions flipped as required"; else echo "REDCHECK FAILED"; fi
exit $fail
