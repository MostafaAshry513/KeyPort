#!/usr/bin/env bash
# KeyPort caret, palette and go-to rows. Usage: caret_rows.sh app-debug.apk outdir
#
# WHY THIS IS ITS OWN SCRIPT. These rows lived in run_f01_f22.sh, which has no row filter: every arm of their red/green
# controls paid a full ~59 minute run, and the run that would have caught the shared-caret bug cost the same as the one
# that would not. Here the same rows cost minutes and the controls cost minutes with them. The dispatch is the named
# group 'caret' in qa-multi.yml, the same shape paste_rows.sh already has.
#
# THE ROWS MOVED, THEY WERE NOT COPIED. A copy would pay twice in every gate and would break the declared population in
# row_population_check, which is the reason paste_rows.sh's header gives for the same move. Grepping run_f01_f22.sh for
# any row id below returns nothing.
#
# THE CONTROLS TRAVEL WITH THEIR ROWS. R06-SPLIT-MIRROR-CTL, R06-TYPED-CTL, R06-CURSOR-CTL, R06-CARET-PANES-CTL,
# R06-UNDO-CTL and F04-GOTO-TAB-CTL are here because a row that arrives without its control cannot go red, and a row
# that cannot go red is worse than no row: it looks like coverage. R06-CARET-PANES's control is the one that feeds its
# verdict a line where both panes report col 9 and requires a 0.
#
# THE SPLIT BLOCK IS ONE FIXTURE AND TRAVELS WHOLE. R06-SPLIT-MIRROR types the document and opens the split; R06-CURSOR,
# R06-CARET-PANES, R06-UNDO, R06-CLOSE-PANE, R06-ROTATE, R06-TOGGLE-RAPID and R06-TERMINAL all read what it left on
# screen - R06-UNDO reads the very buffers the caret row derived its expected columns from. Cutting the caret rows out
# of that chain and leaving the rest behind would leave seven rows measuring a screen nobody set up.
#
# WHAT IS SHARED, AND WHERE IT LIVES. buf(), r06_mirror_ok() and r06_typed_ok() are also read by R06-SPLIT-MIRROR-TAB,
# which stayed behind, so they are one copy in lib/split.inc.sh with both callers sourcing it. dismiss_welcome() moved to
# lib/ready.inc.sh, where the cold-start wait already lives. Everything else here is fixture plumbing, and this script
# carries its own copy the way every row driver in this tree does: row_population_check reads the emitters out of the
# script that writes the ledger, so this file has to define the emitters it writes with. It does not carry a second
# copy of the shared ones: row_cells.inc.sh provides res() and resm(), rows.inc.sh provides resn(), and this file
# writes its asserting rows through res_guarded() below - a different reader with its own name, because it judges a
# dump, carries the SAF reasons and exempts the row that judges the capture itself (ANRROW).
#
# THE APK HAS TO BE ON THE DEVICE BEFORE A ROW OPENS IT. The install row below is the one every other driver writes,
# with the same id and the same evidence: a leg whose APK did not install has measured nothing, and the rows after it
# would report NO-SIGNAL about a package that was never there.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-caret-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
. "$(dirname "$0")/lib/storage.inc.sh"
. "$(dirname "$0")/lib/precondition.inc.sh"
. "$(dirname "$0")/lib/env_precondition.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_node(): the terminal node's screen, and which attribute it came from
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), resm(), and the row_guard_fail / row_post_write defaults; the asserting rows here call res_guarded(), which is this file's own reader and not a copy of res()
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/logcount.inc.sh"   # count_read()/count_occurrences(): a count that can say the read failed
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the row that could not reach its subject
. "$(dirname "$0")/lib/unrun_rows.inc.sh"   # unrun_rows_flush(): every declared id the ledger is missing, when the script stops
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/split.inc.sh"
. "$(dirname "$0")/lib/type_verified.inc.sh"   # F08-RUN types 200 characters; the helper proves they arrived before the row judges the palette
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel: Ctrl+J is a toggle, so the terminal is read before the chord is pressed
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done
anr_suppress "$OUT" setup || true
# PROVENANCE BEFORE THE HEADER, so a line stamped after it lands inside the table.
stamp_provenance
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
# THE GUARD THE CUT DROPPED WITH THE KEY TABLE. In run_f01_f22.sh:23-26 this block stands in front of the logcat stream:
# on an emulator it takes root before the stream starts, and DEVROOT=yes is what lets the rows that need a trace pull
# /data/anr. The cut kept one line of its body - a bare `adb root` - and dropped the condition and both assignments. On a
# non-emulator device that roots the phone for no reason (and `adb root` restarts adbd, which ends the logcat stream the
# crash rows are cut from); on the emulator DEVROOT is never set, so every read of it expands to nothing and the trace
# pull never runs. Restored from run_f01_f22.sh:23-26, ahead of the stream, where it was.
DEVROOT=no
if [ "$(adb shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r')" = "1" ]; then
  adb root >/dev/null 2>&1; adb wait-for-device; sleep 1
  adb shell id 2>/dev/null | grep -q 'uid=0' && DEVROOT=yes
fi
# WHETHER A BRANCH COULD HAVE RUN IS PART OF WHAT THE LEDGER KNOWS. The ANR pull below is guarded on DEVROOT, and until
# this line nothing in the run said whether that guard was satisfied - a reader of a ledger with no ANR row could not
# tell "no trace because none was taken" from "no trace because the device was not rooted". The note states it, the way
# an evidence cell names its artifact.
echo "anr capture: device root=$DEVROOT (ro.kernel.qemu=$(adb shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r'), adb root=$([ "$DEVROOT" = yes ] && echo ok || echo not-held))" >> "$OUT/results.md"
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
UNRUN_WHY="the script exited before this row ran"
# EVERY DECLARED ID GETS A ROW, EVEN WHEN THE SCRIPT STOPS. The stop paths below used to leave the ids behind them
# unwritten, and an id that never reaches the ledger is not a measurement: run 51894428011 counted 31 of them for this
# script. The flush reads the declarations from this file, so it cannot fall behind them. Chained with the log kill so
# neither handler replaces the other.
trap 'unrun_rows_on_exit "$?" "row_evidence_sweep; kill $LCPID 2>/dev/null || true"' EXIT
env_precondition kvm adb || exit 2
CTRL=113; SHIFT=59; ALT=57
# THE KEY TABLE WAS LEFT BEHIND BY THE MOVE, AND WITHOUT IT NO CHORD IN THIS SCRIPT SENDS A KEY AT ALL.
# ctrl(), cshift(), key() and the R06-TOGGLE-RAPID loop all read ${K[...]}, and neither this script nor the seven
# libs it sources ever declared K: every call degenerated to a modifier-only keycombination (113 59 for the palette
# chord), so the app was sent Ctrl+Shift and no letter. Run 48709053555 shows the consequence: 04pal.xml is
# byte-identical to the dump before the chord, and seven chord rows reddened a product that was never asked. The
# table below is run_f01_f22.sh:35 byte for byte, the script these rows were cut from, whose palette row passes in
# conf48569875649.
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
# A KEY TABLE THAT CANNOT BE READ IS A FIXTURE THAT CANNOT MEASURE, so the table is asserted against the keys this
# script actually uses before any row runs. A move that drops it again stops the script with a named cause instead
# of a ledger full of chords that never fired.
for _k in 1 2 a bsl del enter esc e f g j n p w z; do
  [ -n "${K[$_k]:-}" ] || { echo "caret_rows: the key table has no '$_k', so a chord using it would send a modifier and no key; refusing to run rows that cannot measure" >&2; exit 2; }
done

ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }

cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }

key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }

# THE INJECTION'S OWN ANSWER IS PART OF THE READING. Run 48763204498's F08-RUN ended at 184 of 200 after three passes: the
# first landed characters, the last two changed nothing at all, and nothing recorded whether adb had failed or the editor
# had refused them. A pass that moves the buffer and a pass that never arrived are different worlds, so adb's exit status
# and its stderr are kept on TXT_RC/TXT_ERR for the caller that has to tell them apart. The stderr still goes to the job
# log as it always did; the capture is in addition to it, not instead of it.
TXT_RC=0; TXT_ERR=""
txt()   { local t="${1// /%s}"; t="${t//\'/}"; TXT_ERR=$(adb shell "input text '$t'" 2>&1 >/dev/null); TXT_RC=$?; [ -n "$TXT_ERR" ] && printf '%s\n' "$TXT_ERR" >&2; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal

line()  { txt "$1"; key enter; }                                  # type and submit

shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }

term_text() { # $1 = dump name : the terminal pane's own visible text; $OUT/$1.termattr says which attribute it came from
  # The pane draws on a canvas, so the only reading of what the remote shell printed is the accessibility node it exposes
  # (TerminalPane.onInitializeAccessibilityNodeInfo): class app.keyport.ide.TerminalPane, one node holding the visible rows.
  # IT IS IN content-desc, NOT text: run 48951416345's PTY0b.xml carries the whole screen - echoed command included - in
  # content-desc with text="". This function read only `text` and reported a terminal that drew nothing while the shell was
  # on the node. lib/text_attrs.inc.sh reads both and names the one it used, so the cell can say which. Returns 1 when the
  # node is not on the screen (a build without it, or a panel that is not open), so the caller can say NO-SIGNAL.
  text_attrs_node "$OUT/$1.xml" app.keyport.ide.TerminalPane "$OUT/$1.termattr"
}

untitled_tabs() { # $1 = dump name : how many tab titles on the strip say untitled
  grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -ci untitled
}

disp_wh() { # the display's current size from the device itself, as WIDTHxHEIGHT: `dumpsys window displays` cur=
  adb shell dumpsys window displays 2>/dev/null | tr -d '\r' | grep -o -m1 'cur=[0-9]*x[0-9]*' | sed 's/cur=//'
}

screen_wh() { # $1 = dump name : the screen as WIDTHxHEIGHT, from the hierarchy root's bounds
  # THE ROTATION IS READ OFF THE WINDOW, NOT ASSUMED FROM THE SETTING. `settings put system user_rotation 1` is a request:
  # a device that ignores it leaves the app in portrait, and a row that judged the split after it would be judging an
  # unrotated screen. The root node's bounds say what the window actually became.
  python3 - "$OUT/$1.xml" <<'PYW'
import re, sys
try:
    x = open(sys.argv[1], errors="ignore").read()
except OSError:
    sys.exit(1)
m = re.search(r'bounds="\[0,0\]\[(\d+),(\d+)\]"', x)
if not m:
    sys.exit(1)
print(m.group(1) + "x" + m.group(2))
PYW
}

r06_undo_ok() { # $1 before the row typed, $2 after 'y', $3 after 'z', $4 after the first Ctrl+Z, $5 after the second
  # EACH UNDO HAS TO WALK BACK THROUGH A STATE THIS ROW TYPED, AND NO FURTHER. The rule used to be that each result is a
  # PREFIX of the one before it, which holds only while the typing appends at the END of the buffer. This row types at the
  # START of the line - Home, 'y', Ctrl+1, 'z' - so the first undo removes the character at index 1 and the second the one
  # at index 0: both correct, neither a prefix change. Run 48550500642 redded on exactly that, taking 'yzleftxx' to
  # 'yleftxx' to 'leftxx' on a product that behaved, while the same row passed on 48476017168 where the typing appended.
  # The document only ever had three states in this row, so an undo has to land on one of them: the first Ctrl+Z on the
  # text before the 'z' (or, if the editor grouped the two keystrokes into one step, on the text before the 'y'), the
  # second on the text before the typing at all. A dead Ctrl+Z leaves the text the typing produced, which is still 0, and
  # so is an undo that took the wrong character or a second undo that did nothing.
  [ -n "${1:-}" ] && [ -n "${2:-}" ] && [ -n "${3:-}" ] && [ -n "${4:-}" ] && [ -n "${5:-}" ] || { echo 2; return; }
  [ "$1" != "$2" ] && [ "$2" != "$3" ] || { echo 2; return; }     # the typing has to have changed the document at all
  [ "$4" = "$3" ] && { echo 0; return; }                           # the first undo left the text the typing produced
  { [ "$4" = "$2" ] || [ "$4" = "$1" ]; } || { echo 0; return; }   # it took the 'z', or a grouped step took 'yz'
  [ "$5" = "$1" ] || { echo 0; return; }                           # the second undo is back at the text before the typing
  echo 1
}

pane_count() { # $1 = dump name : how many editor panes the screen carries (a split is two)
  grep -o 'class="io.github.rosemoe.sora.widget.CodeEditor"' "$OUT/$1.xml" 2>/dev/null | wc -l | tr -d ' '
}

term_out_line() { # $1 = terminal text, $2 = a word : 1 when a row is exactly that word, i.e. the shell's own output
  # THE ECHOED COMMAND IS NOT THE OUTPUT. A tty echoes what is typed, so a grep for the word is satisfied by the line
  # "echo SPLIT_TERM" even when the shell never ran it - which is what a terminal that drew nothing, or an interrupt that
  # never landed, both look like. Only a row whose whole content is the word says the shell printed it.
  printf '%s\n' "${1:-}" | sed 's/[[:space:]]*$//' | grep -qx "$2" && echo 1 || echo 0
}

# THE TERMINAL'S OWN LOG LINES ARE THE SECOND READING. The pane draws on a canvas, and on a split screen the accessibility
# node term_text() reads is not in the dump at all (run 48445505345: 27t.xml carries no TerminalPane node, so R06-TERMINAL
# read "no node" while 27-split-term.png shows the shell and its echo). TerminalPane logs the shell's own lifecycle, so
# tmark() sets a point in the stream the run already keeps and tlog() prints the matching lines written after it. Neither
# invents anything: a line that is not there prints nothing, and the row says so instead of guessing.
tmark() { TMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null); TMARK=${TMARK:-0}; }

tlog() { # $1 = extended regex : KeyPort lines written after the mark that match it, newest last
  tlines | grep -E "$1" | tail -n 2
}

# THE WINDOW ITSELF, FOR THE ROWS THAT COUNT OR TAKE ONE LINE RATHER THAN THE LAST TWO. It lives here with the mark it
# reads, not inline at the call site: a dollar-brace NAME with a -0 default written inside a row's own block is read by
# doc_rows_check as that row's GUARD (doc_rows_check.py:159, applied :260, within 25 lines above a row), so the inline
# form made R06-CARET-PANES and its legs claim TMARK - the logcat line the window opens at - as the condition they hang
# on. The row hangs on the caret line; the window is how it is read.
tlines() { tail -n +$(( ${TMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null; }

# THE SHELL'S OWN WRITE IS THE THIRD READING, AND THE ONLY ONE THAT SAYS THE TYPED COMMAND RAN. The pane's text is a
# canvas; a log line says a shell started; a file the shell was told to write says the command reached a live shell and
# executed. The shell's HOME is the app's files dir (TerminalPane.startShell), so run-as reads it back without root.
appfiles() { # the app's files dir as the device reports it, empty when run-as cannot say
  [ -n "${APPFILES:-}" ] && { printf '%s' "$APPFILES"; return 0; }
  local d; d=$(adb shell run-as $PKG pwd 2>/dev/null | tr -d '\r')
  [ -n "$d" ] && APPFILES="$d/files"
  printf '%s' "${APPFILES:-}"
}

marker_rm() { adb shell run-as $PKG rm -f "files/$1" >/dev/null 2>&1 || true; }

marker_read() { adb shell run-as $PKG cat "files/$1" 2>/dev/null | tr -d '\r'; }

status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar

ed_focused() { # $1 = dump name : 1 when an editor node in that dump holds focus, 0 otherwise
  # THE OTHER HALF OF "DID ANYTHING REACH THE EDITOR". A buffer that never moved has two causes and the dump separates one of
  # them: an editor that was not focused was never offered the keys, while a focused editor that takes them and commits none
  # is the product refusing input. uiautomator writes class before focused inside a node, so the slice below is one node.
  # A DUMP THAT WAS NEVER WRITTEN IS NOT "NOT FOCUSED". The grep above answers 0 for a file it could not read, and 0 is a
  # reading about the app - so the row blamed the editor for a dump it never opened. 2 is the third answer, and every caller
  # treats it as no reading rather than as unfocused.
  [ -s "$OUT/$1.xml" ] || { echo 2; return 2; }
  grep -o 'class="io\.github\.rosemoe\.sora\.widget\.CodeEditor"[^>]*' "$OUT/$1.xml" 2>/dev/null | grep -q 'focused="true"' && echo 1 || echo 0; }

editor_text() { # $1 = dump name : the text of every CodeEditor node on that screen, nodes separated by " ||| "
  # THE BUFFER ITSELF, NOT A SUBSTRING OF THE SCREEN. A precondition written as `texts | grep -c word` is satisfied by the
  # word inside any longer buffer (48340840561: R06 read 'left' inside a buffer that also held another row's text), so the
  # rows that assert on what they typed read the editor node's own text attribute here.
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

alive() { adb shell pidof $PKG >/dev/null || { sleep 2; adb shell pidof $PKG >/dev/null; }; }   # one failed pidof is not a death certificate: adb can drop a call under load, and the row must not read that as a crash


res_guarded() { # id feature ok evidence
  # A row that could not reach its subject reports NO-SIGNAL, never a verdict on the feature: the guard is here, in the
  # emitter, so no caller can paste the precondition into an evidence cell and still write PASS or FAIL from it.
  precondition_unmet "$4" && { resn "$1" "$2" "$4"; return; }
  # The same rule for the measurement itself. A dump that failed leaves an empty file, not an empty screen, so the row's
  # count is zero because nothing was read. The cost of this guard is the other direction: a row that dumps for evidence
  # and then judges from a log line also reports NO-SIGNAL when that dump failed. That is the safe direction - NO-SIGNAL
  # is never a PASS - and the evidence cell names the dump, so the reason is never a guess.
  if [ -n "${SAF_REASON:-}" ]; then resn "$1" "$2" "$SAF_REASON"; SAF_REASON=""; return; fi
  # THE BLOCK, NOT JUST THE NEXT ROW. SAF_REASON is spent by the first row that reports it, and in run 48192680555
  # that was R01B-GOTO: it said NO-SIGNAL naming the picker, the six rows after it measured the same open picker with
  # no reason left, and they wrote product FAILs about a screen nobody had read. One open serves a block of rows, so
  # the block keeps the reason until its last row has reported it.
  if [ -n "${SAF12:-}" ]; then resn "$1" "$2" "$SAF12"; return; fi
  local dn why; dn=$(dump_last_name); why=$(dump_last_reason)
  if ! dump_last_ok; then
    resn "$1" "$2" "the dump this row judges with ($dn) failed: $why; the screen was never read, so this row has no reading of the feature"
    dump_last_consume; return
  fi
  # A RESET PICKER IS NOT A CLEAN ONE. When saf_open had to clear DocumentsUI's data to get the picker out of a state it
  # could not be read in, the row's evidence says so: a later reader who sees this row green should know the screen was
  # recovered rather than found in a readable state, because the second attempt is a different observation.
  if [ -n "${SAF_RESET:-}" ]; then set -- "$1" "$2" "$3" "$4 (picker reset: DocumentsUI data was cleared and the open retried, so this screen was recovered, not found readable first time)"; fi
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  # A ROW THAT JUDGES THE CAPTURE IS NOT FAILED BY WHAT IT CAPTURED. ANR-TRACE exists because the app crashed; the crash
  # is its subject, not its verdict, so it is the one row that skips the two guards below.
  if [ "${ANRROW:-0}" != 1 ]; then
    alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
    # THE CRASH HAS TO BE IN THIS ROW'S WINDOW, AND THE EVIDENCE HAS TO SAY WHEN. A bare "crash in logcat" cannot be told
    # from a crash three rows earlier; the time and the window's start make the claim checkable against the log.
    crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat at ${CRASH_AT:-unknown}, inside this row's window (which began at ${WIN_AT:-unknown}); $4"; }
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$4"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r $4"; ROWLOG=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '); row_window_close
}

# resn IS NOT DEFINED HERE. lib/rows.inc.sh provides it, and it does everything this body did and two things more, both of
# them on paths this body read differently:
#   the app's state is computed with the device's own state in it - a device that is gone is "unknown (the device was gone
#   when this row ended)" rather than "app alive at row end: no", which is a death certificate for a phone that was unplugged;
#   and a crash inside the row's window is not only captured for ANR-TRACE, it is written into the evidence.
# The rule this body argued for - run 48225957126, five NO-SIGNAL rows turned into product FAILs about a drawer that never
# opened, so the app's state stays in the evidence and never decides the verdict - is the emitter's rule now. A copy of it
# here would be the older behaviour waiting to be restored by whoever deletes it next.

anr_capture_once() { # $1 = the log line this row's window starts at
  # THE TRACE WAS NEVER PULLED IN THE RUN THAT ANRED. /data/anr is read only by ALL and ANR-REPLAY, and only when they see
  # an ANR newer than their own baseline - and both run at the end, after the monkey stream. Run 48225957126 ANRed at
  # 04:59:53, both baselines already contained it by the time they ran, their count came back zero, and ALL printed "no
  # crash, no new ANR" in the same run whose log carries the ANR. The pull never happened and the stack is gone.
  # This captures it the first time any row sees a crash, at that moment, and records which dump the run was reading.
  [ -e "$OUT/anr-capture/.done" ] && return 0
  mkdir -p "$OUT/anr-capture" 2>/dev/null || true
  : > "$OUT/anr-capture/.done"
  ANR_TRACE_FROM="$1"; ANR_TRACE_WHY=$(dump_last_name 2>/dev/null || true)
  # Only an emulator this run booted: adb root is not something to do to somebody's own device, and it is not taken here
  # either - it was taken at the top of the run, before the log stream, because taking it now restarts adbd and ends the
  # capture this row's own window is read from.
  if [ "$DEVROOT" = yes ]; then adb pull /data/anr/. "$OUT/anr-capture" >/dev/null 2>&1 || true; fi
  ANR_TRACE_N=$(ls "$OUT/anr-capture" 2>/dev/null | grep -v '^\.done$' | wc -l | tr -d ' ')
  printf 'captured at log line %s (dump on screen: %s), crash at %s\n' "$ANR_TRACE_FROM" "${ANR_TRACE_WHY:-unknown}" "${CRASH_AT:-unknown}" > "$OUT/anr-capture/INDEX.txt" 2>/dev/null || true
  return 0
}

# The tap and welcome helpers are defined HERE, above the first row that uses them: they used to live 150 lines below,
# so line 98 called tapt and line 107 called welcome_probe before either existed ("command not found"), the v4.6 ANR
# warm-up became a silent no-op through its || break, and F01-WELCOME-CLOSE reported an empty tap count on every run.
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  # rc 2 means the dump could not be certified, and that is a PRECONDITION rather than a tap that missed: reporting
  # "the command did not take" when the screen was never read sends the next reader to the palette for nothing.
  dump_to "$1" || return 2
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import html,re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    # The dump is XML, so a label the screen shows as "Edit: Line Endings -> CRLF" arrives as "-&gt;". Match against
    # the UNESCAPED text: a pattern written the way the screen shows it is the only kind a reader can check by looking,
    # and a pattern written against the escaping fails silently - the tap does not happen and the row reports NO-SIGNAL.
    tt = html.unescape(t.group(1)) if t else None
    dd = html.unescape(d.group(1)) if d else None
    if b and ((tt and pat.search(tt)) or (dd and pat.search(dd))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}

tapt() { local xy; xy=$(tap_text "$1" "$2") || return $?; adb shell input tap $xy; sleep 1.5; return 0; }

# THE ALL-FILES GRANT GOES IN WITH THE CLEAR, NOT AFTER THE START. `pm clear` revokes MANAGE_EXTERNAL_STORAGE and the
# picker is then answered by the app's own "Allow access to manage all files" page, so every fixture that clears has to
# put the grant back before the app starts again - this is the one place in this script where both happen.

# THE COMMAND HAS TO DO SOMETHING. "see 05-palette-ran.png" was a hardcoded 1: the row typed a query, pressed Enter and
# read no result, so a palette that ran nothing passed. It now puts a line long enough to wrap into the editor first, so
# the command it runs has a visible effect: the screen has to change while the buffer stays byte-identical. Keystrokes
# that land in the document instead of the palette are the other way this row can be wrong, and the buffer catches that.
# THE PALETTE'S OWN NODES, READ ONE WAY BY EVERY BRANCH BELOW. pal_up counts the '> ' prompt, the one node shape that
# says a palette is on screen; pal_field is what that prompt currently holds; pal_rows lists the command rows in SCREEN
# order, because a dump's node order is not the screen's and head -1 over it can hand back a row that is not on top -
# a verdict about whichever command happened to be serialised first.
pal_up() { # dump name -> the '> ' prompt node count, or non-zero when the dump could not be read
  # ZERO PROMPTS AND NO DUMP ARE NOT THE SAME ANSWER. `grep -c` prints 0 and exits 1 when nothing matches, and prints
  # nothing and exits 2 when the file cannot be read; the old body echoed ${c:-0}, so the second case arrived at every
  # caller as "no palette is up". A caller that cannot tell them apart reports the product for a dump it never read, so this
  # returns non-zero and says nothing in that case, and each caller decides what to say.
  local f="$OUT/$1.xml" c rc
  [ -s "$f" ] || return 1
  c=$(grep -c 'text="&gt;' "$f" 2>/dev/null); rc=$?
  [ "$rc" -le 1 ] || return 1
  printf '%s\n' "$c"
}

pal_field() { grep -o 'text="&gt;[^"]*"' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/^text="&gt;//;s/"$//'; }

pal_rows() { python3 - "$OUT/$1.xml" <<'PYR'
import html,re,sys
try: x=open(sys.argv[1],errors='ignore').read()
except OSError: print(''); raise SystemExit(0)
rows=[]
for m in re.finditer(r'<node\b[^>]*>',x):
    t=m.group(0); tx=re.search(r'\btext="([^"]*)"',t); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not tx or not b: continue
    v=html.unescape(tx.group(1))
    if int(b.group(4))>int(b.group(2)) and re.match(r'^[A-Za-z][^:]*: \S',v): rows.append((int(b.group(2)),v))
rows.sort()
print('|'.join(v for _,v in rows))
PYR
}

# F04-GOTO-TAB IS THE DOC-LESS ROW, AND F04-FIND-REQUERY-TAB IS THE WITH-TAB TWIN OF THE ROW ABOVE IT. Run 48301157742's
# F04DIAG lines show a window with NO document (openFind doc=null/null docs=0, branch=nodoc) where Ctrl+F wipes the typed
# text: a product defect. This row used to open a tab with Ctrl+N and ask F04-GOTO's question again, which made two rows
# measure one thing; it now stays in the state the defect is in and asks the question that state can answer - the chord
# must not eat the text the row typed, and must not open a tab behind it. It reds if that is what the build does, and a
# red here is the defect named rather than hidden behind a row that would have passed. The claim holds whether or not the
# start is doc-less, so the row keeps measuring if the doc-less start is ever fixed; the strip in the cell says which
# state it ran in.
# The verdicts are functions so the CTL rows can feed them evidence that is WRONG and require a 0: a check that returns 1
# for the state it should reject cannot tell the states it is meant to tell apart.
f4nodoc_ok() { # $1 words in the buffer before the chord, $2 after it, $3 tab strip before, $4 after, $5 find bar on screen
  # 1 = the typing survived Ctrl+F, the query, Esc and Ctrl+G 2, and the chord opened no tab behind it; 0 = it did not;
  # 2 = this row has no reading at all.
  #
  # THE BAR READING IS HERE BECAUSE NOTHING ELSE IN THIS ROW DEPENDS ON THE CHORD HAVING HAPPENED. Every other field is
  # invariant across the two worlds: the text the row typed is in the buffer whether Ctrl+F fired or not, and the strip
  # reads the same in both, so a build where the chord did nothing produced exactly the cell a build where it worked
  # produced. 'Enter next' is the find bar's own hint line, so it is on screen only if Ctrl+F raised the bar - that is
  # the one field that would differ, and when it is absent the row has no reading rather than a pass.
  [ "${5:-0}" -ge 1 ] || { echo 2; return; }
  [ "${1:-0}" -ge 2 ] || { echo 2; return; }
  [ "${2:-0}" -ge "${1:-0}" ] && [ "${3:-}" = "${4:-}" ] && echo 1 || echo 0; }

f4tabs() { python3 - "$OUT/$1.xml" <<'PYX'
import html,re,sys
try: x=open(sys.argv[1],errors='ignore').read()
except OSError: print('tabs=[]'); raise SystemExit(0)
t=[]
for m in re.finditer(r'<node\b[^>]*>',x):
    s=m.group(0); tx=re.search(r'\btext="([^"]*)"',s); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',s)
    if not tx or not b: continue
    v=html.unescape(tx.group(1))
    if int(b.group(2))<250 and re.search(r'\.[A-Za-z0-9]+$|untitled|Untitled',v): t.append(v)
print('tabs=['+'|'.join(t)+']')
PYX
}

r06_cursor_ok() { # $1 = buffer after the right pane typed, $2 = buffer after Ctrl+1 and the left pane typed
  # 1 = the two characters sit at two carets, 0 = the second landed on the first, 2 = these buffers do not separate them
  [ -n "$1" ] && [ -n "$2" ] || { echo 2; return; }
  case "$1" in y*) : ;; *) echo 2; return ;; esac           # the right pane's character has to begin the buffer
  printf '%s' "$2" | grep -q 'z' || { echo 2; return; }     # and the second one has to be in the buffer at all
  printf '%s' "$2" | grep -qE 'yz|zy' && { echo 0; return; }
  printf '%s' "$2" | grep -q 'xxz' && { echo 1; return; }
  echo 2
}

# THE PER-PANE CARET READ IS ITS OWN ROW, BECAUSE THE BUFFER CANNOT NAME THE PANE. R06-CURSOR above can say one caret took
# both characters ('yz') and still not say whose, and a Ctrl+1 that never returned focus leaves the same buffer. The app
# writes both panes' carets from its own numbers - MainActivity.kt caretRead(), tag KeyPort, "caret pane=L ln=<line>
# col=<col> sel=<a>-<b> | pane=R ln=<line> col=<col> sel=<a>-<b>", posted 400 ms after the caret settles and only while a
# split is up - and this row reads that line and nothing else. The columns it expects come from what this row measured:
# the left caret is at the end of the buffer once 'z' is typed there, and the right pane typed exactly one character at the
# start of its line. A shared cursor reports one column twice, which is the shape this row exists to catch.
r06_caret_cols() { # $1 = the log line, $2 = L or R -> that pane's column, or nothing when the line does not carry it
  printf '%s' "${1:-}" | grep -o "pane=$2 ln=[0-9]* col=[0-9]*" | sed 's/.*col=//'
}

r06_type_pane_ok() { # $1 caret line before the typing, $2 after it, $3 the pane typed into (R or L), $4 characters typed
  # 1 = that pane's own column advanced by exactly what was typed; 0 = it did not; 2 = one of the two lines cannot carry
  # the claim.
  #
  # WHY THE TYPED PANE'S OWN COLUMN IS THE WITNESS, AND THE OTHER PANE'S IS NOT. Both panes mirror one document, so a
  # character inserted at the right pane's caret also moves the left pane's column when the left caret sits after it -
  # 'bb' typed at the right pane takes the left column from 7 to 9 exactly as 'cc' typed at the left does. The column that
  # tells the two worlds apart is the one belonging to the pane the chord was supposed to focus: it advances by the typed
  # count if the chord moved focus there, and does not move at all if it did not. Counting 'bb' nodes in a mirrored split
  # cannot see this, because the word is on screen in both panes either way.
  local b a
  b=$(r06_caret_cols "${1:-}" "$3"); a=$(r06_caret_cols "${2:-}" "$3")
  [ -n "$b" ] && [ -n "$a" ] || { echo 2; return; }
  [ "$a" -eq $(( b + ${4:-0} )) ] 2>/dev/null && echo 1 || echo 0
}
r06_caret_ok() { # $1 = the caret line, $2 = the left column the settle should report, $3 = the right pane's column
  # 1 = each pane reports the column its own typing put it at; 0 = it does not, and two equal columns mean one caret for
  # both views; 2 = this line cannot carry the claim at all
  RCCL=$(r06_caret_cols "${1:-}" L); RCCR=$(r06_caret_cols "${1:-}" R)
  [ -n "$RCCL" ] && [ -n "$RCCR" ] || { echo 2; return; }
  [ "$RCCL" = "${2:-}" ] && [ "$RCCR" = "${3:-}" ] && echo 1 || echo 0
}

# ===== v4.1 tail: SAF helper based opens (the app has no VIEW intent filter), ssh re-setup, R07 =====
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }

# THE ROWS BELOW OPEN A PACKAGE, SO IT HAS TO BE THERE FIRST. A leg whose APK did not install has measured nothing.
install_or_stop "$APK"
echo '| install | APK install | PASS | adb install -r -t returned 0; every row below ran against this APK |' >> "$OUT/results.md"

# --------------------------------------------------------------------------------------------------------
# THE STATE THE CHORD ROWS BELOW CLAIM TO TEST, ESTABLISHED AND ASSERTED ONCE, BEFORE ANY OF THEM RUNS
# --------------------------------------------------------------------------------------------------------
# EVERY CHORD ROW BELOW ASSUMES THREE THINGS AND NOT ONE OF THEM WAS EVER ESTABLISHED HERE: the Welcome panel is
# gone, a document is open, and the editor holds focus. In run_f01_f22.sh those three were left behind by rows that
# ran before the palette block - F01-CLEAN-START, F01-WELCOME-CLOSE (which taps "Don't show this again", so every
# later fresh() restart comes up without the panel), F01-TYPING and F01-CLOSETAB. The move took the rows and left
# that setup behind, and run 48707203982 measured the consequence: 04-palette.png is the Welcome panel with the
# shortcut list on it and 04pal.xml carries no '> ' prompt node, so Ctrl+Shift+P was read as "the palette does not
# open" when the chord had landed on a panel that covers the editor.
# THE PANEL'S DISMISSAL IS PERSISTENT AND THAT IS WHY ONE CALL IS ENOUGH: dismiss_welcome taps "Don't show this
# again" (lib/ready.inc.sh), which the app stores, so the fresh() restarts inside the rows below come up clean.
# A SETUP THAT CANNOT BE ESTABLISHED IS A READING, NOT A SILENT PROCEED: this row carries it, and the rows that need
# it report NO-SIGNAL naming this row instead of a verdict on their own feature. A panel that will not close within
# three taps is a FAIL here, which is the same stance F01-WELCOME-CLOSE takes.
CAREREADY=0; CAREWHY="no attempt was made"
for _cw in 1 2 3; do
  fresh; dismiss_welcome 00w || { CAREWHY="the Welcome panel would not close within three taps (00w.xml)"; continue; }
  ctrl n; sleep 2; texts 00ed >/dev/null
# NON-EMPTINESS IS THIS ROW'S SIGNAL, NOT A LAZY TEST. The app clears cursorText to "" on a doc-less
# editor (MainActivity.kt:2363), so a non-empty status line is what proves that a document is open behind the popup here. If that
# behaviour changes, revisit this row; do not "tighten" it into a value comparison on its own.
  # A DUMP THAT WAS NEVER WRITTEN IS NOT "NO EDITOR HELD FOCUS". `grep -c … 2>/dev/null` prints nothing and exits 2 when the
  # file cannot be read, so both counts arrived as ${...:-0} and this row said the panel closed while no editor was focused -
  # a reading about the app for a dump it never read. The attempt is named unread instead, and the next one runs.
  if [ ! -s "$OUT/00ed.xml" ]; then CAREWHY="00ed.xml, the dump taken after Ctrl+N in attempt $_cw, could not be read, so whether the panel closed and a document opened is not measured"; continue; fi
  S00=$(status 00ed); PN00=$(grep -c "Don.t show this again" "$OUT/00ed.xml" 2>/dev/null); ED00=$(grep -c "CodeEditor" "$OUT/00ed.xml" 2>/dev/null)
  if [ "${PN00:-0}" = 0 ] && [ -n "$S00" ] && [ "${ED00:-0}" -ge 1 ]; then
    CAREREADY=1; CAREWHY="the Welcome panel closed, Ctrl+N opened a document, 00ed.xml carries ${ED00} editor node(s) and the status line '${S00}' (attempt $_cw)"; break
  fi
  CAREWHY="the Welcome panel closed but no editor held focus after Ctrl+N (00ed.xml: overlay nodes ${PN00:-?}, status '${S00:-none}', editor nodes ${ED00:-0})"
done
res_guarded CARET-READY "the chord rows' precondition: the Welcome panel is gone, a document is open and the editor holds focus" "$CAREREADY" "$CAREWHY"

# --------------------------------------------------------------------------------------------------------
# F08: the palette opens and runs a command  (run_f01_f22.sh 547-662)
# --------------------------------------------------------------------------------------------------------
# F08: palette opens and runs a command
fresh; dismiss_welcome 04w || true; B=$(sha); cshift p; sleep 1; shot 04-palette; A=$(sha); dump 04pal >/dev/null
# THE ROW ASSERTS THE PALETTE, NOT A REDRAW. Its evidence was "screen changed", which a palette, a toast or any redraw
# satisfies equally - the same defect as EF10 and the literal PASSes. The palette puts a '> ' prompt and a list of
# "Command: Name" rows on screen, so those are what the row counts, in a dump of its own.
# AND IT ASSERTS IT WITH THE FILE'S OWN DETECTOR. The verdict ORed the two counts together, so one node whose text held
# ": " passed a row whose subject is the palette - and CR0's pattern matches any such node, not only a command row. That
# made this the one palette row in the file that would pass on a screen pal_up() calls "no palette up", which is how the
# rows below it decide whether to raise one.
# THE OR WAS THERE FOR A DUMP THAT CARRIED THE COMMAND ROWS WITHOUT THE PROMPT, AND IT IS THE WRONG REPAIR. The same
# run's s06a.xml and s06b.xml carry no '> ' node at all and one colon node whose text is "Find: ", so a find-bar dump
# satisfies PN0 + CR0 while pal_up() says no palette is up. Tightening the OR would have kept the same subject error:
# the prompt is what the chord has to put on screen, so the verdict reads the prompt and the command rows are evidence.
# A UIAUTOMATOR DUMP IS ONE LINE, SO `grep -c` REPORTS 0 OR 1 FOR ANY NUMBER OF NODES. 04pal.xml is 19,992 bytes with
# no newline in it, and these two lines printed 1 and 1 for a dump holding one prompt node and ten colon-bearing rows -
# a number in the cell that the run did not measure. Both counts are occurrences now, and the cell says so. The verdict
# was and is a presence test on the prompt, so it never moved with this.
# THE DUMP IS READ OR THE CELL SAYS IT WAS NOT. `2>/dev/null` plus `${PN0:-0}` made an unreadable dump print the same
# number as a dump with no prompt node in it, which is the one thing this cell must not do: 0 prompt nodes is a reading,
# and a file that could not be read is not a reading. The count is a dump read either way - the verdict is pal_up().
if [ -r "$OUT/04pal.xml" ]; then
  PN0=$(grep -o 'text="&gt;' "$OUT/04pal.xml" | wc -l | tr -d ' ')
else
  PN0="unread (04pal.xml is absent or unreadable)"
fi
if [ -r "$OUT/04pal.xml" ]; then
  CR0=$(grep -o 'text="[^"]*: [^"]*"' "$OUT/04pal.xml" | wc -l | tr -d ' ')
else
  CR0="unread (04pal.xml is absent or unreadable)"
fi
# A PALETTE THAT DID NOT OPEN IS ONLY A READING OF THE CHORD IF THE EDITOR HAD FOCUS WHEN THE CHORD WAS TYPED.
# CARET-READY carries that state; when it did not hold, this row says so instead of reddening the palette.
# A WELCOME PANEL STILL UP IS A PRECONDITION OF THIS ROW, NOT A READING OF THE CHORD. `dismiss_welcome 04w || true` above
# is allowed to miss - the panel may not be there, and the dismissal is best effort - but the row cannot then judge the
# chord on a screen the welcome still covers, which is a red about the palette for a reason that has nothing to do with
# it. CARET-READY cannot speak for this screen: it was established before the `fresh` at the top of this section, and a
# cold start is exactly what brings the panel back.
# FOUR STATES, AND ONLY ONE OF THEM IS "THE WELCOME PANEL IS GONE". This count is a precondition, so a dump that was never
# written used to read as "the panel is not up", the row went on, and it judged the chord on a screen it never read.
if ! count_occurrences "$OUT/04pal.xml" "Don.t show this again"; then
  WN0=0; PAL_UNREAD="$LC_WHY"
else
  WN0=$LC_N; PAL_UNREAD=""
fi
if [ -n "$PAL_UNREAD" ] || [ "$CAREREADY" != 1 ] || [ "${WN0:-0}" -ge 1 ]; then
  if [ -n "$PAL_UNREAD" ]; then
    PAL_WHY="the palette dump this row judges could not be read ($PAL_UNREAD), so a palette that did not open is not a reading of the chord"
  elif [ "${WN0:-0}" -ge 1 ]; then
    PAL_WHY="the Welcome panel was still on screen in 04pal.xml (${WN0} node(s) matching 'Don't show this again'), so the chord landed on a panel this row's own dismissal did not close and a palette that did not open says nothing about the chord"
  else
    PAL_WHY="the precondition CARET-READY names was not established ($CAREWHY), so a palette that did not open says nothing about the chord"
  fi
  resn F08-PALETTE "Ctrl+Shift+P opens palette" "$PAL_WHY; 04pal.xml carries $PN0 '> ' prompt node(s) and $CR0 'Command: Name' row(s) and frame 04-palette.png is the screen the chord landed on (artifacts 04pal.xml, 04-palette.png)"
else
  # AN UNREADABLE DUMP IS NOT A PALETTE AND NOT A FAILURE OF ONE. pal_up() answers non-zero when it cannot read the dump, and
  # `[ "$(pal_up 04pal)" -ge 1 ]` read that as "at least one prompt node" - so a dump that was never read made this row PASS
  # about a palette nobody saw. The count and the read's exit are separated here: a failed read is a NO-SIGNAL with its own
  # reason, and only a read dump can satisfy or fail the row.
  if ! PU=$(pal_up 04pal); then
    resn F08-PALETTE "Ctrl+Shift+P opens palette" "04pal.xml could not be read (pal_up exited non-zero), so whether the chord opened a palette was not measured - the screen change ${B} -> ${A} and frame 04-palette.png are what the leg has"
  else
  res_guarded F08-PALETTE "Ctrl+Shift+P opens palette" $([ "$PU" -ge 1 ] && echo 1 || echo 0) "04pal.xml holds $PN0 '> ' prompt node(s) and $CR0 'Command: Name' row(s), counted as occurrences because a uiautomator dump is one line and a line count reports 0 or 1 for any number; the verdict is whether a prompt node is there, the same pal_up() detector every other palette row in this file judges with, and the command rows are evidence only; screen ${B} -> ${A}; frame 04-palette.png"
  fi
fi
# THE COMMAND HAS TO DO SOMETHING. "see 05-palette-ran.png" was a hardcoded 1: the row typed a query, pressed Enter and
# read no result, so a palette that ran nothing passed. It now puts a line long enough to wrap into the editor first, so
# the command it runs has a visible effect: the screen has to change while the buffer stays byte-identical. Keystrokes
# that land in the document instead of the palette are the other way this row can be wrong, and the buffer catches that.
key esc; sleep 1; adb shell input tap 400 600; sleep 1; LW=$(printf 'w%.0s' $(seq 1 200))
# NO ALLOWANCE FOR F08-RUN ANY MORE, AND THIS IS A DELETION RATHER THAN A RENEWAL. The declaration was dated 2026-12-18 and
# expired, and an expired declaration reds its leg whether or not the row is exercised - which is how it redded run
# 50454143448 while the row itself PASSED. The transport under load was the reason for it, and the same run that made the
# case for deleting it also showed the transport surviving: one dropped character on the way in, then the text arrived and
# the row measured. If the injection fails again it is a reading about adb that a person looks at, not a tolerance granted
# in advance.
# THE 200-CHARACTER LINE IS THE ROW'S OWN PRECONDITION AND `adb shell input text` DROPS CHARACTERS UNDER LOAD. Three arms,
# three outcomes for this row: precondition failed at 199 of 200 (48458072681), the terminal opened after the line landed
# (48445505345's screen), precondition failed again at 199 of 200 (48465717865). The suite then measured the cause: under a
# full gate, thirteen emulators at once, this row lost 16 of 200 characters (48763204498) and pty's PTY0b lost the leading
# "e" of "echo first" in the same run (48776342904), while either fixture alone on the same build lost none (48766073459).
# So a short buffer is not by itself a statement about the editor. The typing now goes through lib/type_verified.inc.sh,
# which proves what arrived before the row judges the palette, and the verdict reads the delivery, the transport's exit
# statuses and the editor's focus together - see f08_verdict below for which combination accuses whom.
f08_verdict() { # arrived bad_injections focused -> 1 PASS, 0 FAIL (the editor dropped it), 2 NO-SIGNAL (the transport or the focus)
  # THE ROW'S ACCUSATION FOLLOWS THE EVIDENCE, NOT THE MOST COMMON CAUSE. The suite now knows that `adb shell input text`
  # loses characters under a full gate: 16 of 200 here in run 48763204498, the leading "e" of "echo first" in pty's PTY0b
  # in 48776342904, and no loss at all when either fixture ran alone on the same build. So "the buffer landed short" is
  # not by itself a statement about the editor - it is the shape of a transport that dropped characters. The three
  # readings decide it together:
  #   the text arrived               -> PASS, and the cell records which attempt delivered it;
  #   it never arrived, the editor held focus, every injection exited 0 with empty stderr -> the editor committed none of
  #     what it was given, which is the product refusing input and the FAIL this row exists for;
  #   it never arrived with an injection-side failure, or with the editor unfocused -> the row never reached its subject,
  #     so it is NO-SIGNAL naming which of the two, and the dated declaration below covers only these cases.
  if [ "$1" = 1 ]; then echo 1
  elif [ "$2" = 0 ] && [ "$3" = 1 ]; then echo 0
  else echo 2; fi; }
# THE TYPING IS ITS OWN MEASURED STEP. lib/type_verified.inc.sh types, reads the buffer back, and completes only the
# missing suffix, re-reading before it re-types so a partial delivery is not doubled. What it cannot tell - and does not
# pretend to - is which side dropped the characters, because its read-back is the same buffer; so the transport's own
# answer is kept beside it, per attempt, and f08_verdict uses the two together.
FBADINJ=0; FLOG=""; FINJ=0; FDROPS=0; FINATT=0
# PACED, COUNTED INJECTION. 200 characters in one `adb shell input text` is a burst the input system may discard under
# load, and it says so itself: on 2026-12-19 an idle emulator delivered 200 of 200 in one call with 0 "Dropped event
# because it is stale" lines, and the same call on the same build under a running gate delivered 142 of 200 with those
# lines present. So the row sends in small chunks with a settle between them (the burst is the thing that overloads the
# queue), counts every character it injected, and counts the platform's own stale-drop lines during the typing window.
# Those two numbers are what the verdict reads: delivered against injected, with the drop count in the evidence cell.
F08_CHUNK=${F08_CHUNK:-20}
F08_PACE=${F08_PACE:-0.4}
f08_send() { local s="$1" i=0 part=""
  while [ "$i" -lt "${#s}" ]; do
    part="${s:$i:$F08_CHUNK}"
    FINATT=$((FINATT+1))
    txt "$part"
    [ "$TXT_RC" != 0 ] && FBADINJ=1
    [ -n "$TXT_ERR" ] && FBADINJ=1
    FINJ=$((FINJ+${#part})); i=$((i+F08_CHUNK))
    sleep "$F08_PACE"
  done
  FERR=$(printf '%s' "$TXT_ERR" | tr '\n' ' ' | cut -c1-120)
  FLOG="$FLOG typed ${#1} in $(( (${#s} + F08_CHUNK - 1) / F08_CHUNK )) chunk(s), input text exit $TXT_RC${FERR:+ (stderr: $FERR)};"; }
TV_SEND='f08_send "$1"'
TV_READER='dump 05pre >/dev/null; editor_text 05pre | sed "s/ *|||.*//"'
TV_MAX=3
# THE DROP COUNT IS WINDOWED TO THIS TYPING. A drop line left by an earlier row is not this row's evidence, so the
# device buffer is cleared and the file read is marked immediately before the typing, and only the lines after that mark
# are counted (tmark/tlines are this script's own windowing, the same pair the ANR rows read with).
adb logcat -c 2>/dev/null; tmark
# THE BUFFER IS A PRECONDITION, NOT AN ASSUMPTION. This step did `key esc` and a tap and then assumed the editor was empty;
# on 2026-12-24 run 2097 it held 'left', four characters an earlier step in this same row had left behind, and the row read
# that as "4 of 200 delivered" - a transport signature that is really a statement about the buffer it started from. The
# reader is the row's own (TV_READER), so this costs one dump and makes every number below attributable to this row.
tv_read_into; FPRERC=$?
FBEFORE="$TV_SEEN"
if [ "$FPRERC" = 0 ] && [ -z "$FBEFORE" ]; then
tv_type "$LW"; FTVRC=$?
FB0="$TV_LAST"
FFOCUS=$(ed_focused 05pre); FRD=$?
# THE CELL SAYS WHICH ANSWER IT GOT: a focus the dump could not be read for is not an unfocused editor, and f08_verdict reads
# 2 as no reading rather than as a verdict about the app.
if [ "$FRD" = 2 ]; then FFOCUS_TXT="unread (05pre.xml is absent or unreadable)"; else FFOCUS_TXT="$FFOCUS"; fi
# THE PLATFORM'S OWN ANSWER ABOUT THE INJECTION. "Dropped event because it is stale" is InputDispatcher saying it threw the
# event away before the app ever saw it, so a typing window that carries those lines is a lossy injection and nothing the
# row reads afterwards is a statement about the editor. Counted from this run's own logcat, and from THIS row's window of
# it only: tlines starts at the mark taken just before the typing, so a drop from an earlier row cannot be attributed here.
# ZERO DROPS IS THE ASSUMPTION THIS ROW RESTS ON, SO IT HAS TO BE A READING. tlines reads a window of
# $OUT/logcat-full.txt from the mark taken before the typing, and a failed read of that file produced zero drops - which is
# exactly what a clean transport also produces, so a lossy injection could be read as the editor refusing input. The window
# is kept as a file and checked before its zero is believed; an unreadable window is NO-SIGNAL naming it, never a verdict.
tlines > "$OUT/f08-window.txt" 2>/dev/null || true
FDROPS=$(grep -c "Dropped event because it is stale" "$OUT/f08-window.txt" 2>/dev/null || echo 0)
FDSEEN=1; [ -s "$OUT/f08-window.txt" ] || FDSEEN=0
if [ "$FB0" != "$LW" ]; then
  # THE ACCUSATION FOLLOWS THE EVIDENCE. The line did not arrive; what decides who is accused is the transport's own
  # answer beside the focus reading, never the shape of the buffer alone.
  # DELIVERED AGAINST INJECTED, WITH THE DROP COUNT. A short buffer on its own cannot accuse the editor: ${#FB0} delivered
  # of $FINJ injected is a statement about the transport unless the platform dropped nothing, and the drop count says
  # which. Keyed on the drops first, so a lossy injection can never be read as the product refusing input.
  # ZERO DELIVERED IS NOT A MEASUREMENT OF THE EDITOR. A transport that put nothing at all into the buffer has told this
  # row nothing about what the editor does with input, and the row says so instead of accusing the product: NO-SIGNAL.
  if [ "$FDSEEN" = 0 ]; then
    # THE WINDOW WAS NOT READ AT ALL, so neither the drop count nor the delivered length can be attributed: the row has no
    # transport reading and no product reading, and it says which file was empty instead of guessing between them.
    resn F08-RUN "palette runs a command" "not measured: the log window this row reads the transport from (f08-window.txt, taken from logcat-full.txt after mark ${TMARK:-0}) was empty, so the drop count of $FDROPS and the ${#FB0} delivered characters are the silence of a file that was not read, not the app's behaviour"
    FV=2
  elif [ "$FDROPS" -gt 0 ] && [ "${#FB0}" -lt "$FINJ" ]; then FV=2
  elif [ "${#FB0}" = 0 ]; then FV=2
  else FV=$(f08_verdict "$([ "$FTVRC" = 0 ] && echo 1 || echo 0)" "$FBADINJ" "$FFOCUS"); fi
  if [ "$FV" = 2 ]; then
    resn F08-RUN "palette runs a command" "the 200-character line never arrived: $TV_ATTEMPT pass(es) of $TV_MAX through lib/type_verified left the buffer at ${#FB0} of 200 characters (05pre.xml), so the palette's 'wrap' was never reached and this row has no reading of it. Editor focused in 05pre.xml: $FFOCUS_TXT; the injection side was clean: $([ "$FBADINJ" = 0 ] && echo yes || echo no); delivered ${#FB0} of $FINJ injected, platform stale-drop lines $FDROPS.$FLOG $TV_WHY An injection that did not land is not a measurement of the palette."
  else
    res_guarded F08-RUN "palette runs a command" 0 "the 200-character line never arrived across $TV_ATTEMPT pass(es) of $TV_MAX with $FINATT chunk-send(s) attempted (exit $TXT_RC${FERR:+, stderr: $FERR}) while the editor held focus: it holds ${#FB0} of 200 characters (05pre.xml), so the palette's 'wrap' was never reached. Delivered ${#FB0} of $FINJ injected with $FDROPS platform stale-drop line(s). Nothing here shows the characters reaching the editor: adb reporting exit 0 with empty stderr is the transport's claim, not a delivery, so this row reports the buffer and that claim and does not name the editor as the side that lost them.$FLOG $TV_WHY"
  fi
else
  # THE PALETTE IS RAISED FROM A CLOSED STATE. F08-PALETTE judges the chord and leaves the palette it opened up, so this
  # row used to raise a palette that was already open: its field still held what the row before it had put there, 'wrap'
  # was typed onto that, and the list read back was the product's answer to a query this row never asked. Run
  # 48607479625 wrote NO-SIGNAL here on a state the fixture made rather than one the product was in. Esc up to three
  # times against this row's own dump, so the query below is the whole query in a palette this row opened.
  PCLOSE=""
  for pc in 1 2 3 4; do
    dump 05pc >/dev/null
    if ! PU=$(pal_up 05pc); then
      # THE DUMP WAS NOT WRITTEN, SO "NO PALETTE IS UP" IS NOT THIS ROW'S READING. It used to arrive as 0 and the loop went
      # on to type into a palette it had never seen and then judge the typing.
      PCLOSE="05pc.xml could not be read, so whether a palette was up before this row typed is not measured"; break
    elif [ "$PU" = 0 ]; then
      if [ "$pc" = 1 ]; then PCLOSE="no palette was up when this row raised one"; else PCLOSE="closed by $(( pc - 1 )) Esc(s) after the row before it left it open"; fi
      break
    fi
    [ "$pc" = 4 ] && { PCLOSE="still up after 3 Esc(s)"; break; }
    key esc; sleep 1
  done
  G=$(sha); cshift p; sleep 1; dump 05pal >/dev/null
  # TWO DUMPS, ONE BEFORE THE TYPING AND ONE AFTER IT. Without the first, "the palette did not filter" and "the chord opened
  # something else" are the same end state; run 48458072681's F08-RUN ended with 05post.xml carrying no CodeEditor node while
  # the frame showed "Terminal 1/1 shell (ash)" and the app logged a terminal handoff. Without the second, "the query reached
  # the field and the palette ran the wrong entry" and "the typing never reached the field" are the same end state too, and
  # they are opposite verdicts: the first is a product red in the palette's run path, the second is this fixture's.
  # Ctrl+Shift+P is bound once in the app (MainActivity.kt:2035, openPalette(PalMode.COMMANDS) with shift), the filter is a
  # subsequence match over the command name, and "wrap" matches exactly "View: Toggle Word Wrap" - so a field holding 'wrap'
  # with that row on top and the terminal opening on Enter is the product's, and an empty field is not.
  # A DUMP THAT WAS NOT WRITTEN IS NOT "THE CHORD RAISED NO PALETTE". `${PROMPT:-0}` turned an unreadable 05pal.xml into a 0,
  # so the res_guarded below reported the product for a dump it never read - the same shape as F08-PALETTE's PAL_UNREAD,
  # which is why it takes the same answer: the dump is checked once, and an unread one abstains instead of accusing.
  if [ -s "$OUT/05pal.xml" ]; then
    PROMPT=$(grep -c 'text="&gt; ' "$OUT/05pal.xml" 2>/dev/null); PROMPT=${PROMPT:-0}
    ROWS0=$(grep -c 'text="[^"]*: [^"]*"' "$OUT/05pal.xml" 2>/dev/null); ROWS0=${ROWS0:-0}
    PALQ_UNREAD=0
  else
    PROMPT=0; ROWS0=0; PALQ_UNREAD=1
  fi
  FW1=$(grep -o 'package="[^"]*"' "$OUT/05pal.xml" 2>/dev/null | sort -u | tr '\n' ' ')
  if [ "$PALQ_UNREAD" = 1 ]; then
    resn F08-RUN "palette runs a command" "05pal.xml, the dump taken after Ctrl+Shift+P and before anything was typed, could not be read, so whether the chord raised a palette is not measured and the query this row types has no field to land in"
  elif [ $(( PROMPT + ROWS0 )) = 0 ]; then
    res_guarded F08-RUN "palette runs a command" 0 "Ctrl+Shift+P raised no palette: 05pal.xml, the dump taken after the chord and before anything was typed, carries neither a '> ' prompt node nor a single 'Command: Name' row (windows in it: ${FW1:-none}), so the query and the Enter went to whatever the chord did open. This row measures the chord here, not the palette's filtering"
  else
  # THE FIELD IS THIS ROW'S BEFORE IT TYPES INTO IT. A palette that reopens holding the previous query turns 'wrap' into
  # a second word on someone else's search, and the list that comes back answers neither. Whatever the prompt holds is
  # read, cleared with as many Dels as it has characters, and read again; the cell says what it held.
  PALINH=$(pal_field 05pal); PALINH=${PALINH# }
  if [ -n "$PALINH" ]; then
    for i in $(seq 1 ${#PALINH}); do key del; done
    sleep 1; dump 05pal >/dev/null
    PCLOSE="$PCLOSE; the field opened holding '$PALINH' and was cleared, it now holds '$(pal_field 05pal | sed 's/^ //')'"
  fi
  txt "wrap"; sleep 1; dump 05palq >/dev/null
  # AND THE SAME FOR THE DUMP AFTER THE TYPING: ${QF:-0} made an unreadable 05palq.xml say "the query never reached the
  # palette's field", which is a statement about the fixture's typing for a file that was never read.
  if [ -s "$OUT/05palq.xml" ]; then QF=$(grep -c 'text="wrap"' "$OUT/05palq.xml" 2>/dev/null); QF=${QF:-0}; else QF=unread; fi
  ROWS1A=$(pal_rows 05palq); ROW1=${ROWS1A%%|*}
  if [ "$QF" = unread ]; then
    resn F08-RUN "palette runs a command" "05palq.xml, the dump taken after typing 'wrap' and before Enter, could not be read, so whether the query reached the palette's field is not measured"
  elif [ "$QF" = 0 ]; then
    resn F08-RUN "palette runs a command" "the query never reached the palette's field: 05palq.xml, the dump taken after typing 'wrap' and before Enter, carries no 'wrap' text node, so whatever Enter did next says nothing about the palette's filtering (rows in it: ${ROW1:-none})"
  elif ! printf '%s' "$ROW1" | grep -q 'Word Wrap'; then
    # A LIST THAT DOES NOT CARRY THE COMMAND IS A READING OF THE FILTER, NOT A MISSING READING. This branch wrote
    # NO-SIGNAL, and that is what kept the run at exit 2 through two runs: the row had a field it had proved held
    # exactly its own query, in a palette it had raised from a closed state, and a list that did not answer it. A second
    # dump a second later rules out a frame caught mid-render before the row calls it either way.
    sleep 1; dump 05palq2 >/dev/null
    ROWS2=$(pal_rows 05palq2)
    [ -n "$ROWS2" ] && ROWS1A="$ROWS2"; ROW1=${ROWS1A%%|*}
    if printf '%s' "$ROWS1A" | grep -q 'Word Wrap'; then
      res_guarded F08-RUN "palette runs a command" 0 "the field holds 'wrap' and 'View: Toggle Word Wrap' is in the palette's list but not on top, where '${ROW1:-no row}' is, so Enter runs that one and the wrap this row measures never happens (05palq rows '${ROWS1A:-no row nodes}', 05palq2 rows '${ROWS2:-no dump}'; $PCLOSE)"
    else
      res_guarded F08-RUN "palette runs a command" 0 "the palette was raised by this row ($PCLOSE) and its field holds 'wrap', but its list carries no 'View: Toggle Word Wrap' row: 05palq rows '${ROWS1A:-no row nodes}', 05palq2 rows '${ROWS2:-no dump}'. The subsequence filter never surfaced the command the query names, so Enter would run '${ROW1:-nothing}'"
    fi
  else
  key enter; sleep 2; shot 05-palette-ran; H=$(sha); dump 05post >/dev/null; FB1=$(editor_text 05post | sed 's/ *|||.*//')
  if [ "$FB1" != "$FB0" ]; then
    res_guarded F08-RUN "palette runs a command" 0 "the buffer changed across the palette's command ('${FB0:0:12}...' -> '${FB1:0:12}...') although 05pal.xml shows the palette up with its '> ' prompt: the typed query reached the document, so the palette was on screen but not taking the keys"
  elif [ "$G" = "$H" ]; then
    res_guarded F08-RUN "palette runs a command" 0 "the screen did not change across 'wrap' from the palette (${G} before, ${H} after) with the 200-character line intact, so the command ran nothing"
  else
    res_guarded F08-RUN "palette runs a command" 1 "palette up in 05pal.xml ($PCLOSE), the query in its field and 'View: Toggle Word Wrap' on top in 05palq.xml, screen ${G} -> ${H} across its 'wrap', the 200-character line byte-identical afterwards (it arrived on attempt $TV_ATTEMPT of $TV_MAX, delivered ${#FB0} of $FINJ injected, platform stale-drop lines $FDROPS;$FLOG)"
  fi
  fi
  fi
fi
else
  # NOTHING WAS TYPED, SO NOTHING ABOUT THE PALETTE WAS MEASURED. The buffer this row starts from is a precondition and the
  # row refuses on it rather than reading a buffer that carries another step's text as if it were this row's delivery.
  resn F08-RUN "palette runs a command" "the editor held text before this row typed anything: ${#FBEFORE} character(s), '${FBEFORE:0:40}' (05pre.xml, reader exit $FPRERC${TV_READ_WHY:+; $TV_READ_WHY}), so a buffer read afterwards could not say what this row's typing delivered. Nothing was injected ($FINJ of ${#LW} characters sent) and the palette was never reached."
fi

res_guarded F08-RUN-CTL "the F08-RUN verdict accuses the editor only when the transport was clean and the editor had focus, and names the transport or the focus otherwise" "$([ "$(f08_verdict 1 0 1)" = 1 ] && [ "$(f08_verdict 1 1 0)" = 1 ] && [ "$(f08_verdict 0 0 1)" = 0 ] && [ "$(f08_verdict 0 1 1)" = 2 ] && [ "$(f08_verdict 0 0 0)" = 2 ] && [ "$(f08_verdict 0 1 0)" = 2 ] && echo 1 || echo 0)" "arrived with clean injections and focus -> 1; arrived with a failed injection and no focus -> 1 (arrival is arrival); never arrived with clean injections and focus -> 0 (the editor dropped it, the FAIL this row exists for); never arrived with a failed injection -> 2 (the transport, not the editor); never arrived with clean injections and no focus -> 2; never arrived with both -> 2"

# --------------------------------------------------------------------------------------------------------
# F04-GOTO: Ctrl+G jumps to line 2  (run_f01_f22.sh 664-726)
# --------------------------------------------------------------------------------------------------------
# F04: find and go-to
# THE ROW OPENS ITS OWN DOCUMENT BEFORE IT TYPES. On the pre-fix branch a cleared start leaves a doc-less editor that
# still draws the previous text, so the words the precondition below looks for were in the dump while no document
# existed: run 48393124246 read tabs=[] editor_lines=3 alpha=2 before the jump, judged Ctrl+G on it and reported FAIL
# for a state in which there was nothing to jump inside. A row that cannot measure because its own fixture left the
# editor empty is measuring the fixture, not the product, so the tab is opened here - Ctrl+N, the same setup
# F04-REPLACE-ALL passes on - and the empty-tab branch below stays as the guard for a Ctrl+N that did not take.
# THE BUFFER IS EMPTIED BEFORE THE ROW TYPES INTO IT. The app restores the last document across a force-stop, so a
# fresh() start after earlier rows comes up holding their text, and this row's own precondition counts the words
# 'alpha' and 'beta' - words a restored buffer can already contain, which would let the row judge a jump into text it
# did not type. Ctrl+A then delete makes the buffer empty; the read after it is what the precondition below counts.
# THE TAB IS ESTABLISHED BEFORE THE ROW TYPES, AND ONE Ctrl+N IS NOT ENOUGH ON THIS IMAGE. Run 48713806938 read
# tabs=[] here with editor_lines=3, alpha=2 and 'Ln 3, Col 6' - the row's own three typed lines, in a view with no tab
# strip entry - and the guard below then refused to judge Ctrl+G on it. So the tab is asked for up to three times and the
# answer is recorded, rather than one attempt being assumed to have taken.
fresh; ctrl n; sleep 1
F4TABSET="no tab after 0 Ctrl+N attempt(s)"
for _tn in 1 2 3; do
  adb shell input tap 400 600; sleep 1
  dump s06tab >/dev/null
  # THE SAME RULE AS THE PALETTE DUMP: a tab strip that could not be read is not a strip with no tab in it. The read
  # keeps its status instead of defaulting to 0, and the attempt records which of the two it saw.
  _strip=$(grep -c 'untitled\|Untitled' "$OUT/s06tab.xml" 2>/dev/null); _strip_rc=$?
  if [ "$_strip_rc" -gt 1 ] || [ ! -r "$OUT/s06tab.xml" ]; then _strip="unread"; fi
  if [ "$_strip" = unread ]; then F4TABSET="s06tab.xml could not be read on Ctrl+N attempt $_tn, so the strip was not counted"; break; fi
  if [ "$_strip" -ge 1 ]; then F4TABSET="tab present after Ctrl+N attempt $_tn"; break; fi
  F4TABSET="no tab after $_tn Ctrl+N attempt(s)"
  ctrl n; sleep 1
done
sleep 1; ctrl a; adb shell input keyevent 67; sleep 1
texts s06pre0 >/dev/null; BG0=$(editor_text s06pre0)
txt "alpha"; key enter; txt "beta"; key enter; txt "alpha"; sleep 1
# THE ROW PROVES THE BUFFER IS THERE BEFORE IT JUDGES A JUMP INTO IT. On ebbd068 (run 48139789303) this row read
# "Ln 1, Col 1" - the state of an untouched empty buffer, where a go-to-line has nothing to jump to - and reported
# FAIL, a verdict about its own setup rather than about the product. The two typed words are the precondition, and the
# tap gets a second to take focus before the first keystroke, which the cold-start path needs.
# THE PRECONDITION COUNTS WORDS, NOT NODES. The editor puts a multi-line buffer in ONE node whose text carries the line
# breaks as &#10; (s83: text="puts 1&#10;"), so grep -c over the node list read 1 for a buffer holding both words and
# run 48261630647 reported "1 of 2 words" on a setup that may have landed whole. Each word is looked for on its own.
TYTXT=$(texts s06pre); TY=0; for w in alpha beta; do printf '%s\n' "$TYTXT" | grep -q "$w" && TY=$((TY+1)); done
if [ -n "$BG0" ]; then
  resn F04-GOTO "Ctrl+G jumps to line 2" "the buffer would not clear before this row typed into it ('${BG0}' is still there after Ctrl+A and delete, s06pre0.xml), so a jump into line 2 would be a jump into text this row did not type (artifact s06pre0.xml)"
elif [ "${TY:-0}" -lt 2 ]; then
  resn F04-GOTO "Ctrl+G jumps to line 2" "the typed lines are not in the buffer ($TY of 2 words in s06pre), so there was nothing to jump to; the keystrokes did not reach the editor"
else
  # NOT A RULING ON WHY. 06-find.png of run 48276783549 shows the find bar reading "lpha" with "no matches" over an editor
  # whose gutter is "1" only, while s06pre held alpha/beta/alpha at Ln 3, Col 6 and the status after Ctrl+G read Ln 1,
  # Col 1. Four things fit (the text vanished, the editor stopped drawing, the first character was eaten, a different
  # empty tab is in front), so each step is dumped AND photographed - after Ctrl+F (before typing), after the query, after
  # Esc - and every dump states the tab strip, the editor's line count (the gutter's count, from the line breaks in the
  # editor node) and the status line. A snapshot whose tab strip differs from s06pre's is a different tab and the row
  # is NO-SIGNAL; the same strip with fewer lines is the text vanishing; neither is a verdict about Ctrl+G.
  f4snap() { python3 - "$OUT/$1.xml" <<'PYX'
import re,sys,html
x=open(sys.argv[1],errors='ignore').read(); tabs=[]; lines=0; alpha=x.count('alpha'); st=''
for m in re.finditer(r'<node\b[^>]*>',x):
    t=m.group(0); tx=re.search(r'\btext="([^"]*)"',t); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not tx or not b: continue
    v=html.unescape(tx.group(1))
    if int(b.group(2))<250 and re.search(r'\.[A-Za-z0-9]+$|untitled|Untitled',v): tabs.append(v)
    lines=max(lines,tx.group(1).count('&#10;')+(1 if v.strip() else 0)) if ('&#10;' in tx.group(1) or 'alpha' in v or 'beta' in v) else lines
    mm=re.search(r'Ln \d+, Col \d+',v)
    if mm and not st: st=mm.group(0)
print('tabs=['+'|'.join(tabs)+'] editor_lines=%d alpha=%d status=%s'%(lines,alpha,st or 'none'))
PYX
  }
  F4P=$(f4snap s06pre)
  ctrl f; sleep 1; shot 06a-after-ctrlf; texts s06a >/dev/null; F4A=$(f4snap s06a)
  txt "alpha"; sleep 1; shot 06-find; texts s06b >/dev/null; F4B=$(f4snap s06b)
  key esc; sleep 1; shot 06c-after-esc; texts s06c >/dev/null; F4C=$(f4snap s06c)
  # THE STATUS IS READ AFTER THE JUMP HAD TIME TO HAPPEN. It was read straight after Enter, so "Ln 1, Col 1" could be a
  # read taken before the jump; the second here is the same settle every other row gives its keystroke.
  ctrl g; txt "2"; key enter; sleep 2; S=$(status s07)
  F4TABS() { printf '%s' "$1" | sed -n 's/^\(tabs=\[[^]]*\]\).*/\1/p'; }
  F4DIFF=""; for sn in "$F4A" "$F4B" "$F4C"; do [ "$(F4TABS "$sn")" != "$(F4TABS "$F4P")" ] && F4DIFF=1; done
  F4EV="$S (buffer words $TY); before: $F4P; after Ctrl+F: $F4A; after the query: $F4B; after Esc: $F4C (s06pre.xml s06a.xml s06b.xml s06c.xml 06a-after-ctrlf.png 06-find.png 06c-after-esc.png)"
  F4PTABS=$(F4TABS "$F4P")
  # NO TAB, NO DOCUMENT, NO VERDICT - AND NOW THE ONLY WAY TO GET HERE IS A Ctrl+N THAT DID NOT TAKE. This row opens its
  # own document (the Ctrl+N above), so an empty strip below is the editor refusing to make one, not the fixture starting
  # without one: the twin F04-GOTO-TAB, which opened a tab with Ctrl+N and passed in the same runs, is the evidence that
  # the feature works and the state was the problem.
  # AN EMPTY STRIP IS A READING OF THE STRIP, NOT OF THE DOCUMENT. This branch used to refuse the row on tabs=[] alone.
  # Run 48713806938 is what that cost: the strip was empty and the buffer held the row's own three typed lines at
  # 'Ln 3, Col 6', and the row refused to judge a Ctrl+G it had set up itself - while its sibling F04-GOTO-TAB read
  # tabs=[] in the same run and got a real jump, Ln 5, Col 6 -> Ln 2, Col 1. The words are the document here: the row
  # cleared the buffer before typing (BG0 empty above) and then counted its own two 'alpha's, so what is in s06pre is
  # this row's typing and not a leftover. The strip goes into the evidence instead of deciding the verdict.
  if [ -n "$F4DIFF" ]; then
    resn F04-GOTO "Ctrl+G jumps to line 2" "a different tab was in front after Ctrl+F, the query or Esc than in s06pre (tab strips differ), so the jump was not tried on the buffer the row typed into: $F4EV"
  else
    ok=0; echo "$S" | grep -q "Ln 2" && ok=1; res_guarded F04-GOTO "Ctrl+G jumps to line 2" $ok "$F4EV; strip: $F4TABSET"
  fi
fi

# --------------------------------------------------------------------------------------------------------
# --------------------------------------------------------------------------------------------------------
# F04-GOTO-TAB: the doc-less go-to, and its control  (run_f01_f22.sh 776-788)
# --------------------------------------------------------------------------------------------------------
fresh; adb shell input tap 400 600; sleep 2; txt "alpha"; key enter; txt "beta"; key enter; txt "alpha"; sleep 1
texts s06tpre >/dev/null; TW=0; for w in alpha beta; do grep -q "$w" "$OUT/s06tpre.xml" && TW=$((TW+1)); done
TPRE=$(status s06tpre); TSPRE=$(f4tabs s06tpre)
if [ "$TW" -lt 2 ]; then
  resn F04-GOTO-TAB "Ctrl+G with no document open must not lose the text the row typed, and must not open one" "the typed lines are not in the buffer ($TW of 2 words in s06tpre, status '${TPRE:-none}'), so this row has no text whose survival it could judge"
else
  ctrl f; sleep 1; texts s06tfind >/dev/null
  # THE BAR COUNT IS THE ONE FIELD THAT TELLS "the chord fired" FROM "it did not", so it cannot answer 0 for a file that was
  # never read: `|| TFB=0` did exactly that and the row then said "Ctrl+F raised no find bar", a reading about the app for a
  # dump nobody opened. unread is a third value, and the branch below abstains on it instead of reading it as zero.
  # THE FILE IS CHECKED FIRST, SO THE COUNT NEEDS NO 2>/dev/null AND NO DEFAULT: grep -c prints 0 and exits 1 when nothing
  # matches, which is the answer this row wants, and an unreadable file never reaches it.
  if [ -s "$OUT/s06tfind.xml" ]; then TFB=$(grep -c 'Enter next' "$OUT/s06tfind.xml"); else TFB=unread; fi
  txt "alpha"; sleep 1; key esc; sleep 1
  ctrl g; txt "2"; key enter; sleep 2; shot 06t-goto-tab; texts s06t >/dev/null
  TPOST=$(status s06t); TSPOST=$(f4tabs s06t)
  TA=0; for w in alpha beta; do grep -q "$w" "$OUT/s06t.xml" && TA=$((TA+1)); done
  F4V=$(f4nodoc_ok "$TW" "$TA" "$TSPRE" "$TSPOST" "$TFB")
  # THE FIELD THAT WOULD DIFFER, NAMED AS SUCH. The strip and the words read the same in a world where Ctrl+F never fired,
  # so the cell says which field moves between the two worlds and that it is the only one - otherwise a reader has to work
  # out for himself whether this cell could have been written by a build that did nothing.
  F4BAR="find bar on screen after Ctrl+F: 'Enter next' nodes $TFB in s06tfind.xml - the field that would differ if the chord had not fired, and the only one in this cell that does"
  if [ "$TFB" = unread ]; then
    resn F04-GOTO-TAB "Ctrl+G with no document open must not lose the text the row typed, and must not open one" "s06tfind.xml, the dump taken after Ctrl+F, could not be read, so whether the find bar was on screen is not measured and nothing after the chord is a reading of it (words before $TW of 2, status before '${TPRE:-none}')"
  elif [ "$F4V" = 2 ] && [ "${TFB:-0}" -lt 1 ]; then
    resn F04-GOTO-TAB "Ctrl+G with no document open must not lose the text the row typed, and must not open one" "Ctrl+F raised no find bar: $TFB nodes carrying the bar's own 'Enter next' hint in s06tfind.xml, taken after the chord, so the query and the Ctrl+G that follow went to a state this row cannot name and nothing here is a reading of the chord (words before $TW of 2, status before '${TPRE:-none}')"
  elif [ "$F4V" = 2 ]; then
    resn F04-GOTO-TAB "Ctrl+G with no document open must not lose the text the row typed, and must not open one" "the typed lines are not in the buffer ($TW of 2 words in s06tpre, status '${TPRE:-none}'), so this row has no text whose survival it could judge ($F4BAR)"
  else
    res_guarded F04-GOTO-TAB "Ctrl+G with no document open must not lose the text the row typed, and must not open one" "$F4V" "words in the buffer before: $TW of 2, after Ctrl+F, the query, Esc and Ctrl+G 2: $TA of 2; tab strip before '$TSPRE', after '$TSPOST'; status before '${TPRE:-none}', after '${TPOST:-none}'; $F4BAR (s06tpre.xml s06tfind.xml s06t.xml 06t-goto-tab.png)"
  fi
fi
res_guarded F04-GOTO-TAB-CTL "the F04-GOTO-TAB verdict refuses a chord that ate a word and one that opened a tab, passes text that survived with the strip unchanged, and refuses a world where the chord never raised the bar" $([ "$(f4nodoc_ok 2 2 'tabs=[]' 'tabs=[]' 1)" = 1 ] && [ "$(f4nodoc_ok 2 1 'tabs=[]' 'tabs=[]' 1)" = 0 ] && [ "$(f4nodoc_ok 2 0 'tabs=[]' 'tabs=[]' 1)" = 0 ] && [ "$(f4nodoc_ok 2 2 'tabs=[]' 'tabs=[untitled.txt]' 1)" = 0 ] && [ "$(f4nodoc_ok 1 1 'tabs=[]' 'tabs=[]' 1)" = 2 ] && [ "$(f4nodoc_ok 0 0 'tabs=[]' 'tabs=[]' 1)" = 2 ] && [ "$(f4nodoc_ok 2 2 'tabs=[]' 'tabs=[]' 0)" = 2 ] && [ "$(f4nodoc_ok 2 1 'tabs=[]' 'tabs=[]' 0)" = 2 ] && echo 1 || echo 0) "survived with the strip unchanged and the bar on screen -> 1; one word lost -> 0; both lost -> 0; the chord opened a tab -> 0; one word typed -> 2; nothing typed -> 2; the same two worlds that would pass, with no bar on screen -> 2 and 2 (the chord never fired, so there is nothing to judge)"

# --------------------------------------------------------------------------------------------------------
# the split fixture and the eight rows it feeds, the per-pane caret among them  (run_f01_f22.sh 1027-1245)
# --------------------------------------------------------------------------------------------------------
T0=$(ms); fresh clear; TFRESH=$(since "$T0"); TFRESH_MS=$(( $(ms) - T0 )); fresh_split_check "$TFRESH_MS"
WD6=0; dismiss_welcome s19w || WD6=1; TOVL=$(since "$T0")
adb shell input tap 400 600
# THE RESET IS A PRECONDITION THE ROW CAN CHECK, AND UNTIL THIS IT DID NOT. edready types a probe character, waits for
# the caret to reach Col 2 and then resets the document with Ctrl+A and delete. Nothing read the document between that
# reset and `txt "left"`, so the row could not say the typing had started from an empty buffer - and its red at the end
# of this block asserted exactly that ("was reset to empty, and then kept ...: the product lost the rest"). A reset that
# left the probe character behind makes the buffer 'aleft', which r06_typed_ok reads as a short buffer and reds against
# the PRODUCT. That is the distinction the probe exists to make, open in the one branch that fires on a short buffer.
# The guard reads the document itself, so "empty" is a reading rather than an assumption; a dump with no editor node in
# it returns 2, because an unread screen is not an empty document.
r06_reset_ok() { # $1 = editor nodes in the dump after the reset, $2 = the document text read from it
  # 1 = the reset left an empty document; 0 = it left text behind; 2 = no editor node, so nothing was read
  [ "${1:-0}" -ge 1 ] || { echo 2; return; }
  [ -z "${2:-}" ] && echo 1 || echo 0
}

# THE WORD IS NOT TYPED INTO AN EDITOR THAT HAS NOT ACCEPTED ANYTHING YET. Run 48569875649 read 'ft' where this row typed
# 'left': two characters went nowhere after the cold start, and the row could not say whether the product dropped them or
# the fixture typed before the editor was listening.
RDY=0; T1=$(ms); edready && RDY=1; TREADY=$(since "$T0")   # sets READY_ATTEMPTS: how many probe characters the editor took
                         # measured from T0 like every other number in this chain: it used to be from T1, which is why
                         # the printed parts did not add up to the total (19s.5 + 5s.1 against 28s.0 in 48914267329)
PROBES=$READY_ATTEMPTS   # read once here, and written with no default on purpose: doc_rows_check reads a dollar-brace
                         # NAME with a -0 default within 25 lines above a row as that row's GUARD, so a default written
                         # here made R05-SECOND, R05-SWITCH, R05-COPYMODE and R05-CLOSE list READY_ATTEMPTS as the guard
                         # they hang on when they never read it
# THE DOCUMENT IS READ HERE, AFTER THE RESET AND BEFORE THE WORD, which is the only point at which "the typing started
# from an empty document" is a fact this row has measured. s19z is its own dump so the buffer it reads is not s19pre's.
texts s19z >/dev/null; BG=$(buf s19z); EDZ=$(pane_count s19z); TRESET=$(since "$T0")
# THE RESET AND ITS TWO DUMPS ARE A STEP, NOT A GAP BETWEEN STEPS. In 48914267329 they were the 3s.4 that no printed
# number owned: between the editor taking a character and the word being typed, this line dumps the screen and reads the
# buffer, and nothing named it. An untimed segment is where the next 17 minutes hides.
RV=$(r06_reset_ok "$EDZ" "$BG")
txt "left"; sleep 1
TCOST="cold start ${TFRESH:-?} to the app up, ${TOVL:-?} to the Welcome panel gone, ${TREADY:-?} to the editor taking a character ($PROBES probe(s)), ${TRESET:-?} to the reset and its two dumps, $(since "$T0") to the word typed; ${FRESH_SPLIT:-the cold start was not split}"
texts s19pre >/dev/null; BUF=$(buf s19pre)
ctrl bsl; sleep 2; adb shell input tap 400 300; sleep 1; txt "x"; shot 19-split; txt "x"; sleep 1; dump s19 >/dev/null
MIR=$(grep -o 'leftxx' $OUT/s19.xml | wc -l); SL=$(status s19)
TV=$(r06_typed_ok "$RDY" "$BUF" "left")
if [ -n "${FRESH_SPLIT_WHY:-}" ]; then
  # THE PARTS MUST ADD UP TO THE NUMBER PRINTED BESIDE THEM, AND A SPLIT THAT DOES NOT IS AN INSTRUMENT DEFECT, NOT A
  # PRODUCT VERDICT - so it is NO-SIGNAL naming the step and the difference, never FAIL.
  resn R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" "the cold start's parts do not compose into the number this row prints beside them (${FRESH_SPLIT_WHY} is the step to blame; ${FRESH_SPLIT}), so this row's own timing is an instrument defect and it has no reading of the split; $TCOST"
elif [ "$WD6" = 1 ]; then
  resn R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" "the Welcome screen could not be dismissed (s19w.xml), so the typing that came before the split never had an editor to reach ($TCOST)"
elif [ "$RV" = 2 ]; then
  resn R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" "the document could not be read after the reset (s19z.xml carries ${EDZ:-0} editor node(s)), so this row cannot say the typing started from an empty document and nothing below it is a reading of the split (artifact s19z.xml; $TCOST)"
elif [ "$RV" = 0 ] && [ "$BG" = "a" ]; then
  resn R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" "the probe character is still in the buffer after the reset ('${BG}', s19z.xml), so Ctrl+A and delete did not clear the document and the four characters typed next land in a buffer this row did not measure from empty. This is 48569875649's shape - a caret that moves while the document is not what the row thinks - and it is a fact about the reset, not about the split (artifact s19z.xml; $TCOST)"
elif [ "$RV" = 0 ]; then
  resn R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" "the reset left '${BG}' in the buffer (s19z.xml), so the typing that follows did not start from an empty document and a short buffer at the end of this block would be the reset's, not the product's (artifact s19z.xml; $TCOST)"
elif [ "$TV" = 2 ]; then
  resn R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" "the editor never took a probe character after the cold start (${READY_ATTEMPTS:-12} attempts, edr.xml s19pre.xml), so the buffer read '${BUF:-empty}' of the four characters typed is the fixture typing before the editor accepted input, not the product dropping them; $TCOST"
elif [ "$TV" = 0 ]; then
  res_guarded R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" 0 "the editor took a probe character after ${READY_ATTEMPTS:-1} attempt(s) and was reset to an empty document (s19z.xml read '${BG:-empty}' before the typing), and then kept '${BUF:-nothing}' of the four characters typed after it ('left'): the product lost the rest (s19pre.xml, the first CodeEditor node with ' ||| ' stripped); $TCOST"
else
  res_guarded R06-SPLIT-MIRROR "split opens, typing in left pane shows in both (same doc)" $(r06_mirror_ok "$MIR") "status $SL; 'leftxx' occurrences in the split dump: $MIR (the buffer held exactly 'left' before the split, s19pre.xml; the editor accepted its first character after ${READY_ATTEMPTS:-1} attempt(s); $TCOST)"
fi
res_guarded R06-SPLIT-MIRROR-CTL "the R06-SPLIT-MIRROR verdict refuses a dump that shows the word in one pane only, and passes one that shows it in both" $([ "$(r06_mirror_ok 0)" = 0 ] && [ "$(r06_mirror_ok '')" = 0 ] && [ "$(r06_mirror_ok 1)" = 0 ] && [ "$(r06_mirror_ok 2)" = 1 ] && echo 1 || echo 0) "0 occurrences -> 0, none -> 0, one pane (1 occurrence) -> 0, both panes (2) -> 1"
res_guarded R06-RESET-CTL "the R06-SPLIT-MIRROR reset guard passes an empty document after the reset, names a reset that left text, and never reads an unreadable dump as an empty document" $([ "$(r06_reset_ok 1 '')" = 1 ] && [ "$(r06_reset_ok 1 'a')" = 0 ] && [ "$(r06_reset_ok 1 'aleft')" = 0 ] && [ "$(r06_reset_ok 0 '')" = 2 ] && [ "$(r06_reset_ok 0 'a')" = 2 ] && echo 1 || echo 0) "empty document with an editor node -> 1; the probe character left behind -> 0; other text left behind -> 0; no editor node with an empty read -> 2 (an unread screen is not an empty document); no editor node with text -> 2"
res_guarded R06-TYPED-CTL "the R06-SPLIT-MIRROR typing verdict refuses to blame the product when the probe never landed, and reds a word that lost characters after it did" $([ "$(r06_typed_ok 1 'left' 'left')" = 1 ] && [ "$(r06_typed_ok 1 'ft' 'left')" = 0 ] && [ "$(r06_typed_ok 1 'lef' 'left')" = 0 ] && [ "$(r06_typed_ok 0 'ft' 'left')" = 2 ] && [ "$(r06_typed_ok 0 '' 'left')" = 2 ] && [ "$(r06_typed_ok 1 '' 'left')" = 2 ] && echo 1 || echo 0) "probe landed and the word is whole -> 1; probe landed and two characters were lost -> 0; one character short -> 0; probe never landed -> 2 (the fixture, not the product); an empty buffer with no probe -> 2; an empty buffer after a probe -> 2 (the dump, not the typing)"
ctrl 2; sleep 1; SR=$(status s20); adb shell input tap 400 1200; sleep 1
# THE RIGHT PANE'S CARET IS MOVED OFF THE LEFT'S BEFORE ANYTHING IS JUDGED, and the row proves it arrived. One character
# typed at the right pane's caret and one typed after Ctrl+1 are the same character if two views share a caret, and two
# characters in two places if they do not - but only if the carets were apart to begin with. So the right pane's caret
# goes to the start of its line first, and the buffer has to begin with this pane's character before the second one is
# typed. Without that the row would call a Home key that did nothing a shared caret.
adb shell input keyevent 122; sleep 1; dump s20pre >/dev/null; PREY=$(buf s20pre)
txt "y"; sleep 1; dump s21 >/dev/null; S2=$(status s21); BUFY=$(buf s21); shot 20-right
ctrl 1; sleep 1; dump s22l >/dev/null; S3=$(status s22l)
# THE WINDOW THE CARET ROW READS OPENS HERE, BEFORE THE TYPING, NOT AT THE READ. R06-CARET-PANES judges a line the app
# writes 400 ms after a caret settles, so a plain "last caret line in the log" can be one written before this row's own
# action - from the split toggle, from Ctrl+1, from anything earlier in the block - and a stale line that happens to carry
# two different columns would be a false green on exactly the defect the row exists to prove gone. tmark records the line
# count now, and the row reads only lines after it.
tmark; txt "z"; sleep 1; dump s22z >/dev/null; S4=$(status s22z); BUFZ=$(buf s22z); shot 22-left-back
# THE COMPARISON IS THE ROW'S OWN WORK. It used to hand the three status strings to a reader with "if equal numbers the
# cursor may be SHARED", and a row that asks a human to do the comparison cannot go red. The panes are two editor views
# (MainActivity.kt:189 picks the focused one, 1482-1483 keep the status of the focused view), so the left pane's cursor is
# where it was before the split, and a shared cursor would leave it reading the right pane's moved column.
# WHICH CARET TOOK THE SECOND CHARACTER IS THE WHOLE ROW. It read only the status line, and merge solo 48476017168 shows
# why that cannot decide: the left status after Ctrl+1 read the right pane's column, which is one caret for two views OR a
# status line that does not refresh when focus moves back, and the row has no reading that tells those apart. The buffer
# does. 'yz' means the second character landed on the first, so one caret took both; 'xxz' means it landed where the left
# pane's caret was, so each pane kept its own. The status readings stay in the evidence as corroboration only.
CV=$(r06_cursor_ok "$BUFY" "$BUFZ")
if [ "$CV" = 2 ]; then
  resn R06-CURSOR "Ctrl+2 puts the cursor in the right pane and Ctrl+1 puts it back: a character typed at each pane's caret lands at its own caret, not both at one" "these buffers do not separate the carets (the right pane typed into '${BUFY:-nothing}', the left pane after Ctrl+1 into '${BUFZ:-nothing}'; the right pane's character has to begin the buffer, which is what proves the two carets were apart; status left before the split '$SL', right after Ctrl+2 '$SR', right after its typing '$S2', left after Ctrl+1 '$S3', after the left typing '$S4') (readings from s21.xml, s22l.xml and s22z.xml)"
elif [ "$CV" = 0 ]; then
  # WHAT THIS PROVES, AND WHAT IT CANNOT. The buffer says the character typed after Ctrl+1 landed immediately after the one
  # the right pane typed, so the caret did not move to a different position in the document. It does not say why: one caret
  # shared by two views and a Ctrl+1 that never returned focus to the left pane both produce this buffer, because both panes
  # mirror one document. The cell names both instead of picking one. Telling them apart needs the focused editor node read
  # out of a dump, which this row does not take yet.
  res_guarded R06-CURSOR "Ctrl+2 puts the cursor in the right pane and Ctrl+1 puts it back: a character typed at each pane's caret lands at its own caret, not both at one" 0 "the character typed after Ctrl+1 landed immediately after the one the right pane typed: buffer '${BUFY}' -> '${BUFZ}', so Ctrl+1 did not move the caret to a different position in the document. This row cannot say which of the two it is - one caret shared by both views, or a Ctrl+1 that never returned focus to the left pane - because both panes mirror one document and either produces this buffer (status right '$S2', left after Ctrl+1 '$S3', after the left typing '$S4') (readings from s21.xml, s22l.xml and s22z.xml)"
else
  res_guarded R06-CURSOR "Ctrl+2 puts the cursor in the right pane and Ctrl+1 puts it back: a character typed at each pane's caret lands at its own caret, not both at one" 1 "buffer '${BUFY}' -> '${BUFZ}': the right pane's character at the start of the line, the character typed after Ctrl+1 at the left pane's own caret (status right '$S2', left after Ctrl+1 '$S3', after the left typing '$S4') (readings from s21.xml, s22l.xml and s22z.xml)"
fi
res_guarded R06-CURSOR-CTL "the R06-CURSOR verdict refuses a second character that landed on the first and passes two separate carets" $([ "$(r06_cursor_ok 'yleftxx' 'yzleftxx')" = 0 ] && [ "$(r06_cursor_ok 'yleftxx' 'yleftxxz')" = 1 ] && [ "$(r06_cursor_ok 'yleftxx' 'yleftxx')" = 2 ] && [ "$(r06_cursor_ok '' 'yleftxxz')" = 2 ] && [ "$(r06_cursor_ok 'leftxxy' 'yleftxxz')" = 2 ] && echo 1 || echo 0) "shared caret -> 0, two carets -> 1, no second character -> 2, empty buffer -> 2, right character not at the line start -> 2"

# THE PER-PANE CARET READ IS ITS OWN ROW, BECAUSE THE BUFFER CANNOT NAME THE PANE. R06-CURSOR above can say one caret took
# both characters ('yz') and still not say whose, and a Ctrl+1 that never returned focus leaves the same buffer. The app
# writes both panes' carets from its own numbers - MainActivity.kt caretRead(), tag KeyPort, "caret pane=L ln=<line>
# col=<col> sel=<a>-<b> | pane=R ln=<line> col=<col> sel=<a>-<b>", posted 400 ms after the caret settles and only while a
# split is up - and this row reads that line and nothing else. The columns it expects come from what this row measured:
# the left caret is at the end of the buffer once 'z' is typed there, and the right pane typed exactly one character at the
# start of its line. A shared cursor reports one column twice, which is the shape this row exists to catch.
r06_caret_cols() { # $1 = the log line, $2 = L or R -> that pane's column, or nothing when the line does not carry it
  printf '%s' "${1:-}" | grep -o "pane=$2 ln=[0-9]* col=[0-9]*" | sed 's/.*col=//'
}
r06_caret_ok() { # $1 = the caret line, $2 = the left column the settle should report, $3 = the right pane's column
  # 1 = each pane reports the column its own typing put it at; 0 = it does not, and two equal columns mean one caret for
  # both views; 2 = this line cannot carry the claim at all
  RCCL=$(r06_caret_cols "${1:-}" L); RCCR=$(r06_caret_cols "${1:-}" R)
  [ -n "$RCCL" ] && [ -n "$RCCR" ] || { echo 2; return; }
  [ "$RCCL" = "${2:-}" ] && [ "$RCCR" = "${3:-}" ] && echo 1 || echo 0
}
if [ -z "$BUFZ" ]; then
  resn R06-CARET-PANES "the app's per-pane caret read reports each pane's own caret while split, not one caret for both views" "the buffer after the left typing read empty (s22z.xml), so the column this row expects the left pane to report cannot be derived from what the row measured, and the caret line in logcat cannot be judged against nothing"
else
  WANTCARETL=$(( ${#BUFZ} + 1 )); WANTCARETR=2
  CARELN=""
  # ONLY A LINE WRITTEN AFTER tmark CAN BE ABOUT THIS ROW'S TYPING. caretwin reads the log from the mark onwards, so a
  # leftover line from the split toggle or from Ctrl+1 is not a candidate at all; if one of those landed inside the window
  # it is skipped by the two breaks below (its left column is the pre-typing one and its two columns are not equal), and
  # the loop keeps waiting for the settle the typing caused.
  for _ci in 1 2 3 4 5 6 7 8 9 10 11 12; do
    CARELN=$(tlines | grep -E 'KeyPort.*caret pane=L' | tail -1)
    RCCL=$(r06_caret_cols "$CARELN" L); RCCR=$(r06_caret_cols "$CARELN" R)
    [ "$RCCL" = "$WANTCARETL" ] && break                   # the settle this row asked for
    [ -n "$RCCL" ] && [ "$RCCL" = "$RCCR" ] && break        # one caret for both views: no later settle changes that
    sleep 0.5
  done
  CPV=$(r06_caret_ok "$CARELN" "$WANTCARETL" "$WANTCARETR")
  # NO DEFAULTS IN THIS ROW'S EVIDENCE. Both counts are assigned here, so a zero default on either bought nothing and cost the
  # record: doc_rows_check read the default as this row's GUARD, and R06-CARET-PANES, its asserting legs and its control
  # listed CAREN - a count of log lines taken for display - as the condition they hang on. The row hangs on the caret
  # line; CAREN is what it says about the window.
  # THE COMMENT ABOVE SAYS NO DEFAULTS IN THIS ROW'S EVIDENCE, AND `|| CAREN=0` WAS ONE: an unreadable logcat-full.txt printed
  # "0 in the file", which is the same number a log with no caret line prints. unread is its own answer and the cells below
  # carry it as written.
  if [ -s "$OUT/logcat-full.txt" ]; then CAREN=$(grep -c 'caret pane=' "$OUT/logcat-full.txt"); else CAREN="unread (logcat-full.txt is absent or unreadable)"; fi
  CAREW=$(tlines | grep -c 'caret pane=')
  if [ "$CPV" = 2 ]; then
    resn R06-CARET-PANES "the app's per-pane caret read reports each pane's own caret while split, not one caret for both views" "no caret line after the left typing: the window opened at logcat-full.txt line ${TMARK:-?} and holds ${CAREW} caret line(s), while the file holds ${CAREN} in all, so the read is not a line this row can judge. caretRead() writes both panes in one Log.i call, so a line carries both or the read did not run; the split was up (R06-SPLIT-MIRROR counted the text twice in s19.xml) and the typing moved the caret, so this is the app's read not reporting that settle rather than a line split across two writes"
  elif [ "$CPV" = 0 ]; then
    res_guarded R06-CARET-PANES "the app's per-pane caret read reports each pane's own caret while split, not one caret for both views" 0 "the app's own read says pane=L col ${RCCL:-none} and pane=R col ${RCCR:-none}, against the columns this row's own measurements put them at: L $WANTCARETL (the end of '${BUFZ}') and R $WANTCARETR (the single character the right pane typed at the start of its line). $( [ "${RCCL:-x}" = "${RCCR:-y}" ] && echo "The two panes report the same column, which is one caret shared by both views." || echo "The two panes report different columns, but not the ones their own typing put them at." ) The line was '${CARELN}' (${CAREW} caret line(s) after the typing, ${CAREN} in the file); status right '$S2', left after Ctrl+1 '$S3', after the left typing '$S4' (the caret line is in logcat-full.txt, the buffer in s22z.xml)"
  else
    res_guarded R06-CARET-PANES "the app's per-pane caret read reports each pane's own caret while split, not one caret for both views" 1 "the app's own read says pane=L col $RCCL and pane=R col $RCCR: the left pane at the end of '${BUFZ}' and the right pane one column past the start of its line, so the two panes kept their own carets (${CAREW} caret line(s) after the typing, ${CAREN} in the file; status right '$S2', left after Ctrl+1 '$S3', after the left typing '$S4') (the caret line is in logcat-full.txt, the buffer in s22z.xml)"
  fi
fi
res_guarded R06-CARET-PANES-CTL "the R06-CARET-PANES verdict passes two panes at their own columns and reds a shared one, a drifted one and a line with no panes in it" $([ "$(r06_caret_ok '12-10 19:33:01.123  1234  1250 I KeyPort : caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=2 sel=1-1' 9 2)" = 1 ] && [ "$(r06_caret_ok 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=9 sel=8-8' 9 2)" = 0 ] && [ "$(r06_caret_ok 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=3 sel=2-2' 9 2)" = 0 ] && [ "$(r06_caret_ok 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=2 sel=1-1' 9 3)" = 0 ] && [ "$(r06_caret_ok 'caret pane=L ln=1 col=2 sel=1-1 | pane=R ln=1 col=9 sel=8-8' 9 2)" = 0 ] && [ "$(r06_caret_ok 'caret pane=L ln=1 col=9 sel=8-8' 9 2)" = 2 ] && [ "$(r06_caret_ok '' 9 2)" = 2 ] && [ "$(r06_caret_ok 'caret ' 9 2)" = 2 ] && echo 1 || echo 0) "match -> 1 (through the real threadtime prefix); both panes at col 9 -> 0 (one caret for both views); left 9 right 3 -> 0 (a pane that drifted); right column wanted 3 and reported 2 -> 0 (the right pane is judged, not ignored); panes swapped -> 0; one pane only -> 2; empty line -> 2; no col fields -> 2"
# UNDO HAS TO CHANGE THE DOCUMENT. "see 22/23 png" was a hardcoded 1 and the row never read a buffer, so an undo that
# undid nothing passed. The split shows one document in two views, so the text read after each Ctrl+Z says whether that
# pane's undo took anything off what the rows above typed.
dump s22a >/dev/null; UB0=$(buf s22a)
ctrl z; sleep 1; shot 22-undo-right; dump s22b >/dev/null; UB1=$(buf s22b)
ctrl 1; sleep 1; ctrl z; sleep 1; shot 23-undo-left; dump s23b >/dev/null; UB2=$(buf s23b)
UBV=$(r06_undo_ok "$PREY" "$BUFY" "$BUFZ" "$UB1" "$UB2")
if [ "$UB0" != "$BUFZ" ]; then
  # THE UNDO HAS TO START FROM THE TEXT THE TYPING LEFT. Ctrl+1 sits between the two dumps, and if the document changed
  # there, the first Ctrl+Z is not undoing this row's keystroke and the whole chain is about something else.
  resn R06-UNDO "undo in either pane takes the document back to the text before the last edit (no crash)" "the text changed between the typing and the first Ctrl+Z ('$BUFZ' -> '$UB0', both read as the first CodeEditor node's text with the ' ||| ' pane separator stripped), so the undo cannot be attributed to this row's own keystroke (s22z.xml s22a.xml)"
elif [ "$UBV" = 2 ]; then
  resn R06-UNDO "undo in either pane takes the document back to the text before the last edit (no crash)" "a buffer read came back empty or the typing changed nothing to undo (before the typing '${PREY:-empty}', after the right pane typed '${BUFY:-empty}', after the left pane typed '${BUFZ:-empty}', after the right-pane undo '${UB1:-empty}', after the left-pane undo '${UB2:-empty}'), so this row cannot say what either undo did"
else
  res_guarded R06-UNDO "undo in either pane takes the document back to the text before the last edit (no crash)" "$UBV" "buffer '${PREY}' before the typing -> '${BUFY}' after the right pane typed 'y' -> '${BUFZ}' after the left pane typed 'z'; Ctrl+Z in the right pane took it to '$UB1' (expect '$BUFY', or '$PREY' if the editor grouped both keystrokes), Ctrl+Z in the left pane to '$UB2' (expect '$PREY' back) (s20pre.xml s21.xml s22z.xml s22a.xml s22b.xml s23b.xml)"
fi
res_guarded R06-UNDO-CTL "the R06-UNDO verdict refuses an undo that changed nothing, one that took the wrong character and a second undo that did nothing, and passes one step per undo and a grouped step" $([ "$(r06_undo_ok 'leftxx' 'yleftxx' 'yzleftxx' 'yleftxx' 'leftxx')" = 1 ] && [ "$(r06_undo_ok 'leftxx' 'yleftxx' 'yzleftxx' 'leftxx' 'leftxx')" = 1 ] && [ "$(r06_undo_ok 'leftxx' 'yleftxx' 'yzleftxx' 'yzleftxx' 'leftxx')" = 0 ] && [ "$(r06_undo_ok 'leftxx' 'yleftxx' 'yzleftxx' 'zleftxx' 'leftxx')" = 0 ] && [ "$(r06_undo_ok 'leftxx' 'yleftxx' 'yzleftxx' 'yleftxx' 'yleftxx')" = 0 ] && [ "$(r06_undo_ok 'leftxx' 'yleftxx' 'yzleftxx' 'yleftxx' '')" = 2 ] && [ "$(r06_undo_ok 'leftxx' 'leftxx' 'yzleftxx' 'yleftxx' 'leftxx')" = 2 ] && echo 1 || echo 0) "one step per undo -> 1; both keystrokes in one undo step -> 1; first undo changed nothing -> 0; first undo took the wrong character -> 0; second undo did nothing -> 0; an empty reading -> 2; typing that did not change the document -> 2"
# THE TAB HAS TO GO. The row pressed Ctrl+W in the right pane and hardcoded 1, so a key that closed nothing passed as
# long as the process lived. It counts the strip before and after: the tabs it opens with Ctrl+N are empty, so the close
# is not armed and one press has to remove exactly one title.
ctrl n; sleep 1; ctrl 2; ctrl n; sleep 1; dump 24a >/dev/null; TC0=$(untitled_tabs 24a)
ctrl w; sleep 1; shot 24-closetab; dump 24b >/dev/null; TC1=$(untitled_tabs 24b)
if [ -z "$TC0" ] || [ "$TC0" -lt 1 ]; then
  resn R06-CLOSE-PANE "Ctrl+W in right pane (no crash)" "the strip carried no untitled title before the key (count '${TC0:-?}', 24a.xml), so there was no tab for Ctrl+W to close"
elif [ "${TC1:-0}" -ne $(( TC0 - 1 )) ]; then
  res_guarded R06-CLOSE-PANE "Ctrl+W in right pane (no crash)" 0 "untitled tab titles $TC0 -> ${TC1:-?} across Ctrl+W in the right pane, so the key did not close one tab (24a.xml and 24b.xml)"
else
  res_guarded R06-CLOSE-PANE "Ctrl+W in right pane (no crash)" 1 "untitled tab titles $TC0 -> $TC1 across Ctrl+W in the right pane, no crash in logcat (24a.xml and 24b.xml)"
fi
# THE PANE COUNT IS PART OF THE ROW'S CLAIM, AND THE CLAIM IS TWO. R06-ROTATE redded only on a landscape dump with no
# editor pane at all, so a rotation that collapsed the split to a single pane fell through to the pass and its evidence
# read "1 editor pane(s)" - the row could not tell a surviving split from a lost one, which is the thing the comment below
# says it exists to catch. A split is two panes; one is a lost split. The predicate is separate so the CTL row after the
# block can feed it a one-pane reading and require a 0.
r06_rotate_ok() { # $1 = editor panes in the landscape dump : 1 the split survived the rotation, 0 it did not
  [ "${1:-0}" -ge 2 ] && echo 1 || echo 0; }

# THE ROTATION IS THE SUBJECT, AND THE WINDOW SAYS WHETHER IT HAPPENED. The row set user_rotation and then asserted
# nothing: a device that ignored the setting, and an app that lost its split when the window changed shape, both passed.
# screen_wh reads the root bounds, so the row proves the window really became landscape before judging what the split
# looks like in it.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; shot 25-split-land; dump 25a >/dev/null
RWD=$(disp_wh); RWH=$(screen_wh 25a); RWH=${RWH:-$RWD}; RWFROM="the hierarchy root's bounds in 25a.xml"
[ -n "$RWH" ] && [ "$RWH" = "$RWD" ] && RWFROM="the hierarchy root's bounds in 25a.xml and dumpsys window displays cur=$RWD"
[ -z "$(screen_wh 25a)" ] && [ -n "$RWD" ] && RWFROM="dumpsys window displays cur=$RWD (the dump carried no bounds)"
PN25=$(pane_count 25a); S25=$(status 25a)
adb shell settings put system user_rotation 0; sleep 3; dump 25b >/dev/null; RWD0=$(disp_wh); RWH0=$(screen_wh 25b); RWH0=${RWH0:-$RWD0}
# A ROW THAT CAN ASK THE DEVICE MUST NOT REPORT NO-SIGNAL. In 48465717865 the landscape dump carried no bounds at all while
# the portrait one carried 1080x2400, so the row went to NO-SIGNAL although `dumpsys window displays` names the display's
# current size on every Android this runs on. The window shape now comes from the dump when it has one and from the device
# when it does not, and the evidence says which.
if [ -z "$RWH" ] || [ -z "$RWH0" ]; then
  resn R06-ROTATE "rotate with split on" "neither the dump nor the device named the display's size ('${RWH:-none}' after user_rotation=1, '${RWH0:-none}' back in portrait; dumpsys cur= '${RWD:-none}' / '${RWD0:-none}'), so this row cannot say the window turned"
elif [ "${RWH%%x*}" -le "${RWH##*x}" ]; then
  resn R06-ROTATE "rotate with split on" "the window was still ${RWH} after user_rotation=1, so the rotation never reached the app and nothing here is a reading of the split under rotation"
elif [ "$(r06_rotate_ok "$PN25")" = 0 ]; then
  res_guarded R06-ROTATE "rotate with split on" 0 "$PN25 editor pane(s) in the landscape dump (${RWH}), so the split did not survive the rotation"
elif [ -z "$S25" ]; then
  res_guarded R06-ROTATE "rotate with split on" 0 "landscape ${RWH} kept $PN25 editor pane(s) but no status line, so no pane holds focus"
else
  res_guarded R06-ROTATE "rotate with split on" 1 "portrait ${RWH0} -> landscape ${RWH} (read from ${RWFROM}), $PN25 editor pane(s), status $S25"
fi
res_guarded R06-ROTATE-CTL "the R06-ROTATE verdict passes a landscape dump with two panes and reds one with a single pane" $([ "$(r06_rotate_ok 2)" = 1 ] && [ "$(r06_rotate_ok 1)" = 0 ] && [ "$(r06_rotate_ok 0)" = 0 ] && echo 1 || echo 0) "two panes -> 1; one pane, the split lost -> 0; no pane -> 0"
for i in 1 2 3 4 5 6 7 8 9 10; do adb shell input keycombination $CTRL ${K[bsl]}; sleep 0.2; done; sleep 2; shot 26-split10
dump s26 >/dev/null; PN=$(pane_count s26); S26=$(status s26)
# TEN TOGGLES MUST LAND ON A SPLIT THAT STILL MAKES SENSE. "alive check applied" passed a build where the key toggled
# nothing: the process was alive either way. A split is one or two editor panes, so a count of zero (the editor is gone)
# or three or more (panes multiplied) is the defect this row exists to catch, and the status line says an editor is still
# focused after them.
if [ -z "$PN" ]; then
  resn R06-TOGGLE-RAPID "Ctrl+\\ x10 quickly (no crash/ANR)" "the dump after the ten presses carries no editor pane count (s26.xml)"
elif [ "$PN" -lt 1 ] || [ "$PN" -gt 2 ]; then
  res_guarded R06-TOGGLE-RAPID "Ctrl+\\ x10 quickly (no crash/ANR)" 0 "$PN editor pane(s) after ten toggles; a split is one or two (s26.xml)"
elif [ -z "$S26" ]; then
  res_guarded R06-TOGGLE-RAPID "Ctrl+\\ x10 quickly (no crash/ANR)" 0 "$PN editor pane(s) after ten toggles but no status line, so no pane holds focus (s26.xml)"
else
  res_guarded R06-TOGGLE-RAPID "Ctrl+\\ x10 quickly (no crash/ANR)" 1 "$PN editor pane(s) after ten toggles, status $S26, no crash in logcat (s26.xml)"
fi
tmark
if ensure_panel cr-27t 4; then
  line "echo SPLIT_TERM"; sleep 2; shot 27-split-term; dump 27t >/dev/null
# THE TERMINAL HAS TO ANSWER, NOT JUST EXIST. "see 27-split-term.png" was a hardcoded 1: green on a build whose terminal
# drew nothing, because a pane on screen with no text is not an answer. The pane's accessibility node holds the visible
# rows, and the shell's own output is a row that is exactly SPLIT_TERM - term_out_line refuses the echoed command line,
# which is what a terminal that never ran anything shows. That node is the first reading and the strongest; on a split
# screen it is not in the dump at all (48445505345: 27t.xml carries no TerminalPane node), and the row used to call that a
# terminal that drew nothing. So it falls back to the two readings a canvas cannot hide: the app's own lifecycle line for
# this pane ("term: shell started ok=true" after Ctrl+J), and the shell executing the typed command, proved by the file that
# command writes and run-as reads back. The echo itself is in 27-split-term.png, which the cell names.
TT=$(term_text 27t || true)
TTW=$(printf '%s' "$TT" | tr -d '[:space:]')
if [ "$(term_out_line "$TT" SPLIT_TERM)" = 1 ]; then
  res_guarded R06-TERMINAL "terminal works with split on" 1 "the pane's own node carried the shell's output row SPLIT_TERM, read from $(cat "$OUT/27t.termattr" 2>/dev/null || echo 'no attribute recorded') (terminal text ends: '$(printf '%s' "$TT" | tail -n 3 | tr '\n' '|')') (27t.xml and 27t.termattr)"
else
  TSHELL=$(tlog 'term: shell started ok=true')
  TSAY="no 'term: shell started' line was logged after Ctrl+J"
  [ -n "$TSHELL" ] && TSAY="the app's own log says the shell started ('$(printf '%s' "$TSHELL" | cut -c1-110)')"
  AF=$(appfiles); TFILE=""; TNOTE=""
  if [ -n "$AF" ]; then
    marker_rm qa-split-term.txt
    line "echo SPLIT_TERM > $AF/qa-split-term.txt"; sleep 2
    TFILE=$(marker_read qa-split-term.txt)
  else
    TNOTE="run-as could not name the app files dir, so the write was never attempted; "
  fi
  TFW=$(printf '%s' "$TFILE" | tr -d '[:space:]')
  if [ "$TFW" = SPLIT_TERM ]; then
    res_guarded R06-TERMINAL "terminal works with split on" 1 "the split's terminal node carries no text in either attribute (27t.xml), so the echo is read from 27-split-term.png; $TSAY and the shell executed the typed command: $AF/qa-split-term.txt holds SPLIT_TERM"
  elif [ -z "$TTW" ] && [ -z "$TFW" ]; then
    resn R06-TERMINAL "terminal works with split on" "neither reading answered: the dump after 'echo SPLIT_TERM' carries no TerminalPane node in either attribute (27t.xml) and the shell left no ${AF:-app-files}/qa-split-term.txt ('${TFILE:-nothing}'), so this row cannot say what the terminal did (${TNOTE}${TSAY}; 27-split-term.png is the visual record)"
  else
    res_guarded R06-TERMINAL "terminal works with split on" 0 "the shell answered '${TFILE:-nothing}' instead of SPLIT_TERM in $AF/qa-split-term.txt (terminal text: '$(printf '%s' "$TT" | tail -n 3 | tr '\n' '|')'; ${TSAY}; 27-split-term.png is the visual record) (qa-split-term.txt is a path on the device, not a file in the archive; 27-split-term.png is the visual record)"
  fi
fi
else
  # NO CHORD PRESSED, NO PRODUCT VERDICT. Ctrl+J toggles, so a press made with the panel already up closes it and every reading
  # in this block would describe a screen with no terminal. The helper presses only when the panel is proven down.
  resn R06-TERMINAL "terminal works with split on" "the terminal panel could not be brought up, so no terminal was opened and nothing was typed into one: ${PANEL_WHY:-see panel.txt}"
fi

# --------------------------------------------------------------------------------------------------------
# THE LOST KEYSTROKES: does the product drop them, or did the fixture type early?  (todo-01M9GAKHED5G64V6J6WHQN8DNN)
# --------------------------------------------------------------------------------------------------------
# R06 typed "left" after a cold start and the buffer held "ft" (run 48569875649: s19pre.xml carries the editor node
# text="ft" and the status line Ln 1, Col 3, so the caret moved and two leading characters never landed). Two
# candidates, and they are very different: the fixture typed before the editor took focus, in which case the row was
# measuring its own impatience; or the product drops the first keystrokes after a cold start, in which case anyone who
# opens a file and starts typing loses characters. The only thing that separates them is the same word typed with and
# without an explicit wait, so this block types it both ways, on two cold starts, and names the world it found.
# Both legs are timed by fresh()'s own split, so a slow leg is attributable rather than a number in a total.
cold_type_world() { # $1 = buffer after typing WITH an explicit wait, $2 = without one; prints the world
  # 1 = both legs kept every character; 2 = the wait leg kept them and the no-wait leg did not, so the earlier loss was
  # the fixture's own impatience; 0 = the wait leg lost characters too, which is the product; 3 = the wait leg's buffer
  # could not be read at all, so nothing was compared.
  [ -n "${1:-}" ] || { echo 3; return; }
  if [ "$1" = left ]; then
    if [ "${2:-}" = left ]; then echo 1; else echo 2; fi
  else
    echo 0
  fi
}
cold_type_leg() { # $1 = wait|nowait ; sets CTBUF, CTWHY when the screen could not be read, CTSPLIT for THIS leg
  # EACH LEG'S SPLIT IS ITS OWN, AND THE GUARD IS CLEARED BETWEEN THEM. Two defects found by reading this back after the
  # first run: FRESH_SPLIT was never recomputed here, so a leg's cell carried whatever the split block above it had left -
  # a stale clause about a different cold start, or "not split" when there was none; and FRESH_FAILED is global, so a
  # failed wait leg would have turned the no-wait leg's row into NO-SIGNAL and thrown away an observation that was made.
  CTBUF=""; CTWHY=""; CTSPLIT=""
  if fresh clear >/dev/null 2>&1; then
    fresh_split_check "$FRESH_MS"
    CTSPLIT="${FRESH_SPLIT:-the split helper produced no clause}"
  else
    CTWHY="the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s), so this leg has no reading"
  fi
  FRESH_FAILED=""   # this leg's failure is CTWHY, and it must not speak for the other leg's row
  dismiss_welcome "s19ct$1" >/dev/null 2>&1 || true
  adb shell input tap 400 600
  [ "$1" = wait ] && { edready || CTWHY="${CTWHY:+$CTWHY; }the editor never took a probe character, so the explicit wait never completed"; }
  txt "left"; sleep 1
  texts "s19ct$1" >/dev/null 2>&1
  CTBUF=$(buf "s19ct$1")
  [ -n "$CTBUF" ] || [ -n "$CTWHY" ] || CTWHY="the dump after the typing carried no editor node, so the buffer was never read"
}
cold_type_leg nowait; CTN="$CTBUF"; CTNWHY="$CTWHY"; CTNSPLIT="$CTSPLIT"
cold_type_leg wait;   CTW="$CTBUF"; CTWWHY="$CTWHY"; CTWSPLIT="$CTSPLIT"
CTWORLD=$(cold_type_world "$CTW" "$CTN")
res_guarded COLD-TYPE-CTL "the cold-start typing verdict names the world from the two buffers, and refuses to blame the product when the wait leg was never read" $([ "$(cold_type_world left left)" = 1 ] && [ "$(cold_type_world left ft)" = 2 ] && [ "$(cold_type_world ft left)" = 0 ] && [ "$(cold_type_world '' left)" = 3 ] && [ "$(cold_type_world ft '')" = 0 ] && echo 1 || echo 0) "both whole -> 1; wait whole and no-wait short -> 2 (the fixture typed early); wait short -> 0 (the product); wait leg unreadable -> 3; wait short with nothing read on the no-wait leg -> 0"
if [ "$CTWORLD" = 0 ]; then
  res_guarded COLD-TYPE-WAIT "typing after an explicit wait for the editor keeps every character of the word" 0 "the editor took a probe character and then kept '${CTW}' of the four characters typed ('left') on a cold start, so the product lost the rest after the fixture had waited for it - this is the world where anyone who opens a file and starts typing loses characters (s19ctwait.xml; cold start ${CTWSPLIT:-not split})"
elif [ "$CTWORLD" = 3 ]; then
  resn COLD-TYPE-WAIT "typing after an explicit wait for the editor keeps every character of the word" "${CTWWHY:-the buffer after the typing could not be read} (s19ctwait.xml), so this row cannot say whether the product keeps the characters (cold start ${CTWSPLIT:-not split})"
else
  res_guarded COLD-TYPE-WAIT "typing after an explicit wait for the editor keeps every character of the word" 1 "the editor took a probe character, then kept all four characters typed ('${CTW}') on a cold start (s19ctwait.xml); the same word typed with NO wait kept '${CTN:-nothing}'${CTNWHY:+ ($CTNWHY)}; cold start ${CTWSPLIT:-not split}"
fi
resm COLD-TYPE-NOWAIT "typing with no wait after the cold start: the observation the two legs are read against, not a verdict on the product" 1 "no wait after the cold start and the buffer held '${CTN:-nothing}'${CTNWHY:+ ($CTNWHY)} where the wait leg held '${CTW:-nothing}'; world ${CTWORLD} - $([ "$CTWORLD" = 1 ] && echo 'both legs whole, so the 48569875649 loss did not reproduce in this run' || { [ "$CTWORLD" = 2 ] && echo 'the no-wait leg lost characters and the wait leg did not: the earlier row was measuring its own impatience' || { [ "$CTWORLD" = 0 ] && echo 'the wait leg lost characters too, so the product drops them and COLD-TYPE-WAIT is red' || echo 'the wait leg could not be read, so no comparison was made'; }; }) (s19ctnowait.xml; cold start ${CTNSPLIT:-not split})"

# --------------------------------------------------------------------------------------------------------
# R06 no-tap typing: the split toggle and the caret it must keep  (run_f01_f22.sh 1752-1762)
# --------------------------------------------------------------------------------------------------------
# R06 no-tap typing (no pm clear this time, so the ssh key stays)
# THE COLUMN THIS ROW EXPECTS IS DERIVED FROM A BUFFER THAT HOLDS 'base' AND NOTHING ELSE, SO THE ROW READS THAT
# BUFFER BEFORE IT JUDGES THE TOGGLE. The app restores the last document across a force-stop, so a fresh() start after
# the split rows comes up holding their text: run 48707203982 typed 'base' onto a restored buffer and read Col 16
# where the row wanted Col 7, a verdict about the fixture's starting column rather than about the caret.
# AND A GUARD IS NOT A SETUP, ONE LEVEL UP FROM THE BUFFER. editor_text joins every CodeEditor node with ' ||| ', so a
# restored split reads 'base ||| ' and a 'the buffer is exactly base' guard fires on every run of a tree that restores a
# split - a row that looks principled and can never measure. The state this row claims to start from is ONE pane, so the
# setup closes extra panes until exactly one editor node is on screen, asserts it, and only then clears and types. The
# refusal stays below, for the surprise: a split that will not close is not a reading of the caret either.
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2
PANE1=0; PANEWHY="no attempt was made"; EP=0
for _pn in 1 2 3; do
  texts s40pane >/dev/null; EP=$(pane_count s40pane)
  if [ "${EP:-0}" = 1 ]; then PANE1=1; PANEWHY="s40pane.xml carries exactly 1 editor node (attempt $_pn)"; break; fi
  PANEWHY="s40pane.xml carries ${EP:-0} editor node(s) (attempt $_pn)"
  if [ "${EP:-0}" -ge 2 ]; then ctrl bsl; sleep 2; fi
done
BG40=""; B40=""
if [ "$PANE1" = 1 ]; then
  ctrl a; adb shell input keyevent 67; sleep 1; texts s40pre0 >/dev/null; BG40=$(editor_text s40pre0)
  txt "base"; sleep 1; texts s40pre >/dev/null; B40=$(editor_text s40pre)
fi
# A GUARD IS NOT A SETUP: the buffer is emptied above, so 'base' is this row's own text and the column it expects is
# derived from it. The NO-SIGNAL branches below cover only the surprises - a split that would not close to one pane, a
# buffer that would not clear, a buffer that is not this row's own 'base' - rather than standing in for the measurement
# on every run. One if/elif/else, so there is no no-op branch to delete into a duplicate row id.
if [ "$PANE1" != 1 ]; then
  resn R06-CARET "split toggle keeps the caret (typed text lands at the end: baseaa, status Col 7)" "the screen could not be reduced to the single editor pane this row starts from ($PANEWHY), and with a second pane up the buffer reads as both panes' text joined, so the column this row expects is not derived from one document (artifact s40pane.xml)"
  resn R06-TYPE-AFTER-TOGGLE "typing right after Ctrl+backslash reaches editor (no tap)" "the screen could not be reduced to the single editor pane this row starts from ($PANEWHY), so the status line this row judges is a focused pane's rather than a single document's (artifact s40pane.xml)"
elif [ -n "$BG40" ]; then
  resn R06-CARET "split toggle keeps the caret (typed text lands at the end: baseaa, status Col 7)" "the buffer would not clear before this row typed into it ('${BG40}' is still there after Ctrl+A and delete, s40pre0.xml), so the column this row expects is not derived from its own typing (artifact s40pre0.xml)"
  resn R06-TYPE-AFTER-TOGGLE "typing right after Ctrl+backslash reaches editor (no tap)" "the buffer would not clear before this row typed into it ('${BG40}' still there after Ctrl+A and delete, s40pre0.xml), so a status line that did not move says nothing about where the typing landed (artifact s40pre0.xml)"
elif [ "$B40" != 'base' ]; then
  resn R06-CARET "split toggle keeps the caret (typed text lands at the end: baseaa, status Col 7)" "the buffer before the toggle is '${B40:-empty}', not 'base', so the column this row expects is not derived from this row's own typing (artifact s40pre.xml)"
  resn R06-TYPE-AFTER-TOGGLE "typing right after Ctrl+backslash reaches editor (no tap)" "the buffer before the toggle is '${B40:-empty}', not 'base', so a status line that did not move says nothing about where the typing landed (artifact s40pre.xml)"
else
ctrl bsl; sleep 3; txt "aa"; sleep 1; texts s40 >/dev/null; T1=$(grep -c 'baseaa' $OUT/s40.xml); S40=$(grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' $OUT/s40.xml | head -1); [ "$S40" = 'Ln 1, Col 7' ] && T1=$((T1+1))
ctrl 2; sleep 2
# THE CARET LINE IS THE READING, AND IT IS TAKEN ON BOTH SIDES OF THE TYPING. Before: the last settle in the log, which is
# the one Ctrl+2 caused. After: only lines written past this mark, so a leftover settle from the toggle or from Ctrl+1
# cannot stand in for the one this typing caused.
CAREL0R=$(grep -E 'KeyPort.*caret pane=L' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
tmark; txt "bb"; sleep 1; texts s41 >/dev/null; T2=$(grep -c 'bb' $OUT/s41.xml)
CAREL1R=$(tlines | grep -E 'KeyPort.*caret pane=L' | tail -1)
ctrl 1; sleep 2
CAREL0L=$(grep -E 'KeyPort.*caret pane=L' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
tmark; txt "cc"; sleep 1; texts s42 >/dev/null; T3=$(grep -c 'cc' $OUT/s42.xml); shot 40-notap
# THE EDITOR NODE HAS TO HAVE SAID SOMETHING BEFORE THESE TWO ROWS COUNT. It publishes its buffer as the node's text
# because it is an editable view - a property of io.github.rosemoe.sora.widget.CodeEditor, not a decision this harness made:
# DSH's dump on this build carries text="MARK1797726340" beside content-desc="Code editor" on one node. If a future change
# stops that exposure, the 'bb'/'cc' counts read 0 while the verdict comes from the caret line, so a PASS would carry an
# evidence cell contradicting itself and a FAIL would blame the product for a buffer no reader could see.
EDT41=$(text_attrs_node "$OUT/s41.xml" io.github.rosemoe.sora.widget.CodeEditor "$OUT/s41.edtattr" 2>/dev/null)
EDT42=$(text_attrs_node "$OUT/s42.xml" io.github.rosemoe.sora.widget.CodeEditor "$OUT/s42.edtattr" 2>/dev/null)
CAREL1L=$(tlines | grep -E 'KeyPort.*caret pane=L' | tail -1)
res_guarded R06-TYPE-AFTER-TOGGLE "typing right after Ctrl+backslash reaches editor (no tap)" $([ -n "$S40" ] && [ "$S40" != 'Ln 1, Col 5' ] && echo 1 || echo 0) "status after typing aa: $S40 (changed from Col 5 = typing reached an editor; see 40-notap.png)"
# WHAT AN OLDER BUILD DID IS HISTORY, NOT EVIDENCE. This cell used to end "v0.28.5 screenshot showed aabbccbase = caret
# jumps to column 1 on split (product)" - a note about a version the run never touched, in the evidence field of a row
# that passed at Col 7. On a later reader that reads as a product defect the current build does not have, which is the
# same defect as a cell that names no artifact: it says something the run did not measure. The history lives here.
res_guarded R06-CARET "split toggle keeps the caret (typed text lands at the end: baseaa, status Col 7)" $([ "$S40" = 'Ln 1, Col 7' ] && echo 1 || echo 0) "status $S40 after the typing reached the editor, which is the end of the typed text (s40.xml)"
TPR=$(r06_type_pane_ok "$CAREL0R" "$CAREL1R" R 2)
if [ -z "$EDT41" ]; then
  resn R06-TYPE-RIGHT "typing after Ctrl+2 reaches editor (no tap)" "the editor node (io.github.rosemoe.sora.widget.CodeEditor) published no text in s41.xml, so neither the 'bb' count nor the caret line says whether the typing landed: there was no buffer to read (attribute seen: $(cat "$OUT/s41.edtattr" 2>/dev/null))"
elif [ "$TPR" = 2 ]; then
  resn R06-TYPE-RIGHT "typing after Ctrl+2 reaches editor (no tap)" "no caret line on one side of the typing: before it '${CAREL0R:-none}', after it '${CAREL1R:-none}', so this row cannot say which pane took the two characters ('bb' nodes on screen: $T2; s41.xml). The count alone cannot answer it - both panes mirror one document, so the word is in the dump whichever pane received it"
elif [ "$TPR" = 0 ]; then
  res_guarded R06-TYPE-RIGHT "typing after Ctrl+2 reaches editor (no tap)" 0 "the right pane's own column did not advance by the two characters typed: pane=R col $(r06_caret_cols "$CAREL0R" R) before the typing, $(r06_caret_cols "$CAREL1R" R) after it, while the row typed 'bb'. The 'bb' nodes are on screen ($T2 in s41.xml) either way, which is exactly why the count could not decide: a Ctrl+2 that moved focus and one that did nothing both leave the word in a mirrored split"
else
  res_guarded R06-TYPE-RIGHT "typing after Ctrl+2 reaches editor (no tap)" 1 "pane=R col $(r06_caret_cols "$CAREL0R" R) -> $(r06_caret_cols "$CAREL1R" R), which is the two characters typed, so the keystrokes reached the right pane's own caret; pane=L col $(r06_caret_cols "$CAREL1R" L) on the same settle ('bb' nodes $T2 in s41.xml, which the other pane would also show, so the column is the witness and the count is corroboration)"
fi
TPL=$(r06_type_pane_ok "$CAREL0L" "$CAREL1L" L 2)
if [ -z "$EDT42" ]; then
  resn R06-TYPE-LEFT "typing after Ctrl+1 reaches editor (no tap)" "the editor node (io.github.rosemoe.sora.widget.CodeEditor) published no text in s42.xml, so neither the 'cc' count nor the caret line says whether the typing landed: there was no buffer to read (attribute seen: $(cat "$OUT/s42.edtattr" 2>/dev/null))"
elif [ "$TPL" = 2 ]; then
  resn R06-TYPE-LEFT "typing after Ctrl+1 reaches editor (no tap)" "no caret line on one side of the typing: before it '${CAREL0L:-none}', after it '${CAREL1L:-none}', so this row cannot say which pane took the two characters ('cc' nodes on screen: $T3; s42.xml)"
elif [ "$TPL" = 0 ]; then
  res_guarded R06-TYPE-LEFT "typing after Ctrl+1 reaches editor (no tap)" 0 "the left pane's own column did not advance by the two characters typed: pane=L col $(r06_caret_cols "$CAREL0L" L) before the typing, $(r06_caret_cols "$CAREL1L" L) after it, while the row typed 'cc' after Ctrl+1. The 'cc' nodes are on screen ($T3 in s42.xml) either way, so a Ctrl+1 that returned focus and one that did not both leave the word in a mirrored split"
else
  res_guarded R06-TYPE-LEFT "typing after Ctrl+1 reaches editor (no tap)" 1 "pane=L col $(r06_caret_cols "$CAREL0L" L) -> $(r06_caret_cols "$CAREL1L" L), which is the two characters typed, so the keystrokes reached the left pane's own caret after Ctrl+1; pane=R col $(r06_caret_cols "$CAREL1L" R) on the same settle ('cc' nodes $T3 in s42.xml)"
fi
res_guarded R06-TYPE-PANE-CTL "the R06-TYPE pane verdict passes a pane whose own column advanced by the typing, and reds the world where the chord did nothing, a half-delivered typing, and a line with no panes in it" $([ "$(r06_type_pane_ok 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=2 sel=1-1' 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=4 sel=3-3' R 2)" = 1 ] && [ "$(r06_type_pane_ok 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=2 sel=1-1' 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=2 sel=1-1' R 2)" = 0 ] && [ "$(r06_type_pane_ok 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=2 sel=1-1' 'caret pane=L ln=1 col=8 sel=7-7 | pane=R ln=1 col=3 sel=2-2' R 2)" = 0 ] && [ "$(r06_type_pane_ok 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=2 sel=1-1' 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=4 sel=3-3' L 2)" = 1 ] && [ "$(r06_type_pane_ok 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=2 sel=1-1' 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=4 sel=3-3' L 2)" = 0 ] && [ "$(r06_type_pane_ok '' 'caret pane=L ln=1 col=9 sel=8-8 | pane=R ln=1 col=4 sel=3-3' R 2)" = 2 ] && [ "$(r06_type_pane_ok 'caret pane=L ln=1 col=7 sel=6-6 | pane=R ln=1 col=2 sel=1-1' 'caret ' R 2)" = 2 ] && echo 1 || echo 0) "right pane advanced 2 -> 4 -> 1; the same left column movement with the right column static -> 0 (this is the world where Ctrl+2 did nothing: the left pane took the typing, and the 'bb' count would have passed it); right advanced by 1 of 2 -> 0; left pane advanced 7 -> 9 -> 1 (judged on its own pane); left static while the right advanced -> 0 (the world where Ctrl+1 did nothing); no line before the typing -> 2; a line with no pane fields after it -> 2"
ctrl bsl; sleep 2; txt "dd"; sleep 1; texts s43 >/dev/null; T4=$(grep -c 'dd' $OUT/s43.xml)
res_guarded R06-TYPE-AFTER-CLOSE "typing right after closing split with Ctrl+backslash (no tap)" $([ "$T4" -gt 0 ] && echo 1 || echo 0) "dd nodes: $T4 (s43.xml)"
fi

# --------------------------------------------------------------------------------------------------------
# EF15 / F08: Ctrl+E lists the files this run opened, and not one it did not
#
# WHY THIS ROW IS HERE AND NOT IN qa_features.sh. EF15 was one of two ids in QA_MATRIX.md that no step claimed:
# qa_features.sh:201 takes a screenshot of this surface and nothing asserts it, so the feature had a picture and no
# check. The surface is the palette's own list (MainActivity.kt:557 Cmd("Go: Recent Files", "Ctrl+E") {
# showRecentFiles() }, :8173 showRecentFiles -> showList(..., "Recent files")), so the row belongs in this script with
# the other palette rows.
#
# WHAT MAKES IT A READING AND NOT A SCREENSHOT. Three files exist in one folder and two are opened; the list has to
# carry the ones that were opened. The control is what stops the first row from being satisfied by any list: a Ctrl+E
# that listed the folder instead of the recents would carry the third file too, and only the control notices.
#
# THE FIXTURE CAN FAIL WITHOUT ACCUSING THE PRODUCT, AND IT SAYS WHICH PART FAILED. The folder is opened by typed path
# (MainActivity.kt:3953 openFolderAtPathPrompt -> promptInput("Folder path", ...)), not by the SAF picker, so the row
# does not depend on picker automation. If the prompt did not appear, the tree never showed the folder, or the file
# never opened, both rows say NO-SIGNAL and name the step that stopped: an empty recent list is then a fact about this
# fixture, not a verdict about the chord.
RECF=/sdcard/Documents/kprec
fresh; dismiss_welcome 08w || true
adb shell mkdir -p "$RECF"
adb shell "echo '# one' > $RECF/one.md"
adb shell "echo '# two' > $RECF/two.md"
adb shell "echo '# never' > $RECF/never.md"
cshift p; sleep 1; dump 08rpal >/dev/null
RECWHY=""
if ! PU=$(pal_up 08rpal); then
  RECWHY="08rpal.xml, the dump taken after Ctrl+Shift+P, could not be read, so whether a palette opened is not measured and the folder this row needs was never reached"
elif [ "${PU:-0}" -lt 1 ]; then
  RECWHY="Ctrl+Shift+P raised no palette (08rpal.xml carries no '> ' prompt node), so the folder this row needs was never opened and the recent list is empty for that reason"
else
  line "Open Folder at Path"; sleep 2; dump 08rpath >/dev/null
  if ! count_occurrences "$OUT/08rpath.xml" "Folder path"; then
    RECWHY="the folder-path prompt did not appear after File: Open Folder at Path (08rpath.xml could not be read: $LC_WHY)"
  elif [ "$LC_N" -lt 1 ]; then
    RECWHY="the folder-path prompt did not appear after File: Open Folder at Path (08rpath.xml carries no 'Folder path' node)"
  else
    txt "$RECF"; sleep 1; key enter; sleep 3; dump 08rfolder >/dev/null
    if ! grep -q 'kprec' "$OUT/08rfolder.xml" 2>/dev/null; then
      RECWHY="the tree never showed $RECF after the path was submitted (08rfolder.xml carries no 'kprec' node), so no file was opened from it"
    else
      ctrl p; sleep 1; txt "one"; sleep 1; key enter; sleep 2; dump 08ropen >/dev/null
      if ! grep -q 'one\.md' "$OUT/08ropen.xml" 2>/dev/null; then
        RECWHY="Ctrl+P then 'one' then Enter never opened one.md (08ropen.xml carries no 'one.md' node), so nothing was recorded as recent"
      fi
    fi
  fi
fi
if [ -n "$RECWHY" ]; then
  resn F08-RECENT "Ctrl+E lists the recent files" "$RECWHY"
  resn F08-RECENT-CTL "Ctrl+E does not list a file that was never opened" "$RECWHY"
else
  key esc; sleep 1; ctrl e; sleep 1; dump 08recent >/dev/null
  # THE LIST'S OWN TITLE IS PART OF THE READING: the palette in LIST mode shows the name it was given ("Recent files"),
  # so a dump with the title and no rows is a different world from a dump of some other list.
  TITLE0=0; OURS=0; OTHER=0
  if count_occurrences "$OUT/08recent.xml" "Recent files"; then TITLE0=$LC_N; fi
  if count_occurrences "$OUT/08recent.xml" "one\.md"; then OURS=$LC_N; fi
  if count_occurrences "$OUT/08recent.xml" "never\.md"; then OTHER=$LC_N; fi
  UP=$(pal_up 08recent)
  res_guarded F08-RECENT "Ctrl+E lists the recent files" $([ "$UP" -ge 1 ] && [ "$TITLE0" -ge 1 ] && [ "$OURS" -ge 1 ] && echo 1 || echo 0) "08recent.xml: $UP '> ' prompt node(s), $TITLE0 'Recent files' title node(s), $OURS 'one.md' row(s) for the file this run opened; a list that did not open shows 0 in the first count and the row says so rather than accusing the chord"
  # THE CONTROL MUST GO RED ON A LIST THAT IS NOT A RECENT LIST. never.md exists in the same folder and was never
  # opened, so a Ctrl+E that showed the folder would carry it, and this row is the only one that would notice.
  res_guarded F08-RECENT-CTL "Ctrl+E does not list a file that was never opened" $([ "$OTHER" = 0 ] && echo 1 || echo 0) "08recent.xml carries $OTHER 'never.md' node(s) for a file that exists in $RECF and was never opened; 0 is the reading that the list is the app's recent files and not the folder"
  key esc
fi
