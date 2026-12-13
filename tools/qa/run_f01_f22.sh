#!/usr/bin/env bash
# KeyPort QA driver v4.7b (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/anr_stall_cell.inc.sh"   # the clause a leg that never fired owes its reader
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/precondition.inc.sh"   # one predicate for "this row could not see its subject"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/ready.inc.sh"   # the one copy of the cold-start wait: the editor took a character, document empty

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
# ROOT IS TAKEN ONCE, BEFORE THE LOG STREAM, NOT IN THE MIDDLE OF THE RUN. /data/anr is readable only as root and the ANR
# pulls below need it, but `adb root` restarts adbd and ends every adb client already connected - the tree already says so
# twice (qa_touch.sh:192 "adb root restarts adbd and ends the logcat capture started above", r15a_rows.sh:11 "must happen
# before logcat starts"). Taken inside the ANR branches, where it stood until now, it truncated this run's
# logcat-full.txt at the first crash any row saw, and that file is what every later row's crash window is cut from.
# Taken here, before a client exists, the stream survives the whole run. On a device that is not an emulator /data/anr
# belongs to its owner and is not ours to pull: DEVROOT stays no and the rows that need a trace say so.
DEVROOT=no
if [ "$(adb shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r')" = "1" ]; then
  adb root >/dev/null 2>&1; adb wait-for-device; sleep 1
  adb shell id 2>/dev/null | grep -q 'uid=0' && DEVROOT=yes
fi
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# The harness rows: a leg that cannot reach the device measures the host, not the build. This leg also drives a host
# sshd over 10.0.2.2, so a host without one cannot judge it. ENV-APP is wired in restore_enc_rows.sh only so far.
. "$(cd "$(dirname "$0")" && pwd)/lib/env_precondition.inc.sh"
env_precondition kvm adb sshd || { kill $LCPID 2>/dev/null; exit 2; }
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# ONE dump helper for the whole tree, sourced and not redefined. The local one that stood here threw away uiautomator's
# output and exit status and then read /sdcard/u.xml, which keeps the PREVIOUS screen when a dump fails - so a failed
# dump silently certified an image of the past (QA measured it: run 47727565939, r16r.xml byte-identical to r16pre.xml
# after a restart). The helper deletes the device file first, requires the file to be non-empty, a hierarchy, and no
# older than the request, retries DUMP_ATTEMPTS times, and on failure prints nothing, leaves $OUT/NAME.xml empty, and
# names why in dump_reason. A caller that ignores its exit status gets an empty file, never a stale one.
. "$(dirname "${BASH_SOURCE[0]}")/lib/dump.inc.sh"
. "$(dirname "${BASH_SOURCE[0]}")/lib/split.inc.sh"   # buf(), r06_mirror_ok(), r06_typed_ok(): the document read and the split verdicts
. "$(dirname "${BASH_SOURCE[0]}")/lib/count.inc.sh"   # a read that failed is not a 0: dev_count/xml_count leave the variable empty and name the file
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
# A ROW THAT COULD NOT READ ITS SCREEN HAS NO READING OF THE FEATURE. Every count in this script comes from a dump taken in a
# command substitution, so the failure cannot travel back in a variable; lib/dump.inc.sh writes the last dump's outcome to
# $OUT/last-dump.txt and this reads it, for res() and resn() to judge with. Run 48167159951 is the reason it exists:
# uiautomator itself died walking a 2 MB text node (NullPointerException in AccessibilityNodeInfoDumper.childNafCheck, 2325
# frames of it after the 12 MB open), every dump came back empty, and rows reported "app not running" and "first-line nodes
# 0" about an app that was alive the whole run. It is the last dump of the run, which in every row here is the one the row
# just took; when a row's evidence names a dump, this is the dump whose outcome is being read.

term_text() { # $1 = dump name : the terminal pane's own visible text
  # The pane draws on a canvas, so the only reading of what the remote shell printed is the accessibility node it
  # exposes (TerminalPane.onInitializeAccessibilityNodeInfo): class app.keyport.ide.TerminalPane, one text attribute
  # holding the visible rows. Returns 1 when that node is not on the screen (a build without it, or a panel that is
  # not open), so the caller can say NO-SIGNAL instead of claiming the shell printed nothing.
  python3 - "$OUT/$1.xml" <<'PYT'
import sys
import xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    sys.exit(1)
for n in root.iter('node'):
    if n.get('class') == 'app.keyport.ide.TerminalPane':
        print(n.get('text') or '')
        sys.exit(0)
sys.exit(1)
PYT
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
ROWLOG=0    # the log's length at the end of the previous row: the start of this row's own window
helper_crashes(){ grep -E "Fatal signal|FATAL EXCEPTION" "$OUT/logcat-full.txt" | wc -l; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
res() { # id feature ok evidence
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
    crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat at ${CRASH_AT:-unknown}, inside this row's window (which began at ${WIN_AT:-unknown}); $4"; }
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; ROWLOG=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; ROWLOG=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
}
resrem() { # id feature evidence : THE APP'S TASK WAS TAKEN AWAY, WHICH IS NOT THE APP DYING.
  # Run 48340840561's ALL row injected 1000 of 1000 events, monkey reported no crash and the log names the task being
  # removed, and the row still read "app not running" because the emitter's liveness gate can only see a process or no
  # process. A removal is its own state: this emitter reports it as MANUAL, never PASS (nothing here proved the app would
  # have survived), and a crash or an ANR in this row's window is still a FAIL, because a removal explains a missing
  # process and never a crash.
  local r=MANUAL ev="$3"
  if crashed; then r=FAIL; ev="$ev; a crash or ANR of the app is in this row's window at ${CRASH_AT:-unknown} (the window began at ${WIN_AT:-unknown})"; fi
  echo "| $1 | $2 | $r | $ev |" >> "$OUT/results.md"; echo "$1 $r $ev"; ROWLOG=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
}
setting_value() { # $1 = dump name, $2 = the label : the value the Settings overlay renders after that label
  # Settings renders a label node and a value node ("Word wrap" then ON/OFF, "Font size" then 14), so the value is the
  # next text node in document order. Prints nothing when the overlay is not on screen, which the row then reports.
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re, sys
try:
    x = open(sys.argv[1], errors="ignore").read()
except OSError:
    print(""); raise SystemExit(0)
t = [m.group(1) for m in re.finditer(r'text="([^"]*)"', x)]
for i, v in enumerate(t):
    if v.strip() == sys.argv[2]:
        # The stepper renders an EMPTY text node between the label and its value ("Font size", "", "16"), so the next
        # node is not the value: the next node that has text is. Word wrap happens to have no gap, which is why the
        # same helper read it and reported 'none' for the font size.
        nxt = next((t[j].strip() for j in range(i + 1, len(t)) if t[j].strip()), "")
        print(nxt); raise SystemExit(0)
print("")
PYX
}
folder_why() { # the reason the project is not open, WITHOUT emitting a row; prints nothing when it is open
  # The tree rows below have a second fact to report (the file is not in the tree) and still owe exactly one row per id,
  # so they take the diagnosis from here and write it into their own row. A gate that both answers and emits cannot be
  # composed with another finding without producing two rows for one id - which is what run 48192680555 did.
  [ "$FOLDER_OK" = 1 ] && return 0
  # The two ways a row can measure nothing are different findings: the OS refused the folder, or the picker never got
  # there. A single "not open" would send the next reader to the app for a tap that missed. The third way - a walk that
  # stopped at a named step - is the one run 48203995910 could not tell apart from a refusal, so it is named first.
  if [ -n "${FOLDER_STOP:-}" ]; then printf 'the folder walk stopped at %s: %s (the walk is checkpointed and USE THIS FOLDER is never tapped unless the breadcrumb shows kpproj)' "$FOLDER_STOP" "${FOLDER_STOP_WHY:-no reason was recorded}"
  elif [ "${REF:-0}" -gt 0 ]; then printf 'the picker refused the folder (Can'"'"'t use this folder)'
  else printf 'the picker never reached the project and no refusal appeared either, so the taps missed'; fi
}
folder_gate() { # $1 = row id, $2 = feature : 0 when the project is open, else NO-SIGNAL naming which way it failed, 1
  [ "$FOLDER_OK" = 1 ] && return 0
  local why; why=$(folder_why)
  resn "$1" "$2" "the project never opened, so nothing below was measured - $why (refusal nodes: ${REF:-0}, project files in the tree: ${PROJ:-0}, see 93-folder.png)"
  return 1
}
resn() { # id feature evidence : PRECONDITION. The row ran and could not reach the feature; never a PASS, never a FAIL on the feature.
  # The app's state goes into the evidence: a NO-SIGNAL that ends with the app gone is a different finding from one that
  # ends with it running, and without the reading nobody can tell which one they are looking at.
  # But a failed pidof is only a death certificate when the screen was readable. In 48167159951 both failed together - the
  # dumper crashed and adb dropped calls under the load - and "app not running" was written about a live process. So when
  # the row's own dump also failed, the app's state is unknown here, not dead.
  # A ROW THAT COULD NOT REACH ITS SUBJECT WRITES NO-SIGNAL AND NOTHING ELSE. This wrote FAIL when the app was dead and the
  # screen was readable, and forced FAIL on any crash anywhere in the run's log - which in run 48225957126 turned five
  # NO-SIGNAL rows into product FAILs about a drawer that never opened: F03, F09-FIND-FILES, R09-REPLACE, TABS-NINTH and
  # TREE. The app's state stays in the evidence; it no longer decides the verdict, and the crash test is not run at all,
  # because a row that measured nothing has no reading of the feature to be red about.
  # THE CAPTURE MUST FIRE EVEN WHEN THIS ROW WRITES NO-SIGNAL. This row does not judge the app, but its window is the last
  # place a crash can be seen before ROWLOG moves past it: without this call a NO-SIGNAL row swallows the first ANR of the
  # run, the next row's window starts after it, and ANR-TRACE then reports "no crash or ANR was seen" in a run whose log
  # carries one - the same defect shape as the ALL baseline, one row smaller.
  crashed >/dev/null 2>&1 || true
  local r=MANUAL a=yes; alive || { a=no; dump_last_ok || a="unknown (pidof failed while the dump was failing)"; }
  echo "| $1 | $2 | $r | NO-SIGNAL: $3 (app alive at row end: $a) |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; ROWLOG=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
}
anr_capture_once() { # $1 = the log line this row's window starts at
  # THE TRACE WAS NEVER PULLED IN THE RUN THAT ANRED. /data/anr is read only by ALL and ANR-REPLAY, and only when they see
  # an ANR newer than their own baseline - and both run at the end, after the monkey stream. Run 48225957126 ANRed at
  # 04:59:53, both baselines already contained it by the time they ran, their count came back zero, and ALL printed "no
  # crash, no new ANR" in the same run whose log carries the ANR. The pull never happened and the stack is gone.
  # This captures it the first time any row sees a crash, at that moment, and records which dump the run was reading.
  [ -e "$OUT/anr-capture/.done" ] && return 0
  mkdir -p "$OUT/anr-capture" 2>/dev/null || true
  ANR_TRACE_FROM="$1"; ANR_TRACE_WHY=$(dump_last_name 2>/dev/null || true)
  # Only an emulator this run booted: adb root is not something to do to somebody's own device, and it is not taken here
  # either - it was taken at the top of the run, before the log stream, because taking it now restarts adbd and ends the
  # capture this row's own window is read from.
  local prc=1
  if [ "$DEVROOT" = yes ]; then
    adb pull /data/anr/. "$OUT/anr-capture" >/dev/null 2>&1; prc=$?
  fi
  # THE GUARD IS SET BY THE CAPTURE SUCCEEDING, NOT BY THE ATTEMPT STARTING. It used to be written before the pull, so a
  # failed pull burned the once-per-run capture: the next ANR in the same run found .done and never tried again, and the
  # row then reported an empty capture as the run's only answer.
  [ "$prc" = 0 ] && : > "$OUT/anr-capture/.done"
  ANR_TRACE_PULL=$prc
  # THE PULL TAKES EVERY TRACE THE DEVICE KEPT, INCLUDING EARLIER RUNS'. /data/anr is a directory, not a queue: filter by
  # the run's own start and set the rest aside, so the row can say "5 traces, 2 from this run" instead of counting five and
  # implying all five are this ANR's.
  mkdir -p "$OUT/anr-capture/older" 2>/dev/null || true
  ANR_TRACE_OLDER=0
  for _f in "$OUT"/anr-capture/*; do
    [ -f "$_f" ] || continue
    case "$_f" in *.done|*/older/*|*/INDEX.txt) continue;; esac
    if [ -n "${LOGSTART:-}" ] && [ "$(stat -c %Y "$_f" 2>/dev/null || echo 0)" -lt "$LOGSTART" ]; then
      mv "$_f" "$OUT/anr-capture/older/" 2>/dev/null && ANR_TRACE_OLDER=$((ANR_TRACE_OLDER+1))
    fi
  done
  ANR_TRACE_N=$(ls "$OUT/anr-capture" 2>/dev/null | grep -v -e '^\.done$' -e '^older$' -e '^INDEX.txt$' | wc -l | tr -d ' ')
  printf 'captured at log line %s (dump on screen: %s), crash at %s\n' "$ANR_TRACE_FROM" "${ANR_TRACE_WHY:-unknown}" "${CRASH_AT:-unknown}" > "$OUT/anr-capture/INDEX.txt" 2>/dev/null || true
  return 0
}
anr_trace_row() { # ALWAYS EMITTED: the run either holds the trace of the crash it saw, or it says why it holds none
  # It must not depend on the ALL or ANR-REPLAY baselines: those two read an ANR count that has already moved past the
  # crash by the time they run, which is the defect this row exists to remove.
  dump_last_consume; SAF_REASON=""; SAF_RESET=""; SAF12=""
  # THE COUNT IS COMPUTED BEFORE THE BRANCH, NOT AFTER IT. It was computed below the early return, so the clean-trace
  # row - the one this text exists for - read an empty value and its cell ended in a bare "; " (run 48261630647's
  # ANR-TRACE row, which says "nothing to capture;" and then nothing). A cell that names a count it never computed is
  # the same shape as the rows this patch is about.
  local ns nsids nstext
  ns=$(grep -c "NO-SIGNAL:" "$OUT/results.md" 2>/dev/null || true); ns=${ns:-0}
  nsids=$(grep -oE '^\| [A-Za-z0-9_.-]+ \|[^|]*\| [A-Z]+ \| NO-SIGNAL:' "$OUT/results.md" 2>/dev/null | awk '{print $2}' | tr '\n' ' ' | sed 's/ *$//')
  nstext="this run reports $ns NO-SIGNAL row(s)${nsids:+ ($nsids)}, so a clean trace is only as good as the rows that reached the trigger"
  if [ ! -e "$OUT/anr-capture/.done" ]; then
    # NOT A PASS. This branch means the capture never ran: no crash, no ANR, no file, and therefore no reading of the
    # thing this row exists to measure. It said PASS with "nothing to capture" until now, which is the same shape as the
    # other vacuous rows: a row certifying a capture it never attempted, on a run where the ANR may simply have been
    # out of reach (48237489497 passed this row while every R01B row was NO-SIGNAL). It is a NO-SIGNAL naming what was
    # not captured and what the row therefore cannot say. It is not INFO either: INFO is for a reading that stands on
    # its own, and an empty capture is the absence of a reading, not a weaker one.
    resn ANR-TRACE "the trace of the first crash or ANR the run saw is captured in the run that saw it" "no crash or ANR of $PKG was seen in this run, so nothing was captured and this row has no reading of the capture - whether a trace would have been pulled had one occurred is not something this run measured; $nstext"
    return
  fi
  local n=${ANR_TRACE_N:-0}
  # A CLEAN TRACE ON A RUN THAT NEVER REACHED ITS TRIGGER IS NOT EVIDENCE THE ANR IS GONE. Run 48237489497's ANR-TRACE
  # passed with "no crash or ANR was seen" while every R01B row was NO-SIGNAL because the 12 MB tab never opened - the run
  # that would have produced the ANR never got there. The run's NO-SIGNAL count and ids go in the cell, so a clean trace
  # cannot be quoted without what did not run standing next to it.
  ANRROW=1
  local pull=${ANR_TRACE_PULL:-unknown} older=${ANR_TRACE_OLDER:-0} rd rc
  # WHAT THE TRACE SAYS, NOT HOW MANY FILES ARRIVED. The reader opens the section Android wrote for this app - matched on
  # the trace's own "Cmd line:" - and reads the main thread: its state line, its frames, and any lock line with the holder
  # named in the same file. Until now this row counted files, so a green ANR-TRACE meant "something landed in the artifact"
  # and every green ANR row in this repo's history says only that.
  # ANR_TRACE_READER lets a host-side test drive this row against a fixture without a device; the run never sets it.
  rd=$(python3 "${ANR_TRACE_READER:-$(dirname "$0")/anr_trace_read.py}" --dir "$OUT/anr-capture" --pkg "$PKG" 2>&1); rc=$?
  # THE TRACE IS WRITTEN WHEN THE TIMEOUT IS DECLARED, five seconds after the input arrived. It shows where the main thread
  # was at that moment. It does not contain the dispatch that hung, the key code, or the five seconds - those are the
  # logcat line. The cell says so, because a green row must not be read as having seen the stall.
  local limits="the trace is written when the timeout was declared, five seconds after the input arrived: it shows where the main thread was at that moment, and it cannot show the dispatch that hung, its key code, or the five seconds - those are the logcat line"
  case $rc in
    0) res ANR-TRACE "the trace of the first crash or ANR the run saw is read, and says what the app was doing when the timeout was declared" 1 "$rd. $n trace file(s) from this run (pull exit $pull, $older older set aside), captured at the first crash while the run was reading dump ${ANR_TRACE_WHY:-unknown} (crash at ${CRASH_AT:-unknown}, that row's window began at ${WIN_AT:-unknown}); $limits; $nstext" ;;
    2) resn ANR-TRACE "the trace of the first crash or ANR the run saw is read, and says what the app was doing when the timeout was declared" "$rd. The capture ran (pull exit $pull, $n file(s) from this run, $older older set aside) and produced no section for $PKG, so this row has no reading of the app's main thread; $nstext" ;;
    *) res ANR-TRACE "the trace of the first crash or ANR the run saw is read, and says what the app was doing when the timeout was declared" 0 "$rd. $n trace file(s) from this run (pull exit $pull, $older older set aside); $nstext" ;;
  esac
  ANRROW=0
}

# ===== ANR-INDUCE: make the hang happen instead of waiting for it =====
# THE ARM ABOVE WAITS. ANR-REPLAY replays a monkey stream and hopes the defect appears; on run 48817743039 it did not, and the
# row said so honestly and measured nothing about the hang. This row drives the condition instead: a document large enough
# that a full reflow costs seconds, a forced reflow, and a key dispatched into the main thread while it is busy.
#
# THE MEASUREMENT IS THE DEVICE'S CLOCK AND THE APP'S OWN KEY LOG, NOT THE DURATION OF AN ADB CALL. Two instruments were tried
# and both were wrong. Frame statistics (until run 48851744194) report the gap between two presents and were read across every
# pid, so a SystemUI gap of 92157ms was reported as this app's block while the app's own longest gap was 909ms, and a dump
# inside that interval showed the app's main thread idle in __epoll_pwait. The duration of `input keyevent` (until run
# 48866677683) read 26ms on an idle app, which is adb latency and not a dispatch wait: the app logged both actions of that key
# 6ms apart, so the call returns when the event is queued. What is left is the thing the defect is actually made of: the time
# between the key being injected and the app's own main thread logging that it handled it. The reference is printed by the
# same adb shell that injects the key, so no adb round trip sits inside the measurement, and the app's own `dpad-key` line is
# the other end. Both are on the device clock.
#
# THE THRESHOLD IS STILL HALF THE DISPATCH BUDGET. "Input dispatching timed out" means the main thread did not service the
# dispatch for five seconds, so the row counts the main thread as able to produce the defect only when one key is handled
# 2500ms or more after it was injected, and the cell prints the wait, the app's own line for that key, and the idle floor the
# instrument resolves on this device.
#
# THE LADDER raises the load rather than changing it, and the cell names the rung that qualified and the wait it read. Three
# rungs, the top being 24 MB plus a wrap toggle: if that cannot hold a key for 2.5s the row says so and reports NO-SIGNAL
# naming the best wait it measured, which is a finding about this app and not a shrug.
#
# THE INSTRUMENT IS PROVED BEFORE IT IS USED, AND THE CONTROL CAN FAIL. The app is frozen with SIGSTOP and SIGCONT is fired
# from a background process at 3000ms, so the app cannot log the key until it is resumed: the app's own line must then read at
# or over the 2500ms bar. The control fails two ways - the app logs no line at all for that key, or the line lands at the
# reference time because the freeze never took - and either way the row reports the instrument as unproved instead of
# reporting every rung as "no block". The 3000ms is under the framework's 5000ms budget on purpose: the control must not raise
# the dialog it exists to measure.
anr_pid() { adb shell pidof $PKG 2>/dev/null | tr -d '\r' | awk '{print $1}'; }
anr_pids() { # $1 = this row's first logcat line; the app's pids NOW, plus any it started as inside this row's window
  # RESOLVED AT EVERY READ, NOT ONCE PER ROW. Run 48894953072 kept a pid list taken at row start and the app restarted before
  # the rungs - the keys it handled at 00:04:29 and 00:04:44 were logged by pid 1588 while the list held only 718 - so three
  # rungs with a real 25ms line in the log read as "no dpad-key line" and the row reported a wait of 0ms. The list is the pid
  # running now plus any pid the app started as inside this row's window, and it is rebuilt before every measurement.
  { adb shell pidof $PKG 2>/dev/null | tr -d '\r' | tr ' ' '\n'
    tail -n +"$((${1:-0}+1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -oE 'Start proc [0-9]+:app\.keyport\.ide/' | grep -oE '[0-9]+'
  } | grep -E '^[0-9]+$' | sort -u | tr '\n' ' '
}
# A FROZEN APP THAT IS NOT RESUMED POISONS EVERY ROW BEHIND IT. The control stops the app's main process with SIGSTOP, so the
# resume cannot live on the success path alone: it is a trap on EXIT, INT and TERM as well as an explicit resume, and the row
# verifies the app is alive and its main thread is not in state T before it writes anything. A resume that cannot be verified
# is not a row: the process underneath may still be stopped, so the row says so and the script stops (exit 2) rather than
# measuring every row behind it against an app that is not running its own code.
ANR_FROZEN=""
anr_trap_resume() {
  if [ -n "$ANR_FROZEN" ]; then adb shell kill -CONT "$ANR_FROZEN" >/dev/null 2>&1 || true; ANR_FROZEN=""; fi
  return 0
}
trap anr_trap_resume EXIT INT TERM
anr_resume() { # resume the app if a control froze it; prints "resumed state=<s>", "not frozen", or why it could not be verified
  local pid st
  if [ -z "$ANR_FROZEN" ]; then echo "not frozen"; return 0; fi
  pid=$ANR_FROZEN
  adb shell kill -CONT "$pid" >/dev/null 2>&1 || true
  ANR_FROZEN=""
  st=$(adb shell cat "/proc/$pid/stat" 2>/dev/null | tr -d '\r' | awk '{print $3}')
  if [ -z "$st" ]; then echo "pid $pid is gone or its /proc/$pid/stat could not be read after SIGCONT, so whether it is still frozen is not known"; return 1; fi
  if [ "$st" = T ]; then echo "pid $pid is still in state T after SIGCONT"; return 1; fi
  echo "resumed state=$st"
  return 0
}
anr_unstick() { # a previous run that died can leave the app stopped; resume it and verify, or say why not
  # A SIGKILL OF THE SCRIPT BYPASSES THE TRAP THAT RESUMES THE APP, so a row can start with the app still in state T and every
  # measurement after it would be of a process that is not running its own code. A stopped app at row start can only have come
  # from a run that died, so resuming it is never wrong - and it makes the failure self-healing instead of one lost artifact.
  local pid st
  pid=$(anr_pid); [ -n "$pid" ] || { echo "no app on the device"; return 1; }
  st=$(adb shell cat "/proc/$pid/stat" 2>/dev/null | tr -d '\r' | awk '{print $3}')
  [ -n "$st" ] || { echo "the app's /proc/$pid/stat could not be read, so whether it is stopped is not known"; return 1; }
  [ "$st" = T ] || { echo "not stopped state=$st"; return 0; }
  adb shell kill -CONT "$pid" >/dev/null 2>&1 || true
  st=$(adb shell cat "/proc/$pid/stat" 2>/dev/null | tr -d '\r' | awk '{print $3}')
  if [ -z "$st" ] || [ "$st" = T ]; then echo "pid $pid was found in state T at row start and SIGCONT did not take it out of T"; return 1; fi
  echo "resumed a stopped pid $pid at row start, now state=$st"
  return 0
}
anr_key_ref() { # $1 = key code; injects the key in the SAME shell that prints the device clock and prints that clock line
  # THE REFERENCE AND THE INJECTION ARE ONE SHELL. Read separately, the adb round trip between them would sit inside the
  # measurement, which is how a 26ms idle floor got read as a dispatch wait.
  adb shell "date +'%m-%d %H:%M:%S.%3N'; input keyevent $1" 2>/dev/null | head -1 | tr -d '\r'
}
anr_key_line_ms() { # $1 = device reference, $2 = key code, $3 = app pid(s): "ms|<the app's own line>" or "none|<why>"
  # THE OTHER END OF THE MEASUREMENT IS THE APP'S OWN LOG LINE, printed verbatim so a reader can check the subtraction.
  # No line at all is not a zero and not a pass: it is a reading that could not be made, and the reason names the key code
  # and the reference. The subtraction itself lives in anr_keyline.py so it can be tested on its own (--self-test), and the
  # host checks run that self-test.
  python3 "${ANR_KEYLINE:-$(dirname "$0")/anr_keyline.py}" --log "$OUT/logcat-full.txt" --ref "$1" --key "$2" --pids "${3:-}" 2>&1
}
anr_fw_line() { # $1 = the device reference; the framework's own dispatch-timeout line at or after it, or nothing
  # THE VERDICT'S OWN EVIDENCE, read from the same window as the app line, so a run where the framework declared the app
  # unresponsive is never reported as an instrument with nothing to say.
  awk -v ref="$1" 'substr($0,1,18) >= ref && /Input dispatching timed out/ {print}' "$OUT/logcat-full.txt" 2>/dev/null \
    | tail -1 | sed 's/^[0-9-]* [0-9:.]* *[0-9]* *[0-9]* *[A-Z] *//' | cut -c1-240
}
anr_key_wait_read() { # $1 = reference, $2 = key code, $3 = pid(s), $4 = seconds: "ms|<app line>" | "fw|<framework line>" | "none|<why>"
  # THE READ WAITS, AND STOPS ON EITHER END. Run 48884218080 read the log once, half a second after the reference, so every rung
  # read "the app logged no dpad-key line" while the control - which waits for its 3s SIGCONT first - found its line at 3017ms.
  # A wait longer than half a second was reported as no reading at all: the instrument going blind on the case it exists to
  # catch. The poll watches both ends and stops on whichever appears first, because in the hang the app may never log at all
  # and the framework's own line is then the verdict. The window is 10s against the framework's 5000ms budget, so a declaration
  # always falls inside it with margin, and the cell says both numbers.
  local i out fw
  for i in $(seq 1 $(( ${4:-10} * 2 ))); do
    out=$(anr_key_line_ms "$1" "$2" "$3")
    case "$out" in
      none*)
        fw=$(anr_fw_line "$1")
        if [ -n "$fw" ]; then printf 'fw|%s\n' "$fw"; return 0; fi
        sleep 0.5 ;;
      *) printf '%s\n' "$out"; return 0 ;;
    esac
  done
  printf 'none|%s (the poll waited %ss, against the framework 5000ms budget, and no framework line appeared either)\n' "${out#none|}" "${4:-10}"
}
anr_ctl_ms() { # $1 = app pid(s): freeze the app, SIGCONT from a background process at 3000ms, measure the same way
  local pid out kp
  pid=$(anr_pid); [ -n "$pid" ] || { echo "none|there was no app on the device to freeze"; return; }
  adb shell kill -STOP "$pid" >/dev/null 2>&1 || { echo "nofreeze|kill -STOP failed on pid $pid, so the app was never stopped"; return; }
  ANR_FROZEN=$pid
  ( sleep 3; adb shell kill -CONT "$pid" >/dev/null 2>&1 ) & kp=$!
  out=$(anr_key_ref 20)
  wait "$kp" 2>/dev/null || true
  sleep 0.6
  anr_key_wait_read "$out" 20 "${1:-}" 10
}
anr_stall_read() { # $1 = first logcat line, $2 = the app's current pid: "stallpid frames foreignpid foreignms foreignname"
  # THE APP'S OWN STALL, FROM THE APP'S OWN MAIN THREAD, AS CORROBORATION. Choreographer prints "Skipped N frames!" from the
  # thread that missed them, so N is a frame count and not a duration: the cell says "N frames, about N x 16.7ms" and never
  # "N ms". No such line in the window is a reading that could not be made - the app's main thread reported no missed frame -
  # and the cell says that instead of 0. The foreign maximum is printed so the filter can be checked rather than trusted: it is
  # the largest frame gap in the same window belonging to another process, named where the log names it, and it is never used
  # as this app's number.
  python3 - "$OUT/logcat-full.txt" "$1" "${2:-}" <<'PYB'
import re, sys
path, start, cur = sys.argv[1], int(sys.argv[2] or 0), (sys.argv[3] or '').strip()
app, names = set(), {}
try:
    lines = open(path, errors='replace').read().splitlines()
except OSError:
    lines = []
for line in lines:
    m = re.search(r'Start proc (\d+):([^/ ]+)/', line)
    if m:
        names[m.group(1)] = m.group(2)
        if m.group(2) == 'app.keyport.ide':
            app.add(m.group(1))
if cur:
    app.add(cur)
stall, foreign = ('-', 0), ('-', 0.0)
for i, line in enumerate(lines, 1):
    if i <= start:
        continue
    m = re.match(r'\S+ \S+ +(\d+) +(\d+) [VDIWEF] Choreographer: Skipped (\d+) frames', line)
    if m and m.group(1) in app:
        n = int(m.group(3))
        if n > stall[1]:
            stall = (m.group(1), n)
    m2 = re.search(r'EGL_emulation: app_time_stats:.*max=([0-9.]+)ms', line)
    if m2:
        pid = line.split()[2]
        if pid not in app and float(m2.group(1)) > foreign[1]:
            foreign = (pid, float(m2.group(1)))
print(stall[0], stall[1], foreign[0], (int(foreign[1]) if foreign[0] != '-' else '-'),
      (names.get(foreign[0], 'another process') if foreign[0] != '-' else '-'))
PYB
}
anr_induce_row() {
  local BUDGET=5000 HALF=2500 idle ctl lat best=0 bestrung="" rung=0 timedout="" rd rc limits noopen="" doc12=0
  local R1="12 MB document + wrap toggle" R2="12 MB document + two back-to-back rotates" R3="24 MB document + wrap toggle"
  local APID APIDS ref out idle_ev ctl_ev lat_ev bestev rs un UNNOTE="" stalls foreign pt mark2 w nolines="" fwline wnote mark0 bestnote idlefw=0 KLSHAPE rungnotes=""
  # FWOVER is "far over the bar" for the one case where the ceiling is not a number this row measured: the framework itself
  # declared the app unresponsive while it was frozen. It is a constant so the cell never carries a bare magic number.
  local FWOVER=99999 fwseen=0
  dump_last_consume; SAF_REASON=""; SAF12=""
  mark0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
  APID=$(anr_pid); APIDS=$(anr_pids "$mark0")
  un=$(anr_unstick)
  case "$un" in
    "not stopped"*) UNNOTE="" ;;
    "resumed"*) UNNOTE="; the app was found stopped at row start (state T, left by an earlier run that died) and was resumed before the measurement ($un)" ;;
    *) UNNOTE="; the app's state at row start could not be verified ($un)" ;;
  esac
  # WHICH BUILD SHAPE CARRIES THE PER-KEY LOG. A build that logs every key says so once at startup; without that line a key
  # other than DPAD_DOWN or DPAD_UP has no line in it at all, and "the key never arrived" and "this APK cannot see that key"
  # would print the same words. The cell carries which one it has.
  if grep -q 'key-log=all' "$OUT/logcat-full.txt" 2>/dev/null; then
    KLSHAPE="this build writes the per-key line for every key (key-log=all in its own startup log)"
  else
    KLSHAPE="this build writes the per-key line for the DPAD pair only (no key-log=all line in its log), so a key other than DPAD_DOWN or DPAD_UP has no line in it"
  fi
  # THE IDLE FLOOR: what this instrument resolves on this device, measured the same way as everything else.
  APIDS=$(anr_pids "$mark0"); ref=$(anr_key_ref 20)
  out=$(anr_key_wait_read "$ref" 20 "$APIDS" 10); idle=${out%%|*}; idle_ev=${out#*|}
  # A framework line on an IDLE app is a finding of its own, not a floor: it says the app was already unresponsive before any load
  # was applied, so it is reported as such rather than being subtracted from anything.
  case "$idle" in
    fw*) idle_ev="${idle_ev}"; idlefw=1; idle=none ;;
  esac
  if [ "$idle" = none ]; then
    # THE FRAMEWORK LINE LEADS WHEN IT IS THERE. A cell whose first clause says "the app logged no line" and whose explanation
    # comes second is the shape that cost us a night: a reader stops at the first clause. When the framework declared the app
    # unresponsive, that is the headline and the missing app line is the consequence.
    if [ "$idlefw" = 1 ]; then
      resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "the framework raised its own 'Input dispatching timed out' line on an app with no load on it at all, before any rung ran: $idle_ev. The app's own line for key code 20 never came, so there is no wait to report - and the framework line is not a wait this row measured, it is the framework's own verdict; this row has no reading of the hang${UNNOTE}"
    else
      resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "the app logged no line for the key this row dispatches (key code 20, DPAD_DOWN) after the device reference $ref on pid(s) ${APIDS:-none}, so the instrument has no other end to measure to: $idle_ev; this row has no reading of the hang${UNNOTE}"
    fi
    return
  fi
  # THE CONTROL, AND IT CAN FAIL: a frozen app cannot log the key until SIGCONT, so its own line must read at or over the bar.
  APIDS=$(anr_pids "$mark0")
  out=$(anr_ctl_ms "$APIDS"); ctl=${out%%|*}; ctl_ev=${out#*|}
  # THE FRAMEWORK LINE WHILE FROZEN IS THE STRONGEST CEILING THERE IS: the framework itself declared the app unresponsive, so the
  # instrument cannot be blind to a freeze. It is counted as far over the bar rather than parsed as a number.
  case "$ctl" in
    fw*) ctl_ev="the framework declared the app unresponsive while it was frozen: ${ctl_ev}"; ctl=$FWOVER ;;
  esac
  rs=$(anr_resume)
  case "$rs" in
    resumed*|"not frozen") : ;;
    *)
      resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "the control froze the app (pid ${APID}) and the resume could not be verified: $rs. The app underneath may still be stopped, so this row has no reading of the hang, and the script stops here rather than measuring every row behind it against a process that is not running its own code"
      printf '\nANR-INDUCE: the run stops here because the app could not be proved resumed: %s\n' "$rs" >> "$OUT/results.md"
      kill $LCPID 2>/dev/null
      exit 2 ;;
  esac
  case "$ctl" in
    none|nofreeze)
      resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "the instrument could not be proved on this device: with the app (pid ${APID}) frozen for 3000ms and SIGCONT fired at 3000ms, $ctl_ev; the idle floor was ${idle}ms and the app was resumed and read $rs, and the ladder was not run${UNNOTE}"
      return ;;
  esac
  if [ "$ctl" -lt "$HALF" ]; then
    resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "the instrument could not be proved on this device: the app (pid ${APID}) was frozen for 3000ms and its own line for the key still came ${ctl}ms after the reference ($ctl_ev), under the ${HALF}ms bar - a freeze did happen and this measurement did not see it, so no rung's wait would mean anything; the idle floor was ${idle}ms and the app was resumed and read $rs${UNNOTE}"
    return
  fi
  # THE WINDOW FOR THE CORROBORATION STARTS AFTER THE CONTROL, so the 3s freeze the control imposes is not read back as a stall
  # one of the rungs produced.
  mark=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
  # RUNG 1: the key is injected 200ms into the wrap toggle's reflow rather than after it.
  if saf_open big12.txt 4; then doc12=1
    ( adb shell input keycombination $ALT ${K[z]} >/dev/null 2>&1 ) & pt=$!
    sleep 0.2
    APIDS=$(anr_pids "$mark0")
    ref=$(anr_key_ref 20)
    out=$(anr_key_wait_read "$ref" 20 "$APIDS" 10)
    case "$out" in
      fw*) lat=none; lat_ev="the framework declared the app unresponsive before any app line: ${out#fw|}"; fwseen=1 ;;
      none*) lat=none; lat_ev="${out#none|}" ;;
      *) lat=${out%%|*}; lat_ev=${out#*|} ;;
    esac
    wait "$pt" 2>/dev/null || true
    rung=1
    if [ "$lat" != none ] && [ "$lat" -gt "$best" ]; then best=$lat; bestrung=$R1; bestev=$lat_ev; fi
    if [ "$lat" = none ]; then nolines="$nolines rung 1 ($R1): $lat_ev;"
    else rungnotes="$rungnotes rung 1 ($R1) was handled by the app ${lat}ms after its reference $ref (${lat_ev});"; fi
  else
    noopen="$noopen rung 1 could not open big12.txt: ${SAF_REASON:-the picker recorded no reason};"
  fi
  if [ "$best" -lt "$HALF" ] && [ "$doc12" = 1 ]; then
    # RUNG 2 ROTATES THE DOCUMENT RUNG 1 OPENED, so it runs only when that document is on screen. Rotating a screen with no
    # document on it would measure a key waiting behind something else and report it as this document's reflow.
    ( adb shell settings put system user_rotation 1 >/dev/null 2>&1 ) & pt=$!
    sleep 0.2
    APIDS=$(anr_pids "$mark0")
    ref=$(anr_key_ref 20)
    out=$(anr_key_wait_read "$ref" 20 "$APIDS" 10)
    case "$out" in
      fw*) lat=none; lat_ev="the framework declared the app unresponsive before any app line: ${out#fw|}"; fwseen=1 ;;
      none*) lat=none; lat_ev="${out#none|}" ;;
      *) lat=${out%%|*}; lat_ev=${out#*|} ;;
    esac
    wait "$pt" 2>/dev/null || true
    adb shell settings put system user_rotation 0 >/dev/null 2>&1; sleep 2
    rung=2
    if [ "$lat" != none ] && [ "$lat" -gt "$best" ]; then best=$lat; bestrung=$R2; bestev=$lat_ev; fi
    if [ "$lat" = none ]; then nolines="$nolines rung 2 ($R2): $lat_ev;"
    else rungnotes="$rungnotes rung 2 ($R2) was handled by the app ${lat}ms after its reference $ref (${lat_ev});"; fi
  fi
  if [ "$best" -lt "$HALF" ] && [ "$doc12" = 0 ]; then
    noopen="$noopen rung 2 was not run because rung 1's document was never on screen to rotate;"
  fi
  if [ "$best" -lt "$HALF" ]; then
    python3 - <<'PYX'
open('/tmp/big24.txt','w').write(''.join('line of text %d abcdefghijklmnopqrstuvwxyz\n' % i for i in range(800000)))
PYX
    adb push /tmp/big24.txt /sdcard/Download/big24.txt >/dev/null 2>&1
    if saf_open big24.txt 6; then
      ( adb shell input keycombination $ALT ${K[z]} >/dev/null 2>&1 ) & pt=$!
      sleep 0.2
      APIDS=$(anr_pids "$mark0")
      ref=$(anr_key_ref 20)
      out=$(anr_key_wait_read "$ref" 20 "$APIDS" 10)
      case "$out" in
        fw*) lat=none; lat_ev="the framework declared the app unresponsive before any app line: ${out#fw|}"; fwseen=1 ;;
        none*) lat=none; lat_ev="${out#none|}" ;;
        *) lat=${out%%|*}; lat_ev=${out#*|} ;;
      esac
      wait "$pt" 2>/dev/null || true
      rung=3
      if [ "$lat" != none ] && [ "$lat" -gt "$best" ]; then best=$lat; bestrung=$R3; bestev=$lat_ev; fi
      if [ "$lat" = none ]; then nolines="$nolines rung 3 ($R3): $lat_ev;"
      else rungnotes="$rungnotes rung 3 ($R3) was handled by the app ${lat}ms after its reference $ref (${lat_ev});"; fi
    else
      noopen="$noopen rung 3 could not open big24.txt: ${SAF_REASON:-the picker recorded no reason};"
    fi
  fi
  adb shell settings put system user_rotation 0 >/dev/null 2>&1
  # THE FRAMEWORK'S OWN LINE IS THE VERDICT; THE APP'S OWN LINE IS THE WAIT MEASUREMENT. They are not interchangeable, and the
  # ordering matters in the one case where the app is killed by the ANR and logs nothing at all: a run with "Input dispatching
  # timed out ... Waited 5000ms for KeyEvent" and no dpad-key line is the hang OBSERVED, with the trace as its evidence - not a
  # blind instrument. The no-line sentence is for a run where the framework line is absent too.
  fwline=$(tail -n +"$((mark+1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 'Input dispatching timed out' | sed 's/^[0-9-]* [0-9:.]* *[0-9]* *[0-9]* *[A-Z] *//' | cut -c1-240)
  if [ "$fwseen" = 1 ] && [ -z "$fwline" ]; then fwline="${lat_ev#the framework declared the app unresponsive before any app line: }"; fi
  if [ -n "$fwline" ]; then timedout=1; fi
  if [ "$best" -ge "$HALF" ] || [ -n "$timedout" ]; then
    mark2=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
    adb shell input keyevent 20 >/dev/null 2>&1; adb shell input keyevent 20 >/dev/null 2>&1; sleep 8
    w=$(tail -n +"$((mark2+1))" "$OUT/logcat-full.txt" 2>/dev/null)
    if printf '%s\n' "$w" | grep -q 'Input dispatching timed out'; then timedout=1; fi
    crashed || true    # an ANR here is this row's subject, not its verdict, and the capture fires on this line
  fi
  read -r stallpid stalln forpid forms forname <<< "$(anr_stall_read "$mark" "$APID")"
  if [ "$stallpid" = "-" ] || [ "$stalln" = 0 ]; then
    stalls="the app's main thread logged no Choreographer stall in this window (it reports one only past 30 skipped frames, so its silence is a floor of about 500ms, not a reading of zero)"
  else
    stalls="the app's own Choreographer report read $stalln frames on pid $stallpid, about $(( stalln * 1000 / 60 ))ms at 16.7ms a frame"
  fi
  if [ -n "$bestev" ]; then bestnote="the app's own line: $bestev"; else bestnote="no rung produced an app line for its key"; fi
  foreign=""
  if [ "$forpid" != "-" ]; then
    foreign="; the largest frame gap in the same window belongs to another process and was not used as this app's: pid $forpid ($forname) at ${forms}ms"
  fi
  limits="the trace, when there is one, is written when the timeout was declared - five seconds after the input arrived - so it shows where the main thread was at that moment and cannot show the dispatch, its key code, or the five seconds"
  rd="no capture was made"; rc=2
  if [ -e "$OUT/anr-capture/.done" ]; then
    rd=$(python3 "${ANR_TRACE_READER:-$(dirname "$0")/anr_trace_read.py}" --dir "$OUT/anr-capture" --pkg "$PKG" 2>&1); rc=$?
  fi
  if [ -n "$timedout" ]; then
    if [ -z "$bestev" ]; then
      wnote="the app never logged the key it was sent, because the framework had already declared it unresponsive: that is what an ANR looks like from inside the app, and the wait is the framework's own five seconds rather than a number this row can read"
    else
      wnote="rung $rung ($bestrung) was handled by the app ${best}ms after the key was injected, at or over the ${HALF}ms that is half the ${BUDGET}ms dispatch budget; the app's own line: ${bestev}"
    fi
    res ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" 1 "the framework raised its own 'Input dispatching timed out' line in this run: ${fwline}; $wnote; the instrument's ceiling in this run was the app frozen for 3000ms, whose line for the same key came ${ctl}ms after its reference (${ctl_ev}), against an idle floor of ${idle}ms (${idle_ev}); $stalls$foreign$UNNOTE; $KLSHAPE; trace: $rd; $limits"
  elif [ "$best" -ge "$HALF" ]; then
    resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "rung $rung ($bestrung) was handled by the app ${best}ms after the key was injected, at or over half the ${BUDGET}ms budget, and the two keys dispatched behind it were serviced inside the budget: no 'Input dispatching timed out' line appeared in 8s, so this run measured a main thread slow to take a key and not one the framework declared unresponsive; ${bestnote}; the instrument's ceiling in this run was the app frozen for 3000ms, whose line came ${ctl}ms after its reference (${ctl_ev}), against an idle floor of ${idle}ms; $stalls$foreign$UNNOTE; $KLSHAPE; trace: $rd"
  elif [ "$rung" = 0 ]; then
    resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "no rung could put a document on screen to load, so no key was injected behind anything:${noopen} the instrument itself was proved in this run (idle floor ${idle}ms, and a 3000ms freeze put the app's own line ${ctl}ms after its reference), so this is a result about the fixture and not a reading about the app${UNNOTE}"
  else
    # A WAIT OF ZERO IS NOT A MEASUREMENT, and printing one beside a real ceiling is how "nothing was read" starts looking like
    # "the block was small". With no app line anywhere on the ladder there is no wait to report, and the cell says that instead.
    if [ -n "$bestev" ]; then
      wn="the ladder raised the load through rung $rung and the longest a key took to be handled behind it was ${best}ms${bestrung:+ ($bestrung)}, under the ${HALF}ms that is half the ${BUDGET}ms dispatch budget, so no key was dispatched behind a qualifying block and this row has no reading of the hang"
    else
      wn="the ladder raised the load through rung $rung and no rung produced an app line for its key, so there is no wait to report and no reading of the hang"
    fi
    resn ANR-INDUCE "a key dispatched behind a main-thread block of at least half the dispatch budget times out the way the defect did" "$wn${noopen:+; and$noopen}; ${bestnote}; the instrument's ceiling in this run was the app frozen for 3000ms, whose line for the same key came ${ctl}ms after its reference (${ctl_ev}), against an idle floor of ${idle}ms; the rungs were $R1, $R2 and $R3${rungnotes:+; $rungnotes}${nolines:+; and$nolines} the framework line 'Input dispatching timed out' did not appear either, so no rung reached a reading of the hang; $stalls$foreign$UNNOTE; $KLSHAPE"
  fi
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
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
# The package list comes from the shared dump helper, not from a bare uiautomator call: this one used its own device path
# (/sdcard/fg.xml), so it never read another row's screen, but it threw the exit status away like every other bare call and
# a failed dump would report the packages of a screen that was already gone. fg_wait treats an empty list as "not seen
# yet", so a failed dump still just retries; it no longer pretends to have measured anything.
fgsnap() { { adb shell dumpsys window | grep -m1 mCurrentFocus; adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; dump fgsnap >/dev/null 2>&1; grep -o 'package="[^"]*"' "$OUT/fgsnap.xml" 2>/dev/null | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out; for i in 1 2 3 4 5 6; do out=$(fgsnap); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return $?; adb shell input tap $xy; sleep 1.5; return 0; }
# A cleared start shows the welcome overlay ABOVE a live editor, so the status line behind it can read true while a
# modal covers the screen the user is looking at - the assertion is right and the observation is of a screen nobody can
# use. Every row that asserts on a dump takes this precondition first. It duplicates the shared helper's modal guard
# until that helper is in this branch; when it lands, delete this function and its calls.
# Returns 0 when no overlay is in the dump, 1 when one is - and 1 is a PRECONDITION, not a property result: an overlay
# that will not close and a broken property are different findings, and a row that reports the second when the first is
# true sends the next reader to the wrong file. Callers gate their assertion on the return code and paste
# OVERLAY_UP into the evidence column, so a failure names the overlay instead of the feature.
OVERLAY_UP="PRECONDITION NOT ESTABLISHED: the welcome overlay did not close after 3 taps, nothing below was measured"
welcome_probe() { # $1 = dump name. Sets WELCOME_SEEN (0/1) and WELCOME_TAPS; returns 0 when no overlay is left.
  # dismiss_welcome answers "is it gone"; this answers "was it ever there and how many taps did it take", which is what
  # the row needs: a row that passes because there was no overlay measured nothing, and it must say so.
  WELCOME_SEEN=0; WELCOME_TAPS=0
  texts "$1" >/dev/null
  grep -q "Don.t show this again" "$OUT/$1.xml" || return 0
  WELCOME_SEEN=1
  while [ "$WELCOME_TAPS" -lt 3 ]; do
    tapt "${1}_w$WELCOME_TAPS" "Don.t show this again" || return 1
    sleep 2; WELCOME_TAPS=$((WELCOME_TAPS+1))
    texts "$1" >/dev/null
    grep -q "Don.t show this again" "$OUT/$1.xml" || return 0
  done
  return 1
}

# THE WORD IS "IN THE BUFFER" ONLY WHEN THE EDITOR HAS IT. A grep for the typed word in a dump also matches a palette's or a
# find bar's query field: run 48288411478's F20-ROTATE-RESUME typed "keep" into the Files palette (the first-run Welcome
# screen had swallowed the tap on the editor, so the keystrokes opened the palette; 16-resumed.png shows "No folder open"
# with "keep" in the field) and the precondition counted that node. So the editor is proved three ways: no Welcome screen,
# no palette or bar hint on screen, and the status line's caret column is the one the typed word leaves ($3). Prints
# nothing when the editor was reached, otherwise the screen that was in front, for the NO-SIGNAL cell.
edit_reached() { # $1 = dump name, $2 = the typed word, $3 = the caret column it leaves
  local f="$OUT/$1.xml" st; st=$(status "$1")
  if [ ! -s "$f" ]; then echo "the screen could not be read ($(dump_reason))"
  elif grep -q "Don.t show this again" "$f"; then echo "the Welcome screen is still up"
  elif grep -qE 'No folder open|Enter next|Type text, Enter to search|Alt\+C case' "$f"; then echo "a palette or find bar is open over the editor (a node holding '$2' there is its query field, not the buffer)"
  elif ! grep -q "$2" "$f"; then echo "'$2' is on no node of the screen"
  elif [ "$st" != "Ln 1, Col $3" ]; then echo "the status reads '${st:-none}', not Ln 1, Col $3, so the caret is not after the typed word in an editor"
  fi
}

# THE ALL-FILES GRANT GOES IN WITH THE CLEAR, NOT AFTER THE START. `pm clear` revokes MANAGE_EXTERNAL_STORAGE and the
# picker is then answered by the app's own "Allow access to manage all files" page, so every fixture that clears has to
# put the grant back before the app starts again - this is the one place in this script where both happen.
# THE COLD START IS THE LIBRARY'S, AND IT CAN FAIL. This file used to carry its own fresh(): 30 iterations of a dump, a
# trailing sleep, and a return of 0 whether the editor appeared on the first iteration or never appeared at all, so a row
# could measure a screen that was never ready and call the result a product verdict. lib/ready.inc.sh's fresh() returns 1
# on exhaustion with FRESH_SECONDS and FRESH_ITERATIONS, and the six rows below turn that 1 into their own NO-SIGNAL
# naming the wait. The deadline is the library's ${FRESH_TIMEOUT:-90}s rather than a 30-iteration count, so a run either
# side of this change is compared against a stated number and not an implied one.
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# F01/F21: clean start, editor status bar visible, KeyPort tag appears
# v4.6 warm-up: first emulator boot often shows a launcher ANR over the app
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2
fresh clear; FRESH_RC=$?; shot 01-launch
S=$(status s01); ok=0; [ -n "$S" ] && ok=1
if [ "${FRESH_RC:-0}" != 0 ]; then
  resn F01-CLEAN-START "clean start shows editor with status bar" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the clean start"
else
res F01-CLEAN-START "clean start shows editor with status bar" $ok "status bar: ${S:-none}"
fi

# The welcome overlay is what a cleared start shows above a live editor, and every row below that asserts on a dump
# needs it gone. This is the assertion for it: it has to close within three taps of "Don't show this again". The rows
# that need it gone take it as a precondition, so a product that will not close it reds here once, and those rows
# report NO-SIGNAL naming the overlay instead of a verdict on their own feature.
welcome_probe s01 && WOK=1 || WOK=0
if [ "$WELCOME_SEEN" = 0 ]; then
  resn F01-WELCOME-CLOSE "the welcome overlay closes within 3 taps on a cleared start (branch NO OVERLAY: the cleared start showed none, so the close path was never exercised - this row is not coverage for the precondition)" "s01.xml"
else
  res F01-WELCOME-CLOSE "the welcome overlay closes within 3 taps on a cleared start (branch OVERLAY SEEN, taps used: $WELCOME_TAPS)" $WOK "branch: overlay seen; taps used: $WELCOME_TAPS; overlay nodes left: $(grep -c 'Don.t show this again' "$OUT/s01.xml")"
fi
logwait "KeyPort : python: runtime ready" 60; ok=$?; ok=$((1-ok))
KP=$(grep -m1 'KeyPort : python: runtime ready' "$OUT/logcat-full.txt" | cut -c1-110)
res F21-LOGTAG "logcat tag KeyPort emits (python runtime ready)" $ok "${KP:-not seen in logcat}"
ABI=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')
res F21-ABI "the emulator runs an x86_64 APK (ro.product.cpu.abi = '$ABI')" $([ "$ABI" = "x86_64" ] && echo 1 || echo 0) "abi: $ABI"

# F01: type in editor, status bar column moves
# THE BUFFER IS READ BEFORE THE FIVE CHARACTERS, because a start no longer necessarily begins empty: a build that opens an
# untitled tab on start (kp-f20-fix) hands this row whatever the hot-exit restore left in it, and "Col 6" would then be
# somebody else's text plus five characters. A buffer that already holds something is NO-SIGNAL, not a verdict.
fresh; adb shell input tap 400 600; sleep 3; adb shell input tap 400 600; sleep 2; texts s02pre >/dev/null; BUF2=$(editor_text s02pre)
txt "abcde"; S=$(status s02); shot 02-typing
if [ -n "$BUF2" ]; then
  resn F01-TYPING "typing reaches editor (Ln/Col updates)" "the editor already held '${BUF2}' before the typing (s02pre), so a column of Col 6 would not be this row's five characters"
else
  ok=0; echo "$S" | grep -q "Col 6" && ok=1; res F01-TYPING "typing reaches editor (Ln/Col updates)" $ok "$S (the buffer was empty before the five characters, s02pre.xml)"
fi

# F01 tabs: Ctrl+N adds a tab, Ctrl+W closes it
fresh; B=$(texts t0 | grep -c -i 'untitled'); ctrl n; A=$(texts t1 | grep -c -i 'untitled')
shot 03-newtab; ok=0; [ "$A" -gt "$B" ] && ok=1; res F01-NEWTAB "Ctrl+N opens a new tab" $ok "untitled tabs $B -> $A"
ctrl w; ctrl w; A2=$(texts t2 | grep -c -i 'untitled'); ok=0; [ "$A2" -le "$A" ] && ok=1
res F01-CLOSETAB "Ctrl+W closes a tab" $ok "untitled tabs $A -> $A2"

# F01: the LAST tab closed, then typing - a doc-less editor must refuse the characters, not take them
# ON A BUILD WHERE A START OPENS AN UNTITLED TAB (kp-f20-fix: startDoc() calls newDoc(showWelcomeOn), and "Don't show this
# again" closes Welcome and opens one) the doc-less state is reached by closing that last tab with Ctrl+W. Before that
# change the editor stayed editable with no tab behind it: it took the first characters of a burst and lost them at
# adoption (F20DIAG, run 48340840561 - one of four characters adopted, buffer empty, no tab strip), so on that build this
# row reds with the buffer holding the typed text. The refusal's note is a Toast and is F01-LASTTAB-NOTE's subject.
f01_docless_ok() { [ -z "${1:-}" ] && echo 1 || echo 0; }   # $1 = the buffer after typing into a doc-less editor
fresh clear; FRESH_RC=$?; WD8=0; dismiss_welcome s35w || WD8=1
NT0=$(texts s35w | grep -ci untitled)
ctrl w; sleep 2; texts s35pre >/dev/null; NT1=$(texts s35pre | grep -ci untitled); BUF0=$(editor_text s35pre)
txt "abc"; sleep 1; dump s35 >/dev/null; BUF1=$(editor_text s35); NOTE35=$(grep -c 'No tab is open' "$OUT/s35.xml"); S35=$(status s35)
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F01-LASTTAB-REFUSE "typing with the last tab closed is refused (no characters taken)" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the refusal"
elif [ "$WD8" = 1 ]; then
  resn F01-LASTTAB-REFUSE "typing with the last tab closed is refused (no characters taken)" "the Welcome screen could not be dismissed (s35w), so the last tab was never closed and the doc-less state was never reached"
elif [ "${NT1:-0}" -gt 0 ] || [ -n "$BUF0" ]; then
  resn F01-LASTTAB-REFUSE "typing with the last tab closed is refused (no characters taken)" "Ctrl+W left ${NT1:-?} untitled tab node(s) and the buffer held '${BUF0}' (s35pre), so the editor was not doc-less and no refusal was due"
else
  res F01-LASTTAB-REFUSE "typing with the last tab closed is refused (no characters taken)" $(f01_docless_ok "$BUF1") "the buffer after typing 'abc' into the doc-less editor held '${BUF1}'; status ${S35:-none}; untitled tab nodes before the close ${NT0:-?}, after ${NT1:-?}; note nodes in the same dump: $NOTE35 (F01-LASTTAB-NOTE reads the note itself)"
fi
res F01-LASTTAB-REFUSE-CTL "the F01-LASTTAB-REFUSE verdict refuses a buffer that took the text and passes an empty one" $([ "$(f01_docless_ok 'abc')" = 0 ] && [ "$(f01_docless_ok 'a')" = 0 ] && [ "$(f01_docless_ok '')" = 1 ] && echo 1 || echo 0) "'abc' -> 0, 'a' -> 0, '' -> 1"

# F01: the note that comes with the refusal
# THE NOTE IS A Toast (LENGTH_SHORT), AND A TOAST CAN BE GONE BEFORE A DUMP LANDS - this tree already says so in
# GAP-WELCOME-RELAUNCH-REENABLE, where the toast count is informational for exactly that reason. So the row types, dumps at
# once, and tries three times five seconds apart (the app rate-limits the note to one every four seconds), and when no dump
# caught it the row reports NO-SIGNAL rather than a verdict on a toast it never saw. It fails only when a note was caught
# carrying other words.
f01_note_ok() { [ "${1:-0}" -ge 1 ] && printf '%s' "${2:-}" | grep -q 'No tab is open' && echo 1 || echo 0; }   # $1 note nodes, $2 the note's text
FNT=""; FNODE=0; FNTRY=0; FROUTE=""
# THE NOTE IS A SYSTEM TOAST (MainActivity.toast -> Toast.makeText, LENGTH_SHORT, at most one every four seconds), and
# on API 34 a uiautomator dump does not carry the system's toast window: three dumps five seconds apart is a route that
# cannot see it, which is why this row has only ever reported NO-SIGNAL (48376495356). A toast does raise an
# accessibility TYPE_NOTIFICATION_STATE_CHANGED carrying its text, so the events stream is the route that can read it.
# The dumps stay as the fallback for a build that shows the note in its own window.
adb shell uiautomator events > "$OUT/toast-events.txt" 2>&1 &
TEPID=$!
sleep 1
txt "a"; sleep 3
kill $TEPID 2>/dev/null || true
FNT=$(grep -o 'No tab is open[^]]*' "$OUT/toast-events.txt" 2>/dev/null | head -1)
if [ -n "$FNT" ]; then FNODE=1; FNTRY=1; FROUTE="the accessibility events stream"
else
  for i in 1 2 3; do
    FNTRY=$i; txt "a"; dump s36 >/dev/null; FNODE=$(grep -c 'No tab is open' "$OUT/s36.xml"); FNT=$(grep -o 'No tab is open[^"]*' "$OUT/s36.xml" | head -1)
    [ "$FNODE" -ge 1 ] && { FROUTE="dump attempt $i of 3"; break; }
    sleep 5
  done
fi
if [ "${NT1:-0}" -gt 0 ]; then
  resn F01-LASTTAB-NOTE "typing with the last tab closed shows the note 'No tab is open. Press Ctrl+N for a new one.'" "Ctrl+W left ${NT1:-?} untitled tab node(s) (s35pre), so there was no doc-less editor to refuse the typing and no note was due"
elif [ "$FNODE" -ge 1 ]; then
  res F01-LASTTAB-NOTE "typing with the last tab closed shows the note 'No tab is open. Press Ctrl+N for a new one.'" $(f01_note_ok "$FNODE" "$FNT") "caught via $FROUTE: '$FNT' ($FNODE node(s), s36.xml)"
else
  resn F01-LASTTAB-NOTE "typing with the last tab closed shows the note 'No tab is open. Press Ctrl+N for a new one.'" "neither the accessibility events stream nor three dumps five seconds apart caught the note; the typing itself was still refused (F01-LASTTAB-REFUSE read the buffer after it), and a Toast can be gone before a dump lands, so its absence here is not a reading of it (s36.xml)"
fi
res F01-LASTTAB-NOTE-CTL "the F01-LASTTAB-NOTE verdict refuses a missing note and a note carrying other words" $([ "$(f01_note_ok 0 '')" = 0 ] && [ "$(f01_note_ok 0 'No tab is open. Press Ctrl+N for a new one.')" = 0 ] && [ "$(f01_note_ok 1 'No tab')" = 0 ] && [ "$(f01_note_ok 1 'No tab is open. Press Ctrl+N for a new one.')" = 1 ] && echo 1 || echo 0) "no note -> 0, text but no node -> 0, another toast -> 0, the note -> 1"

# F01-LASTTAB-PASTE and its CTL MOVED OUT. They cost four keystrokes and a dump, and this script has no row filter, so
# every arm of their red/green control paid a full run here. They live in tools/qa/paste_rows.sh now, dispatched by the
# named group 'paste' in qa-multi.yml, with the row id and the verdict function unchanged.

# F04-FIND-REQUERY: Ctrl+F on a find bar that is already open and holding a query selects that query again, so the next
# thing typed REPLACES it. Before a1728db it left the caret after the query and the new text was appended
# ("lline of text 9000" in run 48276783549's 92c-find.png is that append, from a one-character query). The row opens the bar,
# types a first query, presses Ctrl+F again, types a second one, and reads the bar. Two tokens that are not words in any
# fixture, so the editor can never hold them; "Enter next" is the bar's own hint line and says the bar is on screen, because a
# Ctrl+F that CLOSED the bar would leave the second token in the editor behind it and look like a replace.
fresh; adb shell input tap 400 600; sleep 2; txt "alpha"; sleep 1
ctrl f; sleep 1; txt "kqone"; sleep 1; texts s04rq1 >/dev/null
RQ1=$(grep -c 'kqone' "$OUT/s04rq1.xml"); RQB1=$(grep -c 'Enter next' "$OUT/s04rq1.xml")
ctrl f; sleep 1; txt "kqtwo"; sleep 1; shot 06d-requery; texts s04rq2 >/dev/null
RQ2=$(grep -c 'kqtwo' "$OUT/s04rq2.xml"); RQA=$(grep -c 'kqone' "$OUT/s04rq2.xml"); RQB2=$(grep -c 'Enter next' "$OUT/s04rq2.xml")
RQT=$(grep -o 'text="[^"]*kq[^"]*"' "$OUT/s04rq2.xml" | head -2 | sed 's/^text="//;s/"$//' | tr '\n' '|')
if [ "${RQ1:-0}" -eq 0 ] || [ "${RQB1:-0}" -eq 0 ]; then
  resn F04-FIND-REQUERY "Ctrl+F on an open find bar selects its query: the next typing replaces it" "the first query did not reach the bar (bar visible $RQB1, nodes holding 'kqone' $RQ1, s04rq1.xml), so there was no query to replace"
else
  res F04-FIND-REQUERY "Ctrl+F on an open find bar selects its query: the next typing replaces it (second query 'kqtwo' in the bar $RQ2, first query 'kqone' still in it $RQA, expect 1 and 0; bar on screen $RQB2)" $([ "${RQ2:-0}" -ge 1 ] && [ "${RQA:-0}" = 0 ] && [ "${RQB2:-0}" -ge 1 ] && echo 1 || echo 0) "bar nodes after the second query: '${RQT:-none}'; first query present before the second chord: $RQ1; s04rq1.xml s04rq2.xml 06d-requery.png"
fi

f4tab_requery_ok() { # $1 nodes holding the second query, $2 nodes holding the first, $3 bar visible
  [ "${1:-0}" -ge 1 ] && [ "${2:-0}" = 0 ] && [ "${3:-0}" -ge 1 ] && echo 1 || echo 0; }
# F08-PALETTE, F08-RUN, F04-GOTO AND F04-GOTO-TAB MOVED OUT. They cost minutes of work and this script has no row
# filter, so every arm of their red/green controls paid a full ~59 minute run. They live in tools/qa/caret_rows.sh,
# dispatched by the named group 'caret' in qa-multi.yml, with the row ids and the verdict functions unchanged.
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "alpha"; sleep 1
ctrl f; sleep 1; txt "kqone"; sleep 1; texts s04tq1 >/dev/null
TQ1=$(grep -c 'kqone' "$OUT/s04tq1.xml"); TQB1=$(grep -c 'Enter next' "$OUT/s04tq1.xml")
ctrl f; sleep 1; txt "kqtwo"; sleep 1; shot 06t-requery; texts s04tq2 >/dev/null
TQ2=$(grep -c 'kqtwo' "$OUT/s04tq2.xml"); TQA=$(grep -c 'kqone' "$OUT/s04tq2.xml"); TQB2=$(grep -c 'Enter next' "$OUT/s04tq2.xml")
if [ "${TQ1:-0}" -eq 0 ] || [ "${TQB1:-0}" -eq 0 ]; then
  resn F04-FIND-REQUERY-TAB "Ctrl+F on an open find bar selects its query: the next typing replaces it (a tab opened with Ctrl+N first)" "the first query did not reach the bar (bar visible $TQB1, nodes holding 'kqone' $TQ1, s04tq1.xml), so there was no query to replace"
else
  res F04-FIND-REQUERY-TAB "Ctrl+F on an open find bar selects its query: the next typing replaces it (a tab opened with Ctrl+N first)" $(f4tab_requery_ok "$TQ2" "$TQA" "$TQB2") "second query in the bar $TQ2, first query still in it $TQA, expect 1 and 0; bar on screen $TQB2; s04tq1.xml s04tq2.xml 06t-requery.png"
fi
res F04-FIND-REQUERY-TAB-CTL "the F04-FIND-REQUERY-TAB verdict refuses an appended query, a missing second query and a closed bar" $([ "$(f4tab_requery_ok 1 1 1)" = 0 ] && [ "$(f4tab_requery_ok 0 0 1)" = 0 ] && [ "$(f4tab_requery_ok 1 0 0)" = 0 ] && [ "$(f4tab_requery_ok 1 0 1)" = 1 ] && echo 1 || echo 0) "(second,first,bar): 1,1,1 -> 0; 0,0,1 -> 0; 1,0,0 -> 0; 1,0,1 -> 1"

# F17: settings.json tab (editor focus), then it survives a restart (F20)
fresh; adb shell input tap 400 600; ctrl comma; sleep 2; shot 08-settings
T=$(texts s08 | grep -c 'settings.json'); ok=0; [ "$T" -gt 0 ] && ok=1
res F17-SETTINGS "Ctrl+, opens settings.json tab" $ok "settings.json nodes: $T"
adb shell am force-stop $PKG; sleep 2; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 10; shot 09-restore
T2=$(texts s09 | grep -c 'settings.json'); ok=0; [ "$T2" -gt 0 ] && ok=1
res F20-SETTINGS-RESTORE "settings.json tab restored after kill (v4.4: asserted)" $([ "$T2" -gt 0 ] && echo 1 || echo 0) "settings.json nodes after restart: $T2"

# F17: theme cycle, wrap, zoom
fresh; sleep 1; shot 10-theme-before; B=$(sha); calt t; sleep 1; shot 10-theme; A=$(sha)
# THE COLOUR THE EDITOR BAND IS MOSTLY MADE OF, BEFORE AND AFTER THE CHORD. A screenshot hash changes when a caret blinks
# or the clock ticks, so it cannot say a theme cycled; a count of unique colours cannot either. The band's dominant colour
# is the editor's background, and that is exactly what a theme switch changes.
TB=$(python3 tools/qa/band_colors.py "$OUT/10-theme-before.png" --dominant 0 600 1080 800 2>/dev/null | tail -1)
TA=$(python3 tools/qa/band_colors.py "$OUT/10-theme.png" --dominant 0 600 1080 800 2>/dev/null | tail -1)
if [ -z "$TB" ] || [ -z "$TA" ]; then
  resn F17-THEME "Ctrl+Alt+T cycles theme" "neither frame could be read for its band colour ('${TB:-none}' before, '${TA:-none}' after), so this row cannot say the palette changed"
else
  res F17-THEME "Ctrl+Alt+T cycles theme" $([ "$TB" != "$TA" ] && echo 1 || echo 0) "the editor band's dominant colour changed ${TB} -> ${TA} across the chord (band 0,600 1080x800 of 10-theme-before.png and 10-theme.png; screen ${B} -> ${A}). A caret blink, a clock tick or a redraw of the same theme leaves that colour unchanged"
fi
adb shell input tap 400 600; sleep 1; dump 11pre >/dev/null; WZ0=$(editor_text 11pre); SZ0=$(status 11pre)
alt z; ctrl equals; ctrl minus; sleep 1; shot 11-zoom; dump 11post >/dev/null; WZ1=$(editor_text 11post); SZ1=$(status 11post)
# "no crash" WAS THE WHOLE ROW, AND IT WAS HARDCODED. The shortcuts are chords, so the defect they can have is a chord
# that leaks a character into the document (Alt+Z arriving as 'z'), and the empty buffer before them is what makes that
# visible: the buffer must still be empty afterwards, and the status line must still be there.
if [ -z "$SZ0" ]; then
  resn F17-WRAP-ZOOM "wrap and zoom shortcuts" "no editor status line before the shortcuts ('$SZ0'), so this row cannot say what they did to the document"
elif [ "$WZ1" != "$WZ0" ]; then
  res F17-WRAP-ZOOM "wrap and zoom shortcuts" 0 "the buffer changed from '$WZ0' to '$WZ1' across Alt+Z, Ctrl+= and Ctrl+-, so a chord typed into the document"
elif [ -z "$SZ1" ]; then
  res F17-WRAP-ZOOM "wrap and zoom shortcuts" 0 "no editor status line after the shortcuts, so the editor did not survive them"
else
  res F17-WRAP-ZOOM "wrap and zoom shortcuts" 1 "buffer '$WZ1' unchanged (it was '$WZ0'), status $SZ1 after Alt+Z, Ctrl+= and Ctrl+-, no crash in logcat"
fi

# F06: terminal focus moves; typing goes to terminal, not editor
fresh; adb shell input tap 400 600; txt "ab"; S0=$(status s12a); ctrl j; sleep 2; line "help"; sleep 1; shot 12-terminal
# The open terminal replaces the status line with its own header, so the editor is read after closing it again: the
# property is that the keystrokes went to the terminal and not to the editor, and the caret line is what shows that.
ctrl j; sleep 2; S1=$(status s12b)
res F06-FOCUS "Ctrl+J focuses terminal: typing there leaves the editor alone (caret before $S0, after the terminal session $S1)" $([ -n "$S1" ] && [ "$S0" = "$S1" ] && echo 1 || echo 0) "before: ${S0:-none} after: ${S1:-none}"

# F06: key + ssh to local sshd with the app's own public key. TWO LEGS, and the row keeps them apart:
#   setup   - the app has a key, the runner authorized it, and sshd says it accepted it. If any of that is missing the
#             row is NO-SIGNAL: the ssh was never given a chance to fail. Run 48359423868's DBG0 is the shape of the
#             mistake this replaces - a FAIL for a server that never had the key.
#   product - the shell opens AND the remote shell answers. 'id -un' typed in the terminal must come back as the line
#             'qa' in the pane's own text node: the local BusyBox shell cannot produce that, so the row cannot pass on
#             a session that never left the device. F06-KEYGEN above covers the 'key' command itself.
fresh; ctrl j; sleep 2; line "key"; sleep 5; shot 13-key
PUB=$(adb shell run-as $PKG cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//')
ok=0; [ -n "$PUB" ] && ok=1
res F06-KEYGEN "terminal 'key' generates a public key" $ok "${PUB:0:30}"
SSHF="ssh to local sshd with the app key (a shell opens and the remote shell answers)"
SSH_SETUP=""; SSHOK=1
if [ -z "$PUB" ]; then SSH_SETUP="no public key in shared_prefs/keyport_ssh.xml after 'key' in the terminal"
elif ! sshkey_authorize; then SSH_SETUP="$SSHKEY_WHY"
fi
if [ -z "$SSH_SETUP" ]; then
  line "ssh qa@10.0.2.2"; logwait "KeyPort : ssh: shell open" 30; SSHOK=$?; shot 14-ssh
  # SSHD'S LOG CAN ONLY SPEAK AFTER THE ATTEMPT. This is the first ssh in this script, so the gate that read the log
  # before it demanded an "Accepted publickey for qa" line for a key nothing had used yet: F06-SSH could not reach its
  # subject in this script on any build (48376495356). Read it here instead. A refusal names the fault; a log that
  # cannot be read is no evidence either way, and then the product evidence below decides.
  sshkey_sshd_authline
  case "$SSHKEY_AUTHLINE" in
    *"Failed publickey"*|*"Authentication refused"*|*"Connection closed by authenticating user qa"*)
      SSH_SETUP="the runner sshd refused the app's key: $SSHKEY_AUTHLINE" ;;
  esac
fi
if [ -n "$SSH_SETUP" ]; then
  resn F06-SSH "$SSHF" "setup: $SSH_SETUP"
elif [ "$SSHOK" = 1 ]; then
  # The shell never opened and the log named no refusal: this row cannot say whether the key or the app failed.
  resn F06-SSH "$SSHF" "the shell never opened and the sshd log named no refusal (${SSHKEY_AUTHLINE:-the log could not be read}), so this row cannot say whether the key or the app was refused"
else
  REMOTEQ=0; REMOTE=""; TERMWHY=""; SSHANS=""
  line "id -un"; sleep 3; shot 14-ssh-id
  dump 14ssh >/dev/null 2>&1
  if REMOTE=$(term_text 14ssh); then
    printf '%s\n' "$REMOTE" > "$OUT/f06ssh-term.txt"
    printf '%s\n' "$REMOTE" | grep -qx 'qa' && REMOTEQ=1
  else
    TERMWHY="the terminal exposed no text node"
  fi
  # A PANE THAT EXPOSES NOTHING IS NOT AN ANSWER. term_text succeeds whenever the node is on screen, so a present node with
  # no text read the same as a shell that printed nothing: run 48393124246's FAIL rested on that, with the fixture's own
  # sshd log empty as well, which left nothing at all saying what the shell did.
  [ -z "$TERMWHY" ] && [ -z "$(printf '%s' "$REMOTE" | tr -d '[:space:]')" ] && TERMWHY="the terminal pane exposed no text at all"
  # THE ANSWER IS READ FROM THE FAR END WHEN THE CANVAS HAS NO TEXT. On 48445505345 the pane's accessibility node was not in
  # the dump at all, so this row redded on "the terminal pane exposed no text at all" while the shell was answering. The
  # shell this row opens runs on the runner as qa, so the same command is asked to write its answer to a file the runner can
  # read: that file is the answer itself, not a picture of it, and a local BusyBox shell cannot produce 'qa'. The answer also
  # stays in 14-ssh-id.png, and the cell names which reading it came from.
  if [ "$REMOTEQ" = 0 ]; then
    rm -f /tmp/kp-qa-ssh-answer.txt
    line "id -un > /tmp/kp-qa-ssh-answer.txt"; sleep 2
    SSHANS=$(cat /tmp/kp-qa-ssh-answer.txt 2>/dev/null | tr -d '\r\n')
    [ "$SSHANS" = qa ] && REMOTEQ=1
  fi
  SSHREAD="the pane's own text"; [ -n "$TERMWHY" ] && SSHREAD="the remote shell's own file /tmp/kp-qa-ssh-answer.txt on the runner, with the answer also in 14-ssh-id.png"
  TERMSHOW=$(printf '%s' "$REMOTE" | tr '\n' '|' | cut -c1-160)
  # THE ENDPOINT HAS TO BE THE FIXTURE'S. An empty sshd log cannot confirm that the shell the app opened was the runner's,
  # and without that this row would be blaming the product for a session it cannot see the far end of. A log that names
  # the session lets a missing answer be a product red; no log and no answer is NO-SIGNAL, with both facts named.
  SSHREC=$(grep -icE 'publickey for qa|session opened for user qa|Accepted publickey' "$OUT/sshd-auth.txt" 2>/dev/null); SSHREC=${SSHREC:-0}
  if [ "$REMOTEQ" = 1 ]; then
    res F06-SSH "$SSHF" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no); 'id -un' answered 'qa': yes, read from $SSHREAD; sshd log names the session: $([ "${SSHREC:-0}" -gt 0 ] && echo yes || echo no); terminal text: '${TERMSHOW:-empty}'; sshd auth line: ${SSHKEY_AUTHLINE:-none}"
  elif [ -n "$SSHANS" ]; then
    res F06-SSH "$SSHF" 0 "the remote shell answered '${SSHANS}' to 'id -un', not 'qa' (read from /tmp/kp-qa-ssh-answer.txt on the runner; sshd log names the session: $([ "${SSHREC:-0}" -gt 0 ] && echo yes || echo no); terminal text: '${TERMSHOW:-empty}')"
  elif [ "${SSHREC:-0}" -eq 0 ]; then
    resn F06-SSH "$SSHF" "the app's log says a shell opened but the fixture's own sshd log names no session for qa (sshd-auth.txt), so this row cannot say the shell it opened was the fixture's; 'id -un' answered 'qa': no; no answer file on the runner; terminal text: '${TERMSHOW:-empty}'"
  elif [ -n "$TERMWHY" ]; then
    resn F06-SSH "$SSHF" "$TERMWHY and the remote shell left no /tmp/kp-qa-ssh-answer.txt on the runner, so neither reading produced the answer (shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no); sshd log names the session: yes; terminal text: '${TERMSHOW:-empty}')"
  else
    res F06-SSH "$SSHF" 0 "the shell opened and the fixture logged the session, but 'id -un' answered nothing that reads 'qa' (terminal text: '${TERMSHOW:-empty}'; no answer file on the runner)"
  fi
  line "exit"; sleep 2
fi

# F20: rotate, background, resume
restore_branch() { # $1 = first logcat line; the app's own restore decisions in this row's window, compacted
  # THE CARET'S FATE HAS A WITNESS THE ROW WAS NOT ASKING. On run 48851744194 the text survived rotate + background + resume
  # and the caret came back at column 1 (1 of 8 runs), and the artifact could not say which restore path did it while the app
  # had already logged the path. The branches are printed beside the reading, so the next occurrence names its own.
  local w
  w=$(tail -n +"$(($1+1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -o "restore branch=[a-z-]*" | sort | uniq -c | awk '{n=$1; $1=""; sub(/^ /,""); printf "%s x%s, ", $0, n}' | sed 's/, $//')
  echo "${w:-none}"
}
# WHICH TAB THE WORD LANDS IN DEPENDS ON THE BUILD, AND THE ROW NOW SAYS WHICH IT SAW. On kp-f20-fix a start with "Don't
# show this again" opens an empty untitled tab, so the tap and the four characters go into that tab. On the builds before it
# the cleared start left a doc-less editor, the typing was adopted or lost (F20DIAG, run 48340840561: one of four characters
# adopted, buffer empty) and this row could only report NO-SIGNAL. Either way the verdict below is about rotate + resume.
fresh clear; FRESH_RC=$?; WD=0; dismiss_welcome s15w || WD=1; adb shell input tap 400 600; sleep 2; txt "keep"; sleep 1
# THE PRECONDITION IS THE WORD IN THE BUFFER, read before anything rotates. "Col 5" is the caret after four characters,
# so a buffer that never received them reports Col 1 and the row used to call that a lost cursor. Same shape as F04.
texts s15pre >/dev/null; KPW=$(edit_reached s15pre keep 5); KP=1; [ "$WD" = 1 ] && KPW="the Welcome screen could not be dismissed"; [ -n "$KPW" ] && KP=0
T15=$(texts s15pre | grep -ci untitled)
F20MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')   # this row's own window, for the restore branches below
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15-landscape; adb shell settings put system user_rotation 0; sleep 3
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; S=$(status s16); shot 16-resumed
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F20-ROTATE-RESUME "rotate + background + resume keeps text/cursor" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the resume"
elif [ "${KP:-0}" -eq 0 ]; then
  resn F20-ROTATE-RESUME "rotate + background + resume keeps text/cursor" "the editor was not reached before the rotation (s15pre): $KPW; so the resume had nothing to keep; status after resume $S; untitled tab nodes on screen then: ${T15:-?}; the app's restore branches in this window: $(restore_branch "$F20MARK")"
else
  ok=0; echo "$S" | grep -q "Col 5" && ok=1; res F20-ROTATE-RESUME "rotate + background + resume keeps text/cursor" $ok "$S (the word was in the buffer before rotating; untitled tab nodes on screen then: ${T15:-?}; the app's restore branches in this window: $(restore_branch "$F20MARK"))"
fi

# F20: hot exit, unsaved text survives a kill
# Same build difference as the rotation row above: on kp-f20-fix the typing goes into the untitled tab the start opened,
# and on the earlier builds it went into a doc-less editor that lost it.
fresh clear; FRESH_RC=$?; WD2=0; dismiss_welcome s17w || WD2=1; adb shell input tap 400 600; sleep 1; txt "unsaved_text"; sleep 7
# The text has to be in the buffer BEFORE the kill, or "restored after kill" is a claim about text that never existed.
texts s17pre >/dev/null; HTW=$(edit_reached s17pre unsaved_text 13); HT=1; [ "$WD2" = 1 ] && HTW="the Welcome screen could not be dismissed"; [ -n "$HTW" ] && HT=0
T17=$(texts s17pre | grep -ci untitled)
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 10; S=$(status s17); shot 17-hotexit
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F20-HOTEXIT "unsaved text restored after kill (hot exit; text only, cursor resets by design)" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the restore"
elif [ "${HT:-0}" -eq 0 ]; then
  resn F20-HOTEXIT "unsaved text restored after kill (hot exit; text only, cursor resets by design)" "the editor was not reached before the kill (s17pre): $HTW; so there was nothing to restore; status after restart $S; untitled tab nodes before the kill: ${T17:-?}"
else
  ok=0; texts s17t | grep -q "unsaved_text" && ok=1; res F20-HOTEXIT "unsaved text restored after kill (hot exit; text only, cursor resets by design)" $ok "$S text nodes: $(texts s17t | grep -c unsaved_text); untitled tab nodes before the kill: ${T17:-?}"
fi

# THE WITH-TAB TWINS OF THE TWO F20 ROWS ABOVE. Run 48317012534's s15pre is an editor that holds focus and is EMPTY (Ln 1, Col 1, no tab
# strip) after "fresh clear; tap; txt keep", while logcat says "KeyPortLsp: orphan: adopting 1 chars typed with no tab open" at each
# of the two rows: of four typed characters one was adopted and the buffer shows none, and with no tab there is nothing for a rotation
# or a hot exit to keep. The originals stay as they are (NO-SIGNAL is the right thing for them to say), and these twins open a tab with
# Ctrl+N first, so a red here is rotate-resume / hot exit and a green here with the originals NO-SIGNAL isolates the no-tab typing.
# The verdicts are functions so the CTL rows can be fed evidence that is wrong and must come out 0.
f20tab_rotate_ok() { printf '%s' "$1" | grep -q 'Col 5' && echo 1 || echo 0; }   # $1 status after the resume
f20tab_hotexit_ok() { [ "${1:-0}" -ge 1 ] && echo 1 || echo 0; }                  # $1 nodes holding the text after the restart
fresh clear; FRESH_RC=$?; WD3=0; dismiss_welcome s15tw || WD3=1; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "keep"; sleep 1
texts s15tpre >/dev/null; KTW=$(edit_reached s15tpre keep 5); [ "$WD3" = 1 ] && KTW="the Welcome screen could not be dismissed"
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15t-landscape; adb shell settings put system user_rotation 0; sleep 3
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; ST=$(status s16t); shot 16t-resumed
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the resume"
elif [ -n "$KTW" ]; then
  resn F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the editor was not reached before the rotation (s15tpre): $KTW; so the resume had nothing to keep; status after resume $ST"
else
  res F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" $(f20tab_rotate_ok "$ST") "$ST (the word was in the buffer before rotating, s15tpre.xml)"
fi
res F20-ROTATE-RESUME-TAB-CTL "the F20-ROTATE-RESUME-TAB verdict refuses a lost cursor and a wrong column" $([ "$(f20tab_rotate_ok 'Ln 1, Col 1')" = 0 ] && [ "$(f20tab_rotate_ok 'Ln 1, Col 6')" = 0 ] && [ "$(f20tab_rotate_ok '')" = 0 ] && [ "$(f20tab_rotate_ok 'Ln 1, Col 5')" = 1 ] && echo 1 || echo 0) "Col 1 -> 0, Col 6 -> 0, none -> 0, Col 5 -> 1"
fresh clear; FRESH_RC=$?; WD4=0; dismiss_welcome s17tw || WD4=1; ctrl n; sleep 1; adb shell input tap 400 600; sleep 1; txt "unsaved_text"; sleep 7
texts s17tpre >/dev/null; HTX=$(edit_reached s17tpre unsaved_text 13); [ "$WD4" = 1 ] && HTX="the Welcome screen could not be dismissed"
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 10; ST2=$(status s17t); shot 17t-hotexit
HTN=$(texts s17tt | grep -c unsaved_text)
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F20-HOTEXIT-TAB "unsaved text restored after kill (a tab opened with Ctrl+N first)" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the restore"
elif [ -n "$HTX" ]; then
  resn F20-HOTEXIT-TAB "unsaved text restored after kill (a tab opened with Ctrl+N first)" "the editor was not reached before the kill (s17tpre): $HTX; so there was nothing to restore; status after restart $ST2"
else
  res F20-HOTEXIT-TAB "unsaved text restored after kill (a tab opened with Ctrl+N first)" $(f20tab_hotexit_ok "$HTN") "$ST2 text nodes: $HTN"
fi
res F20-HOTEXIT-TAB-CTL "the F20-HOTEXIT-TAB verdict refuses a restart with no text and passes one with it" $([ "$(f20tab_hotexit_ok 0)" = 0 ] && [ "$(f20tab_hotexit_ok '')" = 0 ] && [ "$(f20tab_hotexit_ok 1)" = 1 ] && echo 1 || echo 0) "0 nodes -> 0, none -> 0, 1 node -> 1"

# R06 split panes (Ctrl+\ toggle, Ctrl+1/Ctrl+2 focus)
# THE ROW STARTS FROM A CLEARED APP AND READS THE BUFFER WHOLE. In run 48340840561 R06-SPLIT-MIRROR redded on a buffer it
# had not read: the F20-HOTEXIT-TAB row above leaves an untitled tab holding 'unsaved_text' (F20DIAG: docLen=12 restored
# after that row's restart), `fresh` force-stops and restarts without clearing app data so the hot-exit restore hands that
# tab to this row, and the old precondition was `texts | grep -c left`, a substring test the word 'left' inside a longer
# buffer satisfies. Its FAIL (status Ln 1, Col 12) was about inheriting another row's text, not about the split. So the
# row now starts from `fresh clear` - a state it owns - and compares the buffer itself: anything but exactly 'left' and it
# reports NO-SIGNAL, because a missing 'leftxx' would then be about the typing before the split, not about the split.
# THE FIXTURE WAITS FOR THE APP'S STATE, NOT FOR A CLOCK. This was `fresh clear; dismiss_welcome; tap; sleep 2`, and the
# two seconds were the whole of the wait for the editor to be there. On a cold emulator the tap lands before the app has
# drawn, the keystrokes go to whatever has focus, and the same row code on the same APK gave two different verdicts on
# byte-identical rows in runs 48569875649 and 48585631820 (R06-SPLIT-MIRROR MANUAL then PASS, F20-ROTATE-RESUME PASS then
# MANUAL) purely on whether the Welcome panel had gone. dismiss_welcome already loops on the dump rather than on a sleep;
# the tap now has no sleep after it at all, because edready below IS the wait for the editor - it types a probe, requires
# the caret to move to column 2, and resets the document. Every step is timed, because the two cold starts cost about
# 8.4 minutes a run and no cell carried a number.
# THE SPLIT BLOCK MOVED OUT, WHOLE. R06-SPLIT-MIRROR types the document and opens the split, and R06-CURSOR,
# R06-CARET-PANES, R06-UNDO, R06-CLOSE-PANE, R06-ROTATE, R06-TOGGLE-RAPID and R06-TERMINAL all read what it left on
# screen - R06-UNDO reads the very buffers the caret row derived its expected columns from. It is one fixture, so it
# moved as one: tools/qa/caret_rows.sh, group 'caret'. buf(), r06_mirror_ok() and r06_typed_ok() went to
# lib/split.inc.sh instead, because R06-SPLIT-MIRROR-TAB below still reads the document through them.

# THE WITH-TAB TWIN, so the split keeps being measured while the no-tab typing above is broken. On the fixed build the
# adoption path loses characters (F20DIAG 48340840561: one of four characters reached the editor before it fired), which
# leaves the original NO-SIGNAL by design; this twin opens the tab first and reads its buffer the same whole-buffer way.
# THE TWIN WAITS FOR STATE TOO, AND READS ONE DOCUMENT. It was the same fixed `tap; sleep 2; txt "left"` as the row above,
# with no probe at all, so it could judge a buffer the fixture had typed into an editor that was not listening - the race
# that made its own verdicts disagree between runs. It now times the same steps and proves the editor answered first. Its
# buffer read goes through buf() as well: editor_text joins the panes with ' ||| ', so a raw read of a screen that still
# had two panes could never equal 'left' and this row would report NO-SIGNAL about a document that was exactly 'left'.
T0T=$(ms); fresh clear; TFRESHT=$(since "$T0T"); TFRESHT_MS=$(( $(ms) - T0T )); fresh_split_check "$TFRESHT_MS"
WD7=0; dismiss_welcome s19tw || WD7=1; TOVLT=$(since "$T0T")
ctrl n; sleep 1; adb shell input tap 400 600
RDY=0; T2=$(ms); edready && RDY=1; TREADYT=$(since "$T0T")   # from T0T, not from T2: every number in this chain is measured from one origin
PROBES=$READY_ATTEMPTS   # no default here either, for the same reason: see the note above
txt "left"; sleep 1; TTYPEDT=$(since "$T0T")
TCOSTT="cold start ${TFRESHT:-?} to the app up, ${TOVLT:-?} to the Welcome panel gone, ${TREADYT:-?} to the editor taking a character ($PROBES probe(s)), ${TTYPEDT:-?} to the word typed; ${FRESH_SPLIT:-the cold start was not split}; the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline"
texts s19tpre >/dev/null; TBUF=$(buf s19tpre)
ctrl bsl; sleep 2; adb shell input tap 400 300; sleep 1; txt "x"; shot 19t-split; txt "x"; sleep 1; dump s19t >/dev/null
TMIR=$(grep -o 'leftxx' $OUT/s19t.xml | wc -l); TSL=$(status s19t)
TTV=$(r06_typed_ok "$RDY" "$TBUF" "left")
if [ -n "${FRESH_SPLIT_WHY:-}" ]; then
  # THE PARTS MUST ADD UP TO THE NUMBER PRINTED BESIDE THEM, AND A SPLIT THAT DOES NOT IS AN INSTRUMENT DEFECT, NOT A
  # PRODUCT VERDICT - so it is NO-SIGNAL naming the step and the difference, never FAIL. A row whose own timing does not
  # compose has no reading of the split it exists to judge, and printing it as a product colour would say the opposite.
  resn R06-SPLIT-MIRROR-TAB "split opens, typing in left pane shows in both (a tab opened with Ctrl+N first)" "the cold start's parts do not compose into the number this row prints beside them (${FRESH_SPLIT_WHY} is the step to blame; ${FRESH_SPLIT}), so this row's own timing is an instrument defect and it has no reading of the split; $TCOSTT"
elif [ "$WD7" = 1 ]; then
  resn R06-SPLIT-MIRROR-TAB "split opens, typing in left pane shows in both (a tab opened with Ctrl+N first)" "the Welcome screen could not be dismissed (s19tw.xml), so the typing that came before the split never had an editor to reach (s19tpre.xml, cleared start); status $TSL; $TCOSTT"
elif [ "$TTV" = 2 ]; then
  resn R06-SPLIT-MIRROR-TAB "split opens, typing in left pane shows in both (a tab opened with Ctrl+N first)" "the editor never took a probe character after the cold start (${READY_ATTEMPTS:-12} attempts, edr.xml s19tpre.xml), so the buffer read '${TBUF:-empty}' of the four characters typed is the fixture typing before the editor accepted input, not the product dropping them; status $TSL; $TCOSTT"
elif [ "$TTV" = 0 ]; then
  res R06-SPLIT-MIRROR-TAB "split opens, typing in left pane shows in both (a tab opened with Ctrl+N first)" 0 "the editor took a probe character after ${READY_ATTEMPTS:-1} attempt(s) and was reset to empty, and then kept '${TBUF:-nothing}' of the four characters typed after it ('left'): the product lost the rest (s19tpre.xml, the first CodeEditor node with ' ||| ' stripped); status $TSL; $TCOSTT"
else
  res R06-SPLIT-MIRROR-TAB "split opens, typing in left pane shows in both (a tab opened with Ctrl+N first)" $(r06_mirror_ok "$TMIR") "status $TSL; 'leftxx' occurrences in the split dump: $TMIR (the buffer held exactly 'left' before the split, s19tpre.xml; the editor accepted its first character after ${READY_ATTEMPTS:-1} attempt(s); $TCOSTT)"
fi

# R05 terminals: new terminal, switch, copy mode, search, close
fresh; ctrl j; sleep 2; line "echo ONE_MARK"; cshift grave; sleep 2; line "echo TWO_MARK"; sleep 1; shot 28-term2
T=$(texts s28 | grep -o 'Terminal [0-9]/[0-9]' | head -1); ok=0; [ "$T" = "Terminal 2/2" ] && ok=1
res R05-SECOND "Ctrl+Shift+\` opens 2nd terminal" $ok "header: ${T:-none}"
adb shell input keycombination $CTRL 92; sleep 1; T=$(texts s29 | grep -o 'Terminal [0-9]/[0-9]' | head -1); ok=0; [ "$T" = "Terminal 1/2" ] && ok=1
res R05-SWITCH "Ctrl+PgUp switches terminal" $ok "header: ${T:-none}"
adb shell input keycombination $CTRL $SHIFT 62; sleep 1; key enter; sleep 1; shot 30-copy
logwait "KeyPort : term: copied" 10; ok=$?; ok=$((1-ok)); res R05-COPYMODE "copy mode Enter copies line (logcat confirmation)" $ok "term: copied line in logcat"
adb shell input keycombination $CTRL $SHIFT 51; sleep 1; T=$(texts s31 | grep -o 'Terminal [0-9]/[0-9]' | head -1); ok=0; [ "$T" = "Terminal 1/1" ] && ok=1
res R05-CLOSE "Ctrl+Shift+W closes terminal" $ok "header: ${T:-none}"
# THE SUBJECT IS THE INTERRUPT, NOT JUST THE PROCESS. The old row pressed Ctrl+C and hardcoded 1 with "alive check
# applied", so it was green on a build where the key reached nothing. This one proves the shell answers before the key,
# starts a command that is still running when the key arrives, presses Ctrl+C, and then asks the shell to print a second
# marker. The marker appearing is what says the interrupt returned control: with the sleep still running, the typed line
# would only sit in the tty echo and never be printed.
tmark; line "echo CTRLC_READY"; sleep 1; dump 31c0 >/dev/null; TA=$(term_text 31c0 || true)
line "sleep 20"; sleep 1; adb shell input keycombination $CTRL 31; sleep 1
line "echo CTRLC_AFTER"; sleep 3; dump 31c1 >/dev/null; TB=$(term_text 31c1 || true)
# THE INTERRUPT IS READ FROM WHAT IT DOES WHEN THE CANVAS IS NOT IN THE DUMP. With the pane's text on screen the row reads
# the two markers as before. On 48445505345's screen the TerminalPane node was absent (31c1.xml), so the row could not see an
# interrupt that worked. The interrupt has a second reading: the command typed after the key is a write, and it only runs if
# the shell came back - a shell still inside 'sleep 20' leaves the typed line in the tty and writes nothing. The app's own
# lines say the session was live before the key ("term: shell started ok=true") and that it was not torn down after it (a
# "term: leaveShell(...)" line would say so). 31c1.png is the visual record.
TAW=$(printf '%s' "$TA" | tr -d '[:space:]'); TBW=$(printf '%s' "$TB" | tr -d '[:space:]')
CF=""; CNOTE=""; CTSAY=""
if [ "$(term_out_line "$TB" CTRLC_AFTER)" = 1 ]; then
  res R05-CTRLC "Ctrl+C in shell (no crash)" 1 "legs used: dump text answered - shell printed CTRLC_READY before the key, and after Ctrl+C over a running 'sleep 20' its own output carried CTRLC_AFTER (terminal text ends: '$(printf '%s' "$TB" | tail -n 3 | tr '\n' '|')'); the marker file and the log lines were not needed for this verdict"
elif [ -n "$TAW" ] && [ "$(term_out_line "$TA" CTRLC_READY)" != 1 ]; then
  resn R05-CTRLC "Ctrl+C in shell (no crash)" "the shell never printed CTRLC_READY before the key (terminal text '$(printf '%s' "$TA" | tail -n 3 | tr '\n' '|')'), so this row cannot say the key reached a live shell"
else
  CTSH=$(tlog 'term: shell started ok=true'); CTLEFT=$(tlog 'term: leaveShell\(')
  # THE LEGS, NAMED ONE BY ONE IN EVERY VERDICT. Three readings can answer this row: the pane's text in the dump, the file
  # the command typed after the key writes, and the app's own log lines (the shell starting before the key, no leaveShell
  # after it). Run 48458072681's R05-CTRLC passed on the file plus a missing leaveShell line while the log leg was absent
  # entirely, and its sentence did not say so. A PASS with two of three legs must not read like a PASS with all three.
  if [ -n "$CTSH" ]; then CTSAY="log leg: the app logged the shell starting ('$(printf '%s' "$CTSH" | cut -c1-90)')"; else CTSAY="log leg: the app logged no 'term: shell started' line in this row, so that half of the log leg is absent"; fi
  if [ -n "$CTLEFT" ]; then CTLEFT_LEG="log leg: a 'term: leaveShell' line followed the key ('$(printf '%s' "$CTLEFT" | cut -c1-90)')"; else CTLEFT_LEG="log leg: no 'term: leaveShell' line followed the key"; fi
  CTLEGS="legs used: dump text absent (31c0.xml/31c1.xml carry no terminal text); ${CTSAY}; ${CTLEFT_LEG}"
  AF3=$(appfiles)
  if [ -n "$AF3" ]; then
    marker_rm qa-ctrlc-after.txt
    line "echo CTRLC_AFTER > $AF3/qa-ctrlc-after.txt"; sleep 2
    CF=$(marker_read qa-ctrlc-after.txt)
  else
    CNOTE="run-as could not name the app files dir, so the marker write was never attempted; "
  fi
  CFW=$(printf '%s' "$CF" | tr -d '[:space:]')
  if [ "$CFW" = CTRLC_AFTER ]; then
    res R05-CTRLC "Ctrl+C in shell (no crash)" 1 "the interrupt is read from the file leg and the log leg, not from all three: the command typed after Ctrl+C wrote $AF3/qa-ctrlc-after.txt holding CTRLC_AFTER, which a shell still inside 'sleep 20' could not have run; ${CTLEGS} (31c1.png is the visual record)"
  elif [ -z "$CFW" ] && [ -z "$TBW" ]; then
    resn R05-CTRLC "Ctrl+C in shell (no crash)" "neither reading answered: the dump after the key carries no terminal text (31c1.xml) and the command typed after the key left no ${AF3:-app-files}/qa-ctrlc-after.txt ('${CF:-nothing}'), so this row cannot say whether the key reached a live shell (${CNOTE}${CTLEGS})"
  else
    res R05-CTRLC "Ctrl+C in shell (no crash)" 0 "after Ctrl+C over a running 'sleep 20' the shell wrote '${CF:-nothing}' to $AF3/qa-ctrlc-after.txt instead of CTRLC_AFTER (terminal text: '$(printf '%s' "$TB" | tail -n 3 | tr '\n' '|')'; ${CTLEGS})"
  fi
fi

# ===== v4.1 tail: SAF helper based opens (the app has no VIEW intent filter), ssh re-setup, R07 =====
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
# THE PICKER IS A SUBJECT TOO, AND saf_open USED TO GIVE UP SILENTLY. When DocumentsUI listed the folder in grid view
# without the file in it, every caller carried on and measured the picker: run 48183201799 redded seven rows on a screen
# that was not the app (92-big12-goto.png shows the grid - broken.kt, broken.json, p5.py, saf_test.txt - with big12.txt
# nowhere and the editor behind it). A tap that misses is not a product finding, so saf_open now answers: it returns 1
# with SAF_REASON naming what it could not do, res() turns that into NO-SIGNAL for the row, and the failure is reported
# once (SAF_REASON is cleared when it is used, and at the start of every open).
SAF_REASON=""
saf_name_re() { # the file name as an ERE that cannot match inside a longer name: "test.txt" must not match "saf_test.txt"
  printf '(^|[^A-Za-z0-9_.])%s([^A-Za-z0-9_.]|$)' "$(printf '%s' "$1" | sed 's/[][\.^$*+?(){}|]/\\&/g')"; }
# THE PICKER'S LIST IS SCROLLED WITH EVIDENCE, NOT A FIXED NUMBER OF SWIPES. Run 48203995910's picker was sitting in
# Downloads with d.py, p5.py and the small files at the top and big12.txt below the fold: the five unchecked swipes after
# the drawer walk never reached it, so seven R01B rows reported NO-SIGNAL about a file one scroll away. Each swipe now has
# to move the screen - a swipe that leaves the dump byte-identical means the surface under it is not the list, and the
# loop stops and says so instead of swiping at nothing - and the picker's own search is the last fallback, because it
# filters by name, so where the file sits in the list stops mattering.
# saf_listed() went with them: it answered "is the name in this dump" for a loop that then tapped blind, and the scroll
# that replaced it answers the same question about a screen it just proved moved.
SAF_REVEAL_WHY=""
SAF_SWIPES=0
SAF_TAPPED=0
SAF_DUMPFAIL=0
SAF_OPEN_FAIL=0
CH_SEEN=0
CH_WHY=""
# A SCREEN THAT COULD NOT BE READ IS NOT A SCREEN WITHOUT THE NAME. Every dump in the picker code used to be read whether or
# not it succeeded, and a failed dump leaves an empty file: run 48214667094 has 17 zero-byte dumps and 15 of them sit in
# this code, on the first dump after an action. Each was counted as "the name is not on this screen", which is the one moment
# this code decides whether its subject is present. The helper already retries (DUMP_ATTEMPTS 5) and refuses what comes back
# empty; what was missing was the caller refusing the reading. Every dump below is now checked, and a failure is named.
saf_scroll_tap() { # $1 = file name, $2 = dump prefix, $3 = max swipes -> 0 when the name was on screen and its tap landed
  local f=$1 p=$2 max=${3:-12} i=0 pat prev cur rc
  SAF_SWIPES=0
  pat=$(saf_name_re "$f")
  if dump_to "${p}_0"; then
    if grep -qE "$pat" "$OUT/${p}_0.xml"; then
      tapt "${p}_t0" "$pat"; rc=$?
      [ "$rc" = 0 ] && return 0
      if [ "$rc" = 2 ]; then SAF_REVEAL_WHY="the name was on screen and the screen before its tap could not be read (${p}_t0: $(dump_reason))"; SAF_DUMPFAIL=1; return 1; fi
    fi
    prev=$(md5sum < "$OUT/${p}_0.xml" | cut -d' ' -f1)
  else
    SAF_REVEAL_WHY="the first screen of the picker could not be read (${p}_0: $(dump_reason))"; SAF_DUMPFAIL=1; return 1
  fi
  while [ "$i" -lt "$max" ]; do
    adb shell input swipe 540 1600 540 600 250; sleep 1; i=$((i+1))
    if ! dump_to "${p}_$i"; then
      SAF_REVEAL_WHY="the screen after swipe $i could not be read (${p}_$i: $(dump_reason))"; SAF_DUMPFAIL=1; return 1
    fi
    if grep -qE "$pat" "$OUT/${p}_$i.xml"; then
      SAF_SWIPES=$i
      tapt "${p}_t$i" "$pat"; rc=$?
      [ "$rc" = 0 ] && return 0
      if [ "$rc" = 2 ]; then SAF_REVEAL_WHY="the name was on screen after $i swipe(s) and the screen before its tap could not be read (${p}_t$i: $(dump_reason))"; SAF_DUMPFAIL=1; return 1; fi
      continue
    fi
    cur=$(md5sum < "$OUT/${p}_$i.xml" | cut -d' ' -f1)
    if [ "$cur" = "$prev" ]; then
      SAF_REVEAL_WHY="the picker's list did not scroll (swipe $i left the screen byte-identical, so the surface under the swipe was not the list)"
      return 1
    fi
    prev=$cur
  done
  SAF_REVEAL_WHY="the picker's list scrolled through $max swipe(s) without the name appearing"
  return 1
}
saf_search_tap() { # $1 = file name, $2 = dump prefix -> 0 when the picker's search filtered the list to the name and its tap landed
  local f=$1 p=$2 pat rc
  pat=$(saf_name_re "$f")
  tapt "${p}_s" '^Search$|Search'; rc=$?
  if [ "$rc" = 2 ]; then SAF_REVEAL_WHY="the screen before the search tap could not be read (${p}_s: $(dump_reason))"; SAF_DUMPFAIL=1; return 1; fi
  [ "$rc" = 0 ] || { SAF_REVEAL_WHY="the picker offered no search to fall back on"; return 1; }
  if ! dump_to "${p}_s1"; then SAF_REVEAL_WHY="the screen after the search tap could not be read (${p}_s1: $(dump_reason))"; SAF_DUMPFAIL=1; return 1; fi
  grep -qE 'android\.widget\.EditText' "$OUT/${p}_s1.xml" \
    || { SAF_REVEAL_WHY="the picker's search opened no field to type into"; return 1; }
  txt "$f"; sleep 3; key enter; sleep 3
  if ! dump_to "${p}_s2"; then SAF_REVEAL_WHY="the screen after the search query could not be read (${p}_s2: $(dump_reason))"; SAF_DUMPFAIL=1; return 1; fi
  grep -qE "$pat" "$OUT/${p}_s2.xml" \
    || { SAF_REVEAL_WHY="the picker's own search for the name found nothing"; return 1; }
  tapt "${p}_st" "$pat"; rc=$?
  [ "$rc" = 0 ] && return 0
  if [ "$rc" = 2 ]; then SAF_REVEAL_WHY="the search found it and the screen before its tap could not be read (${p}_st: $(dump_reason))"; SAF_DUMPFAIL=1; return 1; fi
  return 1
}
saf_reach() { # $1 = file name, $2 = dump prefix -> 0 when a tap meant to open the file was made; sets SAF_REVEAL_WHY
  # THE REASON MUST BELONG TO THE ATTEMPT THE ROW IS DESCRIBING. This returned 0 without touching SAF_REVEAL_WHY, so a
  # second scroll that found the name and tapped it left the FIRST scroll's failure in place, and saf_open printed that as
  # the reason the file never opened: run 48214667094's R01B rows said "the list scrolled through 12 swipe(s) without the
  # name appearing" about an attempt whose tap had been made. SAF_TAPPED is the fact those rows could not state.
  local f=$1 p=$2 acc=""
  SAF_TAPPED=0; SAF_DUMPFAIL=0
  if saf_scroll_tap "$f" "${p}_a" 12; then
    SAF_REVEAL_WHY="the list showed it after ${SAF_SWIPES:-0} swipe(s) and its tap was made"; SAF_TAPPED=1; return 0
  fi
  [ "${SAF_DUMPFAIL:-0}" = 1 ] && return 1     # an unread screen is not a fact about the list
  acc=$SAF_REVEAL_WHY
  # Recents is not Downloads: the drawer walk stays, and it now ends in the same evidenced scroll instead of five blind
  # swipes at whatever screen it landed on. THE DRAWER BUTTON IS ITS OWN PATTERN: 'Show roots|Open drawer|Navigate up' in
  # one alternation let dump order pick between three different actions, so the reach could tap "up" out of the picker.
  tapt "${p}_b" 'Show roots|Open drawer' || tapt "${p}_b2" 'Navigate up' || true
  tapt "${p}_c" '^Downloads$' || true; sleep 1
  if saf_scroll_tap "$f" "${p}_d" 12; then
    SAF_REVEAL_WHY="$acc; in Downloads: the list showed it after ${SAF_SWIPES:-0} swipe(s) and its tap was made"; SAF_TAPPED=1; return 0
  fi
  if [ "${SAF_DUMPFAIL:-0}" = 1 ]; then SAF_REVEAL_WHY="$acc; in Downloads: $SAF_REVEAL_WHY"; return 1; fi
  acc="$acc; in Downloads: $SAF_REVEAL_WHY"
  if saf_search_tap "$f" "$p"; then
    SAF_REVEAL_WHY="$acc; the search found it and its tap was made"; SAF_TAPPED=1; return 0
  fi
  if [ "${SAF_DUMPFAIL:-0}" = 1 ]; then SAF_REVEAL_WHY="$acc; $SAF_REVEAL_WHY"; return 1; fi
  SAF_REVEAL_WHY="$acc; search: $SAF_REVEAL_WHY"; SAF_TAPPED=0
  return 1
}
chooser_answer() { # $1 = a dump already on disk : answer the system "Open with" chooser when that is the screen on show.
  # ANDROID ASKED WHICH APP SHOULD OPEN THE FILE AND THE SCRIPT NEVER ANSWERED. In run 48214667094 the tap on big12.txt
  # landed and the next screen was the chooser (safv2_big12.txt.xml: package="android", "Open with", Chrome, HTML Viewer,
  # KeyPort, "Just once", "Always"), so the app was never handed the file and six rows reported NO-SIGNAL about a picker.
  # Answering the chooser is part of opening a file: KeyPort is picked, then "Always" so the next open of the same type
  # cannot come back here, and "Just once" when the chooser does not offer "Always".
  local d=$1 rc
  grep -q 'package="android"' "$OUT/$d.xml" 2>/dev/null || return 1
  grep -qE 'Open with|Just once|Always' "$OUT/$d.xml" 2>/dev/null || return 1
  CH_SEEN=1
  tapt "${d}_kp" 'KeyPort'; rc=$?
  if [ "$rc" = 2 ]; then CH_WHY="the Open-with chooser was up and the screen before the KeyPort tap could not be read ($(dump_reason))"; return 2; fi
  if [ "$rc" != 0 ]; then CH_WHY="the system Open-with chooser was up and KeyPort was not one of its handlers ($d.xml)"; return 2; fi
  sleep 2
  tapt "${d}_always" '^Always$' || tapt "${d}_once" '^Just once$' || true
  sleep 2
  CH_WHY="the system Open-with chooser was up and KeyPort was chosen from it"
  return 0
}
saf_open() { # name [settle]  (file must already be in /sdcard/Download). Returns 1 when the file was never opened.
  local f=$1 sl=${2:-4} i=0 TAP1=0 TAP2=0 WHICH="" VD_WHY="" DF_ANY=0
  SAF_REASON=""; SAF_RESET=""; SAF_REVEAL_WHY=""; SAF_TAPPED=0; SAF_DUMPFAIL=0; SAF_OPEN_FAIL=0; CH_SEEN=0; CH_WHY=""
  SAF_NAMED=0; SAF_NAME_WHY=""
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; sleep 2
  adb shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
  saf_reach "$f" "saf_${f}_1" || true
  [ "${SAF_TAPPED:-0}" = 1 ] && TAP1=1
  [ "${SAF_DUMPFAIL:-0}" = 1 ] && DF_ANY=1
  # DID IT OPEN? The editor's own status line is the answer, and the picker never renders one. Without this check a tap
  # that landed on the grid's background leaves the picker up and the next dump measures it.
  while [ "$i" -lt 6 ]; do
    if dump_to "safv_${f}"; then
      if grep -qE 'Ln [0-9]+, Col [0-9]+' "$OUT/safv_${f}.xml"; then
        # THE STATUS LINE PROVES AN EDITOR OPENED, NOT WHICH FILE IS IN IT. Run 48225957126's F14 rows could not tell "the
        # wrong file is on screen" from "go to definition is off by one", so the finding was undecidable. The verify dump
        # is asked for the name; where it does not carry one the fact is recorded here and the rows that depend on the
        # file's identity report it, instead of passing silently on an open nothing ties to the file that was asked for.
        if grep -qF "$f" "$OUT/safv_${f}.xml"; then SAF_NAMED=1; SAF_NAME_WHY=""
        else SAF_NAMED=0; SAF_NAME_WHY="the verify dump safv_${f}.xml carries the editor's status line but not the file's name '$f'"; fi
        saf_opened "$f"; sleep "$sl"; return 0
      fi
      chooser_answer "safv_${f}" || true
    else
      VD_WHY=$(dump_reason)
    fi
    sleep 1; i=$((i+1))
  done
  # THE PICKER'S OWN VIEW STATE SURVIVES A FORCE-STOP. Run 48192680555 left DocumentsUI in grid view, where uiautomator
  # hands back tiles with neither text nor content-desc - the verify dump had zero of both - so no swipe and no tap could
  # find the file and seven rows measured the picker. Clearing DocumentsUI's own data resets that view; the app's
  # persisted URI grants are held by the system grant table and by KeyPort, not in DocumentsUI's data, so they survive.
  # ONLY ON A DEVICE THIS RUN OWNS. These rows drive an emulator they boot themselves; on a physical device the picker is
  # the user's own app with their own state, and clearing it would be someone else's data. ro.kernel.qemu is 1 on the
  # emulator and unset on hardware, so the clear is skipped there and the failure is reported instead of papered over.
  if [ "$(adb shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r')" = "1" ]; then
    adb shell pm clear com.google.android.documentsui >/dev/null 2>&1; SAF_RESET=1; sleep 2
  fi
  fresh; ctrl o; sleep 4
  # THE RESET PICKER OPENS AT RECENTS, NOT IN DOWNLOAD, so the same reach runs again: the drawer, the Downloads root, the
  # evidenced scroll, then the picker's search. Without it a picker the reset made perfectly readable but that is showing
  # Recents reports NO-SIGNAL, which is the failure the reset exists to remove. Its own dumps name, so the first attempt's
  # dumps stay on disk as the evidence for what the reset recovered from.
  SAF_REVEAL_WHY=""; SAF_TAPPED=0; SAF_DUMPFAIL=0   # the second attempt's own reason is the one the row reports
  saf_reach "$f" "saf_${f}_2" || true
  [ "${SAF_TAPPED:-0}" = 1 ] && TAP2=1
  [ "${SAF_DUMPFAIL:-0}" = 1 ] && DF_ANY=1
  i=0; while [ "$i" -lt 6 ]; do
    if dump_to "safv2_${f}"; then
      if grep -qE 'Ln [0-9]+, Col [0-9]+' "$OUT/safv2_${f}.xml"; then
        # THE STATUS LINE PROVES AN EDITOR OPENED, NOT WHICH FILE IS IN IT. Run 48225957126's F14 rows could not tell "the
        # wrong file is on screen" from "go to definition is off by one", so the finding was undecidable. The verify dump
        # is asked for the name; where it does not carry one the fact is recorded here and the rows that depend on the
        # file's identity report it, instead of passing silently on an open nothing ties to the file that was asked for.
        if grep -qF "$f" "$OUT/safv2_${f}.xml"; then SAF_NAMED=1; SAF_NAME_WHY=""
        else SAF_NAMED=0; SAF_NAME_WHY="the verify dump safv2_${f}.xml carries the editor's status line but not the file's name '$f'"; fi
        saf_opened "$f"; sleep "$sl"; return 0
      fi
      chooser_answer "safv2_${f}" || true
    else
      VD_WHY=$(dump_reason)
    fi
    sleep 1; i=$((i+1)); done
  # THE FILE WAS ASKED FOR AND DID NOT OPEN is a reading of the app. THE NAME WAS NEVER ON SCREEN is a reading of the
  # harness. They were one NO-SIGNAL, and that is why six rows could report "the picker never opened big12.txt" about a
  # tap that had landed on a system chooser nobody answered.
  if [ "$TAP1$TAP2" = "00" ] && { [ "$DF_ANY" = 1 ] || [ -n "$VD_WHY" ]; }; then
    # A SCREEN THAT COULD NOT BE READ IS NOT AN ABSENT FILE. This is the one place the old code turned an instrument
    # failure into "the name was never on screen", and 15 of the run's 17 zero-byte dumps land in this path.
    SAF_OPEN_FAIL=0
    SAF_REASON="the picker was never made to tap $f, and a screen it needed could not be read, so whether the name was ever on it is not known${SAF_REVEAL_WHY:+ ($SAF_REVEAL_WHY)}${VD_WHY:+ (the verify screen could not be read either: $VD_WHY)}"
  elif [ "$TAP1$TAP2" = "00" ]; then
    SAF_OPEN_FAIL=0
    SAF_REASON="the picker never opened $f: the name was never on screen to tap, and the editor's status line never appeared, so what this row measured after it was the picker and not the app${SAF_REVEAL_WHY:+ ($SAF_REVEAL_WHY)}"
  else
    SAF_OPEN_FAIL=1; SAF_OPEN_FAIL_ANY=1
    if [ "$TAP1" = 1 ] && [ "$TAP2" = 1 ]; then WHICH="both attempts"; elif [ "$TAP1" = 1 ]; then WHICH="the first attempt"; else WHICH="the second attempt"; fi
    printf '%s\n' "$f" >> "$OUT/saf-open-failed.txt"
    SAF_REASON="the picker tapped $f in $WHICH and the editor never showed a status line in six dumps after it${CH_WHY:+ ($CH_WHY)}${SAF_REVEAL_WHY:+ (the reach: $SAF_REVEAL_WHY)}; R01-SAF-OPEN carries this as a FAIL"
  fi
  return 1
}
saf_opened() { printf '%s\n' "$1" >> "$OUT/saf-open-opened.txt"; }
saf_open_row() { # THE PICKER'S TAP ON A FILE'S NAME IS A SUBJECT OF ITS OWN. A tap that was made and opened nothing is a
  # reading of the app, so it cannot hide inside the NO-SIGNAL the dependent rows report: it gets a row of its own, always
  # emitted, so the run says which of the two happened without a reader reconstructing it from a reason string.
  local failed opened
  failed=$(sort -u "$OUT/saf-open-failed.txt" 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')
  opened=$(sort -u "$OUT/saf-open-opened.txt" 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')
  # THIS ROW'S EVIDENCE IS THE OPEN LOG, NOT A PICKER REASON. res() turns a leftover SAF_REASON into NO-SIGNAL, so a
  # reason the last open left behind would relabel the FAIL this row exists to write.
  SAF_REASON=""; SAF12=""
  dump_last_consume   # this row judges from the open log, not from a screen: a stale failed dump must not relabel it
  if [ -n "$failed" ]; then
    res R01-SAF-OPEN "the picker's tap on a file's name opens that file in the editor" 0 "asked for and never opened: $failed (the name was on screen and its tap was made, and the editor showed no status line in six dumps after it; the rows that needed the file report NO-SIGNAL naming this one). Opened in the same run: ${opened:-none}"
  elif [ -n "$opened" ]; then
    res R01-SAF-OPEN "the picker's tap on a file's name opens that file in the editor" 1 "every file the picker was made to tap opened: $opened"
  else
    resn R01-SAF-OPEN "the picker's tap on a file's name opens that file in the editor" "no file was opened through the picker in this run, so this row has no reading of the tap"
  fi
}
setup_ssh() { # regenerate the key (earlier steps wipe app data), authorize it, open a first ssh session so the app saves the target
  # SSH_EVID IS THE ROW'S EVIDENCE, BUILT HERE WHERE THE FACTS ARE. "see 49-ssh2.png" is a pointer, not evidence: the row
  # has to say in its own cell what was read, from which file, and which line of the app's log followed the attempt.
  SSH_EVID=""
  fresh; ctrl j; sleep 2; line "key"; sleep 5
  PUB=$(adb shell run-as $PKG cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//')
  if [ -z "$PUB" ]; then SSH_EVID="the app wrote no public key to shared_prefs/keyport_ssh.xml after Ctrl+J and 'key', so nothing was authorized (frame 49-ssh2.png)"; return 1; fi
  echo "$PUB" | sudo -u qa tee /home/qa/.ssh/authorized_keys >/dev/null; sudo chmod 600 /home/qa/.ssh/authorized_keys; sudo chown qa:qa /home/qa/.ssh/authorized_keys
  markl; line "ssh qa@10.0.2.2"; logwait_new "KeyPort : ssh: shell open" 30; local r=$?; shot 49-ssh2
  local got; got=$(tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -m1 'ssh: shell open' | cut -c1-110)
  if [ "$r" = 0 ]; then
    SSH_EVID="key '${PUB:0:20}...' (${#PUB} chars) read back from shared_prefs/keyport_ssh.xml and written to /home/qa/.ssh/authorized_keys; the app's own log then carried '$(printf '%s' "$got")' within 30s of 'ssh qa@10.0.2.2' (frame 49-ssh2.png)"
  else
    SSH_EVID="key '${PUB:0:20}...' (${#PUB} chars) authorized, but the app's log carried no 'ssh: shell open' line within 30s of 'ssh qa@10.0.2.2' (frame 49-ssh2.png), so the shell the SFTP and git rows need was never proved open"
  fi
  line "exit"; sleep 2; return $r
}

# R01 content: files opened through the SAF picker. 2 MB = LIGHT (editable). 12 MB = read-only viewer.
python3 - <<'PYX'
open('/tmp/big2.txt','w').write(''.join('line of text %d\n'%i for i in range(120000)))
open('/tmp/big12.txt','w').write(''.join('line of text %d abcdefghijklmnop\n'%i for i in range(400000)))
PYX
adb push /tmp/big2.txt /sdcard/Download/big2.txt >/dev/null; adb push /tmp/big12.txt /sdcard/Download/big12.txt >/dev/null
# THE WINDOW IS THE CODEBASE'S NUMBER, NOT A REMEMBERED ONE. Main's ruling is that the editor's window must not exceed
# NORMAL_MAX_BYTES and that the note must name the number it actually holds, so the rows below read the constant from the
# source they are testing instead of grepping a remembered "2". On f0136c1d the window became 1 MB for a good reason, and
# three rows written against "first 2 of" and a 50000..70000 line band would have redded a correct fix.
LF_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/app/src/main/kotlin/app/keyport/ide/LargeFileStrategy.kt"
window_mb() { # the MB of a file the viewer shows, read from the source under test; empty when the constant cannot be read
  sed -n 's/.*NORMAL_MAX_BYTES *= *\([0-9]*\)L.*/\1/p' "$LF_SRC" 2>/dev/null | head -1; }
window_lines() { # $1 = MB shown, $2 = the host copy of the file that was pushed -> last line index inside that window
  [ -s "$2" ] || return 1
  python3 - "$1" "$2" <<'PYW'
import sys
mb, path = int(sys.argv[1]), sys.argv[2]
with open(path, 'rb') as f: d = f.read(mb << 20)
print(max(0, d.count(b'\n') - 1))
PYW
}
WMB=$(window_mb); WLINES=""; [ -n "$WMB" ] && WLINES=$(window_lines "$WMB" /tmp/big12.txt)
# EXPERIMENT, THIS COMMIT ONLY: THE PICKER IS CLEARED BEFORE THE FIRST OPEN, NOT ONLY AFTER A FAILURE. Run 48203995910
# left DocumentsUI in a state where the first picker row of the run already could not read it, and a reset that fires on
# failure spends that row's screen discovering what a clear at the start would have prevented. Once per run, and only on
# a device this run owns: on hardware the picker is the user's own app with their own state (ro.kernel.qemu is 1 on the
# emulator and unset on hardware, the same test the failure path uses). Said on stdout, next to the run's other facts,
# rather than inside results.md, because it is a fact about how the run was set up and not a row's reading.
if [ "$(adb shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r')" = "1" ]; then
  adb shell pm clear com.google.android.documentsui >/dev/null 2>&1
  echo "Picker pre-reset: DocumentsUI data was cleared once before the first open, so every picker row in this run starts from a clean picker rather than from whatever the previous row left."
fi
saf_open big2.txt 8; shot 57-big2; T=$(texts s57 | grep -c 'big2.txt'); LM=$(texts s57 | grep -c 'light mode')
adb shell input tap 400 700; sleep 1; S0=$(status s57a); txt "qq"; sleep 1; S1=$(status s57b)
C0=${S0##*Col }; C1=${S1##*Col }
res R01-SAF-2MB "2 MB file opens via SAF in light mode and stays editable (status shows light mode, Col +2 after typing qq; the huge text node is not in the dump)" $([ "$T" -gt 0 ] && [ "$LM" -gt 0 ] && [ -n "$C0" ] && [ "$C1" = "$((C0+2))" ] && echo 1 || echo 0) "tab nodes $T, light-mode nodes $LM, before '$S0' after '$S1'"
# THE ROW CANNOT READ THE DOCUMENT TEXT, SO IT DOES NOT CLAIM TO. Run 48183201799 redded this row on "first-line nodes 0":
# the viewer was up (the tab and the note were in the dump), and the document's own text node was not - a 1 MB text node is
# not something uiautomator hands back, which is why R01-SAF-2MB already reads the status line instead of the text. So the
# row asserts what the instrument can see: the read-only viewer, the note naming the codebase's own window, the caret at the
# top, and the caret NOT moving when qq is typed. That last one is a discriminator, not a formality: the same two keystrokes
# move Col by 2 on the editable 2 MB screen in the row above, so "Col unchanged" separates read-only from editable in this
# run. The document's content is asserted by R01B-GOTO/SCROLL/TAIL/FIND, which read Ln/Col as the viewer scrolls; the drawn
# pixels are a MANUAL row over the screenshot, because only a person can read a picture.
OPEN12=0; saf_open big12.txt 10 && OPEN12=1; shot 58-big12
T=$(texts s58 | grep -c 'big12.txt'); TC=$(grep -c 'text="[^"]' "$OUT/s58.xml" 2>/dev/null)
WN=0; [ -n "$WMB" ] && WN=$(texts s58 | grep -cF "read-only, first $WMB of")
# THE TAP IS NOT TYPING. The caret starts at Ln 1 Col 1, then the tap that focuses the editor moves it wherever it lands -
# in run 48192680555 that was Ln 8 Col 6 - and only then does qq get typed. Reading the status line before the tap and
# after the keystrokes measured the tap, not the refusal. So the top-of-file reading is taken first, the post-tap reading
# is taken after the tap, and the assertion compares that one with the reading after qq.
A0=$(status s58); C00=${A0##*Col }
adb shell input tap 400 700; sleep 1; S0=$(status s58a); txt "qq"; sleep 1; texts s58b >/dev/null; S1=$(status s58b)
Q=$(grep -c '>qq\|qq<\|"qq' "$OUT/s58b.xml" 2>/dev/null)
C0=${S0##*Col }; C1=${S1##*Col }
res R01-SAF-12MB "12 MB file opens via SAF in the read-only viewer: the note names the codebase's window, the caret starts at Ln 1 Col 1, and typing qq does not move it" $([ "$T" -gt 0 ] && [ "$WN" -gt 0 ] && [ "$C00" = 1 ] && [ "$C1" = "$C0" ] && echo 1 || echo 0) "tab nodes $T, window-note nodes $WN (NORMAL_MAX_BYTES=${WMB:-unread}), at open '$A0', after the focusing tap '$S0', after qq '$S1' (the editable 2 MB screen moves Col by +2 for the same qq), qq text nodes $Q, text nodes in the dump $TC"
# THE ROW THAT STANDS BEHIND THE 12 MB CLAIM HAD AN EMPTY EVIDENCE CELL. resm takes four arguments (id, feature, ok,
# evidence) and this call passed three, so the sentence was written into the ignored slot and the artifact carried a blank
# cell (run 48203995910). It also reports NO-SIGNAL when the viewer never opened, instead of a MANUAL that reads as "a
# human looked at it": a picture of the picker is not a picture of the drawn lines.
if [ "$OPEN12" = 1 ]; then
  resm R01-SAF-12MB-TEXT "the first lines of the 12 MB file are drawn on screen" 1 "58-big12.png: the top of the text pane should read \"line of text 0\" and the lines below it in order, which is what this row asks; the dump carries $TC text nodes and none of them is the document's own text, so the picture is the evidence here"
else
  resn R01-SAF-12MB-TEXT "the first lines of the 12 MB file are drawn on screen" "the 12 MB file never opened, so 58-big12.png shows the picker and nothing about the drawn lines was measured (see R01-SAF-12MB)"
fi

# F15 markdown preview
printf '# Title Heading\n\n- item one\n- item two\n\n**bold** text\n' > /tmp/t.md; adb push /tmp/t.md /sdcard/Download/t.md >/dev/null
saf_open t.md 4; cshift v; sleep 3; shot 55-md; EXACT=$(texts s55 | grep -c '^Title Heading$'); RAW=$(texts s55 | grep -c '# Title Heading')
res F15-PREVIEW "markdown preview renders heading without '#'" $([ "$EXACT" -gt 0 ] && echo 1 || echo 0) "exact heading nodes $EXACT, raw '# ' nodes $RAW; tab $(texts s55 | grep -c 't.md')"

# F16 LSP (python): signature help for len(
printf 'x = 1\n' > /tmp/t.py; adb push /tmp/t.py /sdcard/Download/t.py >/dev/null
saf_open t.py 4; adb shell input tap 400 700; sleep 1; adb shell input keycombination $CTRL 123; txt "len("; sleep 35; key del; txt "("; sleep 12; shot 56-lsp
SIG=$(texts s56 | grep -c 'obj'); res F16 "Python signature help shows for len( (LSP running)" $([ "$SIG" -gt 0 ] && echo 1 || echo 0) "signature nodes: $SIG; tab $(texts s56 | grep -c 't.py')"

# F11/F12/F13 over ssh. Needs a fresh key: earlier steps cleared app data.
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt; cd /home/qa && git init -q . 2>/dev/null; git config user.email qa@example.com; git config user.name qa; echo one > tracked.txt; git add tracked.txt; git commit -qm init; echo two >> tracked.txt'
setup_ssh; SSH_RC=$?
res PREREQ-SSH "app key regenerated, authorized, ssh shell opens (prereq for SFTP/git)" $([ "$SSH_RC" = 0 ] && echo 1 || echo 0) "$SSH_EVID"
fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; shot 50-sftp-palette; key down; key enter; sleep 4; shot 51-sftp-open
TAB=$(texts s51 | grep -c 'crlf.txt'); res F07-SFTP-LIST "SFTP palette lists and opens crlf.txt" $([ "$TAB" -gt 0 ] && echo 1 || echo 0) "crlf.txt nodes: $TAB"
# --- v4.4 F12 diagnostic: which action wipes the remote doc? snapshots (shot+status+dump) at each stage ---
snap() { shot "$1"; texts "d$1" >/dev/null; echo "$1: $(grep -o 'Ln [0-9]*, Col [0-9]*' $OUT/d$1.xml | head -1) | lines: $(grep -c 'line1\|line2' $OUT/d$1.xml)" >> "$OUT/f12-diag.txt"; }
: > "$OUT/f12-diag.txt"
snap 51a-after-open
adb shell input tap 400 700; sleep 1; snap 51b-after-tap
adb shell input keycombination $CTRL 123; sleep 1; snap 52a-after-ctrl-end
txt "zz"; sleep 1; snap 52b-after-typing-before-save
ctrl s; sleep 4; shot 52-sftp-saved
BYTES=$(sudo od -An -c /home/qa/crlf.txt | tr -s ' ' | tr '\n' ' '); echo "$BYTES" > "$OUT/crlf-bytes.txt"
BARE=$(sudo python3 -c "d=open('/home/qa/crlf.txt','rb').read(); print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'))")
res R01a "SFTP save of an edited file preserves CRLF (bare LF, CRLF: $BARE)" $([ "${BARE% *}" = "0" ] && [ "${BARE#* }" -ge 2 ] && sudo grep -q zz /home/qa/crlf.txt && echo 1 || echo 0) "bytes: ${BYTES:0:120}"
res F07-SFTP-SAVE "SFTP edit saved to server (contains zz)" $(sudo grep -q zz /home/qa/crlf.txt && echo 1 || echo 0) "see crlf-bytes.txt"
# variant B: restore server file, reopen, plain End (no Ctrl), type yy
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt'
fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; key down; key enter; sleep 4; snap 53a-B-open
adb shell input tap 400 700; sleep 1; key end; sleep 1; snap 53b-B-after-end
txt "yy"; sleep 1; snap 53c-B-after-typing; ctrl s; sleep 4
sudo od -An -c /home/qa/crlf.txt | tr -s ' ' | tr '\n' ' ' > "$OUT/crlf-bytes-B.txt"
res F12-REMOTE-END "variant B (plain End, no Ctrl) remote edit keeps line1/line2 (diag)" $(sudo grep -q line1 /home/qa/crlf.txt && echo 1 || echo 0) "bytes: $(cat $OUT/crlf-bytes-B.txt | cut -c1-120)"
# variant C: type with no cursor move at all
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt'
fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; key down; key enter; sleep 4
txt "ww"; sleep 1; snap 54a-C-after-typing-no-move; ctrl s; sleep 4
sudo od -An -c /home/qa/crlf.txt | tr -s ' ' | tr '\n' ' ' > "$OUT/crlf-bytes-C.txt"
res F12-REMOTE-TYPE "variant C (type at open, no key) remote edit keeps line1/line2 (diag)" $(sudo grep -q line1 /home/qa/crlf.txt && echo 1 || echo 0) "bytes: $(cat $OUT/crlf-bytes-C.txt | cut -c1-120)"
# variant D (control): LOCAL CRLF file via SAF, Ctrl+End, type zz
printf 'line1\r\nline2\r\n' > /tmp/crlfl.txt; adb push /tmp/crlfl.txt /sdcard/Download/crlfl.txt >/dev/null
saf_open crlfl.txt 4; snap 55a-D-local-open; adb shell input tap 400 700; sleep 1; adb shell input keycombination $CTRL 123; sleep 1; txt "zz"; sleep 1; snap 55b-D-local-after-typing
res F12-REMOTE-CRLF "variant D (local CRLF, Ctrl+End, zz) keeps line1/line2 (diag)" $([ "$(grep -c 'line1' $OUT/d55b-D-local-after-typing.xml)" -gt 0 ] && echo 1 || echo 0) "$(tail -1 $OUT/f12-diag.txt)"
# NOTE: the next steps need the ssh session state, so reopen the remote folder as before
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt'

cshift g; sleep 5; shot 54-git; G=$(texts s54 | grep -c 'tracked.txt'); key esc
res F13-GIT-LIST "Ctrl+Shift+G lists changed file tracked.txt (remote git, same session as SFTP)" $([ "$G" -gt 0 ] && echo 1 || echo 0) "tracked.txt nodes: $G; $(texts s54 | grep -m1 'Failed' | cut -c1-80)"
adb shell input keycombination $ALT ${K[e]}; sleep 4; shot 53-remote-tree; N=$(texts s53 | grep -c 'crlf.txt')
res R04 "Alt+E shows server folder in sidebar" $([ "$N" -gt 0 ] && echo 1 || echo 0) "crlf.txt nodes: $N"
# F09 remote grep (Alt+G): a needle on line 3 of a server file must be listed with its line number, and the row must open the file at that line.
# The file is written to both plausible roots of remoteFs.cwd so the row does not depend on which directory the session is in.
sudo -u qa bash -c 'for d in /home/qa /home/qa/repo; do mkdir -p $d; printf "alpha\nbeta\nZZGREP42 needle\n" > $d/greptarget.txt; done'
# Alt+E above ends with goFocus(Focus.TREE), and every Alt chord in MainActivity.dispatchKeyEvent sits inside
# `if (alt && !ctrl && focus == Focus.EDITOR)`, while remoteTreeKey returns on an alt key and its caller still returns
# true - so the next Alt+G is swallowed. Tap the editor first, which is where the shortcut is documented to work, and
# say in the evidence that the focus was restored.
adb shell input tap 400 600; sleep 2; texts s96f >/dev/null; FOC=$(status s96f)
alt g; sleep 2; texts s96p >/dev/null; PAL=$(grep -c 'ZZGREP42\|Search in Files\|grep' "$OUT/s96p.xml")
txt "ZZGREP42"; key enter; sleep 6; shot 96b-rgrep; texts s96b >/dev/null
RG=$(grep -c 'greptarget.txt:3' $OUT/s96b.xml)
res F09-SERVER-GREP "Alt+G greps the server: 'ZZGREP42' lists greptarget.txt:3" $([ "$RG" -gt 0 ] && echo 1 || echo 0) "row nodes: $RG; palette nodes after Alt+G: $PAL (0 = the keystroke never opened the palette); focus restored to the editor before the keystroke (status '${FOC:-none}'); $(texts s96b | grep -m1 -iE 'results|Failed|No results' | cut -c1-70)"
key enter; sleep 5; shot 96c-rgrep-open; texts s96c >/dev/null; RS=$(status s96c)

# The status line alone was not evidence: the editor was already on line 3 of crlfl.txt, so "Ln 3," was true before the
# keystroke and the row passed while the palette had never opened. The opened document has to be named.
# THE COUNT NAMES ITS DUMP WHEN IT CANNOT BE TAKEN. s96c.xml is the screen after Enter on the grep row, which is the only
# thing that can say whether the tab opened; a dump that failed used to arrive here as 0 nodes and read as "no tab".
GTNOSIG=""; xml_count GT 'greptarget.txt' "$OUT/s96c.xml" || GTNOSIG="$COUNT_WHY"
if [ -n "$GTNOSIG" ]; then
  resn F09-GREP-ROW "selecting the grep row opens the server file at that line" "$GTNOSIG; that dump is the screen after Enter on the grep row, so the opened tab was never read (status '$RS' was, and it does not name a file)"
else
res F09-GREP-ROW "selecting the grep row opens the server file at that line (greptarget.txt tab nodes ${GT:-0}, status '$RS', expect Ln 3)" $([ "${GT:-0}" -ge 1 ] && case "$RS" in "Ln 3,"*) echo 1;; *) echo 0;; esac || echo 0) "see 96c-rgrep-open.png"
fi

# F09-FROM-TREE: the same chord, from the state the app itself leaves you in. Alt+E opens the server folder and moves the
# focus into the tree (toggleRemoteTree ends with goFocus(Focus.TREE)), so this is the very next keystroke a user makes
# after opening the server folder. Before the fix it was swallowed and nothing happened.
# The tree has to be CLOSED before the keystroke below, so that the Alt+E that opens it is the one that moves the focus
# into it; a tree that was already on screen would leave the focus in the editor and this row would pass on the editor
# path, which is the path that already worked.
TR=0; for _i in 1 2 3; do texts s96t >/dev/null; xml_count TR 'SFTP' "$OUT/s96t.xml" || { sleep 2; continue; }; [ "$TR" -eq 0 ] && break; alt e; sleep 3; done
TRNOSIG=""; alt e; sleep 4; texts s96t >/dev/null; xml_count TR 'SFTP' "$OUT/s96t.xml" || TRNOSIG="$COUNT_WHY"; SR0=$(status s96t)
PGNOSIG=""; alt g; sleep 3; texts s96t2 >/dev/null; xml_count PG 'Search in Files|grep|Type, Enter to search|rgrep' "$OUT/s96t2.xml" || PGNOSIG="$COUNT_WHY"
key esc; sleep 2; texts s96t3 >/dev/null; SR1=$(status s96t3); adb shell input tap 400 600; sleep 1
if [ -n "$PGNOSIG" ] || [ -n "$TRNOSIG" ]; then
  resn F09-FROM-TREE "Alt+G opens the server grep palette from the tree that Alt+E just opened" "${PGNOSIG:-$TRNOSIG}; s96t2.xml is the screen after Alt+G from the tree and s96t.xml the tree the chord was pressed in, so the palette (or the tree) was never read"
else
res F09-FROM-TREE "Alt+G opens the server grep palette from the tree that Alt+E just opened (server tree nodes ${TR:-0})" $([ "${PG:-0}" -gt 0 ] && echo 1 || echo 0) "palette nodes after Alt+G from the tree: ${PG:-0}; server tree nodes before the keystroke: ${TR:-0}; see s96t2 dump"
fi
# The chord firing is half of what a user feels. The other half is getting back: a palette opened from the tree must
# return the caret to the editor it was in, not leave the keyboard in the tree. openPalette sets
# palReturn = if (focus == Focus.TERMINAL) Focus.TERMINAL else Focus.EDITOR, so this is the assertion that would red if
# that ever stopped being true - and it needs the palette to have OPENED to count, or a dead chord would pass it.
res F09-TREE-RESTORE "closing the palette opened from the tree puts the caret back in the editor where it was (status before '${SR0:-none}', after Esc '${SR1:-none}'; palette had opened: ${PG:-0} nodes)" $([ "${PG:-0}" -gt 0 ] && [ -n "$SR0" ] && [ "$SR0" = "$SR1" ] && echo 1 || echo 0) "see s96t/s96t3 dumps"

# R06-CARET AND THE NO-TAP TYPING ROWS MOVED OUT to tools/qa/caret_rows.sh (group 'caret'): the split toggle and
# the caret it has to keep are the same question the split block above answers, and the four typing rows share
# their fixture.

# R07 multi-cursor
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "one"; line "two"; line "three"; txt "four"
adb shell input keycombination $CTRL 122; sleep 1         # Ctrl+Home
calt down; calt down; calt down; txt "x"; sleep 1; shot 70-multi; texts s70 >/dev/null
M=$(grep -c 'xone.*xtwo.*xthree.*xfour' $OUT/s70.xml)
res R07-MULTI-TYPE "Ctrl+Alt+Down x3 then type x puts x at column 1 of all 4 lines" $([ "$M" -gt 0 ] && echo 1 || echo 0) "matching nodes: $M"
ctrl z; sleep 1; texts s71 >/dev/null; U=$(grep -c 'xone\|xtwo' $OUT/s71.xml); U2=$(grep -c 'one.*two.*three.*four' $OUT/s71.xml)
res R07-MULTI-UNDO "Ctrl+Z undoes the multi-cursor typing in one step" $([ "$U" = 0 ] && [ "$U2" -gt 0 ] && echo 1 || echo 0) "x nodes after undo $U, original nodes $U2"
adb shell input keycombination $CTRL 122; calt down; calt down; key del; sleep 1; shot 72-bs; texts s72 >/dev/null
BS1=$(grep -c 'one' $OUT/s72.xml); BS4=$(grep -c 'four' $OUT/s72.xml)
res R07-BACKSPACE "Backspace at col 0 with three carets: the document still holds all four lines (one nodes $BS1, four nodes $BS4)" $([ "$BS1" -gt 0 ] && [ "$BS4" -gt 0 ] && echo 1 || echo 0) "text: $(grep -o 'one[^"]*four' $OUT/s72.xml | head -1 | cut -c1-80)"
key esc; txt "z"; sleep 1; texts s73 >/dev/null
# The property is that Esc left one caret, so one keystroke edits one place. Counting the z characters in the document
# says that without betting on which line the surviving caret sits on - the Backspace row above joins the lines, so a
# line number here was a bet on a neighbouring row's state, not on the feature.
ZT=$(grep -o 'text="[^"]*"' "$OUT/s73.xml" | grep -o 'z' | wc -l | tr -d ' ')
ZDOC=$(grep -o 'text="[^"]*z[^"]*"' "$OUT/s73.xml" | head -1 | cut -c1-60)
res R07-ESC "Esc leaves multi-cursor: typing then edits one place only (z characters in the document: $ZT, expect 1)" $([ "$ZT" = 1 ] && echo 1 || echo 0) "document node: $ZDOC; see 73 dump"
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "foo bar foo baz foo"
adb shell input keycombination $CTRL 122; ctrl d; ctrl d; ctrl d; txt "q"; sleep 1; shot 74-ctrld; texts s74 >/dev/null
D=$(grep -c 'q bar q baz q' $OUT/s74.xml); res R07-CTRL-D "Ctrl+D x3 on a word then type replaces all 3 occurrences" $([ "$D" -gt 0 ] && echo 1 || echo 0) "nodes: $D"
ctrl z; sleep 1; texts s75 >/dev/null; D2=$(grep -c 'foo bar foo baz foo' $OUT/s75.xml)
res R07-CTRL-D-UNDO "Ctrl+Z after Ctrl+D replace restores in one step" $([ "$D2" -gt 0 ] && echo 1 || echo 0) "nodes: $D2"

# F10 SAF picker: Ctrl+O, pick saf_test.txt
printf 'saf hello\n' > /tmp/saf_test.txt; adb push /tmp/saf_test.txt /sdcard/Download/saf_test.txt >/dev/null
saf_open saf_test.txt 3; shot 60-saf-opened; SF=$(texts s60 | grep -c 'saf hello\|saf_test.txt')
res F10-SAF-PICKER "SAF Ctrl+O picker opens saf_test.txt" $([ "$SF" -gt 0 ] && echo 1 || echo 0) "nodes: $SF; see 60-saf-opened.png"

# ===== v4.5: ROADMAP-ID coverage (F03 F04 F05 F09 F10 F11 F14 F15 F18 F19 R01b). Labels below are ROADMAP IDs. =====
dl() { printf "$2" > /tmp/$1; adb push /tmp/$1 /sdcard/Download/$1 >/dev/null; }
dl p5.py 'import os\n'; dl d.py 'import os\nx = undefined_name\n'; dl f.py 'def hello(a):\n    return a\nhello(1)\n'; dl snp.py '\n'
dl crlfl.txt 'line1\r\nline2\r\n'; printf 'caf\xe9\n' > /tmp/cp.txt; adb push /tmp/cp.txt /sdcard/Download/cp.txt >/dev/null
CE() { adb shell input keycombination $CTRL 123; sleep 1; }   # Ctrl+End
# F05 jedi completion: Ctrl+Space after os.getc
saf_open p5.py 4; adb shell input tap 400 700; sleep 1; CE; txt "os.getc"; adb shell input keycombination $CTRL 62; sleep 12; shot 80-complete; key enter; sleep 1
G=$(texts s80 | grep -c 'os.getcwd'); res F05 "Ctrl+Space after os.getc shows popup (see 80-complete.png) and Enter inserts os.getcwd" $([ "$G" -gt 0 ] && echo 1 || echo 0) "os.getcwd nodes: $G"
# F11 diagnostics (pyflakes) + Problems list
saf_open d.py 4; PRE=0; dismiss_welcome s81pre || PRE=1; sleep 8; cshift m; sleep 3; shot 81-problems; texts s81 >/dev/null
# A problems row renders as "E <line>:<col>  <message>", so the count cannot be satisfied by the source text on screen.
# The dump is taken here, by this row: the row used to grep s81.xml, which no line ever wrote, so an empty variable met
# `[ "$P" -gt 0 ]`, the shell printed "integer expected", and the row reported FAIL with an empty evidence cell.
# THE ROW HAS TO PROVE THE PANEL OPENED, AND TO GIVE AN ASYNC PRODUCER TIME. It used to read one dump after a fixed
# sleep and call 0 rows a FAIL; with diagnostics arriving asynchronously, "not yet" and "never" are the same dump, so
# that FAIL is a verdict on the row's patience. The panel says "No problems" when it opened with an empty list
# (MainActivity:1782), which is how the row tells "the list rendered and held nothing" from "no list was ever read".
PANEL=0; P=0; ATT=0
while [ "$ATT" -lt 3 ]; do
  ATT=$((ATT+1))
  if [ "$ATT" -gt 1 ]; then cshift m; sleep 2; cshift m; sleep 2; fi   # close and reopen: a fresh read of a live list
  shot "81-problems-$ATT"; texts "s81-$ATT" >/dev/null
  [ -s "$OUT/s81-$ATT.xml" ] || { sleep 4; continue; }
  grep -q 'No problems' "$OUT/s81-$ATT.xml" && PANEL=1
  P=0; xml_count P 'text="[EW] [0-9]+:[0-9]+' "$OUT/s81-$ATT.xml" || continue   # a dump that did not land is an attempt, not a panel with no rows
  [ "${P:-0}" -gt 0 ] && { PANEL=1; break; }
  sleep 4
done
if [ "${PANEL:-0}" = 0 ]; then
  resn F11-UNDEFINED "Python diagnostics: undefined name appears in Problems (Ctrl+Shift+M)" "the Problems panel never opened in $ATT attempt(s) - no 'No problems' and no problem row in any dump - so the list was never read; see 81-problems-1.png"
elif [ "${PRE:-0}" != 0 ]; then
  resn F11-UNDEFINED "Python diagnostics: undefined name appears in Problems (Ctrl+Shift+M)" "$OVERLAY_UP, so the editor was not the surface being judged"
elif [ "${P:-0}" -gt 0 ]; then
  res F11-UNDEFINED "Python diagnostics: undefined name appears in Problems (Ctrl+Shift+M)" 1 "problem rows: $P (attempt $ATT)"
else
  res F11-UNDEFINED "Python diagnostics: undefined name appears in Problems (Ctrl+Shift+M)" 0 "the panel opened ('No problems') and still held 0 problem rows after $ATT attempt(s), ~$((ATT*6))s of waiting"
fi
# F11 local diagnostics, JSON and brackets. Both messages are produced by the checker and appear nowhere in the file,
# so a dead dispatch cannot satisfy them: before the language table landed, Diagnostics.check returned emptyList()
# for every file and these two rows were the only thing that would have said so.
dl broken.json '{"a": }\n'
saf_open broken.json 6; PRE=0; dismiss_welcome s97apre || PRE=1; adb shell input tap 400 700; sleep 1; txt " "; sleep 3; cshift m; sleep 3; shot 97a-problems-json; texts s97a >/dev/null
PJ=$(grep -cE 'text="E [0-9]+:[0-9]+ +Expected literal value' "$OUT/s97a.xml")
res F11-JSON "broken JSON raises a problem: Problems shows 'Expected literal value' at the gap, which is not in the source" $([ "$PRE" = 0 ] && [ "$PJ" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE" = 0 ] || echo "$OVERLAY_UP; ")problem rows: $PJ; see 97a-problems-json.png"
dl broken.kt 'fun f() {\n  println(1)\n'
saf_open broken.kt 6; PRE2=0; dismiss_welcome s97bpre || PRE2=1; adb shell input tap 400 700; sleep 1; txt " "; sleep 3; cshift m; sleep 3; shot 97b-problems-bracket; texts s97b >/dev/null
PB=$(grep -c "never closed" "$OUT/s97b.xml")
res F11-BRACKET "unclosed bracket raises a problem: Problems says \"'{' is never closed\"" $([ "$PRE2" = 0 ] && [ "$PB" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE2" = 0 ] || echo "$OVERLAY_UP; ")message nodes: $PB; see 97b-problems-bracket.png"

# F13 grammar honesty: a file the table has no grammar for must say so in the status bar. Before this, a .rb file showed
# "Plain text", which is exactly what a grammar that loaded and produced nothing shows - the same silent-state defect
# as the truncation. statusline-off.patch removes the naming and this row goes red on it.
dl notes.rb 'puts 1\n'
saf_open notes.rb 4; PRE3=0; dismiss_welcome s98pre || PRE3=1; sleep 2; texts s98 >/dev/null
NG=$(grep -c "no grammar for .rb" "$OUT/s98.xml")
res F13-NOGRAMMAR "a file with no grammar names its extension in the status bar (no grammar for .rb)" $([ "$PRE3" = 0 ] && [ "$NG" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE3" = 0 ] || echo "$OVERLAY_UP; ")nodes: $NG"
f14_why() { # prints why the F14 rows cannot judge, or nothing when the editor is known to hold f.py
  # THE REASON THE OPEN FAILED COMES FIRST. The first version of this guard checked only the name, so when saf_open itself
  # failed - run 48237489497, where the verify dump died with no output at all - the row said "the verify dump was never
  # asked for the filename" and threw the real reason in SAF_REASON away. That is the empty-reason shape one layer up.
  # It prints instead of emitting, so each row below keeps its own call site and the emission census still counts three.
  if [ -n "${SAF_REASON:-}" ]; then printf '%s' "the open of f.py never landed: $SAF_REASON"; return 0; fi
  if [ -n "${SAF12:-}" ]; then printf '%s' "$SAF12"; return 0; fi
  if [ "${SAF_NAMED:-0}" != 1 ]; then printf '%s' "the open is not tied to f.py: ${SAF_NAME_WHY:-the verify dump never carried the file name}"; return 0; fi
  return 1
}
# F14 hover / definition / rename on f.py (caret on hello at line 3)
saf_open f.py 4; adb shell input tap 400 700; sleep 1; ctrl g; txt "3"; key enter; sleep 1; markl; adb shell input keycombination $ALT 36; sleep 10; shot 82-hover
H=$(texts s82 | grep -c 'Esc closes')
# THE HOVER ROW IS ON THE SAME OPEN AS THE OTHER TWO, and it was the one that passed. Run 48225957126's s83 shows the editor
# holding notes.rb while these three rows believed it held f.py, so a green hover here was green about a file the row never
# named. Same guard, same reason: the row says which file it measured or it does not judge.
F14W=$(f14_why); SAF_REASON=""    # captured once: all three rows share this one open, so they share its reason
if [ -n "$F14W" ]; then
  resn F14-HOVER "Alt+H hover shows documentation bar" "$F14W, so the row does not judge a file it cannot name (hover nodes: $H, s82.xml)"
else
  res F14-HOVER "Alt+H hover shows documentation bar" $([ "$H" -gt 0 ] && echo 1 || echo 0) "hover nodes: $H (f.py was named in the verify dump; s82.xml)"
fi
key esc; adb shell input keyevent 142; sleep 6; S=$(status s83); shot 83-def; ok=0; echo "$S" | grep -q "Ln 1," && ok=1
# WHICH FILE IS ON SCREEN IS PART OF THE SETUP, NOT A DETAIL. Without it a wrong open and an off-by-one in the jump are
# the same evidence, and run 48225957126's "Ln 2, Col 1" could not be read either way.
if [ -n "$F14W" ]; then
  resn F14-DEFINITION "F12 go to definition jumps from call (line 3) to def (line 1)" "$F14W, so the row does not judge a file it cannot name (the status line reads '${S:-none}', s83.xml)"
else
  res F14-DEFINITION "F12 go to definition jumps from call (line 3) to def (line 1)" $ok "from Ln 3, F12 left the status line at '${S:-none}'; f.py was named in the verify dump and the screen is s83.xml"
fi
adb shell input keyevent 132; sleep 2; texts s84pre >/dev/null; RDLG=$(grep -cE 'Rename|rename' "$OUT/s84pre.xml")
if [ -n "$F14W" ]; then
  resn F14-RENAME "F2 rename symbol renames def and call (greet appears)" "$F14W, so the row does not judge a file it cannot name"
elif [ "${RDLG:-0}" -eq 0 ]; then
  # A RENAME THAT NEVER OPENED ITS DIALOG IS NOT A RENAME THAT DID NOTHING. The row counted 'greet' nodes after typing
  # into whatever was on screen, so "the dialog never appeared" and "the symbol was not renamed" were one FAIL.
  resn F14-RENAME "F2 rename symbol renames def and call (greet appears)" "F2 opened no rename dialog: no node matching Rename is in s84pre.xml, so the text typed after it went into whatever had focus"
else
  txt "greet"; key enter; sleep 8; shot 84-rename; R=$(texts s84 | grep -c 'greet')
  res F14-RENAME "F2 rename symbol renames def and call (greet appears)" $([ "$R" -gt 0 ] && echo 1 || echo 0) "greet nodes: $R (the dialog was up first: $RDLG nodes in s84pre.xml; f.py named in the verify dump)"
fi
# F15 snippet tab stops: for<Tab> n<Tab> xs
snp() { shot "$1"; texts "d$1" >/dev/null; echo "$1: $(grep -o 'Ln [0-9]*, Col [0-9]*' $OUT/d$1.xml | head -1) size $(wc -c < $OUT/d$1.xml)" >> "$OUT/f15-diag.txt"; }; : > "$OUT/f15-diag.txt"
saf_open snp.py 4; adb shell input tap 400 700; sleep 1; CE; txt "for"; key tab; sleep 1; snp 85a-expanded; txt "n"; sleep 1; snp 85b-typed-n; key tab; sleep 1; snp 85c-second-tab; txt "xs"; sleep 1; snp 85d-typed-xs; shot 85-snippet
SN=$(texts s85 | grep -c 'for n in xs'); res F15-SNIPPET "snippet: for<Tab>, n, Tab, xs gives 'for n in xs:'" $([ "$SN" -gt 0 ] && echo 1 || echo 0) "nodes: $SN"
# F15 variant B: same keys through `input keyevent` (not `input text`) to tell injection from product; NUL check on the dump
dl snp2.py '\n'; saf_open snp2.py 4; adb shell input tap 400 700; sleep 1; CE; txt "for"; key tab; sleep 1; adb shell input keyevent 42; sleep 1; snp 86a-B-typed-n; key tab; sleep 1; adb shell input keyevent 52 47; sleep 1; snp 86b-B-typed-xs
SB=$(texts s86b >/dev/null; grep -c 'for n in xs' $OUT/d86b-B-typed-xs.xml); res F15-SNIPPET-B "variant B (keyevents n, Tab, x s) gives 'for n in xs:' (injection vs product)" $([ "$SB" -gt 0 ] && echo 1 || echo 0) "nodes: $SB; dump bytes $(wc -c < $OUT/d86b-B-typed-xs.xml)"
# F14 format: Alt+Shift+F on x=1 gives x = 1
dl fmt.py 'x=1\ny  =  2\n'; saf_open fmt.py 4; adb shell input tap 400 700; sleep 1
# This row read the screen ONCE, ten seconds after the keystroke, and it came back 0 here and 1 on 849cc4e with the same
# product bytes - a row that flips on unchanged bytes is worse than a red one. The formatter is in-process and the
# emulator's speed is not a property of the product, so the observation gets a deadline instead of one look, and the
# unformatted source has to be on screen before the keystroke or the row was never looking at the file it names.
texts s87pre >/dev/null; FBNOSIG=""; xml_count FB 'x=1' "$OUT/s87pre.xml" || FBNOSIG="$COUNT_WHY"
adb shell input keycombination $ALT $SHIFT 34
FM=0; for _i in $(seq 1 12); do sleep 2; texts s87 >/dev/null; xml_count FM 'x = 1' "$OUT/s87.xml" || continue; [ "${FM:-0}" -gt 0 ] && break; done; shot 87-format
if [ -n "$FBNOSIG" ]; then
  resn F14-FORMAT "Alt+Shift+F formats x=1 to x = 1 (in-process formatter)" "$FBNOSIG; s87pre.xml is the screen the keystroke was aimed at, so whether the source was on screen was never read"
elif [ "${FB:-0}" -lt 1 ]; then
  resn F14-FORMAT "Alt+Shift+F formats x=1 to x = 1 (in-process formatter)" "the fmt.py source was not on screen before the keystroke (x=1 nodes ${FB:-0} in s87pre), so the formatter was not exercised"
else
  res F14-FORMAT "Alt+Shift+F formats x=1 to x = 1 (in-process formatter)" $([ "${FM:-0}" -gt 0 ] && echo 1 || echo 0) "formatted nodes: ${FM:-0}; the unformatted source was on screen before the keystroke: ${FB:-0}; waited up to 24s"
fi
# F10 line commands on an untitled doc (each one undo step)
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "one"; line "two"; txt "three"; adb shell input keycombination $CTRL 122; sleep 1
adb shell input keycombination $ALT 20; sleep 1; texts s86 >/dev/null; M=$(grep -c 'two&#10;one' $OUT/s86.xml)
res F10-MOVE-DOWN "Alt+Down moves the line down (one,two -> two,one)" $([ "$M" -gt 0 ] && echo 1 || echo 0) "nodes: $M"
ctrl z; sleep 1; texts s87 >/dev/null; U=$(grep -c 'one&#10;two&#10;three' $OUT/s87.xml); res F10-MOVE-UNDO "Ctrl+Z undoes the move in one step" $([ "$U" -gt 0 ] && echo 1 || echo 0) "nodes: $U"
adb shell input keycombination $SHIFT $ALT 20; sleep 1; texts s88 >/dev/null; D=$(grep -c 'one&#10;one' $OUT/s88.xml); res F10-DUPLICATE "Shift+Alt+Down duplicates the line" $([ "$D" -gt 0 ] && echo 1 || echo 0) "nodes: $D"
ctrl z; adb shell input keycombination $CTRL $SHIFT 39; sleep 1; texts s89 >/dev/null; DL=$(grep -c 'two&#10;three' $OUT/s89.xml); res F10-DELETE-LINE "Ctrl+Shift+K deletes the line (first line one removed)" $([ "$DL" -gt 0 ] && echo 1 || echo 0) "nodes: $DL"

# ===== v0.28.4 F10 wrap/zoom/indent: the app reports font size and wrap mode (logcat "view: font=.. wrap=.. via=.."),
# so these rows assert the state the app holds instead of a toast. Indent/outdent had no row at all.
K[lbracket]=71; K[rbracket]=72
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 1; txt "wrapcheck"; sleep 1
# Both states are in the app's own Settings overlay - "Word wrap" renders ON/OFF and "Font size" renders the number - so
# the rows read what the app says about itself. There is no logcat line for either: no Kotlin source emits one, and a
# marker added to product code so a test could read it would make the row a lie.
tapt f10_a '^Settings$'; sleep 2; texts s97w >/dev/null; W1=$(setting_value s97w "Word wrap"); key esc; sleep 1
alt z; sleep 1; tapt f10_b '^Settings$'; sleep 2; texts s97w2 >/dev/null; W2=$(setting_value s97w2 "Word wrap"); key esc; sleep 1
# THE SAME RULE AS F10-FONT ONE LINE BELOW IT: an overlay that gave no word-wrap state is a row that could not look,
# not a wrap that did not toggle. The old expression redded for an empty reading, so a Settings overlay that did not open
# would have been reported as Alt+Z failing. The verdict is a function so F10-WRAP-CTL can feed it the cases that must fail.
f10_wrap_ok() { # $1 wrap state before Alt+Z, $2 after -> 1 flipped, 0 did not, 2 nothing to compare
  [ -n "$1" ] && [ -n "$2" ] || { echo 2; return; }
  case "$1$2" in ONON|OFFOFF) echo 0; return ;; esac
  case "$1$2" in ONOFF|OFFON) echo 1; return ;; esac
  echo 2
}
WV=$(f10_wrap_ok "$W1" "$W2")
if [ "$WV" = 2 ]; then
  resn F10-WRAP "Alt+Z toggles word wrap: Settings shows it flipping" "the Settings overlay gave no word-wrap state to compare ('${W1:-none}' before Alt+Z, '${W2:-none}' after), so this row cannot say what the chord did; it opened the overlay twice, so one that did not open and one without a Word wrap line both land here"
elif [ "$WV" = 0 ]; then
  res F10-WRAP "Alt+Z toggles word wrap: Settings shows it flipping ('${W1}' -> '${W2}')" 0 "Word wrap in Settings: '${W1}' -> '${W2}', the same state on both sides of Alt+Z"
else
  res F10-WRAP "Alt+Z toggles word wrap: Settings shows it flipping ('${W1}' -> '${W2}')" 1 "Word wrap in Settings: '${W1}' -> '${W2}' across Alt+Z"
fi
res F10-WRAP-CTL "the F10-WRAP verdict refuses a state that did not flip and reports nothing to compare when a reading is missing or is not a wrap state" $([ "$(f10_wrap_ok ON OFF)" = 1 ] && [ "$(f10_wrap_ok OFF ON)" = 1 ] && [ "$(f10_wrap_ok ON ON)" = 0 ] && [ "$(f10_wrap_ok OFF OFF)" = 0 ] && [ "$(f10_wrap_ok '' ON)" = 2 ] && [ "$(f10_wrap_ok ON '')" = 2 ] && [ "$(f10_wrap_ok 'Font size' ON)" = 2 ] && echo 1 || echo 0) "ON -> OFF = 1; OFF -> ON = 1; ON -> ON = 0; OFF -> OFF = 0; no first reading = 2; no second reading = 2; a value that is not a wrap state = 2"
ctrl equals; sleep 1; tapt f10_c '^Settings$'; sleep 2; texts s97f >/dev/null; F1=$(setting_value s97f "Font size"); key esc; sleep 1
ctrl equals; sleep 1; tapt f10_d '^Settings$'; sleep 2; texts s97f2 >/dev/null; F2=$(setting_value s97f2 "Font size"); key esc; sleep 1
# A ROW THAT CANNOT READ ITS SUBJECT REPORTS NO-SIGNAL, NOT FAIL. Both readings come off the Settings overlay, and an
# overlay that did not open, or opened without its Font size line, leaves the value empty - which the old expression
# turned into a FAIL about the zoom. That is the mirror of EF09, which could never red at all: this one redded for a
# reason that was not the product's, and a red that means "I could not look" teaches everyone to distrust the reds.
# The old test also compared with shell integer arithmetic, so a size the app renders as 18.0 was a bash syntax error
# rather than a reading. The verdict is a function so F10-FONT-CTL can feed it the cases that must fail.
f10_font_ok() { # $1 size after the first press, $2 after the second -> 1 rose by 2, 0 did not, 2 nothing to compare
  [ -n "$1" ] && [ -n "$2" ] || { echo 2; return; }
  printf '%s' "$1" | grep -qE '^[0-9]+([.][0-9]+)?$' || { echo 2; return; }
  printf '%s' "$2" | grep -qE '^[0-9]+([.][0-9]+)?$' || { echo 2; return; }
  awk -v a="$1" -v b="$2" 'BEGIN{exit !((b+0)==(a+0)+2)}' && { echo 1; return; }
  echo 0
}
FV=$(f10_font_ok "$F1" "$F2")
if [ "$FV" = 2 ]; then
  resn F10-FONT "Ctrl+= raises the font by 2 per press: Settings shows the size" "the Settings overlay gave no font size to compare ('${F1:-none}' after the first press, '${F2:-none}' after the second), so this row cannot say what the chord did; it opened the overlay twice, so one that did not open and one without a Font size line both land here"
elif [ "$FV" = 0 ]; then
  res F10-FONT "Ctrl+= raises the font by 2 per press: Settings shows the size ('${F1}' -> '${F2}')" 0 "Font size in Settings: '${F1}' -> '${F2}', not the +2 one press of zoom(2f) writes (MainActivity.kt:3059)"
else
  res F10-FONT "Ctrl+= raises the font by 2 per press: Settings shows the size ('${F1}' -> '${F2}')" 1 "Font size in Settings: '${F1}' -> '${F2}' across one press of Ctrl+= (zoom(2f), MainActivity.kt:3059)"
fi
res F10-FONT-CTL "the F10-FONT verdict refuses a size that did not move and one that moved by the wrong step, and reports nothing to compare when a reading is missing or is not a number" $([ "$(f10_font_ok 16 18)" = 1 ] && [ "$(f10_font_ok 16.0 18.0)" = 1 ] && [ "$(f10_font_ok 16 16)" = 0 ] && [ "$(f10_font_ok 16 20)" = 0 ] && [ "$(f10_font_ok '' 18)" = 2 ] && [ "$(f10_font_ok 16 '')" = 2 ] && [ "$(f10_font_ok ON 18)" = 2 ] && echo 1 || echo 0) "16 -> 18 = 1; 16.0 -> 18.0 = 1; 16 -> 16 = 0; 16 -> 20 = 0; no first reading = 2; no second reading = 2; 'ON' -> 18 = 2"
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 1; txt "abc"; sleep 1
ctrl rbracket; sleep 1; texts s97i >/dev/null; IN=$(grep -c 'text="    abc"' "$OUT/s97i.xml")
res F10-INDENT "Ctrl+] indents the line by one unit of 4 spaces (text='    abc' nodes: $IN)" $([ "$IN" -gt 0 ] && echo 1 || echo 0) "see s97i dump"
ctrl lbracket; sleep 1; texts s97o >/dev/null; OD=$(grep -c 'text="abc"' "$OUT/s97o.xml"); OD2=$(grep -c 'text="    abc"' "$OUT/s97o.xml")
res F10-OUTDENT "Ctrl+[ outdents it back (text='abc' nodes: $OD; still indented: $OD2)" $([ "$OD" -gt 0 ] && [ "$OD2" = 0 ] && echo 1 || echo 0) "see s97o dump"
# F04 replace all
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "alpha%sbeta%salpha"; ctrl h; sleep 1; txt "alpha"; key tab; txt "XX"; adb shell input keycombination $CTRL 66; sleep 1; key esc; sleep 1; shot 90-replace
texts s90 >/dev/null; RP=$(grep -c 'XX beta XX' $OUT/s90.xml); res F04-REPLACE-ALL "Ctrl+H replace all: alpha->XX in both places" $([ "$RP" -gt 0 ] && echo 1 || echo 0) "nodes: $RP"
# F04 find: f.py is "def hello(a):" / "    return a" / "hello(1)", so 'return' occurs on line 2 only.
# The row asserts the caret line, not the column: the column is the find bar's business, the line is the property.
saf_open f.py 4; adb shell input tap 400 700; sleep 1; adb shell input keycombination $CTRL 122; sleep 1
ctrl f; sleep 2; txt "return"; key enter; sleep 2; shot 96-find; FS=$(status s96)
res F04-FIND "Ctrl+F 'return' moves the caret to the only match (status '$FS', expect Ln 2)" $(case "$FS" in "Ln 2,"*) echo 1;; *) echo 0;; esac) "status after find: $FS"
# F18 bracket jump
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "x(ab)"; sleep 1
# The bracket has to be in the buffer before the chord means anything: with an empty buffer every status reads
# "Ln 1, Col 1", the three statuses are equal, and the row reports FAIL about a jump it never had a target for.
BJ=$(texts s91pre | grep -c 'x(ab)')
adb shell input keycombination $CTRL 122; adb shell input keyevent 22; adb shell input keyevent 22; sleep 1; S0=$(status s91a)
adb shell input keycombination $CTRL $SHIFT 73; sleep 1; S1=$(status s91b)
adb shell input keycombination $CTRL $SHIFT 73; sleep 1; S2=$(status s91c); shot 91b-bracket
# THE EVIDENCE CELL HAS TO BE ABLE TO CARRY THE FAILURE. It said "see 91b-bracket.png" while the verdict depended on
# three status strings that lived in the feature column, so a reader could not see why the row was red. The statuses
# are in the evidence now, and a buffer that never received the bracket is a NO-SIGNAL rather than a verdict.
if [ "${BJ:-0}" -eq 0 ]; then
  resn F18-BRACKET "Ctrl+Shift+\\ jumps to the matching bracket and back" "the typed 'x(ab)' is not in the buffer (s91pre), so the chord had no bracket to jump to; statuses ${S0:-none} / ${S1:-none} / ${S2:-none}"
else
  res F18-BRACKET "Ctrl+Shift+\\ jumps to the matching bracket and back: from '$S0' to '$S1' (must differ) and a second jump returns to '$S2' (must equal the start)" $([ -n "$S0" ] && [ "$S1" != "$S0" ] && [ "$S2" = "$S0" ] && echo 1 || echo 0) "from ${S0:-none} to ${S1:-none}, back to ${S2:-none}; see 91b-bracket.png"
fi
dl f.py 'def hello(a):\n    return a\nhello(1)\n'   # F14-RENAME renamed hello to greet above: put the fixture back
saf_open f.py 4; adb shell input tap 400 700; sleep 1; texts s91cpre >/dev/null
# The outline can only list f.py's symbol if f.py is the file on screen: the row reads that first, so an open that
# did not land is a NO-SIGNAL about the row's setup rather than a FAIL about the outline.
# THE SYMBOL IS READ FROM THE BUFFER THE CHORD WILL RUN ON, NOT REMEMBERED. The row asked for 'hello', the name dl writes
# to the device file, but saf_open on a file that is already open as a modified tab ("● f.py") shows the tab's own
# buffer, not the disk: run 48261630647's s91cpre holds "def greet(a): ..." (F14-RENAME's unsaved edit) and its
# 91c-outline.png lists "Function greet :1" - the outline worked and the row reported NO-SIGNAL on a name it never read
# off the screen. The expected symbol is the first def in the dump before the chord; the outline must list that name in
# an outline entry ("Function <name>"), not merely contain the word, because the buffer node behind the palette holds
# it too and a plain count passes with the outline closed.
OSYM=$(grep -oE 'def [A-Za-z_][A-Za-z0-9_]*' "$OUT/s91cpre.xml" 2>/dev/null | head -1 | awk '{print $2}')
OFPNOSIG=""; xml_count OFP 'f\.py' "$OUT/s91cpre.xml" || OFPNOSIG="$COUNT_WHY"
adb shell input keycombination $ALT 43; sleep 3; shot 91c-outline; texts s91d >/dev/null
if [ -n "$OFPNOSIG" ]; then
  resn F18-OUTLINE "Alt+O lists the outline: a symbol of f.py's buffer appears as an outline entry" "$OFPNOSIG; s91cpre.xml is the buffer before the chord, so the symbol the outline should list was never read"
elif [ -z "${OSYM:-}" ] || [ "${OFP:-0}" -eq 0 ]; then
  resn F18-OUTLINE "Alt+O lists the outline: a symbol of f.py's buffer appears as an outline entry" "no f.py tab or no 'def' in the buffer before the chord (s91cpre: f.py nodes ${OFP:-0}, symbol '${OSYM:-none}'), so the outline had no symbol of its to list"
else
  OL=$(texts s91d | grep -c -E "Function.*\b$OSYM\b")
  OLBUF=$(texts s91d | grep -c -E "\b$OSYM\b")
  res F18-OUTLINE "Alt+O lists the outline: f.py's symbol '$OSYM' (read from the buffer before the chord) appears as an outline entry" $([ "$OL" -gt 0 ] && echo 1 || echo 0) "outline entries 'Function ... $OSYM': $OL (any node naming it, buffer included: $OLBUF); symbol read from s91cpre, f.py nodes $OFP; see 91c-outline.png"
fi
# F19 local CRLF and windows-1252 byte-exact save via SAF
saf_open crlfl.txt 4; adb shell input tap 400 700; sleep 1; CE; txt "zz"; ctrl s; sleep 4; adb exec-out cat /sdcard/Download/crlfl.txt | od -An -c | tr -s ' ' | tr '\n' ' ' > "$OUT/crlf-local-bytes.txt"
BL=$(adb exec-out cat /sdcard/Download/crlfl.txt | python3 -c "import sys;d=sys.stdin.buffer.read();print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'), b'zz' in d)")
res F19-LOCAL-CRLF "local CRLF file edited and saved via SAF keeps CRLF (bare LF, CRLF, zz: $BL)" $([ "${BL%% *}" = "0" ] && echo "$BL" | grep -q True && echo 1 || echo 0) "bytes: $(cut -c1-100 $OUT/crlf-local-bytes.txt)"

# The pair lives in f19_pair.inc.sh so a control build runs exactly this code; the body is unchanged.
. "$(dirname "$0")/f19_pair.inc.sh"
f19_pair
saf_open cp.txt 4; adb shell input tap 400 700; sleep 1; CE; txt "x"; ctrl s; sleep 4; CP=$(adb exec-out cat /sdcard/Download/cp.txt | od -An -tx1 | tr -s ' ' | tr '\n' ' ')
res F19-WIN1252 "windows-1252 file (caf+0xE9) saved back with the single byte e9, not UTF-8 c3 a9: $CP" $(echo "$CP" | grep -q 'e9' && ! echo "$CP" | grep -q 'c3 a9' && echo 1 || echo 0) "hex: $CP"
# R01b viewer go-to-line
saf_open big12.txt 10; SAF12="$SAF_REASON"; PRE92=0; dismiss_welcome s92pre || PRE92=1; ctrl g; txt "5000"; key enter; sleep 3; shot 92-big12-goto; texts s92 >/dev/null; BG=$(grep -c 'line of text 49[0-9][0-9]\|line of text 50[0-9][0-9]' $OUT/s92.xml)
# THE ROW ASSERTED TEXT ITS OWN DUMP CANNOT CARRY. This counted 'line of text 49xx|50xx' nodes in s92.xml, and the 12 MB
# viewer's dump holds one text node and none of them is the document's own text - the same fact R01-SAF-12MB-TEXT is
# MANUAL for, and says so. So the row could never pass however the app behaved, and its FAIL said "nodes: 0" about the
# dump rather than about the jump. It is a screenshot judgement now, the way the drawn first lines already are.
if [ "$PRE92" != 0 ]; then
  resn R01B-GOTO "12 MB viewer: Ctrl+G 5000 shows lines around 5000" "$OVERLAY_UP was up, so the chord was typed into it; counted in s92.xml: $BG 'line of text 49xx/50xx' nodes"
else
  resm R01B-GOTO "12 MB viewer: Ctrl+G 5000 shows lines around 5000 (MANUAL, the picture is the evidence: a 12 MB viewer's dump carries no document text)" 0 "s92.xml carries $BG 'line of text 49xx/50xx' nodes and the file's own text is not in this dump at all (see R01-SAF-12MB-TEXT), so the jump is judged from 92-big12-goto.png"
fi
# Which mode is this tab in? LargeOpen cuts a file over the light threshold to the first VIEW_BYTES, read-only, and the
# status bar is where that is visible: "read-only". Every large-file row below asserts it first.
MO=$(grep -c 'read-only' "$OUT/s92.xml")
res R01B-MODE "12 MB file opens in large-file mode: the status bar says read-only" $([ "$PRE92" = 0 ] && [ "$MO" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE92" = 0 ] || echo "$OVERLAY_UP; ")read-only nodes: $MO"
# The truncation must be on screen for as long as it is in force, not only in a toast after a refused keystroke.
TR=$(grep -o 'read-only, first [0-9]* of [0-9]* MB' "$OUT/s92.xml" | head -1)
TRN=$(printf '%s' "$TR" | sed -n 's/read-only, first \([0-9]*\) of [0-9]* MB/\1/p')
if [ -z "$WMB" ]; then
  resn R01B-TRUNC "the truncation is on screen before anyone types and names the codebase's window" "NORMAL_MAX_BYTES could not be read from $LF_SRC, so there is no number to hold the status line to (note on screen: '${TR:-none}')"
else
  res R01B-TRUNC "the truncation is on screen before anyone types and names the codebase's window: status line '${TR:-none}' against NORMAL_MAX_BYTES ${WMB} MB" $([ "$PRE92" = 0 ] && [ -n "$TRN" ] && [ "$TRN" = "$WMB" ] && echo 1 || echo 0) "$([ "$PRE92" = 0 ] || echo "$OVERLAY_UP; ")see s92 dump"
fi
# R01b scroll: the highest visible line number must increase after a swipe (the viewer renders a window, it does not load the file)
LASTV() { texts "$1" | grep -o 'line of text [0-9]*' | sed 's/.* //' | sort -n | tail -1; }
VB=$(LASTV s92); H0=$(sha)
adb shell input swipe 400 1000 400 400 300; sleep 2; adb shell input swipe 400 1000 400 400 300; sleep 2
shot 92b-big12-scroll; texts s92b >/dev/null; VA=$(LASTV s92b); H1=$(sha)
# THE GESTURE HAS TO BE SHOWN TO HAVE LANDED. A swipe that the surface never received leaves the screen identical, and
# the row then reports "the viewer does not scroll" about a surface it never touched. Identical screen = NO-SIGNAL
# about the gesture; a screen that changed while the line number did not rise is the product's answer.
if [ "$H0" = "$H1" ]; then
  resn R01B-SCROLL "12 MB viewer scrolls: the highest visible line number rises (before ${VB:-none}, after ${VA:-none})" "the screen is byte-identical after two swipes ($H0), so the gesture never reached the surface; before ${VB:-none}, after ${VA:-none}"
else
  # THE EVIDENCE CELL HAS TO CARRY THE NUMBERS THE VERDICT RESTS ON. It said only "see 92b-big12-scroll.png" while the
  # decision was VB against VA - the same defect F18-BRACKET's comment describes fixing one block above. And the numbers
  # themselves are not in the dump: a 12 MB viewer's dump carries no 'line of text N' nodes, so the rise is a screenshot
  # judgement, the same one R01-SAF-12MB-TEXT already is.
  resm R01B-SCROLL "12 MB viewer scrolls: the highest visible line number rises (MANUAL, the picture is the evidence: a 12 MB viewer's dump carries no document text)" 0 "the screen changed after two swipes (before $H0, after $H1), so the gesture reached the surface; 'line of text N' nodes before ${VB:-none}, after ${VA:-none} - the dump does not carry them, so the rise is judged from 92b-big12-scroll.png"
fi
# THE FIND BAR ON A TRUNCATED TAB HAS TO ANSWER. Run 48225957126 recorded "ANR in app.keyport.ide ... Waited 5000ms for
# KeyEvent(SPACE)" between R01B-SCROLL and R01B-FIND, while this tab's find bar was being typed into: one keystroke ran a
# search over the whole loaded window, a full copy of the buffer and a match index, on the main thread. THE BASELINE IS
# TAKEN HERE, BEFORE ANYTHING IS TYPED: a baseline taken after the event counts zero and reports "no new ANR" over an ANR,
# which is exactly what run 48225957126's ALL row did (its evidence said "no crash, no new ANR" in the run whose log
# carries the ANR, because its baseline was read after 04:59:53). QA's ANR-TRACE row captures the trace when one appears;
# this row is the verdict on the app answering.
# THE GATE, AND IT IS R01B-MODE RATHER THAN THE FIND BAR. R01B-MODE is the row that says a 12 MB tab is on screen at all:
# without it there is no document for the find bar to search, no keystroke lands in one, and an ANR that never fired
# because nothing was typed is not evidence about the fix. Run 48237489497 had every R01B row NO-SIGNAL - that block's own
# open failed on 14 dumps whose reason was empty - and ANR-TRACE's green there read as if the fix had landed. The bar being
# absent is the symptom; R01B-MODE is the cause, so this asks R01B-MODE first and gives no verdict about the ANR without it.
MODE_PASS=0; grep -q '^| R01B-MODE |.*| PASS |' "$OUT/results.md" 2>/dev/null && MODE_PASS=1
if [ "$MODE_PASS" -eq 0 ]; then
  resn R01B-FIND-ANSWER "12 MB viewer: one character typed into the find bar over the loaded window is answered" "R01B-MODE did not pass in this run, so no 12 MB tab was on screen: the find bar had no document to search and this row typed into none, which is why no ANR can be read from it either way. R01B-MODE's own line: $(grep -m1 '^| R01B-MODE |' "$OUT/results.md" 2>/dev/null | cut -c1-200)"
  resn R01B-FIND-FLOOR "12 MB viewer: a find count the finder stopped counting is shown as a floor ('n/N+'), not as a total it did not compute" "R01B-MODE did not pass in this run, so there was no 12 MB tab and no find count to read; R01B-MODE's own line is in results.md"
else
ctrl f; sleep 1
ANRC0=$(adb logcat -d 2>/dev/null | grep -c "ANR in $PKG" || true)
TF0=$(date +%s)
txt "l"; sleep 1; shot 92e-big12-find-answer; texts s92e >/dev/null
TF1=$(date +%s)
FBAR=$(grep -o 'text="[^"]*\[aa\][^"]*"' "$OUT/s92e.xml" 2>/dev/null | head -1 | sed 's/^text="//;s/"$//')
FBC=$(printf '%s' "$FBAR" | grep -oE '[0-9]+/[0-9]+\+?' | head -1)
# An ANR is declared 5s after the block starts, so the count is read again once it would have been declared.
sleep 8
ANRC1=$(adb logcat -d 2>/dev/null | grep -c "ANR in $PKG" || true)
ANRD=$(( ${ANRC1:-0} - ${ANRC0:-0} ))
if [ -z "$FBAR" ]; then
  resn R01B-FIND-ANSWER "12 MB viewer: one character typed into the find bar over the loaded window is answered" "the find bar is not on the screen after the character was typed (s92e), so there is no count to read; new ANR of app.keyport.ide since this row's own baseline: $ANRD (${ANRC0:-none} -> ${ANRC1:-none}); see 92e-big12-find-answer.png"
  # The floor row's subject is the same count: a bar that is not there measures nothing, so it is NO-SIGNAL too, never a
  # FAIL about a count it never read.
  resn R01B-FIND-FLOOR "12 MB viewer: a find count the finder stopped counting is shown as a floor ('n/N+'), not as a total it did not compute" "the find bar is not on the screen after the character was typed (s92e), so there is no count to read; see 92e-big12-find-answer.png"
else
  res R01B-FIND-ANSWER "12 MB viewer: one character typed into the find bar over the loaded window is answered - the bar shows '${FBC:-no count}' and no ANR of app.keyport.ide follows it (own baseline ${ANRC0:-none}, now ${ANRC1:-none}), typed and dumped in $((TF1-TF0))s" $([ -n "$FBC" ] && [ "$ANRD" -eq 0 ] && [ $((TF1-TF0)) -le 20 ] && echo 1 || echo 0) "bar '${FBAR:-none}', count '${FBC:-none}', new ANR $ANRD, typed+dumped in $((TF1-TF0))s; trace row: ANR-TRACE; see 92e-big12-find-answer.png"
  # ...and the count it shows is a floor, not a total: the loaded window holds far more matches for one character than any
  # finder should enumerate per keystroke, so the bar has to say it stopped counting instead of printing a number it did not
  # compute. The form is asserted, not the cap's value, so a different cap does not make this row red.
  FBF=$(printf '%s' "$FBC" | grep -cE '^[0-9]+/[0-9]+\+$' || true)
  res R01B-FIND-FLOOR "12 MB viewer: a find count the finder stopped counting is shown as a floor ('n/N+'), not as a total it did not compute" $([ "${FBF:-0}" -eq 1 ] && echo 1 || echo 0) "count cell '${FBC:-none}' from the find bar in s92e (floor form: ${FBF:-0})"
fi
fi
# R01b find inside the 12 MB file: Ctrl+F 'line of text 9000' must bring that line into view
# THE FIND BAR IS CLOSED BEFORE IT IS OPENED AGAIN. R01B-FIND-ANSWER leaves its one typed 'l' in the bar and Ctrl+F does not
# clear it, so run 48276783549's 92c-find.png reads "lline of text 9000, no matches" and the caret stayed on Ln 1. The
# row typed into a bar that was not empty. Esc closes it, Ctrl+F opens a fresh one, and a bar that still holds the old
# character is reported as a setup fact (NO-SIGNAL), not as a find that failed.
VFPRE=$(status s92cpre); VFPLN=$(printf '%s' "$VFPRE" | grep -oE 'Ln [0-9]+' | grep -oE '[0-9]+' | head -1)
key esc; sleep 1; ctrl f; sleep 2; txt "line of text 9000"; key enter; sleep 3; shot 92c-big12-find; texts s92c >/dev/null
VFBAR=$(grep -o 'text="[^"]*line of text 9000[^"]*"' "$OUT/s92c.xml" | head -1 | sed 's/^text="//;s/"$//')
# THE NODE COUNT OF THE QUERY IS NOT A MEASUREMENT OF THE FIND. The find bar's own text field holds 'line of text 9000',
# so grepping the dump for it counted the row's own keystrokes: run 48261630647 PASSed this row with "nodes: 1" on a
# screen where nothing said the view had moved. The caret line is the app's own report of where the match landed and it
# is the only thing on this screen that separates "the find worked" from "the query is in the field", so that is what the
# row asserts now.
VFST=$(status s92c); VFLN=$(printf '%s' "$VFST" | grep -oE 'Ln [0-9]+' | grep -oE '[0-9]+' | head -1)
VFWANT=$(awk -v from="${VFPLN:-1}" -v q="line of text 9000" 'BEGIN{n=0} {n++; if(n>=from && index($0,q)){print n; exit}}' /tmp/big12.txt)
if printf '%s' "$VFBAR" | grep -q 'lline of text'; then
  resn R01B-FIND "12 MB viewer find: Ctrl+F 'line of text 9000' and Enter put the caret on line 9000" "the find bar still held an earlier character when the query was typed (bar reads '$VFBAR', 92c-big12-find.png), so the query searched was not the one the row names"
else
res R01B-FIND "12 MB viewer find (read-only tab, inside the loaded window): Ctrl+F 'line of text 9000' and Enter put the caret on line 9000" $([ "${VFLN:-0}" = "$VFWANT" ] && echo 1 || echo 0) "status after the find: '${VFST:-none}' (want Ln $VFWANT: the first line at or after the caret line ${VFPLN:-1} whose text contains the query; fixture line i is 'line of text <i-1>', so 'line of text 9000' is Ln 9001, and Ln 1 means the find did not move); the find bar holds the query too, which is why a node count of it proved nothing; see 92c-big12-find.png"
fi
# R01b tail: Ctrl+End must reach the last line of the file (399999)
adb shell input keycombination $CTRL 123; sleep 3; shot 92d-big12-end; texts s92d >/dev/null
# THE TAIL IS THE CARET LINE, NOT THE LARGEST 'line of text N' NODE ON THE SCREEN. The node reading was the previous
# row's find bar: R01B-FIND leaves it open holding 'line of text 9000', so run 48261630647 measured 9000 and Ctrl+End's
# own effect was never read. The status line is the app's report of where the caret went, and the 399999 count is the
# proof the document is cut at the window; the two together are the row.
VTLST=$(status s92d); VTLLN=$(printf '%s' "$VTLST" | grep -oE 'Ln [0-9]+' | grep -oE '[0-9]+' | head -1); VTL9=$(grep -c 'line of text 399999' "$OUT/s92d.xml")
if [ -z "$WMB" ] || [ -z "$WLINES" ]; then
  resn R01B-TAIL "12 MB viewer tail: Ctrl+End reaches the end of the loaded window" "the window's line count could not be derived (NORMAL_MAX_BYTES '${WMB:-unread}', /tmp/big12.txt '${WLINES:-no line count}'), so there is nothing to hold the caret line to (the status read '${VTLST:-none}')"
else
  res R01B-TAIL "12 MB viewer tail: Ctrl+End reaches the end of the loaded window (line $WLINES of a document that is cut there) and 399999 is not in the document" $([ -n "$VTLLN" ] && [ "$VTLLN" -ge $((WLINES - 200)) ] && [ "$VTLLN" -le $((WLINES + 200)) ] && [ "$VTL9" = 0 ] && echo 1 || echo 0) "status after Ctrl+End: '${VTLST:-none}' (want Ln within 200 of $WLINES); the window is ${WMB} MB = $WLINES lines; 'line of text 399999' nodes $VTL9 (expect 0, the document is cut at the window); see 92d-big12-end.png"
fi
# The truncation is announced at open (the policy toast) and in the status line, and the swallowed keystroke is the
# third announcement - ONCE PER VISIT. An editor that swallows keys in silence reads as a dead keyboard; one that
# toasts on every swallowed key is worse. So: first keystroke announces once, the next one announces nothing, and the
# control in the same row is a WRITABLE tab, where the same keystroke announces nothing and the text lands - without
# that control a row that only ever sees silence passes for the wrong reason.
# THE ANNOUNCEMENT IS COUNTED WHERE IT IS WRITTEN. It is a toast, and no toast reaches a uiautomator dump: run
# 48261630647 found zero "showing the first" nodes in all four dumps while the status line read "read-only, first 1 of
# 14 MB", so the old row could not tell "announced once" from "never announced" and no build could pass it. 492f053 adds
# one logcat line on the first swallowed keystroke per visit (op=refuse result=announced, tag KeyPortLsp), written by a
# pure function that returns null the second time. The row counts that line in its own window of the log, so each
# reading has a baseline: the log length before the keystroke. The status line stays as the proof the tab is truncated.
RFN() { sleep 2; tail -n +"$((RFB + 1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'KeyPortLsp.*op=refuse result=announced'; }
# THE LINE IS WRITTEN ONCE PER OPENED DOCUMENT, SO THE ROW HAS TO OPEN ONE. Run 48276783549 logged the line once, at 10:16:04,
# for an earlier row's keystroke into this same tab, and this row's window (opened after it) counted 0/0/0 on a build
# whose first-keystroke line was already spent. The tab is closed and the file reopened before the baseline is taken, so
# the first keystroke below is the first of a new visit. A reopen that does not land is NO-SIGNAL, not a refusal reading.
key esc; sleep 1; ctrl w; sleep 2
RFOPEN=0; saf_open big12.txt 10 && RFOPEN=1
RFCH=$(grep -c 'KeyPortLsp' "$OUT/logcat-full.txt" 2>/dev/null || true)
RFB=$(wc -l < "$OUT/logcat-full.txt" | tr -d ' ')
adb shell input tap 400 700; sleep 1; txt "zz"; sleep 2; shot 92e-big12-readonly; texts s92e >/dev/null
RO1=$(RFN); RFST=$(grep -o 'read-only, first [0-9]* of [0-9]* MB' "$OUT/s92e.xml" | head -1)
txt "zz"; sleep 2; texts s92g >/dev/null
RO2=$(RFN)
RFB=$(wc -l < "$OUT/logcat-full.txt" | tr -d ' ')
dl w1.txt 'alpha beta\n'; saf_open w1.txt 4; adb shell input tap 400 700; sleep 1; txt "qq"; sleep 2; texts s92h >/dev/null
WC=$(RFN); WL=$(grep -c 'qq' "$OUT/s92h.xml")
if [ "$RFOPEN" != 1 ]; then
  resn R01B-REFUSED "typing in the 12 MB tab is refused and the refusal is logged once per visit" "the 12 MB file did not reopen after its tab was closed ($SAF_REASON), so there was no new visit for the first keystroke to be the first of"
elif [ "${RFCH:-0}" -eq 0 ] && [ "${RO1:-0}" -eq 0 ]; then
  resn R01B-REFUSED "typing in the 12 MB tab is refused and the refusal is logged once per visit" "no KeyPortLsp line is in this run's log at all (before $RFCH, after the first keystroke $RO1), so the log channel is off (a release build, or the line is not written): the log has no baseline to count against"
else
  res R01B-REFUSED "typing in the 12 MB tab is refused and the refusal is logged once per visit: after the first keystroke $RO1 refuse line(s) (expect 1), after the second $RO2 in total (expect 1, a second line means it speaks on every key); control in a writable tab: $WC new refuse line(s) (expect 0) with the typed text on screen ($WL, expect 1+)" $([ "${RO1:-0}" = 1 ] && [ "${RO2:-0}" = 1 ] && [ "${WC:-0}" = 0 ] && [ "${WL:-0}" -ge 1 ] && [ -n "$RFST" ] && echo 1 || echo 0) "logcat window counts: first ${RO1:-0}, second ${RO2:-0}, writable ${WC:-0}; tab truncated per the status line: '${RFST:-not shown}'; the file was closed and reopened first (new visit); KeyPortLsp lines before the block: ${RFCH:-0}; s92e.xml s92g.xml s92h.xml 92e-big12-readonly.png"
fi
SAF12=""   # the block is over: the next open sets its own reason and no row after this one inherits this one
# F03 + F09: open the Downloads folder via the SAF folder picker, then Ctrl+P and Ctrl+Shift+F (picker automation is best effort)
# v4.6c: Android 14 refuses the Download root ("Can't use this folder"), so use /sdcard/Documents/kpproj
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/p5.py /sdcard/Documents/kpproj/p5.py >/dev/null; adb push /tmp/f.py /sdcard/Documents/kpproj/f.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/p5.py >/dev/null 2>&1
# Android 14 refuses a tree grant for the storage root and for Download ("Can't use this folder"), so the picker has to
# land inside Documents/kpproj: open the device root, not Recent, then walk down. A refusal is recorded and every row
# that needs the folder reports NO-SIGNAL naming it, instead of failing as though the app could not open a project.
adb shell am force-stop com.google.android.documentsui; fresh; cshift o; sleep 4
# THE WALK IS FIVE TAPS AND CHECKED NONE OF THEM. Run 48203995910 redded F03, F09-FIND-FILES, R09-REPLACE, TABS-NINTH
# and TREE on "Can't use this folder" with the picker sitting at the internal-storage root and Documents visible in its
# list: one tap missed (the drawer was still open, or the tap hit the wrong row), so kpproj was never entered, and USE
# THIS FOLDER landed on the root, which Android refuses by design. The refusal was the last tap landing somewhere wrong,
# not device state surviving fixes. Each step now dumps and requires the node the NEXT step needs, retries that one step
# once, and names the step it stopped at; USE THIS FOLDER is unreachable unless the breadcrumb shows kpproj, so the
# refusal can no longer be reached by accident.
FOLDER_STOP=""
ck_text() { # $1 = dump; 0 when any node's text or content-desc matches CK_PAT. Anchors are per value, not per line:
  # a grep over the XML matches inside one long line, so ^Documents$ never holds there and the checkpoint would fail on
  # a screen that shows exactly Documents.
  python3 - "$1" "$CK_PAT" <<'PYX'
import html,re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    for a in ('text','content-desc'):
        v=re.search(r' %s="([^"]*)"'%a,n)
        if v and pat.search(html.unescape(v.group(1))): sys.exit(0)
sys.exit(1)
PYX
}
ck_drawer() { # $1 = dump: the roots drawer is open when its own root list is on screen. The picker's file list never
  # carries these, which is what makes this a check on the drawer rather than on whatever screen the tap landed on.
  local CK_PAT='^Images$|^Audio$|^Videos$|^Internal storage$|_x86_64$'; ck_text "$1"; }
edge_drawer() { # $1 = dump prefix, $2 = the step, $3 = its checker : the third try, for a picker whose drawer button the
  # dump does not carry. A navigation drawer opens from a swipe that starts at the screen edge.
  adb shell input swipe 0 1400 900 1400 300; sleep 1
  if ! dump_to "${1}_edge"; then
    FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }$2, left-edge swipe: the screen after it could not be read ($(dump_reason))"
    FOLDER_STOP="$2"; FOLDER_STOP_WHY="$FOLDER_TRIES"; return 1
  fi
  $3 "$OUT/${1}_edge.xml" && return 0
  # THE SWIPE IS ITS OWN ATTEMPT, NOT A REPLACEMENT FOR THE DRAWER TAP'S. It used to overwrite FOLDER_STOP_WHY, so the
  # run could not say whether "Show roots" had even been on screen before the swipe was tried.
  FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }$2, left-edge swipe: the drawer's own root list was not on the next screen (${1}_edge.xml)"
  FOLDER_STOP="$2"; FOLDER_STOP_WHY="$FOLDER_TRIES"
  return 1
}
ck_crumb() { # $1 = dump: the picker's toolbar (top 300px) carries CK_PAT, so that folder is the one actually open
  python3 - "$1" "$CK_PAT" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' (?:text|content-desc)="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]',n)
    if t and b and int(b.group(2)) < 300 and pat.search(t.group(1)): sys.exit(0)
sys.exit(1)
PYX
}
walk_tap() { # $1 = dump prefix, $2 = tap ERE, $3 = the screen this step must reach, $4 = checker, $5 = its pattern
  # ONE MESSAGE FOR THREE FAILURES IS HOW "THE DRAWER TAP IS A FIXED COORDINATE" REACHED A RUN REPORT. A step can fail
  # because no node matched the ERE (nothing was tapped), because the screen before the tap could not be read, or because
  # the tap landed and the next screen did not carry what the step needs. The three send a reader to three different
  # places, so the walk records which one happened and folder_why prints it.
  local i=0 rc CK_PAT=${5:-} kind
  while [ "$i" -lt 2 ]; do
    tapt "${1}_$i" "$2"; rc=$?
    if [ "$rc" = 0 ]; then
      if ! dump_to "ck_${1}_$i"; then kind="the tap landed and the screen after it could not be read ($(dump_reason))"
      elif $4 "$OUT/ck_${1}_$i.xml"; then return 0
      else kind="the tap landed and $3 was not on the next screen (ck_${1}_$i.xml)"; fi
    elif [ "$rc" = 2 ]; then kind="the screen before the tap could not be read ($(dump_reason))"
    else kind="no node matching '$2' was on screen to tap (${1}_$i.xml)"; fi
    # EVERY ATTEMPT IS KEPT. This recorded only the last one, so a first attempt that found no drawer button and a second
    # that landed on the wrong screen reported the second alone, and the reader could not see that the button was missing.
    FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }$3, attempt $((i+1)): $kind"
    i=$((i+1))
  done
  FOLDER_STOP="$3"; FOLDER_STOP_WHY="$FOLDER_TRIES"
  return 1
}
folder_use() {
  tapt fo_c 'USE THIS FOLDER|Use this folder' || true; sleep 1; tapt fo_d '^ALLOW$|^Allow$' || true; sleep 5
  # THE APP'S OWN PROMPT COVERS THE PROJECT AFTER THE GRANT. KeyPort raises "Allow all files access?" over the opened
  # folder, so run 48261630647's tree count read 0 on a walk that had succeeded (93-folder.png, s93.xml: f.py and p5.py
  # behind the modal) and five rows reported the taps as missed. Answer it with NOT NOW (never ALLOW, the same rule
  # bracket_rows.sh's skipaf keeps), then re-dump. A modal still up after that is a stop of its own, named as such, so
  # the rows say NO-SIGNAL for the right reason instead of counting a tree nobody can see.
  local m=0
  if dump_to fo_m0; then
    if grep -q 'Allow all files access?' "$OUT/fo_m0.xml"; then
      m=1; tapt fo_n '^[Nn][Oo][Tt] [Nn][Oo][Ww]$' || true; sleep 2
      if dump_to fo_m1; then
        grep -q 'Allow all files access?' "$OUT/fo_m1.xml" && { FOLDER_STOP="the app's all-files prompt"; FOLDER_STOP_WHY="KeyPort's 'Allow all files access?' prompt was still on screen after NOT NOW (fo_m1.xml), so the project tree behind it was not measured"; }
      else FOLDER_STOP="the app's all-files prompt"; FOLDER_STOP_WHY="the screen after NOT NOW could not be read ($(dump_reason))"; fi
    fi
  else FOLDER_STOP="the app's all-files prompt"; FOLDER_STOP_WHY="the screen after the folder grant could not be read ($(dump_reason)), so whether the app's prompt covers the tree is unknown"; fi
  FOLDER_MODAL=$m
}
folder_search() { # the picker's own search, for a folder: the fallback the file rows already have
  # THE DRAWER IS THE SYSTEM PICKER'S, NOT KEYPORT'S. A drawer that will not open is not a product defect, and run
  # 48225957126 stopped the whole folder walk on it: five rows reported NO-SIGNAL about a drawer instead of about the
  # tree. The file rows never had that problem because saf_reach falls back to the picker's search, so the folder walk
  # does the same before it reports a stop. The breadcrumb is still the checkpoint: a search that shows the folder is not
  # an open folder until the toolbar says kpproj.
  local p=fo_s
  tapt "${p}_s" '^Search$|Search' || { FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the picker offered no search to fall back on"; return 1; }
  if ! dump_to "${p}_s1"; then FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the screen after the search tap could not be read ($(dump_reason))"; return 1; fi
  grep -qE 'android\.widget\.EditText' "$OUT/${p}_s1.xml" || { FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the search opened no field to type into (${p}_s1.xml)"; return 1; }
  txt "kpproj"; sleep 3; key enter; sleep 4
  if ! dump_to "${p}_s2"; then FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the screen after the query could not be read ($(dump_reason))"; return 1; fi
  grep -q 'kpproj' "$OUT/${p}_s2.xml" || { FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the query 'kpproj' appears nowhere on the result screen (${p}_s2.xml)"; return 1; }
  tapt "${p}_st" '^kpproj$' || { FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the result screen carried no kpproj row to tap (${p}_s2.xml)"; return 1; }
  sleep 2
  if ! dump_to "${p}_ck"; then FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the screen after the kpproj tap could not be read ($(dump_reason))"; return 1; fi
  # CK_PAT IS WALK_TAP'S OWN SCOPE: ck_crumb reads it, and bash hands a caller's local to the functions it calls. Called
  # from here it is unbound, and `set -u` stops the run at the one place that was supposed to catch a search that only
  # looked like it opened the folder.
  local CK_PAT='^kpproj$'
  ck_crumb "$OUT/${p}_ck.xml" || { FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the kpproj tap did not open the folder, the breadcrumb does not show it (${p}_ck.xml)"; return 1; }
  FOLDER_TRIES="${FOLDER_TRIES}${FOLDER_TRIES:+; }search: the picker's search found kpproj and the breadcrumb shows it open"
  return 0
}
folder_walk() { # the picker walk from Recents to kpproj; 0 when USE THIS FOLDER was tapped, 1 with FOLDER_STOP set
  FOLDER_STOP=""; FOLDER_STOP_WHY=""; FOLDER_TRIES=""
  # SHORTEST PATH FIRST: THE FOLDER LIST IS OFTEN ALREADY ON SCREEN. Run 48237489497's picker opened at the device root -
  # "Files on sdk_gphone64_x86_64", with Alarms, Android, Audiobooks, DCIM, Documents, Download, Movies, Music and
  # anr-setup.xml in the list - and the dump holds no drawer button and no search field anywhere (fo_0_0.xml). Both of the
  # walk's fallbacks were dead on a screen where the target was one tap away. The privacy notice on that screen is not a
  # dialog to answer: it is the picker saying SAF will not grant this root, and the only move it leaves is to descend into
  # a folder it will grant.
  if dump_to fo_p0; then
    local CK_PAT='^Documents$'
    if ck_text "$OUT/fo_p0.xml"; then
      FOLDER_TRIES="the picker opened with its folder list on screen (fo_p0.xml), so Documents is one tap away"
      if walk_tap fo_d0 '^Documents$' 'Documents' ck_text '^kpproj$' \
         && walk_tap fo_b '^kpproj$' 'kpproj' ck_crumb '^kpproj$'; then
        FOLDER_STOP=""; FOLDER_STOP_WHY=""; folder_use; return 0
      fi
    fi
  fi
  # THE DRAWER STEP IS TWO FACTS, NOT ONE. 'Navigate up' used to sit in the same alternation as 'Show roots|Open drawer',
  # and tap_text taps the first node in dump order that matches any alternative - so the walk could tap "up" out of the
  # picker and then report a drawer tap that never landed. The drawer button is its own pattern now, the drawer being open
  # is its own checkpoint (its root list), the device entry is the next step's requirement, and a left-edge swipe is the
  # third try for a picker whose drawer button the dump does not carry.
  if { walk_tap fo_0 'Show roots|Open drawer' 'the roots drawer' ck_drawer \
       || edge_drawer fo_0 'the roots drawer' ck_drawer; } \
     && walk_tap fo_r '^sdk_gphone64_x86_64$|_x86_64$' 'the device entry' ck_text '^Documents$' \
     && walk_tap fo_a '^Documents$' 'Documents' ck_text '^kpproj$' \
     && walk_tap fo_b '^kpproj$' 'kpproj' ck_crumb '^kpproj$'; then
    folder_use; return 0
  fi
  # THE DRAWER CHAIN IS NOT THE ONLY WAY IN, and it is not KeyPort's UI: a drawer that will not open must not decide
  # whether the tree is measured at all.
  local drawer_stop="$FOLDER_STOP"
  if folder_search; then FOLDER_STOP=""; FOLDER_STOP_WHY=""; folder_use; return 0; fi
  # FOLDER_STOP stays the NAME OF THE STEP, because that is what a reader looks for and what the cases assert; the
  # fallback and every attempt live in FOLDER_STOP_WHY, which now carries the drawer attempts and the search together.
  FOLDER_STOP="${drawer_stop:-the search fallback}"
  FOLDER_STOP_WHY="$FOLDER_TRIES"
  return 1
}
folder_walk || true
shot 93-folder; texts s93 >/dev/null
# POSITIVE EVIDENCE, NOT THE ABSENCE OF A REFUSAL: the project counts as open only when its own files are in the tree.
# No refusal and no files means the taps missed, which is a harness fact and must not be reported as the app failing.
REF=$(grep -c "Can.t use this folder" "$OUT/s93.xml")
PROJ=$(grep -cE 'p5\.py|f\.py' "$OUT/s93.xml")
FOLDER_OK=0; [ "$PROJ" -gt 0 ] && FOLDER_OK=1
ctrl p; sleep 3; txt "p5"; sleep 2; shot 94-quickopen; texts s94 >/dev/null; QO=$(grep -c 'p5.py' $OUT/s94.xml)
folder_gate F03 "folder opened via picker; Ctrl+P fuzzy 'p5' lists p5.py" && res F03 "folder opened via picker; Ctrl+P fuzzy 'p5' lists p5.py" $([ "$QO" -gt 0 ] && echo 1 || echo 0) "p5.py nodes: $QO (0 may mean the picker automation failed: see 93-folder.png)"
# THE SEARCH RUNS ON ENTER. 95-findfiles.png of run 48276783549 shows "/ hello" and the hint "Enter to search all files": the
# row typed the query and read the screen, so it counted f.py nodes on a panel that had not searched. Enter, then wait.
key esc; cshift f; sleep 2; txt "hello"; sleep 1; key enter; sleep 4; shot 95-findfiles; texts s95 >/dev/null; FF=$(grep -c 'f.py' $OUT/s95.xml)
folder_gate F09-FIND-FILES "Ctrl+Shift+F 'hello' finds it in f.py (local find in files)" && res F09-FIND-FILES "Ctrl+Shift+F 'hello' finds it in f.py (local find in files)" $([ "$FF" -gt 0 ] && echo 1 || echo 0) "f.py nodes: $FF"
# ===== v4.8: R09 replace in files (local folder from F03). Checks the file on disk via adb. =====
F=/sdcard/Documents/kpproj/f.py; adb shell cat $F > "$OUT/f-before.txt"; HB=$(grep -c hello "$OUT/f-before.txt")
key esc; sleep 1; cshift h; sleep 2; shot 101-repl-find; txt "hello"; key enter; sleep 2; txt "HOLA"; key enter; sleep 5; shot 102-repl-plan
key enter; sleep 5; shot 103-repl-applied; adb shell cat $F > "$OUT/f-after.txt"; HA=$(grep -c HOLA "$OUT/f-after.txt"); HG=$(grep -c hello "$OUT/f-after.txt")
folder_gate R09-REPLACE "Ctrl+Shift+H hello->HOLA, APPLY writes the file on disk" && res R09-REPLACE "Ctrl+Shift+H hello->HOLA, APPLY writes the file on disk (before hello lines $HB; after HOLA $HA, hello $HG)" $([ "$HB" -gt 0 ] && [ "$HA" -gt 0 ] && [ "$HG" = 0 ] && echo 1 || echo 0) "see 102-repl-plan.png 103-repl-applied.png"
cshift p; sleep 1; txt "Undo%sLast%sReplace"; sleep 1; key enter; sleep 4; shot 104-repl-undone; adb shell cat $F > "$OUT/f-undo.txt"; cmp -s "$OUT/f-before.txt" "$OUT/f-undo.txt" && UD=1 || UD=0
res R09-UNDO "Undo Last Replace restores f.py byte-for-byte" $UD "cmp before vs undo"

# ===== v4.7: R08 keymap + terminal Ctrl+K regression (26c) =====
# Terminal Ctrl+K must reach the shell (readline kill-to-end), not start an editor chord
fresh; ctrl j; sleep 2; markl; line "ssh qa@10.0.2.2"; logwait_new "KeyPort : ssh: shell open" 30; sleep 2
rm -f /tmp/kp_ctrlk_ /tmp/kp_ctrlk_XYZ; txt "touch /tmp/kp_ctrlk_XYZ"; adb shell input keyevent 21 21 21; sleep 1; adb shell input keycombination $CTRL ${K[k]}; sleep 1; texts s96a >/dev/null; TW=$(grep -c 'waiting for the next key' $OUT/s96a.xml)
key enter; sleep 3; shot 96-term-ctrlk; TQ=0; [ -e /tmp/kp_ctrlk_ ] && [ ! -e /tmp/kp_ctrlk_XYZ ] && TQ=1
res R08-CTRLK-SHELL "terminal: Ctrl+K reaches the shell (touch /tmp/kp_ctrlk_XYZ, Left x3, Ctrl+K, Enter => /tmp/kp_ctrlk_ created, XYZ file not) and no chord toast" $([ "$TQ" = 1 ] && [ "$TW" = 0 ] && echo 1 || echo 0) "kill-to-end file ok: $TQ; chord toast nodes: $TW"
line "exit"; sleep 1
# Ctrl+K Ctrl+S in the editor opens keybindings.json
fresh; adb shell input tap 400 600; sleep 1; adb shell input keycombination $CTRL ${K[k]}; sleep 1; adb shell input keycombination $CTRL ${K[s]}; sleep 2; shot 97-keybindings
texts s97 >/dev/null; KB=$(grep -c "JSON   Ln" $OUT/s97.xml); KE=$(grep -c "text=\"\[&#10;\]" $OUT/s97.xml); res R08-KEYBINDINGS "Ctrl+K Ctrl+S opens the keybindings.json tab (JSON mode, template [ ]; tab title is clipped off the strip so not asserted)" $([ "$KB" -gt 0 ] && [ "$KE" -gt 0 ] && echo 1 || echo 0) "JSON status nodes: $KB; template nodes: $KE"

# ===== v4.7b: user keybindings.json (pushed with run-as into filesDir; loaded at first key after launch) =====
printf '[{"key":"ctrl+alt+x","command":"file.new"},{"key":"ctrl+s","command":"-file.save"}]\n' > /tmp/kb.json
adb push /tmp/kb.json /data/local/tmp/kb.json >/dev/null; adb shell "chmod 644 /data/local/tmp/kb.json; run-as $PKG sh -c 'cat /data/local/tmp/kb.json > files/keybindings.json'"
KBN=$(adb shell run-as $PKG cat files/keybindings.json 2>/dev/null | grep -c 'ctrl+alt+x'); res R08-KEYBINDINGS-PRE "keybindings.json placed in app files (precondition)" $([ "$KBN" -gt 0 ] && echo 1 || echo 0) "lines: $KBN"
fresh; adb shell input tap 400 600; sleep 1; txt "OLDX"; sleep 1; B=$(texts k0 | grep -c "OLDX"); adb shell input keycombination $CTRL $ALT ${K[x]}; sleep 2; shot 98-userbind; A=$(texts k1 | grep -c "OLDX"); NC=$(grep -c "Ln 1, Col 1" $OUT/k1.xml)
res R08-USER-BINDING "user binding ctrl+alt+x -> file.new: a new empty tab becomes active (OLDX editor text nodes $B -> $A; tab strip is clipped so tab count is not asserted)" $([ "$B" -gt 0 ] && [ "$A" = 0 ] && echo 1 || echo 0) "see 98-userbind.png"
res F01-NEWTAB-STATUS "new tab status line resets to Ln 1, Col 1 (was stale Col 5 from the previous tab in v0.28.1): $(grep -o 'Ln [0-9]*, Col [0-9]*' $OUT/k1.xml)" $([ "$NC" -gt 0 ] && echo 1 || echo 0) "see 98-userbind.png"
# BOTH ROWS NOW JUDGE THE BYTES ON DISK, BECAUSE THE FOCUS READING CANNOT TELL THE TWO STATES APART. R08-RESTORED
# asserted that the save picker takes focus; run 48261630647 redded it with the app still in front, because the tab it
# typed into had a path and Ctrl+S correctly saved in place - a correct app, a wrong expectation. And the mirror row
# cannot be trusted either: "no picker and the app keeps focus" is what a save that happened in place looks like too.
# So each row opens a known file, types a token of its own, presses Ctrl+S, and reads that file off the device.
dl w1.txt 'alpha beta\n'; if saf_open w1.txt 4; then
  adb shell input tap 400 700; sleep 1
  R8N="zp$U"; txt "$R8N"; sleep 1; adb shell input keycombination $CTRL ${K[s]}; sleep 3; shot 99-removed-save; FOC=$(fg_wait "$PKG"); FOCRC=$?
  R8NB=$(adb shell cat /sdcard/Download/w1.txt 2>/dev/null | grep -c "$R8N")
  res R08-REMOVE-DEFAULT "'-file.save' removes the default: Ctrl+S does nothing - the typed text never reaches the file on disk (device copy of w1.txt holds it ${R8NB:-0} time(s), expect 0) and no save picker takes focus" $([ "${R8NB:-0}" = 0 ] && [ "$FOCRC" = 0 ] && ! echo "$FOC" | grep -q documentsui && echo 1 || echo 0) "device file /sdcard/Download/w1.txt: typed token '$R8N' present ${R8NB:-0} time(s), expect 0; foreground after Ctrl+S: ${FOC:-none}"
else
  resn R08-REMOVE-DEFAULT "'-file.save' removes the default: Ctrl+S does nothing" "the picker never opened w1.txt, so no save could be judged - a token typed into whatever tab was in front would prove nothing either way"
fi
adb shell am force-stop com.google.android.documentsui
adb shell run-as $PKG rm -f files/keybindings.json; adb shell rm -f /data/local/tmp/kb.json
fresh; adb shell input tap 400 600; sleep 1
dl w1.txt 'alpha beta\n'; if saf_open w1.txt 4; then
  adb shell input tap 400 700; sleep 1
  R8R="zr$U"; txt "$R8R"; sleep 1; adb shell input keycombination $CTRL ${K[s]}; sleep 3; shot 100-default-save; FOC2=$(fg_wait "$PKG"); FOC2RC=$?
  R8RB=$(adb shell cat /sdcard/Download/w1.txt 2>/dev/null | grep -c "$R8R")
  res R08-RESTORED "after removing keybindings.json Ctrl+S saves again: the typed text reaches the file on disk (device copy of w1.txt holds it ${R8RB:-0} time(s), expect 1)" $([ "${R8RB:-0}" -ge 1 ] && echo 1 || echo 0) "device file /sdcard/Download/w1.txt: typed token '$R8R' present ${R8RB:-0} time(s), expect 1; foreground after Ctrl+S: ${FOC2:-none} - a picker is not required here, w1.txt has a path, so Ctrl+S saving in place is the app working"
else
  resn R08-RESTORED "after removing keybindings.json Ctrl+S saves again" "the picker never opened w1.txt, so no save could be judged; the old row asserted the save picker took focus and redded a correct app that saved in place"
fi
adb shell am force-stop com.google.android.documentsui; fresh

# ===== v4.9: tab strip scrolls to the active tab (phase28d fix). Tree p5.py is 1 node; once its tab is visible it is 2. =====
fresh; adb shell input tap 400 600; sleep 1; for i in 1 2 3 4 5 6 7 8; do ctrl n; done; sleep 1; shot 105-many-tabs; texts s105a >/dev/null; U8=$(grep -c "untitled.txt" $OUT/s105a.xml)
# tp_a was the dump the tap read, and no line ever took it: tap_text read a file that did not exist, the tap never
# happened, and the two rows below reported the tab strip as broken. Dump the screen the tap will land on, open the
# sidebar once if the tree is closed, and say NO-SIGNAL when the tree does not show the file at all.
TREE_ROW=0
TREE_ROW=0; TRWHY=""; for _t in 1 2; do texts tp_a >/dev/null; xml_count TREE_ROW 'text="p5.py"' "$OUT/tp_a.xml" || { TREE_ROW=0; TRWHY="$COUNT_WHY"; }; [ "${TREE_ROW:-0}" -ge 1 ] && break; ctrl b; sleep 2; done
if [ ! -s "$OUT/tp_a.xml" ] || [ "${TREE_ROW:-0}" -lt 1 ]; then
  # ONE ROW PER ID, WHATEVER THE PATH. These two ids used to be emitted twice when the project was not open as well:
  # once by the folder gate and once here, with two different reasons in the same run, so a reader counting rows got a
  # population that matched no script (run 48192680555: 115 emissions, 113 unique ids). The gate's diagnosis is folded
  # into the single row instead of being written as a row of its own.
  FW=$(folder_why)
  resn TABS-NINTH "tab strip: opening p5.py as the 9th+ tab shows its tab" "${TRWHY:+$TRWHY; }the tree does not show p5.py (nodes ${TREE_ROW:-0} in tp_a), so there was no row to tap and the tab strip was not measured$([ -n "$FW" ] && printf '; the project never opened either - %s' "$FW"); see 105-many-tabs.png"
  resn TREE "touch on a tree file row opens it" "${TRWHY:+$TRWHY; }the tree does not show p5.py (nodes ${TREE_ROW:-0} in tp_a), so there was no row to tap$([ -n "$FW" ] && printf '; the project never opened either - %s' "$FW"); see 105-many-tabs.png"
else
tapt tp_a '^ *p5.py$'; sleep 3; sleep 1; shot 106-p5-tab; texts s106 >/dev/null; P5=$(grep -c "p5.py" $OUT/s106.xml || true); PY=$(grep -c "Python" $OUT/s106.xml || true)
# THE TAB IS A NODE IN THE STRIP, AND THE TREE IS GONE BY THEN. Tapping a tree row closes the drawer, so the dump after the
# tap holds one p5.py node - the tab (106-p5-tab.png of run 48276783549: p5.py active at the right end, drawer closed) -
# and "expect 2 = tree + tab" could never hold. The strip is the band above the editor (top edge under 250 px); a p5.py
# node there is the tab, one lower down would be a tree row.
P5T=$(python3 - "$OUT/s106.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
# THE STRIP IS READ FROM THE DUMP, NOT FROM A NUMBER. 250 px and then 8%-16% of the height were both guesses about where the strip sits,
# and run 48317012534's s106 has it at [121,147][1080,294] with p5.py at [880,189][960,252] (the 48288980677 run had it 65 px lower): a
# band that is a fraction of the screen misses it by 3 px. The strip is the scrollable row that starts where the menu bar (the
# scrollable row holding the 'File' menu) ends; the tab counts when its bounds lie inside that row. No menu bar or no row under it
# is 'X': the strip was not found, and the row says so instead of counting against a guess.
def nodes():
    for m in re.finditer(r'<node\b[^>]*>',x):
        t=m.group(0); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b: yield t,tuple(map(int,b.groups()))
def inside(a,o): return o[0]<=a[0] and o[1]<=a[1] and a[2]<=o[2] and a[3]<=o[3]
rows=[(bb,t) for t,bb in nodes() if 'HorizontalScrollView' in t]
file_=[bb for t,bb in nodes() if re.search(r'\btext="File"',t)]
menu=min((bb for bb,t in rows if file_ and inside(file_[0],bb)),key=lambda r:(r[2]-r[0])*(r[3]-r[1]),default=None)
strip=next((bb for bb,t in rows if menu and bb!=menu and abs(bb[1]-menu[3])<=3),None)
if not strip: print('X'); sys.exit(0)
print(sum(1 for t,bb in nodes() if re.search(r'\b(text|content-desc)="p5\.py"',t) and inside(bb,strip)))
PYX
)

folder_gate TABS-NINTH "tab strip: opening p5.py as the 9th+ tab shows its tab" && { if [ "$P5T" = X ]; then resn TABS-NINTH "tab strip: opening p5.py as the 9th+ tab shows its tab" "the tab strip row was not found in s106.xml (no scrollable row starts where the menu bar ends), so no tab could be counted in it; all p5.py nodes: ${P5:-0}; see 106-p5-tab.png"; else res TABS-NINTH "tab strip: opening p5.py as the 9th+ tab shows its tab (p5.py tab nodes in the strip ${P5T:-0}, expect 1; untitled nodes visible before: $U8; the tree row was on screen before the tap: ${TREE_ROW:-0})" $([ "${P5T:-0}" -ge 1 ] && echo 1 || echo 0) "p5.py nodes inside the tab strip row (the scrollable row that starts where the menu bar ends, from s106.xml): ${P5T:-0}; all p5.py nodes: ${P5:-0}; see 106-p5-tab.png"; fi; }
folder_gate TREE "touch on a tree file row opens it" && res TREE "touch on a tree file row opens it (v0.28.5): Python status or p5.py tab after tap" $([ "${PY:-0}" -ge 1 ] || [ "${P5:-0}" -ge 2 ] && echo 1 || echo 0) "Python nodes ${PY:-0}, p5.py nodes ${P5:-0}; see 106-p5-tab.png (required)"
fi
ctrl n; sleep 2; shot 107-newtab-scrolled; texts s107 >/dev/null; NT=$(grep -c "untitled.txt" $OUT/s107.xml); NTL=$(grep -c "p5.py" $OUT/s107.xml)
res TABS-NEW-IN-VIEW "tab strip: Ctrl+N at the end keeps the new tab in view (visible untitled nodes $NT, p5.py tab scrolled off: p5 nodes $NTL)" $([ "$NT" -ge 1 ] && [ "$NTL" -le 1 ] && echo 1 || echo 0) "see 107-newtab-scrolled.png"

# Monkey stress (random touches and keys). THE ROW'S NUMBERS ARE THE COMMAND'S NUMBERS: the command injects 1000 events and
# the label said 1500 for as long as nobody compared the two, and "1 run" was the count of "Events injected" lines.
# AN ANR IS NOT A CRASH, and monkey did not report one. Run 48192680555 ANR'd twice - "ANR in app.keyport.ide ... Waited
# 5000ms for KeyEvent(... keyCode=TV_NETWORK(241))" - while monkey injected its own keycode mix with a 12 MB read-only tab
# open, and the row wrote "crash in logcat", which is a crash it never saw. So: the count of ANRs of THIS app is taken
# before and after, the row fails on a new one, the reason is quoted, and the trace Android wrote to /data/anr is pulled
# while the emulator still has it - the runner is destroyed when the job ends, so a trace not pulled here is lost.
MONKEY_EVENTS=1000; MONKEY_THROTTLE=300
ANR_PRE=$(adb logcat -d 2>/dev/null | grep -c "ANR in $PKG" || true)
fresh; adb shell monkey -p $PKG --throttle $MONKEY_THROTTLE --pct-syskeys 0 --pct-appswitch 0 --pct-nav 0 --pct-majornav 0 --ignore-security-exceptions $MONKEY_EVENTS > "$OUT/monkey.txt" 2>&1
adb logcat -d -v threadtime > "$OUT/logcat-monkey.txt" 2>/dev/null || true
ANR_POST=$(grep -c "ANR in $PKG" "$OUT/logcat-monkey.txt" 2>/dev/null || true); ANRN=$(( ${ANR_POST:-0} - ${ANR_PRE:-0} ))
# Monkey reports a dead system two ways - a "CRASH:" line and "System appears to have crashed at event N of M using seed S" -
# and the second is what run 48192680555 printed when the app ANR'd. Both are a red, and the seed is the reproduction: the
# same event stream replays with -s.
ok=1; grep -qE "CRASH:|System appears to have crashed|Monkey aborted" "$OUT/monkey.txt" && ok=0
SEED=$(grep -o 'using seed [0-9]*' "$OUT/monkey.txt" | grep -o '[0-9]*$' | head -1)
AT=$(grep -o 'crashed at event [0-9]*' "$OUT/monkey.txt" | grep -o '[0-9]*$' | head -1)
ANRW=""; TRACES=""
if [ "$ANRN" -gt 0 ]; then
  ok=0
  ANRW=$(grep -m1 "ANR in $PKG" "$OUT/logcat-monkey.txt" | sed 's/^[0-9-]* [0-9:.]* *[0-9]* *[0-9]* *[A-Z] *//' | cut -c1-260)
  # The trace, before the runner that holds it is destroyed. Root was taken once at the top of the run and only on the
  # emulator (DEVROOT): on hardware /data/anr belongs to the user's device and is not ours to pull.
  if [ "$DEVROOT" = yes ]; then
    mkdir -p "$OUT/anr"; adb pull /data/anr/. "$OUT/anr" >/dev/null 2>&1 || true
    TRACES=$(ls "$OUT/anr" 2>/dev/null | tr '\n' ' ')
  fi
fi
INJ=$(grep -o 'Events injected: [0-9]*' "$OUT/monkey.txt" | grep -o '[0-9]*$' | head -1)
# THE END OF THE STREAM HAS THREE STATES, NOT TWO, AND THE ROW NAMES THE ONE IT FOUND. Run 48340840561's ALL row injected
# 1000 of 1000 events, monkey reported no crash, no ANR of this app was in the log, and the row still read "app not
# running" - the emitter's liveness gate can see a process or no process and nothing else, and it redded a feature nothing
# showed a fault in. A task the system removed is its own state (reported MANUAL, never PASS); a FATAL or an ANR stays a
# FAIL; and a process that is gone with nothing in the log to explain it stays a FAIL, because that is a death with no
# cause and this row will not invent one for it.
MCR=$(grep -m1 -E "CRASH:|System appears to have crashed|Monkey aborted" "$OUT/monkey.txt" 2>/dev/null | cut -c1-220)
MRM=""; MFAT=""; MONKEY_END=alive
if ! alive; then
  MRM=$(grep -m1 -E "(Removing task|remove task|Force removing|Force stopping|Killing).*$PKG|$PKG.*(Removing task|remove task|Force removing|Force stopping|Killing)" "$OUT/logcat-monkey.txt" 2>/dev/null | cut -c1-220)
  MFAT=$(grep -m1 -E "FATAL EXCEPTION|Fatal signal|Cmdline: $PKG" "$OUT/logcat-monkey.txt" 2>/dev/null | cut -c1-220)
  if [ -n "$MRM" ] && [ -z "$MFAT" ] && [ "${ANRN:-0}" -eq 0 ]; then MONKEY_END=removed; else MONKEY_END=gone; fi
fi
if [ "$ANRN" -gt 0 ]; then
  res ALL "monkey $MONKEY_EVENTS random events" 0 "ANR x$ANRN: $ANRW; trace: ${TRACES:-not pulled}; $INJ of $MONKEY_EVENTS events injected, seed ${SEED:-unknown}${AT:+ at event $AT} - reproduce with -s ${SEED:-?}"
elif [ "$ok" = 0 ]; then
  res ALL "monkey $MONKEY_EVENTS random events" 0 "monkey reported: ${MCR:-a crash line that this row did not quote}; $INJ of $MONKEY_EVENTS events injected, seed ${SEED:-not printed}${AT:+ at event $AT}"
elif [ "$MONKEY_END" = removed ]; then
  resrem ALL "monkey $MONKEY_EVENTS random events" "the app's task was removed by the system after $INJ of $MONKEY_EVENTS events, with no FATAL and no new ANR, so the stream did not end the app itself: $MRM; seed ${SEED:-not printed}${AT:+ at event $AT}"
elif [ "$MONKEY_END" = gone ]; then
  res ALL "monkey $MONKEY_EVENTS random events" 0 "the app's process was gone at the end of the stream with no removal line and no new ANR of this app to explain it, so this row has a death with no cause${MFAT:+ (a fatal-looking line is in the log: $MFAT)}${MRM:+ (nearest removal-shaped line: $MRM)}; $INJ of $MONKEY_EVENTS events injected, seed ${SEED:-not printed}"
else
  res ALL "monkey $MONKEY_EVENTS random events" 1 "no crash, no new ANR, and the app was still running at the end of the stream; $INJ of $MONKEY_EVENTS events injected, seed ${SEED:-not printed}"
fi; shot 18-after-monkey
# ANR-REPLAY: the seed the defect was seen on, replayed on purpose, twice - once undisturbed and once under the
# main-thread sampler below, because the defect reproduces in about one run in three and a dump that stops the world can
# hide the ANR it is meant to explain. Run 48192680555 ANR'd at event 618 of 1000 on seed
# 1796819447468 with a 12 MB read-only tab open, and monkey prints its seed, so the same stream replays with -s. THE
# VERDICT CAN GO RED: a new ANR of this app is a FAIL and quotes what Android was waiting on. A replay that injects all
# 1000 events with no ANR is a PASS, because that is the property the row asserts - the app survives the stream it did
# not survive before. A replay that stops short for any other reason is NO-SIGNAL: the stream never reached the point
# under test. Non-recurrence on its own is not a fix and this row does not treat it as one - it says the seed did not
# reach the block, which is a fact about this run, not about the code path.
ANR_SEED=1796819447468
ANR_PRE2=$(adb logcat -d 2>/dev/null | grep -c "ANR in $PKG" || true)
# PASS 1, UNPERTURBED, THEN PASS 2 UNDER THE SAMPLER. The defect reproduces in roughly one run in three, and a SIGQUIT
# dump stops the world, so a sampler on the only pass could hide the very ANR it exists to explain. The clean pass runs
# first with nothing attached to the app: if the ANR fires here its /data/anr trace is the genuine one, which is the only
# thing a sampled pass cannot reconstruct. The sampled pass then hands over main-thread stacks when the clean one ran
# clean, which is the more likely outcome. Neither pass alone covers both, and the row says which one fired rather than
# averaging the two into one verdict. Root is already held (DEVROOT, taken at the top of the run), so neither pass
# restarts adbd.
fresh
adb shell monkey -p $PKG -s $ANR_SEED --throttle $MONKEY_THROTTLE --pct-syskeys 0 --pct-appswitch 0 --pct-nav 0 --pct-majornav 0 --ignore-security-exceptions $MONKEY_EVENTS > "$OUT/monkey-seed-clean.txt" 2>&1
adb logcat -d -v threadtime > "$OUT/logcat-seed-clean.txt" 2>/dev/null || true
ANR_CC=$(grep -c "ANR in $PKG" "$OUT/logcat-seed-clean.txt" 2>/dev/null || true); ANR_C=$(( ${ANR_CC:-0} - ${ANR_PRE2:-0} ))
INJC=$(grep -o 'Events injected: [0-9]*' "$OUT/monkey-seed-clean.txt" | grep -o '[0-9]*$' | head -1)
SEEDC=$(grep -o 'using seed [0-9]*' "$OUT/monkey-seed-clean.txt" | grep -o '[0-9]*$' | head -1)
ATC=$(grep -o 'crashed at event [0-9]*' "$OUT/monkey-seed-clean.txt" | grep -o '[0-9]*$' | head -1)
TRSC=""; ANRWC=""
if [ "$ANR_C" -gt 0 ]; then
  ANRWC=$(grep -m1 "ANR in $PKG" "$OUT/logcat-seed-clean.txt" | sed 's/^[0-9-]* [0-9:.]* *[0-9]* *[0-9]* *[A-Z] *//' | cut -c1-220)
  if [ "$DEVROOT" = yes ]; then
    mkdir -p "$OUT/anr-clean"; adb pull /data/anr/. "$OUT/anr-clean" >/dev/null 2>&1 || true
    TRSC=$(ls "$OUT/anr-clean" 2>/dev/null | tr '\n' ' ')
  fi
fi
# PASS 2: the same stream again, this time with the main-thread sampler running. Its baseline is the ANR count at the end
# of pass 1, so an ANR the clean pass already raised cannot be counted twice.
# THE MAIN-THREAD SAMPLER. Run 48192680555 ANRed 5.77 s after the app's last log line - a DPAD_UP for which every other
# key wrote an ed-key line - with the main thread at 71% user / 0% kernel after the timeout, which reads as a long
# computation rather than a deadlock; and the AVD was destroyed with the job, so /data/anr from that run can never be
# read. A trace of the moment exists only if this arm takes one while the stream is still running.
# SIGQUIT (kill -3) makes ART write every thread's stack to /data/anr and the app keeps running, so it is safe to aim at
# a live app. Each dump stops the world while it writes, so a stream under the sampler is not the same timing as one
# without it; the row says so rather than presenting the replay as unperturbed. The pid is resolved HERE, before the
# stream starts: a pid read afterwards is the wrong process if the app was restarted or killed by the event under study.
SAMPLES=0; SAMPLE_PTS=0; PTS=""; SAMPLE_WHY=""; SAMPLE_LAST_MAIN=""; SAMPLE_TOP=""
SAMPLE_LOG="$OUT/anr-sample-log.txt"; : > "$SAMPLE_LOG"
# EVERY BRANCH OF THE SAMPLER WRITES ITS REASON HERE, STARTING BEFORE THE FIRST DEVICE CALL. Run 48445505345 left
# anr-sample-log.txt at zero bytes with no anr-sampleN directory: the sampler had been enabled, had taken no point at all,
# and nothing in the arm directory said which step it stopped at. A zero-byte log is not a measurement.
slog() { printf '%s\n' "$*" >> "$SAMPLE_LOG"; }
main_top() { awk '/^"main"/{f=1;c=0;next} f&&c<5{c++; if ($0 ~ /( at | - )/) {gsub(/^ +/,""); print substr($0,1,110); exit}}' "$1" 2>/dev/null; }
SPID=$(adb shell pidof $PKG 2>/dev/null | tr -d '\r' | awk '{print $1}')
[ -n "$SPID" ] || SPID=$(adb shell ps -A 2>/dev/null | tr -d '\r' | awk -v p="$PKG" '$NF==p{print $2; exit}')
[ -n "$SPID" ] || SPID=$(adb shell ps 2>/dev/null | tr -d '\r' | awk -v p="$PKG" '$NF==p{print $2; exit}')
if [ "$DEVROOT" != yes ]; then
  SAMPLE_WHY="this device is not an emulator, so /data/anr belongs to its owner and is not ours to pull: the sampler did not run and this replay has no main-thread sample"
elif [ -z "$SPID" ]; then
  SAMPLE_WHY="the app's pid was not resolved after the restart, so no dump could be aimed at the stream"
fi
# stdbuf -oL: monkey's event lines have to reach the file as they happen, because the sampler now counts them
stdbuf -oL adb shell monkey -p $PKG -s $ANR_SEED -v --throttle $MONKEY_THROTTLE --pct-syskeys 0 --pct-appswitch 0 --pct-nav 0 --pct-majornav 0 --ignore-security-exceptions $MONKEY_EVENTS > "$OUT/monkey-seed.txt" 2>&1 &
MKPID=$!
if [ -z "$SAMPLE_WHY" ]; then
  T0=$(date +%s); TOTALS=$(( MONKEY_EVENTS * MONKEY_THROTTLE / 1000 )); SDEAD=$(( TOTALS + 300 ))
  # THE POINTS ARE EVENT COUNTS, NOT SECONDS. The four points were fifths of a nominal duration (events x throttle), which
  # assumes monkey honours --throttle for the whole stream. Run 48458072681 finished 1000 events in 43s, so the points at
  # 60/120/180/240s never arrived: the sampler logged "point 1 not taken at 43s: the stream ended first" and took no dump
  # at all, which is why the ANR is still unmeasured. Monkey's own event lines are counted from the file as they are
  # written, so each point lands at the same place in the stream whatever pace the runner gives it.
  inj() { local c; c=$(grep -c -E '^: |Sending ' "$OUT/monkey-seed.txt" 2>/dev/null); echo "${c:-0}"; }
  slog "start: pid $SPID on the device, DEVROOT $DEVROOT, host monkey pid ${MKPID:-none}; $MONKEY_EVENTS events at ${MONKEY_THROTTLE}ms would be ${TOTALS}s if the throttle held; points at event $(( MONKEY_EVENTS / 5 )) $(( MONKEY_EVENTS * 2 / 5 )) $(( MONKEY_EVENTS * 3 / 5 )) $(( MONKEY_EVENTS * 4 / 5 )), counted from monkey's own event lines as the stream advances"
  LASTINJ=0; LASTCHG=$(date +%s)
  # THE COUNTER HAS TO BE PROVED TO MOVE BEFORE A POINT WAITS ON IT. Merge solo 48476017168 counted 0 event lines on a
  # stream that injected all 1000 events: monkey prints its per-event lines only with -v, and that pass did not have it,
  # so inj() read 0 for the whole replay, point 1 broke out with "the stream ended first" and the sampler took no dump
  # at all. A gate that cannot move is not a gate, so the first 20 s decide whether this row can count events here: if
  # nothing arrives, the row says the counter never moved instead of spending the stream on a point it cannot reach.
  for w in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    [ "$(inj)" -gt 0 ] && break
    grep -q 'Events injected' "$OUT/monkey-seed.txt" 2>/dev/null && break
    sleep 1
  done
  if [ "$(inj)" -eq 0 ]; then
    SAMPLE_WHY="monkey emitted no per-event lines, so the sampler's event counter could not move and no point was taken ($(wc -l < "$OUT/monkey-seed.txt" 2>/dev/null | tr -d ' ') line(s) in monkey-seed.txt, none matching 'Sending '; the sampled pass runs monkey -v for exactly this reason)"
  fi
  if [ -z "$SAMPLE_WHY" ]; then
  for n in 1 2 3 4; do
    # One sample per fifth of the events, so the four land across the stream instead of in a burst. The count is what the
    # stream has actually done: monkey's event lines, not the throttle's promise.
    # THE POINTS ARE WALL CLOCK, NOT EVENT COUNTS. monkey's per-event lines are not events: run 48851744194 injected 1000
    # events and printed 247 of those lines (3 "Sending Flip", 169 "Sending Touch", 64 "Sending Trackball", 10 "Sending
    # event", 1 "Sending rotation"), so points keyed at 200/400/600/800 lines could never be reached - point 1 fired at 205
    # lines, point 2 never came, and the row reported 1 of 4 with the counter as its reason. One "Sending Touch" line covers
    # a whole gesture, so the line:event ratio is not 1:1 and no line count is a progress meter. What the four dumps have to be
    # spread across is the stream's own duration, and the host clock is the one that measures it from outside.
    case $n in 1) wait_s=0;; 2) wait_s=2;; 3) wait_s=5;; 4) wait_s=8;; esac
    [ "$wait_s" -gt 0 ] && sleep "$wait_s"
    PWHY=""
    # LIVENESS IS THE APP ON THE DEVICE. A dump is aimed at the app's pid, so a pid that is gone ends the sampling, with the
    # reason written to the log either way.
    adb shell "test -d /proc/$SPID" >/dev/null 2>&1 || PWHY="the app's pid $SPID is gone from the device at the point due ${wait_s}s into the stream"
    if [ -z "$PWHY" ] && grep -q 'Events injected' "$OUT/monkey-seed.txt" 2>/dev/null; then
      PWHY="the stream had already ended at the point due ${wait_s}s in ($(grep -o 'Events injected: [0-9]*' "$OUT/monkey-seed.txt" | head -1); $(inj) event line(s) counted)"
    fi
    if [ -n "$PWHY" ]; then
      slog "point $n not taken at $(( $(date +%s) - T0 ))s: $PWHY"
      break     # fewer samples than points: the row says how many and why
    fi
    SAMPLE_PTS=$((SAMPLE_PTS+1)); PTS="$PTS $n@$(( $(date +%s) - T0 ))s"
    mkdir -p "$OUT/anr-sample$n"
    prev=$(adb shell ls -t /data/anr 2>/dev/null | tr -d '\r' | head -1)
    sts=$(adb logcat -d -v threadtime -t 1 2>/dev/null | tail -1 | cut -c1-18)
    adb shell kill -3 "$SPID" >/dev/null 2>&1; KRC=$?
    sleep 4
    adb pull /data/anr/. "$OUT/anr-sample$n" >/dev/null 2>&1; PRC=$?
    newest=$(adb shell ls -t /data/anr 2>/dev/null | tr -d '\r' | head -1)
    # Which file the dump produced, read from the device's own line rather than assumed from a name pattern: the file is
    # named differently across Android versions, and the newest name in the directory is only corroboration.
    wrote=$(adb logcat -d -v threadtime -t 800 2>/dev/null | awk -v t="$sts" 'substr($0,1,18) > t' | grep -m1 -o "Wrote stack traces to .*" | cut -c1-140)
    wfile=$(printf '%s' "$wrote" | grep -o "/data/anr/[^' ]*" | head -1)
    adb shell top -H -p "$SPID" -n 1 > "$OUT/top-sample$n.txt" 2>&1 || true
    top1=$(awk '/%CPU/{h=1;next} h&&NF{print;exit}' "$OUT/top-sample$n.txt" 2>/dev/null | sed 's/  */ /g' | cut -c1-90)
    [ -n "$top1" ] && SAMPLE_TOP="$top1"
    dmp=no
    if [ -n "$wfile" ] && [ -f "$OUT/anr-sample$n/$(basename "$wfile")" ] && grep -q "Cmd line: $PKG" "$OUT/anr-sample$n/$(basename "$wfile")" 2>/dev/null; then dmp=yes; fi
    if [ "$dmp" = no ] && [ -n "$newest" ] && [ "$newest" != "$prev" ] && grep -q "Cmd line: $PKG" "$OUT/anr-sample$n/$newest" 2>/dev/null; then dmp=yes; wfile="/data/anr/$newest"; fi
    if [ "$dmp" = yes ]; then
      SAMPLES=$((SAMPLES+1))
      m=$(main_top "$OUT/anr-sample$n/$(basename "${wfile:-$newest}")")
      [ -n "$m" ] && SAMPLE_LAST_MAIN="$m"
    fi
    printf 'sample %s at %ss / %s event line(s) of the stream: pid %s; /data/anr newest %s (was %s); dump %s; %s; top -H busiest: %s; kill -3 exit %s; pull exit %s; %s file(s) pulled\n' \
      "$n" "$(( $(date +%s) - T0 ))" "$INJ" "$SPID" "${newest:-none}" "${prev:-none}" "$dmp" \
      "${wrote:-no 'Wrote stack traces to' line in the window}" "${top1:-not read}" "${KRC:-?}" "${PRC:-?}" \
      "$(ls "$OUT/anr-sample$n" 2>/dev/null | wc -l | tr -d ' ')" >> "$SAMPLE_LOG"
  done
  fi
  slog "end: $SAMPLES dump(s) at $SAMPLE_PTS of 4 points"
fi
wait $MKPID 2>/dev/null || true
# FEWER THAN THREE DUMPS IS NO SAMPLE OF THE STREAM, and it is a precondition, not a verdict about the app: the row says
# how many points it reached and what the last attempt returned, so a replay that produced no dump is a measurement that
# failed rather than a blank.
if [ -z "$SAMPLE_WHY" ] && [ "$SAMPLES" -lt 3 ]; then
  SAMPLE_WHY="the sampler produced $SAMPLES dump(s) at $SAMPLE_PTS of 4 points in the stream, so most of this replay has no main-thread sample (anr-sample-log.txt: $(tail -3 "$SAMPLE_LOG" 2>/dev/null | tr '\n' ' ' | cut -c1-320))"
fi
adb logcat -d -v threadtime > "$OUT/logcat-seed.txt" 2>/dev/null || true

ANR_P2=$(grep -c "ANR in $PKG" "$OUT/logcat-seed.txt" 2>/dev/null || true); ANRS=$(( ${ANR_P2:-0} - ${ANR_CC:-0} ))
INJS=$(grep -o 'Events injected: [0-9]*' "$OUT/monkey-seed.txt" | grep -o '[0-9]*$' | head -1)
SEEDS=$(grep -o 'using seed [0-9]*' "$OUT/monkey-seed.txt" | grep -o '[0-9]*$' | head -1)
ATS=$(grep -o 'crashed at event [0-9]*' "$OUT/monkey-seed.txt" | grep -o '[0-9]*$' | head -1)
TRS=""; ANRWS=""
if [ "$ANRS" -gt 0 ]; then
  ANRWS=$(grep -m1 "ANR in $PKG" "$OUT/logcat-seed.txt" | sed 's/^[0-9-]* [0-9:.]* *[0-9]* *[0-9]* *[A-Z] *//' | cut -c1-260)
  if [ "$DEVROOT" = yes ]; then
    mkdir -p "$OUT/anr-seed"; adb pull /data/anr/. "$OUT/anr-seed" >/dev/null 2>&1 || true
    TRS=$(ls "$OUT/anr-seed" 2>/dev/null | tr '\n' ' ')
  fi
fi
# WHICH PASS THE ANR FIRED IN IS THE FINDING, NOT AN AVERAGE. An ANR on the clean pass is the product defect on an
# undisturbed stream and its trace is the genuine one; an ANR that fires only under the sampler is a different
# observation, because the sampler's dumps stop the world. Both are red - the app did not survive the stream either way -
# and the cell names the pass, so nobody has to guess which reading they have.
PASSNOTE="no ANR of this app in either pass"
[ "${ANR_C:-0}" -gt 0 ] && PASSNOTE="the ANR fired in the unperturbed pass"
[ "${ANR_C:-0}" -eq 0 ] && [ "$ANRS" -gt 0 ] && PASSNOTE="no ANR in the unperturbed pass, but ANR x$ANRS in the sampled pass: it fired only under the sampler, whose dumps stop the world"
if [ "${ANR_C:-0}" -gt 0 ] || [ "$ANRS" -gt 0 ]; then
  res ANR-REPLAY "monkey -s $ANR_SEED replays the stream the defect was seen on (green here does not close the ANR: the same app source ANRed and then ran clean, so the defect is intermittent)" 0 "$PASSNOTE; unperturbed pass: ANR x${ANR_C:-0} after ${INJC:-?} of $MONKEY_EVENTS events${ATC:+ at event $ATC}${ANRWC:+ ($ANRWC)}${TRSC:+; trace files: $TRSC}${TRSC:-; trace: not pulled}; sampled pass: ANR x$ANRS after ${INJS:-?} of $MONKEY_EVENTS events${ATS:+ at event $ATS}${ANRWS:+ ($ANRWS)}${TRS:+; trace files: $TRS}${TRS:-; trace: not pulled}; seed ${SEEDS:-$ANR_SEED}"
elif [ "${INJS:-0}" -ge "$MONKEY_EVENTS" ] && [ "${INJC:-0}" -ge "$MONKEY_EVENTS" ]; then
  res ANR-REPLAY "monkey -s $ANR_SEED replays the stream the defect was seen on (green here does not close the ANR: the same app source ANRed and then ran clean, so the defect is intermittent)" 1 "no ANR of this app in either pass: unperturbed ${INJC:-0} of $MONKEY_EVENTS events on seed ${SEEDC:-$ANR_SEED}, then sampled ${INJS:-0} of $MONKEY_EVENTS on seed ${SEEDS:-$ANR_SEED} with $SAMPLES main-thread dumps; the clean pass is the one that would have to fire for this to be called reproducible, and it ran clean"
else
  resn ANR-REPLAY "monkey -s $ANR_SEED replays the stream the defect was seen on (green here does not close the ANR: the same app source ANRed and then ran clean, so the defect is intermittent)" "the two passes injected ${INJC:-0} unperturbed and ${INJS:-0} sampled of $MONKEY_EVENTS events with no ANR of this app, so a stream stopped short of the point the defect was seen at (event 618 of 1000) and this is not a pass"
fi

# THE SAMPLER'S OWN ROW, EMITTED WHETHER OR NOT AN ANR FIRES. A replay that does not reproduce is still a measurement:
# this line says how many dumps the stream produced and what the main thread's top frame was at the last one. Green here
# does not close the ANR any more than ANR-REPLAY's green does - it says this arm sampled the thread the ANR was about,
# so a run that catches it hands over a stack instead of a teardown.
dump_last_consume; SAF_REASON=""; SAF_RESET=""; SAF12=""
ANRROW=1
if [ -n "$SAMPLE_WHY" ]; then
  resn ANR-SAMPLE "the replayed stream is sampled on the app's main thread while it runs, so a replay that does not reproduce still says what the main thread was doing" "$SAMPLE_WHY (seed ${SEEDS:-$ANR_SEED}, ${INJS:-0} of $MONKEY_EVENTS events injected)"
else
  res ANR-SAMPLE "the replayed stream is sampled on the app's main thread while it runs, so a replay that does not reproduce still says what the main thread was doing" 1 "the sampler took $SAMPLES dumps of pid $SPID at $SAMPLE_PTS of 4 wall-clock points across the second, sampled pass (points: ${PTS# }; the stream's own end is not one of them, so a stream that outlived the fourth has no sample past it), run with monkey -v so its event lines exist (${INJS:-0} of $MONKEY_EVENTS events on seed ${SEEDS:-$ANR_SEED}), after an unperturbed pass that raised ${ANR_C:-0} ANR(s) of this app (anr-sample*/ and top-sample*.txt in the arm directory, per-point log in anr-sample-log.txt); last main frame: ${SAMPLE_LAST_MAIN:-not read}; busiest thread at the last point: ${SAMPLE_TOP:-not read}; each dump stops the world, so this stream's timing is not an unperturbed replay's"
fi
ANRROW=0

# ===== ANR-STALL: dump the main thread WHEN the app says it is slow, not at four guessed moments =====
# ANR-SAMPLE takes four dumps at four wall-clock points of the replayed stream, which is a lottery against a block that
# lasts a second or two: run 48914267329 dumped four times and every dump landed on an idle main thread, while the same
# run's log carries the app reporting 100, 84, 101, 102, 88 and 30 skipped frames. Choreographer prints "Skipped N frames!"
# from the thread that missed them, and the framework prints "Input dispatching timed out" - either is the app saying its
# main thread is in trouble, and this arm takes the dump on that signal instead of on the clock.
#
# THE TRIGGER IS THE LADDER'S HALF-BUDGET BAR, IN THE UNIT THE APP PRINTS. The dispatch budget is 5000ms, so the bar is
# 2500ms; Choreographer counts frames at 60Hz, so the bar is about 150 frames. A stall under the bar is not the defect, and
# a dump costs four seconds of a world-stopped stream, so this arm does not spend one on ordinary reflow work.
#
# THE TRIGGER IS PROVED BOTH WAYS BEFORE THE REPLAY IS BELIEVED. A 3000ms SIGSTOP freeze during a key and swipe burst is
# over the bar by construction, so the sampler must fire on it and the dump must carry this app's stack. The same freeze
# with the trigger out of reach must produce no dump while the watcher still reports the same stall. One leg alone proves
# nothing: a sampler that fires on everything passes the first, a sampler that fires on nothing passes the second, and the
# pair is what says the trigger is the thing taking the dump.
ANR_TRIGGER_FRAMES=150        # about 2505ms at 16.7ms a frame: the half-budget bar, in the unit Choreographer prints
ANR_TRIGGER_OFF_FRAMES=999999 # out of reach by construction, so the second leg's silence is the trigger's doing
ANR_WATCH_MAX_FIRES=2         # a dump stops the world, so two per stream and no more
anr_stall_dump() { # $1 = a trigger record (json), $2 = the arm directory: dump the pid the trigger named, or say why not
  local rec=$1 dir=$2 pid at frames trig n live krc prc f dmp="" top
  pid=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("pid") or "")' 2>/dev/null)
  at=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("at") or "")' 2>/dev/null)
  frames=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print("" if d.get("frames") is None else d.get("frames"))' 2>/dev/null)
  trig=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("trigger") or "")' 2>/dev/null)
  n=$(ls -d "$dir"/dump[0-9]* 2>/dev/null | wc -l | tr -d ' '); n=$((n+1))
  mkdir -p "$dir/dump$n"
  # A PID THAT IS GONE IS SAID, NOT DUMPED. kill -3 on a dead pid exits 0 on this device, so the check is the process
  # directory, and the cell then reads "the pid was gone" instead of a stack header with nothing under it.
  live=no; adb shell "test -d /proc/$pid" >/dev/null 2>&1 && live=yes
  if [ "$live" = no ]; then
    printf 'trigger %s at %s (%s frames): pid %s was gone from the device when the dump was due, so this trigger has no stack\n' \
      "${trig:-?}" "${at:-?}" "${frames:-none}" "${pid:-none}" >> "$dir/dumps.log"
    return 0
  fi
  adb shell kill -3 "$pid" >/dev/null 2>&1; krc=$?
  sleep 4
  adb pull /data/anr/. "$dir/dump$n" >/dev/null 2>&1; prc=$?
  for f in $(ls -t "$dir/dump$n" 2>/dev/null); do
    if grep -q "Cmd line: $PKG" "$dir/dump$n/$f" 2>/dev/null; then dmp="$f"; break; fi
  done
  top=""
  [ -n "$dmp" ] && top=$(main_top "$dir/dump$n/$dmp")
  printf 'trigger %s at %s (%s frames): pid %s, kill -3 exit %s, pull exit %s, %s%s%s\n' \
    "${trig:-?}" "${at:-?}" "${frames:-none}" "${pid:-none}" "${krc:-?}" "${prc:-?}" \
    "$( [ -n "$dmp" ] && echo "dump $dmp carries this app's stack" || echo "no file in the pull carries 'Cmd line: $PKG'" )" \
    "${top:+; main thread: }" "${top:-}" >> "$dir/dumps.log"
  return 0
}
anr_stall_watch() { # $1 from-line $2 frames $3 dir $4 max fires $5 seconds $6 stop file: watch, and dump on every fire
  local mark=$1 thr=$2 dir=$3 maxf=$4 secs=$5 stop=${6:-} wp seen=0 total
  mkdir -p "$dir"; : > "$dir/raw.jsonl"; : > "$dir/dumps.log"
  python3 "${ANR_STALLWATCH:-$(dirname "$0")/anr_stallwatch.py}" --log "$OUT/logcat-full.txt" --from "$mark" \
    --frames "$thr" --pkg "$PKG" --pid "${APID:-}" --max-fires "$maxf" --timeout "$secs" --stalls \
    > "$dir/raw.jsonl" 2> "$dir/watch.err" &
  wp=$!
  while kill -0 "$wp" 2>/dev/null; do
    if [ -n "$stop" ] && [ -e "$stop" ]; then kill -TERM "$wp" 2>/dev/null; break; fi
    total=$(wc -l < "$dir/raw.jsonl" 2>/dev/null | tr -d ' '); total=${total:-0}
    if [ "$total" -gt "$seen" ]; then
      sed -n "$((seen+1)),${total}p" "$dir/raw.jsonl" | while IFS= read -r rec; do
        case "$rec" in *'"end"'*) continue;; *'"stall": true'*) continue;; esac
        anr_stall_dump "$rec" "$dir"
      done
      seen=$total
    fi
    sleep 0.2
  done
  wait "$wp" 2>/dev/null || true
}
anr_stall_end() { # $1 = the arm directory: the watcher's own end record as shell assignments
  FRZ_PID=""; FRZ_HOLD_MS=0; FRZ_MARK0=""; FRZ_MARK1=""
  python3 - "$1/raw.jsonl" <<'PYE'
import json, sys
rec = None
try:
    for line in open(sys.argv[1], errors='replace'):
        try:
            d = json.loads(line)
        except Exception:
            continue
        if d.get('end'):
            rec = d
except OSError:
    rec = None
if rec is None:
    print('WATCH_MISSING=1')
    raise SystemExit
g = lambda k: '' if rec.get(k) is None else str(rec.get(k))
# EVERY VALUE IS QUOTED, because this is eval'd: an unquoted timestamp read "12-12 04:00:44.481" as an assignment and then
# a command, so run 48923376838 printed "at none" for a timestamp the artifact carried.
print('WATCH_MISSING=0')
for k, v in (('WATCH_SECS', g('watched_s')), ('WATCH_LINES', g('lines')), ('WATCH_FIRES', g('fires')),
             ('WATCH_STALLS', g('stalls')), ('WATCH_MAXF', g('max_frames')), ('WATCH_MAXMS', g('max_ms')),
             ('WATCH_MAXPID', g('max_pid')), ('WATCH_MAXAT', g('max_at')),
             ('WATCH_PIDS', ' '.join(rec.get('app_pids') or []))):
    print("%s='%s'" % (k, v))
PYE
  # WHAT THE FRAME SOURCE SAW INSIDE THE WINDOW, AND WHETHER THE HOLD IS ACCOUNTED FOR. The end record above is the whole
  # watch - the largest stall anywhere in it - so it cannot answer "what did the 3000ms hold produce". This asks the
  # records the watcher wrote with their line numbers, restricted to [freeze, resume], and compares the app's own log
  # gap across the freeze against the hold the leg applied.
  if [ -n "${FRZ_MARK0:-}" ]; then
    eval "$(python3 "$(dirname "$0")/anr_window.py" --logcat "$OUT/logcat-full.txt" --raw "$1/raw.jsonl" \
      --pid "${FRZ_PID:-}" --hold-ms "${FRZ_HOLD_MS:-0}" --mark0 "${FRZ_MARK0:--1}" --mark1 "${FRZ_MARK1:--1}" \
      --tolerance-ms 1000 2>/dev/null || true)"
  else
    WIN_STALLS=0; WIN_MAXF=""; WIN_MAXMS=""; WIN_MAXAT=""; WIN_GAP_MS=""
    WIN_SELFCHECK="this leg applied no freeze, so it has no hold to account for and no window to read"
  fi
}
anr_key_seen() { # $1 = this leg's logcat line mark: "<count> <pid of the last key line>"
  # THE FREEZE PID COMES FROM THE APP'S OWN LINE, NOT FROM pidof. In 48929757936 the legs froze the pid pidof returned while
  # the app's frame loop was still warming, so a 3000ms hold reported 72 frames and a 4000ms hold 67 - while the one leg
  # that froze a process already handling keys reported 240 frames, about 4008ms, which is the hold to 8ms. A pid resolved
  # from the line that proves the app is taking input cannot be stale, and the count is the precondition.
  tail -n +"$(( ${1:-0} + 1 ))" "$OUT/logcat-full.txt" 2>/dev/null \
    | grep "KeyPort : dpad-key" | awk '{c++; p=$3} END{print c+0, p}'
}
anr_stall_leg() { # $1 frames, $2 dir, $3 label, $4 freeze ms, $5 lead s: freeze the app while it is drawing, watched
  # THE FREEZE HAS TO LAND ON A RUNNING FRAME LOOP. Run 48923376838 froze the app 0.6s into a cold start and the app
  # reported 58 frames - the ordinary startup stall, not the 3000ms it was held for - because at that moment its frame
  # loop was not yet running and there was no pending frame to be late. So this waits for the editor and keeps frames
  # scheduled with a key burst, and only then stops the app.
  local thr=$1 dir=$2 label=$3 freeze=${4:-3000} lead=${5:-1.5} mark stopf W apid B i srs
  WATCH_MISSING=1; WATCH_SECS=""; WATCH_FIRES=""; WATCH_STALLS=""; WATCH_MAXF=""; WATCH_MAXMS=""; WATCH_MAXPID=""; WATCH_MAXAT=""
  rm -rf "$dir"; mkdir -p "$dir"
  adb shell am force-stop $PKG >/dev/null 2>&1
  mark=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '); mark=${mark:-0}
  stopf="$dir.stop"; rm -f "$stopf"
  anr_stall_watch "$mark" "$thr" "$dir" "$ANR_WATCH_MAX_FIRES" 60 "$stopf" &
  W=$!
  adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1
  for i in $(seq 1 12); do sleep 1; texts boot 2>/dev/null | grep -qE 'Ln [0-9]+, Col' && break; done
  ( for i in $(seq 1 90); do adb shell input keyevent 20 >/dev/null 2>&1; sleep 0.1; done ) &
  B=$!
  # WAIT UNTIL THE APP IS DEMONSTRABLY TAKING KEYS, THEN FREEZE THE PID THAT LOGGED THEM. A hold applied to an app whose
  # frame loop is still warming reports the app's ordinary startup stall and not the length of the hold, which is what made
  # legs 1 and 1-retry read 72 and 67 frames for 3000ms and 4000ms while leg 2 read 240 for 4000ms.
  local n=0 lp="" k
  for k in $(seq 1 24); do
    read -r n lp <<< "$(anr_key_seen "$mark")"
    [ "${n:-0}" -ge 5 ] && [ -n "$lp" ] && break
    sleep 0.5
  done
  sleep "$lead"
  apid=$lp
  APID=$apid
  if [ -z "$apid" ]; then
    printf '%s: the app logged %s key line(s) in 12s of a key burst, so its frame loop was never shown to be taking input and no freeze was applied - this leg measured nothing\n' "$label" "${n:-0}" >> "$ARM/row.log"
  else
    # THE WINDOW THE LEG OPENS, IN LOG LINES. Everything the frame source reports outside [freeze, resume] belongs to
    # some other moment - run 48949309334 printed the pre-freeze startup jank as the stall its 3000ms hold produced.
    FRZ_PID=$apid; FRZ_HOLD_MS=$freeze
    FRZ_MARK0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '); FRZ_MARK0=${FRZ_MARK0:-0}
    adb shell kill -STOP "$apid" >/dev/null 2>&1; srs=$?
    sleep $(( freeze / 1000 ))
    FRZ_MARK1=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '); FRZ_MARK1=${FRZ_MARK1:-0}
    adb shell kill -CONT "$apid" >/dev/null 2>&1
    printf '%s: the app had logged %s key line(s) before the freeze and pid %s is the one that logged them; froze it for %sms (kill -STOP exit %s), then resumed it\n' \
      "$label" "${n:-0}" "$apid" "$freeze" "${srs:-?}" >> "$ARM/row.log"
  fi
  sleep 2
  : > "$stopf"; wait "$W" 2>/dev/null || true; wait "$B" 2>/dev/null || true
  eval "$(anr_stall_end "$dir")"
}
anr_stall_row() {
  local ARM="$OUT/anr-stall" mark rep stopf on off ondump offdump W
  # WHICH BUILD SHAPE CARRIES THE PER-KEY LOG, IN THIS ROW TOO. A leg that finds no key lines has two possible causes and
  # they must not print the same words: the app took no keys, or this APK cannot log them. ANR-INDUCE already carries this
  # sentence for that reason; ANR-STALL now depends on the key log for its freeze precondition, so it carries it as well.
  local KLSHAPE
  if grep -q 'key-log=all' "$OUT/logcat-full.txt" 2>/dev/null; then
    KLSHAPE="this build writes the per-key line for every key (key-log=all in its own startup log)"
  else
    KLSHAPE="this build writes the per-key line for the DPAD pair only (no key-log=all line in its log), so a key other than DPAD_DOWN or DPAD_UP has no line in it"
  fi
  local REPLAY_DUMPS=0 INJ=0 fwline="" mainf="" FREEZE=3000 LEAD=1.5 RETRY=""
  dump_last_consume; SAF_REASON=""; SAF_RESET=""; SAF12=""
  rm -rf "$ARM"; mkdir -p "$ARM"; : > "$ARM/row.log"
  # ---- LEG 1: the trigger armed, and a freeze under a running frame loop that must fire it and produce a stack
  anr_stall_leg "$ANR_TRIGGER_FRAMES" "$ARM/ctl-on" "leg 1 (trigger armed at $ANR_TRIGGER_FRAMES frames, 3000ms freeze)" 3000 1.5
  ondump=$(grep -c "carries this app's stack" "$ARM/ctl-on/dumps.log" 2>/dev/null || true); ondump=${ondump:-0}
  on="${WATCH_FIRES:-?} fire(s) in ${WATCH_SECS:-?}s, ${WATCH_STALLS:-?} app stall(s) seen, largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, $ondump dump(s) carrying this app's stack"
  [ "$ondump" -gt 0 ] && on="$on; $(grep -m1 "carries this app's stack" "$ARM/ctl-on/dumps.log" | cut -c1-340)"
  # A PROVOCATION THAT PRODUCES NOTHING IS RETRIED ONCE, HARDER, AND THE CELL SAYS WHICH ATTEMPT IT READ. One attempt
  # that misses is a fact about the load, not about the trigger; the retry is a longer hold with the burst already warm,
  # and leg 2 then uses the same numbers so the pair still differs in the trigger alone.
  if [ "$ondump" -eq 0 ]; then
    RETRY="; the first attempt fired nothing, so it was retried with a 4000ms hold under a 3s-warm key burst"
    anr_stall_leg "$ANR_TRIGGER_FRAMES" "$ARM/ctl-on2" "leg 1 retry (4000ms hold, 3s-warm burst)" 4000 3
    ondump=$(grep -c "carries this app's stack" "$ARM/ctl-on2/dumps.log" 2>/dev/null || true); ondump=${ondump:-0}
    on="retry: ${WATCH_FIRES:-?} fire(s) in ${WATCH_SECS:-?}s, ${WATCH_STALLS:-?} app stall(s) seen, largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, $ondump dump(s) carrying this app's stack (first attempt: $on)"
    [ "$ondump" -gt 0 ] && on="$on; $(grep -m1 "carries this app's stack" "$ARM/ctl-on2/dumps.log" | cut -c1-340)"
    FREEZE=4000; LEAD=3
  fi
  # A LEG THAT NEVER FIRED SAYS WHY, IN ONE CLAUSE, AND NAMES THE PRECONDITION IT MISSED. The clause is produced by the
  # same value that decides it (anr_stall_pre returns it only when the fire count is zero), so it cannot appear beside a
  # leg that fired, and it is computed before leg 2 so it cannot borrow leg 2's numbers. Proved on the host by
  # anr_stall_cell_selftest.sh, which calls the function with the counter at 0 and at 3.
  local pre
  pre=$(anr_stall_pre "${WATCH_FIRES:-0}" "$ANR_TRIGGER_FRAMES" "${WATCH_SECS:-?}" "${WATCH_STALLS:-?}" "${WATCH_MAXF:-none}")
  # ---- LEG 2: the same freeze with the trigger out of reach, which must produce no dump while still reporting the stall
  anr_stall_leg "$ANR_TRIGGER_OFF_FRAMES" "$ARM/ctl-off" "leg 2 (trigger out of reach at $ANR_TRIGGER_OFF_FRAMES frames, ${FREEZE}ms freeze)" "$FREEZE" "$LEAD"
  offdump=$(grep -c "carries this app's stack" "$ARM/ctl-off/dumps.log" 2>/dev/null || true); offdump=${offdump:-0}
  off="$offdump dump(s) with the trigger at $ANR_TRIGGER_OFF_FRAMES frames under the same ${FREEZE}ms hold, while the watcher still saw ${WATCH_STALLS:-?} app stall(s), largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none}"
  # ---- LEG 3: the replay with the trigger armed, so a stall over the bar is dumped while it is happening
  adb shell am force-stop $PKG >/dev/null 2>&1
  mark=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '); mark=${mark:-0}
  stopf="$ARM/replay.stop"; rm -f "$stopf"
  anr_stall_watch "$mark" "$ANR_TRIGGER_FRAMES" "$ARM/replay" "$ANR_WATCH_MAX_FIRES" 300 "$stopf" &
  W=$!
  stdbuf -oL adb shell monkey -p $PKG -s $ANR_SEED -v --throttle $MONKEY_THROTTLE --pct-syskeys 0 --pct-appswitch 0 \
    --pct-nav 0 --pct-majornav 0 --ignore-security-exceptions $MONKEY_EVENTS > "$ARM/monkey-stall.txt" 2>&1 || true
  sleep 2
  : > "$stopf"; wait "$W" 2>/dev/null || true
  eval "$(anr_stall_end "$ARM/replay")"
  REPLAY_DUMPS=$(grep -c "carries this app's stack" "$ARM/replay/dumps.log" 2>/dev/null || true); REPLAY_DUMPS=${REPLAY_DUMPS:-0}
  INJ=$(grep -o 'Events injected: [0-9]*' "$ARM/monkey-stall.txt" 2>/dev/null | grep -o '[0-9]*$' | head -1); INJ=${INJ:-0}
  fwline=$(grep -m1 "Input dispatching timed out" "$ARM/replay/raw.jsonl" 2>/dev/null | cut -c1-200)
  if [ "$REPLAY_DUMPS" -gt 0 ]; then
    mainf=$(grep -m1 "main thread:" "$ARM/replay/dumps.log" | sed 's/.*main thread: //' | cut -c1-160)
    rep="the replay caught it: ${WATCH_FIRES:-?} trigger(s) over $ANR_TRIGGER_FRAMES frames and $REPLAY_DUMPS dump(s) carrying this app's stack (${mainf:-the dump read no main frame}); $(grep -m1 "trigger " "$ARM/replay/dumps.log" | cut -c1-300)"
  else
    rep="no stall of this app reached $ANR_TRIGGER_FRAMES frames (about 2505ms) in ${WATCH_SECS:-?}s of replay, so no dump was taken; the largest app stall the watcher saw was ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, ${WATCH_STALLS:-?} app stall(s) in the window"
  fi
  rep="$rep; the stream injected $INJ of $MONKEY_EVENTS events on seed ${ANR_SEED}; the framework's dispatch-timeout line $( [ -n "$fwline" ] && echo "appeared in the window: $fwline" || echo "did not appear in the replay window" )"
  # THE ROW ASSERTS THE TRIGGER PATH, NOT THE ABSENCE OF THE DEFECT. Green means the instrument can take the dump it exists
  # to take, proved both ways in this run; what the replay found is in the cell, and a caught stall is named there with its
  # stack. A replay that catches nothing is a reading about this stream, never a verdict about the defect.
  # A HOLD THE FRAME SOURCE CANNOT ACCOUNT FOR IS NOT A QUIET READING. Run 48949309334 held the app for 3000ms, the
  # app's log gap proved 3035ms, and the cell printed 58 frames of pre-freeze jank as the hold's stall. When the two
  # disagree the row says so and stops - the number it would otherwise print belongs to a window it did not open.
  if [ "${WIN_SELFCHECK:-ok}" != ok ]; then
    resn ANR-STALL "a main-thread dump is taken when the app reports a stall over the bar, so the next occurrence is captured instead of lost" "the frame source cannot account for the hold this leg applied, so this leg has no reading of the trigger: ${WIN_SELFCHECK}; the armed leg read $on; the out-of-reach leg read $off; $KLSHAPE"
    return
  fi
  if [ "$ondump" -gt 0 ] && [ "$offdump" -eq 0 ] && [ -n "${WATCH_MAXF:-}" ]; then
    res ANR-STALL "a main-thread dump is taken when the app reports a stall over the bar, so the next occurrence is captured instead of lost" 1 "the trigger was proved both ways in this run: a ${FREEZE}ms freeze with the editor up and frames running fired it ($on), and the same hold with the trigger at $ANR_TRIGGER_OFF_FRAMES frames produced $off, so the trigger and not the freeze is what takes the dump. $rep${RETRY}; $KLSHAPE; the legs' own records are anr-stall/ctl-on, anr-stall/ctl-off and anr-stall/replay (raw.jsonl, dumps.log, monkey-stall.txt, row.log)"
  else
    resn ANR-STALL "a main-thread dump is taken when the app reports a stall over the bar, so the next occurrence is captured instead of lost" "the trigger path is not proved in this run, so a quiet replay is not evidence about the defect: ${pre}the armed leg read $on; the out-of-reach leg read $off (both legs must hold - the first says the dump happens, the second says it happens because of the trigger); $rep${RETRY}; $KLSHAPE"
  fi
}
ANRROW=1
anr_stall_row
ANRROW=0
adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
# The dump helper's own count goes in the results, next to the rows it served: a run that needed retries, or one where a
# dump never succeeded, says so here rather than in a log nobody reads.
saf_open_row
ANRROW=1
anr_induce_row
ANRROW=0
anr_trace_row
printf '\nDump helper: %s\n' "$(dump_stats)" >> "$OUT/results.md"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"
