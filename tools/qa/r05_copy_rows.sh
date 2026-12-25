#!/usr/bin/env bash
# KeyPort R05 row: the terminal copy-mode selection reaches the system clipboard.
# Usage: r05_copy_rows.sh app-debug.apk outdir
#
# R05's acceptance line says "the selection is highlighted", which only a picture can judge. The property
# this row asserts instead is what a selection is for: the copied text. A terminal is a canvas with no
# accessibility text, so the clipboard is proven the way the bar clipboard rows prove it - paste it into an
# editor tab and read the editor's own text node. The sentinel is unique per run, so a clipboard left over
# from an earlier run cannot satisfy the row, and the row also requires that the whole transcript did NOT
# get copied (that is what Ctrl+Shift+C does, and it is the near miss here).
#
# THE CURSOR IS PLACED BY SEARCHING THE SCROLLBACK FOR THE SENTINEL, NOT BY COUNTING LINES. The old step
# sequence was Ctrl+Shift+M, Up, Home, Space, End, y: one Up from the prompt line assumes the buffer under
# the cursor has not moved, and the app itself says it does move - TerminalPane.kt's resize note is that a
# SIGWINCH makes ash redraw its prompt on a new line, and the panel re-sends the size after the soft
# keyboard settles. Run 47741284177 measured what that costs: the plain leg's Up did reach the terminal
# (logcat dpad-key code=19 action=0/1, focus=TERMINAL) and the copy still took the prompt line - "term:
# copied 8 chars", which is the prompt line "keyport$" - so the row went red on a step sequence that never
# selected the text it meant to select. A search cannot drift: it either lands on the sentinel or it does
# not, and "does not" is a PRECONDITION, not a product failure.
#
# The copy reports its own length. copyKey ends in hintFlash("copied N chars"), logged as
# "KeyPort : term: copied N chars", and N is the length of the text the selection produced. That number is
# this row's precondition: N must equal the sentinel's length. The sentinel is 14 characters BY
# CONSTRUCTION - "R05S" plus two zero-padded 5-digit draws - so the comparison cannot pass by coincidence:
# the line the cursor sits on when a search finds nothing is the prompt line, 8 chars, and no other line in
# the transcript is 14. It is independent of the clipboard, because the mutation below empties copy() and
# leaves hintFlash intact - so on the control build N is still the sentinel's length and the row reds on the
# paste, which is the bug it claims to catch.
#
# COPY_OFF=1 runs the same steps against a build whose terminal copy never reaches the clipboard
# (tools/qa/mutations/term-copy-off.patch). The row is written with its RAW status, so it goes FAIL there,
# and COPYCTL passes only when it does.
APK=$1; OUT=${2:-r05-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# The harness rows: a leg that cannot reach the device measures the host, not the build, and a starved host that
# reports its missing rows as a shortfall reads like a product failure. ENV-KVM and ENV-ADB are the same check in
# every leg. ENV-APP needs that script's own status line, so it is wired in restore_enc_rows.sh only for now;
# ENV-SSHD belongs to the legs that drive a host sshd (run_f01_f22.sh, restore_enc_rows.sh).
. "$(cd "$(dirname "$0")" && pwd)/lib/env_precondition.inc.sh"
env_precondition kvm adb || { kill $LCPID 2>/dev/null; exit 2; }
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [enter]=66 [esc]=111 [space]=62 [slash]=76 [up]=19 [down]=20 [home]=122 [end]=123)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { $ADB shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif ADB get-state >/dev/null 2>&1; then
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
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature evidence : PRECONDITION. The row ran and could not reach the feature; never a PASS, never a FAIL on the feature.
  # The app's state goes into the evidence, as in f19_pair_rows.sh: a NO-SIGNAL that ends with the app gone is a different
  # finding from one that ends with it running. A death is a finding and stays FAIL; a reach failure is not measured and
  # is what makes this script exit 2.
  local r=MANUAL a=yes
  if $ADB get-state >/dev/null 2>&1; then
    alive || { a=no; r=FAIL; }
    crashed "${ROWLOG:-}" && r=FAIL
  fi
  [ "$r" = MANUAL ] && NOTMEASURED=1
  echo "| $1 | $2 | $r | NO-SIGNAL: $3 (app alive at row end: $a) |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL: $3"; row_window_close; }
row() { # $1 id $2 feature $3 ok $4 evidence : the control build writes the SAME verdict the steps produced.
  # It used to invert it here, so the control leg could only ever show PASS and COPYCTL was checking a constant.
  # A raw status is the only kind the assert can judge: R05-SEL-CTRL goes FAIL on the mutated build because the
  # paste is empty, and COPYCTL passes on that FAIL.
  if [ "${COPY_OFF:-0}" = 1 ]; then res "$1-CTRL" "$2 [control build: terminal copy off]" "$3" "$4"
  else res "$1" "$2" "$3" "$4"; fi; }
tapup() { $ADB shell input tap 400 600; sleep 2; }
NOTMEASURED=0
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 2; }   # nothing was measured, so this is not a verdict on the row
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15; sleep 1

# ===== R05-SEL: a copy-mode selection reaches the clipboard =====
# The terminal: Ctrl+J opens the panel on the bundled ash shell. The sentinel is echoed on a line of its own.
# Copy mode is entered with Ctrl+Shift+M (Ctrl+Shift+Space is the IME switch on many keyboards), then "/"
# opens the app's own search, the sentinel is typed and Enter finds it. search() places the cursor on the
# match AND anchors the selection on it (cx = match start, ax = match end), so the selection is exactly the
# sentinel wherever it sits in the scrollback and however many prompt lines came before it. y copies it.
SENT="R05S$(printf '%05d%05d' $RANDOM $RANDOM)"   # 14 chars by construction: a copied-length precondition is only exact if the length is
SENTLEN=${#SENT}
fresh; ctrl j; sleep 4
txt "echo $SENT"; key enter; sleep 3
shot r05a
MARK=$(wc -l < "$OUT/logcat-full.txt")
cshift m; sleep 1
key slash; sleep 1
txt "$SENT"; key enter; sleep 1
key y; sleep 2
shot r05b
COPIED=$(tail -n +$((MARK+1)) "$OUT/logcat-full.txt" | sed -n 's/.*term: copied \([0-9][0-9]*\) chars.*/\1/p' | tail -1)
SEL_OK=0
if [ "${COPIED:-none}" = "$SENTLEN" ]; then SEL_OK=1
else
  # PRECONDITION, not a product failure. The app's own number is in the evidence so a reader can tell
  # "found nothing" (the cursor line, 8 chars of "keyport$") from "found something else" (any other length).
  resn R05-SEL "the copy-mode search did not select the sentinel, so the selection this row means to copy was never made: the app reported 'copied ${COPIED:-no} chars' where the sentinel '$SENT' is $SENTLEN chars (r05a.png r05b.png)" "r05a.png r05b.png"
fi
if [ "$SEL_OK" = 1 ]; then
  ctrl j; sleep 2
  ctrl n; sleep 2; tapup; sleep 1
  ctrl v; sleep 3
  shot r05c
  NODE=$(texts r05c | grep -F "$SENT" | head -1)
  PROMPT=$(texts r05c | grep -cF 'keyport$')
  CMD=$(texts r05c | grep -cF "echo $SENT")
  row R05-SEL "copy mode (Ctrl+Shift+M, / '$SENT', Enter, y) copies the selected text - the app reported $COPIED chars, the sentinel is $SENTLEN - and pasting it into a new tab shows '$SENT' and nothing else (editor node '${NODE:-none}', transcript prompt nodes $PROMPT expect 0, the echo command itself $CMD expect 0)" \
    $([ -n "$NODE" ] && [ "$PROMPT" = 0 ] && [ "$CMD" = 0 ] && echo 1 || echo 0) "r05a.png r05b.png r05c.png r05c.xml"
fi

# COPYCTL reads the control row's raw status: it passes when R05-SEL-CTRL went FAIL, which is the whole point
# of the leg. The grep is satisfied by any FAIL on a line whose first cell is R05-SEL-CTRL, which is safe only
# while this script is the sole producer of that id.
if [ "${COPY_OFF:-0}" = 1 ]; then
  if [ "$SEL_OK" = 1 ]; then
    res COPYCTL "control build (terminal copy off): R05-SEL must go red" $(grep -q '| R05-SEL-CTRL | .*| FAIL |' "$OUT/results.md" && echo 1 || echo 0) \
      "a row that still passes on this build cannot go red on the bug it claims to catch"
  else
    resn COPYCTL "control build: R05-SEL above is a precondition, so this leg certifies nothing (r05b.png)" "r05b.png"
  fi
fi
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"
# EXIT CODES: 2 is NOT MEASURED - a NO-SIGNAL/PRECONDITION row, or an install that never ran the app - and 0 is
# measured, FAIL included. No exit gate on a FAIL row, deliberately: the mutation leg's whole point is that one row
# reds, and a second judge here would fail the job before control_assert.py could rule on the rows it was given.
# Run 47741284177's plain leg is the other half of the same argument: its assert failed the job on a red that came
# from a step sequence, not from the app, and nothing downstream could say so.
if [ "${NOTMEASURED:-0}" = 1 ]; then exit 2; fi
exit 0
