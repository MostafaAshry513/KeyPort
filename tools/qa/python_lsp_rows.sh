#!/usr/bin/env bash
# KeyPort F14 rows: Python LSP (the embedded pylsp over Chaquopy) - hover, definition, references, rename,
# outline, format, and the cold-start warm-up.
# Usage: python_lsp_rows.sh app-debug.apk outdir
#
# Local only: no sshd and no VPS. The fixture is a .py file pushed to /sdcard/Download and opened through
# the SAF picker (the app has no VIEW intent filter), so every verdict comes from the app under test alone.
#
# Each verdict is a durable effect, never a toast and never a screenshot:
#   PY1 hover      the docstring text node appears in the uiautomator dump (the hover panel renders it)
#   PY2 definition the caret status line (Ln N) moves to the definition's line
#   PY3 references Shift+F12 lists them and Enter jumps the caret to a reference line; an empty list leaves
#                  the caret where it was, so this row goes red when references do not come back
#   PY4 rename     the SAVED file on /sdcard/Download, read BEFORE and AFTER: 'greet' occurs three times in
#                  the fixture (the def and both calls) and the saved file must be the before-file with exactly
#                  those three renamed - one half-rename, one extra edit or a mangled file all fail it
#   PY4C control   rename, then rename back: the file returns byte-identical to the original
#   PY5 outline    Alt+O lists the symbols and Enter jumps the caret to the first symbol's line
#   PY6 format     the SAVED file, before and after: the raw line is gone, the spaced line is there, the
#                  92-character call statement that was on one line has been wrapped (no saved line over 88
#                  chars, and the same tokens after removing whitespace), the file has more lines than before,
#                  and the code lines are untouched. The x = 1 + 2 pair alone only says a formatter ran; the
#                  long line is what separates "formatted" from "formatted right" - a reflow to the wrong
#                  width leaves the 92-char line behind and fails here while passing the x = 1 + 2 check.
#   PY6C control   a file that is already formatted must come back byte-identical
#   PY7 warm-up    a cold start's first language request answers: "lsp: ready" in logcat, then the hover text
#
# PY4C passes because of its SECOND condition, not its third. On a build that renames the definition and leaves the
# call sites - a half-rename - a naive round trip returns the file byte-identical: the first rename takes the
# definition, the second puts it back, and the call sites are untouched in both directions, so byte-identity alone
# would go green on that broken build. What catches it is that py4c_ok also requires the MIDDLE state to be a full
# rename (every 'greet' became 'welcome'). If anyone simplifies py4c_ok to a plain before/after comparison, PY4C goes
# green on such a build and the control stops watching without anyone noticing. This paragraph is here to stop that
# simplification, and the unit test drives the half-renamed fixture directly.
# No in-tree mutation produces a half-rename today, and that is measured rather than assumed: pylsp answers a rename
# with ONE TextEdit over the whole document (2026-12-07, python-lsp-server 1.15.0), so a patch that applied "one of
# three edits" was identity and could never fire. It was deleted; mutations/rename-noop.patch replaces it and reds
# PY4 and PY4C by making the rename produce nothing at all.
#
# PY4C and PY6C are controls and are written with res, not row: under LSP_OFF the file is left alone, which is
# what PY6C asserts, so inverting it there would be meaningless. PY4C does go red on that build, because it
# asserts the round trip happened at all.
#
# Which build turns each row red - no row in this script is left without one:
#   PY1 PY2 PY3 PY4 PY5 PY6 PY7   mutations/python-lsp-off.patch   the server never starts
#   PY4  PY4C                     mutations/rename-noop.patch      the rename produces nothing, so the saved file
#                                                                 is the original and the round trip never starts
#   PY6C                          mutations/format-reflow.patch   a file needing no formatting is rewritten anyway
# PY6's wrap conditions have no app-side mutation, and cannot have one: the width a formatter wraps at lives in
# the plugin pylsp loads (black, autopep8, yapf), not in this app, so no patch to app/ can make a correct formatter
# wrap at the wrong width. Its device red is mutations/python-lsp-off.patch (no formatter, file unchanged), and the
# wrong-width and lost-token cases are proven in python_lsp_selftest.sh against the shapes those formatters really
# produce. mutations/format-reflow.patch reds PY6C only: for the raw fixture the server returns real edits, so the
# branch it patches is never taken.
# PY6's wrap conditions assume the formatter pylsp loads wraps at or under 88 characters: black's default is 88,
# autopep8 and yapf default to 79, and the statement is 92. A formatter configured above 92 would leave the line
# whole and red this row - the selftest prints that case, so the assumption is visible rather than implied. A
# wrap that inserts a backslash continuation is accepted (the predicate drops a trailing backslash), a wrap that
# loses or reorders a token is not.
# The fixture line is 92 characters, deliberately over every default, because a line of exactly 88 is left alone by
# black and would prove nothing.
# PY6C's fixture deliberately does NOT carry the long line: an already-formatted file must come back
# byte-identical, and byte-identical is only formatter-agnostic for a file every formatter already agrees on.
# PY6C's red rests on one assumption that only a device can settle: pylsp returns no edits for a file that is
# already formatted, so the mutated branch is the one that runs. If it returned a no-op edit instead, the file
# would stay identical and PY6C would stay green on that build - which is why the selftest also feeds it the
# rewritten file directly, so the predicate itself is known to be able to return 0.
#
# Both PY4 and PY6 need the embedded Python language server alive: F2 is textDocument/rename and Alt+Shift+F is
# textDocument/formatting (MainActivity lspRename / lspFormat), and there is no in-process fallback for either.
#
# NOT covered here, and not claimed as covered: the F14 acceptance line "a dead server restarts". Killing the
# embedded pylsp and proving the client restarts it needs a way to kill the Chaquopy interpreter from outside
# the app, which the app does not expose; a row for it would have to add a hook to the app, so it stays
# unwritten and is counted as uncovered under F14 in ROADMAP.md.
#
# LSP_OFF=1 runs the same steps against a build with the Python language client disabled
# (tools/qa/mutations/python-lsp-off.patch). Every row must FAIL on that build; the PYCTL row passes only
# when they all do, so a row that cannot go red fails the control. The verdicts themselves are the py*_ok
# predicates below, and tools/qa/python_lsp_selftest.sh checks them against both evidence sets without an
# emulator (LSP on -> every row passes, LSP off -> every row fails).

# ---- row predicates: each row's verdict, pure so the self-test can run them on both evidence sets ----
py1_ok() { # caret-line  hover-panel-text
  { [ "$1" = 1 ] && printf '%s' "$2" | grep -qF 'Say hello to name.'; } && echo 1 || echo 0; }
py2_ok() { # caret-before  caret-after  want-before  def-line
  { [ "$1" = "$3" ] && [ "$2" = "$4" ]; } && echo 1 || echo 0; }
py2n_ok() { # want-A-line want-B-line def-line ready py2-landed-on-the-definition a-from a-to a-shows-message b-from b-to b-shows-message
  # the precondition is part of the verdict: on a dead server case B passes for the wrong reason and case A fails for
  # the wrong reason, so neither answer means anything without it
  local wa=$1 wb=$2 wd=$3; shift 3
  [ "$1" = yes ] || { echo 0; return; }
  [ "$2" = 1 ] || { echo 0; return; }
  # case A: a call site with a definition jumps to it, and the empty-result message must not be on screen
  { [ "$3" = "$wa" ] && [ "$4" = "$wd" ] && [ "$5" = no ]; } || { echo 0; return; }
  # case B: no definition, so the caret stays where it was and the message is shown
  { [ "$6" = "$wb" ] && [ "$7" = "$wb" ] && [ "$8" = yes ]; } && echo 1 || echo 0; }
py3_ok() { # caret-before  caret-after-Enter  want-before  def-line  other-call-line (a reference is one of the last two)
  { [ "$1" = "$3" ] && { [ "$2" = "$4" ] || [ "$2" = "$5" ]; }; } && echo 1 || echo 0; }
occ() { printf '%s' "$1" | grep -o "\b$2\b" | wc -l | tr -d ' '; }
# PY6's long line, defined here once: the fixture writes this variable, the verdict reads it, and the evidence
# prints it. 92 characters, past black's default 88 and past every pep8 default (79) - 88 exactly would be the
# line black leaves alone, which is why this is not the 88-character version of it.
PY6_LONG='result = compute(alpha, beta, gamma, delta, epsilon, zeta, eta, theta, iota, kappa, lam, mu)'
PY6_MAX=88
flatws()     { printf '%s' "$1" | sed -e 's/\\$//' | tr -d ' \t\n\r'; }
py6_maxlen() { printf '%s' "$1" | awk '{ if (length($0)>m) m=length($0) } END { print m+0 }'; }
py6_lines()  { printf '%s' "$1" | awk 'END { print NR }'; }
py6_stmt()   { case "$(flatws "$1")" in *"$(flatws "$PY6_LONG")"*) echo 1 ;; *) echo 0 ;; esac; }
py4_ok() { # before-file  after-file  prompt-shown
  [ "$3" = yes ] || { echo 0; return; }
  # there was something to rename, and it was not already renamed
  [ "$(occ "$1" greet)" = 3 ] && [ "$(occ "$1" welcome)" = 0 ] || { echo 0; return; }
  # all three are renamed and none is left
  [ "$(occ "$2" welcome)" = 3 ] && [ "$(occ "$2" greet)" = 0 ] || { echo 0; return; }
  # and the saved file is the before-file with exactly that identifier renamed, nothing else touched
  [ "$(printf '%s' "$2")" = "$(printf '%s' "$1" | sed 's/\bgreet\b/welcome/g')" ] && echo 1 || echo 0; }
py4c_ok() { # before-file  after-the-rename  after-renaming-back
  # (1) the middle state is not the original: a build where nothing renamed at all
  #     (mutations/python-lsp-off.patch) dies here, before the trip back is looked at
  [ "$(printf '%s' "$2")" != "$(printf '%s' "$1")" ] || { echo 0; return; }
  # (2) the middle state is a FULL rename: this is the condition that catches a half-rename, where the round trip
  #     returns the file byte-identical - the definition renamed and renamed back, the call sites untouched in both
  #     directions - so (1) and (3) both pass and only this one fails. mutations/rename-noop.patch reds at (1) first,
  #     which is why the fixture the unit test drives is still here: no in-tree mutation reaches this condition
  [ "$(printf '%s' "$2")" = "$(printf '%s' "$1" | sed 's/\bgreet\b/welcome/g')" ] || { echo 0; return; }
  # (3) and the trip back is exact: a rename that also edited something else leaves the file different
  [ "$(printf '%s' "$3")" = "$(printf '%s' "$1")" ] && echo 1 || echo 0; }

# THE SAVE'S OWN RECORD, not only the bytes it left behind. A row that reads the file back proves what the file
# holds; it does not prove a save happened. A refused save leaves the file exactly as it was, a Ctrl+S that never
# reached the save path leaves it too, and a save that wrote the text from before an edit lands the wrong bytes
# with nothing saying why. Run 47756000320's PY4C red was the first of those and its message could only say "the
# file is not byte-identical", which is true of all three.
# The app logs every save through LspOutcome.save (PureLogic.kt): `op=save result=begin` before the guard,
# `result=refused ... why=changed-on-disk` when the guard refuses, `result=ok ... wrote=<n> buffer=<len>/<hash>`
# after the write. The row reads that line out of the logcat it already captures.
# ABSENCE IS A FAILURE. A log that stops carrying the line must red the row, not silence it: a row cannot claim a
# save it cannot find. Only lines for this row's own document count, so a save of another file in the same window
# is not evidence. The recordedMtime/diskMtime fields are deliberately not read here - this matches the line as it
# exists, and extra fields appended to it ride along without changing the match.
save_ok() { # log-text  file-name -> "1 ok ..." | "0 refused ..." | "0 missing ..." | "0 incomplete ..."
  local log="$1" name="$2" hits last stage why
  hits=$(printf '%s\n' "$log" | grep -F 'op=save ' | grep -F " file=$name " || true)
  [ -n "$hits" ] || { echo "0 missing no op=save line for $name in this save's window - the Ctrl+S did not reach the save path, or the log no longer carries it"; return; }
  # a refusal anywhere in the window means this save did not happen, whatever a later press would have done
  if printf '%s\n' "$hits" | grep -qF ' result=refused '; then
    why=$(printf '%s\n' "$hits" | grep -F ' result=refused ' | sed -n 's/.* why=\([^ ]*\).*/\1/p' | head -1)
    echo "0 refused the save was refused${why:+ (why=$why)} - the file holds the text from before this save, and the bytes alone cannot say that"
    return
  fi
  last=$(printf '%s\n' "$hits" | tail -1)
  stage=$(printf '%s' "$last" | sed -n 's/.* result=\([a-z]*\) .*/\1/p')
  case "$stage" in
    ok) echo "1 ok $(printf '%s' "$last" | sed -n 's/.* result=ok //p')" ;;
    begin) echo "0 incomplete the save began and never finished - only the begin line is in the window, so the write never reported back" ;;
    *) echo "0 missing the last op=save line for $name has result='$stage', which is not a save outcome this row can read" ;;
  esac; }
# Both verdicts, not either. The byte comparison stays: a save that reports ok and writes nothing would pass the
# log check on its own, so this ANDs the two rather than replacing one with the other.
both() { { [ "$1" = 1 ] && [ "$2" = 1 ]; } && echo 1 || echo 0; }
# The line is written at the moment of the save, but logcat reaches the capture file asynchronously, so the row
# waits for it the way the other rows wait for a slow thread: bounded, and a line that never arrives is still a
# red. begin flushes before ok, so an `incomplete` verdict is waited out too - breaking on it would red a save
# that simply had not finished reporting yet.
save_wait() { # file-name  -> the save_ok verdict, polled until it settles or the bound runs out
  local name="$1" i=0 out=''
  while [ "$i" -lt 16 ]; do
    out=$(save_ok "$(logtail)" "$name")
    case "$out" in 0\ missing*|0\ incomplete*) sleep 0.5; i=$((i+1)) ;; *) break ;; esac
  done
  echo "$out"; }

py5_ok() { # caret-before  caret-after-Enter  want-before  the first symbol's line
  { [ "$1" = "$3" ] && [ "$2" = "$4" ]; } && echo 1 || echo 0; }
py6_ok() { # before-file  after-file
  # it started unformatted and ended formatted: the raw line gone, the spaced line there, one of each
  [ "$(printf '%s' "$1" | grep -c '^x=1+2$')" = 1 ] && [ "$(printf '%s' "$1" | grep -c '^x = 1 + 2$')" = 0 ] || { echo 0; return; }
  [ "$(printf '%s' "$2" | grep -c '^x=1+2$')" = 0 ] && [ "$(printf '%s' "$2" | grep -c '^x = 1 + 2$')" = 1 ] || { echo 0; return; }
  # the long line was there, on ONE line, before formatting - or the wrap conditions below prove nothing
  [ "$(printf '%s' "$1" | grep -cxF "$PY6_LONG")" = 1 ] || { echo 0; return; }
  # nothing in the saved file is over the limit: a reflow that wrapped to the wrong width leaves the 89-char line
  [ "$(py6_maxlen "$2")" -le "$PY6_MAX" ] || { echo 0; return; }
  # the statement survived the wrap: whitespace and a trailing backslash removed, the same tokens in the same order
  [ "$(py6_stmt "$2")" = 1 ] || { echo 0; return; }
  # and it really did wrap: more lines than the file had
  [ "$(py6_lines "$2")" -gt "$(py6_lines "$1")" ] || { echo 0; return; }
  # and it formatted the file rather than rewriting it: the code lines are still there verbatim
  printf '%s' "$2" | grep -qx 'def greet(name):' &&
    printf '%s' "$2" | grep -qx '    return "hi " + name' &&
    printf '%s' "$2" | grep -qx '    print(greet("world"))' && echo 1 || echo 0; }
py6c_ok() { # before-file  after-file  (both must be the already-formatted fixture, unchanged)
  [ "$(printf '%s' "$1" | grep -c '^x = 1 + 2$')" = 1 ] &&
    [ "$(printf '%s' "$2")" = "$(printf '%s' "$1")" ] && echo 1 || echo 0; }
py7_ok() { # hover-answered (0 = yes)  logcat-has-lsp-ready
  { [ "$1" = 0 ] && [ "$2" = yes ]; } && echo 1 || echo 0; }

# THE BUFFER HAS TO BE THE FILE THAT WAS PUSHED BEFORE A ROW MEASURES IT.
# openfix pushes a fixture and opens it, and the app can answer that open by focusing a tab it restored instead of
# reading the file: run 47745004117 had PY6C format PY6's 251-byte buffer while the 141-byte fixture sat on disk, and
# the row redded the product for it (logcat said `op=format result=empty` - the app was right, the buffer it was
# given was already formatted). So the subject is checked, not assumed: the editor's own text, as the accessibility
# dump carries it, against the bytes that were pushed.
# Population of the check itself: six dumps from that run, five carrying a freshly read file and one carrying the
# restored document, and the one that carried it is the row that measured the wrong file.
subject_of() { # dump.xml  fixture-file -> "1 <detail>" when the editor's buffer is that file, "0 <detail>" when not
  python3 - "$1" "$2" <<'PYX'
import html,re,sys
try:
    x=open(sys.argv[1],errors='ignore').read()
except OSError:
    print('0 buffer=none'); sys.exit(0)
m=re.search(r"text='([^']*)'[^>]*class=\"io\.github\.rosemoe\.sora\.widget\.CodeEditor\"",x) or \
  re.search(r"class=\"io\.github\.rosemoe\.sora\.widget\.CodeEditor\"[^>]*text='([^']*)'",x)
if not m:
    print('0 buffer=none'); sys.exit(0)
buf=html.unescape(m.group(1))
try:
    want=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
except OSError:
    print('0 fixture=none'); sys.exit(0)
if buf==want:
    print('1 buffer=fixture bytes=%d'%len(buf)); sys.exit(0)
# The editor may not carry the file's final newline: a difference that is only trailing newlines is not a different
# document, and calling it one would turn every row on a correct build into NO-SIGNAL.
if buf.rstrip('\n')==want.rstrip('\n'):
    print('1 buffer=fixture bytes=%d (trailing newlines differ)'%len(buf)); sys.exit(0)
print('0 buffer=other bytes=%d fixture=%d'%(len(buf),len(want))); sys.exit(0)
PYX
}
# A row that cannot see its subject has measured nothing, and NO-SIGNAL is the verdict for that - the same reading
# GATE 22 takes of a leg whose instrument was missing, applied one level down. It is written in the status cell so
# control_assert.py counts it, and with 'NO-SIGNAL: ' in the evidence cell so this script's own exit-2 gate sees it.
nosig() { # id feature why
  echo "| $1 | $2 | NO-SIGNAL | NO-SIGNAL: $3 |" >> "$OUT/results.md"; echo "$1 NO-SIGNAL $3"; row_window_close
}

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  [ "${SUBJECT:-1}" = 0 ] && { nosig "$1" "$2" "$SUBJECT_WHY"; return; }
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif ADB get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES. This script's evidence cell is read by the same person for the same
  # reason, and a cell naming an artifact the run never wrote is a promise about a file nothing opened. Where this
  # instrument's cells cite nothing the guard is inert; where they do, it is the whole of the rule.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
ROWN=0; ROWPASS=0
# A row whose precondition fails has not tested anything: the caret is not on an identifier, the palette
# never opened, the file never loaded. That is not PASS, and it is not FAIL either - a FAIL says the
# behaviour is broken, and a reader who sees FAIL looks for a product bug. It is not SKIP either, which
# means the row did not apply to this build. PRECONDITION says the row ran, its setup did not hold, and
# the row therefore says nothing about the feature.
precond() { # id feature why
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "${3:+$3; }picker $(picker_cell)"
  echo "| $1 | $2 | PRECONDITION | $3 |" >> "$OUT/results.md"; echo "$1 PRECONDITION $3"; row_window_close; }

row() { # id feature ok evidence
  ROWN=$((ROWN+1)); [ "${SUBJECT:-1}" = 1 ] && [ "$3" = 1 ] && ROWPASS=$((ROWPASS+1))
  # No inversion under LSP_OFF. The rows used to flip their own verdicts on the control build, which made a
  # mutation leg whose results.md was all PASS: the workflow's own red assertion could not see the mutation at
  # all, and a green leg and a mutation leg looked identical in the artifact. The rows now go red on their own
  # merits and PYCTL below asserts that every one of them did.
  res "$1" "$2" "$3" "$4"
}

# THE WINDOW LIB IS SOURCED ABOVE THE EARLY RETURN. The predicates above call row_window_close and the source
# line used to sit below this return, so predicate-only mode - the mode python_lsp_selftest.sh uses - wrote each
# row and then died on "row_window_close: command not found", twice per run, while the label still reported PASS
# because the ledger rows were correct. A lib that only defines a function needs nothing from the run, so it
# belongs where every mode that calls it can see it.
# THE WINDOW LIB IS SOURCED ABOVE THE EARLY RETURN. The predicates above call row_window_close and the source line
# used to sit below this return, so predicate-only mode - the mode python_lsp_selftest.sh uses - wrote each row and then
# died on "row_window_close: command not found", twice per run, while the label still reported PASS because the ledger
# rows were correct. A lib that only defines a function needs nothing from the run, so it belongs where every mode that
# calls it can see it.
# THE FIXTURE AND ITS READER ARE ABOVE THE EARLY RETURN FOR THE SAME REASON THE WINDOW LIB IS. The self-test's whole
# job is to prove the row predicates against the file the rows will really read, and it cannot do that if the fixture
# and fixpos are defined below a return it never gets past. Neither writes anything until it is called, and neither
# touches the device.
FIX=/tmp/pylsp_fixture.py
fixture() { # [$1 = fmt] writes the fixture; "fmt" is the same file with its one raw line already formatted
  if [ "${1:-raw}" = fmt ]; then cat > "$FIX" <<'PYF'
def greet(name):
    """Say hello to name."""
    return "hi " + name


def main():
    print(greet("world"))
    greet("again")


x = 1 + 2
PYF
  else cat > "$FIX" <<'PYF'
def greet(name):
    """Say hello to name."""
    return "hi " + name


def main():
    print(greet("world"))
    greet("again")


x=1+2
PYF
  # the raw fixture also carries PY6's long line, which any formatter pylsp loads has to wrap
  printf '%s\n' "$PY6_LONG" >> "$FIX"
  fi
}
fixpos() { # pattern -> "line col" of the first occurrence in the fixture on disk, col 1-based
  awk -v pat="$1" '{ i=index($0,pat); if (i) { print NR, i; exit } }' "$FIX"; }
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
if [ "${LSP_PREDICATES_ONLY:-0}" = 1 ]; then return 0 2>/dev/null || exit 0; fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK this leg was invoked with, refusing a flag there
APK=$(apk_arg "$@") || exit 2; OUT=${2:-lsp-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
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
CTRL=113; SHIFT=59; ALT=57
. "$(cd "$(dirname "$0")" && pwd)/lib/keycodes.inc.sh"   # keycode_checked(): the one keycode map, not a private copy of it
F2=132; F12=142
# THROUGH keycode_checked(), AND THE PRIVATE MAP IS GONE. This file carried its own 40-entry copy of the keycode map at
# line 346. A copy cannot be compared against any other file's call sites, so it drifts in silence - term_band_rows.sh's
# copy answers F9 with 138 where the library computes 139, and that file presses F8 - and an unquoted ${K[$1]} on a name
# the copy lacked pressed Ctrl alone and exited 0. The library answers every name these four use.
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep 1; }
altk()  { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $ALT "$k"; sleep 1; }
ashift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $ALT $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
right() { $ADB shell input keyevent 22; sleep 0.4; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
tap_text() { # id  text-regex  -> echoes "x y" of the first node whose text or content-desc matches
  dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/safpick.inc.sh"   # the picker scroll: the list's own bounds and movement, not a coordinate and a count
. "$(dirname "$0")/lib/editor_point.inc.sh"   # the editor tap point, read from the dump instead of 400 600
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
SAF_WHY=
alive() { $ADB shell pidof $PKG >/dev/null; }

goto()  { ctrl g; txt "$1"; key enter; sleep 1; }
# WHERE THE CARET HAS TO BE IS READ OFF THE FIXTURE, NOT COPIED FROM ITS LAYOUT. 405f5288 removed one blank line from
# both heredocs while its subject was crashed()'s window, so Ln 8 became a blank line and PY2, PY2N and PY3 went on
# asking for Ln 8 Col 5: every run after it reported PRECONDITION and none of them measured the product, while PY5 asked
# for Ln 11 and would have written a FAIL that looked like the app's. A literal line number is a second copy of the
# fixture and the two copies drift; the fixture is written by this script, so the line and the column are read off it.
# fixpos itself is above the early return with the fixture, because the self-test models this fixture and has to be
# able to read the same file the row will.
caret_at() { # line col -> the caret on that character; 1 when either is empty, so the row can say PRECONDITION
  [ -n "${1:-}" ] && [ -n "${2:-}" ] || return 1
  goto "$1"; local i; for i in $(seq 2 "$2"); do right; done; sleep 1; return 0; }
# THE FOCUS TAP AFTER THE OPEN IS DERIVED, NOT 400 600: the middle of the app's own CodeEditor node, so a device
# with another geometry taps the editor rather than the tab strip. A dump with no editor node taps nothing and says why.
tapup() { tap_editor tup || echo "  $EDITOR_TAP_WHY" >&2; sleep 2; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logtail(){ tail -n +${LOGMARK:-1} "$OUT/logcat-full.txt"; }
polltext() { # id tries needle -> the dump shows needle (each dump is ~1.5s)
  local i; for i in $(seq 1 ${2:-15}); do texts "$1" | grep -qF -- "$3" && return 0; sleep 1; done; return 1; }
palwait() { # id : the palette is open in LIST mode (its "> " header prefix is the only text it renders)
  local i; for i in $(seq 1 15); do texts "$1" | grep -qE '^> ?$' && return 0; sleep 1; done; return 1; }
catfile() { $ADB exec-out cat /sdcard/Download/pylsp.py 2>/dev/null; }
# The tab's title exactly as the dump prints it, the "● " dirty marker included: a restored tab is marked, and that
# marker is the cheapest signal that the buffer is not the file on disk. Stripping it is how a harness red got read as
# a product finding twice.
tabtitle() { dump subjtab >/dev/null; grep -oE 'text="(● )?pylsp\.py"' "$OUT/subjtab.xml" | head -1 | sed 's/text="//;s/"$//'; }

# The fixture is rewritten and re-pushed before every row: rename and format change the saved file.
openfix() { # [$1 = fmt]  (the fixture variant, passed through)
  fixture "${1:-raw}"; fixture_push "$FIX" pylsp.py
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/pylsp.py >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui
  # THE TAB IS CLOSED BEFORE THE RESTART, and this is the general fix for a defect that was invisible while every
  # row pushed the same bytes. The app restores its tabs across a force-stop, and opening a path it already has
  # focuses the existing tab instead of re-reading the file - so a fixture pushed under a path the tab already
  # holds never reaches the buffer, and the row reads and saves the previous document. Run 47737975218: PY4C
  # compared PY4's renamed buffer (235 bytes) against the 229-byte original it had just pushed, and PY6C wrote
  # 250 bytes over a 140-byte file. Every other row passed because the buffer happened to match the file it had
  # just written, which is two things agreeing rather than anything being checked.
  ctrl w; sleep 2
  fresh
  # THE CLOSE IS ASSERTED, NOT ASSUMED. Run 47745004117's logcat: the app was killed at 04:02:22.441, restarted at
  # 04:02:23.567 and logged `restore branch=hot-only` at 04:02:24.973 - a tab came back after the ctrl w and the
  # force-stop, so the reopen focused the restored tab instead of reading the 141-byte fixture, and PY6C formatted
  # PY6's buffer. An openfix that assumes its close worked is the same defect as a mutation that assumes its patch
  # changed something: the assumption is what the run is supposed to test.
  local t=0 tt
  while [ $t -lt 2 ]; do tt=$(tabtitle); [ -z "$tt" ] && break; ctrl w; sleep 2; t=$((t+1)); done
  RESTORED_TAB=$(tabtitle)
  ctrl o; sleep 4
  local ok=0
# THE SCROLL IS THE LIST'S OWN BOUNDS AND THE LIST'S OWN MOVEMENT, NOT A COORDINATE AND A COUNT.
# `input swipe 400 1300 400 500` up to five times is a point in a 1080x2400 screen and an assumed depth: on a shorter
# screen the list was still showing rows when the loop gave up, and on any other width the swipe started outside the
# list. lib/safpick.inc.sh swipes a distance across the list's own bounds, stops when the row appears or when two
# successive dumps carry the same labels (a list that ended), and keeps the two failures apart: a list that ENDED is a
# NO-SIGNAL naming the rows it last showed, a list still moving when the bound ran out says it was still moving.
# The fallback below is KEPT, and it is why this was not converted blind: the picker can open on Recents or on another
# root, and scrolling that listing to its end never shows a Download file. The taps go back to Downloads and the same
# bounded scroll runs again from the top of that listing.
  SAF_WHY=
  if picker_scroll_to 'pylsp.py'; then ok=1; else
    SAF_WHY="$PICKER_WHY"
    tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Download$'; sleep 2
    if picker_scroll_to 'pylsp.py'; then ok=1; SAF_WHY=; else SAF_WHY="$SAF_WHY; after switching to Downloads: $PICKER_WHY"; fi
  fi
  [ -n "$SAF_WHY" ] && echo "  SAF-PICKER NO-SIGNAL: $SAF_WHY" >&2
  sleep 4; tapup
  # AND THE SUBJECT IS ASSERTED: the buffer the row is about to measure must be the file that was just pushed.
  SUBJECT=1; SUBJECT_WHY=
  if [ -n "$RESTORED_TAB" ]; then
    SUBJECT=0; SUBJECT_WHY="a tab survived the close ('$RESTORED_TAB'), so the reopen focused it instead of reading the fixture"
  else
    local sres; sres=$(dump subj >/dev/null; subject_of "$OUT/subj.xml" "$FIX")
    case $sres in 1*) : ;; *) SUBJECT=0; SUBJECT_WHY="the buffer is not the fixture that was pushed (${sres#0 })" ;; esac
  fi
  return $((1-ok))
}

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15; for i in 1 2 3; do tapt anr0 '^Wait$|^OK$' || break; done

# ===== PY0: precondition. The fixture is on the device and opens as a Python tab with a live caret. =====
openfix; P0=$?
TAB=$(texts py0 >/dev/null; grep -oE 'text="(● )?pylsp\.py"' "$OUT/py0.xml" | head -1 | sed 's/text="//;s/"$//;s/^● //')
L0=$(stlnr py0)
res PY0 "fixture opens through the SAF picker as a Python tab (tab '$TAB', status 'Ln $L0, Col')" \
  $([ "$P0" = 0 ] && [ -n "$TAB" ] && [ -n "$L0" ] && echo 1 || echo 0) "py0.xml; picker: $([ "$P0" = 0 ] && echo file tapped || echo file not found)"

# ===== PY1: Alt+H hover shows the docstring at the cursor. =====
openfix; goto 1; right; right; right; right; sleep 1
C1=$(stlnr py1a)
altk h
polltext py1b 20 'Say hello to name.'; HOK=$?; shot py1b
HT=$(texts py1b | grep -F 'Say hello to name.' | head -1 | cut -c1-60)
row PY1 "Alt+H hover on 'greet' shows its docstring (caret Ln $C1, hover panel: '${HT:-none}')" \
  "$(py1_ok "$C1" "$(texts py1b | tr '\n' ' ')")" "py1a.xml py1b.xml py1b.png"

# ===== PY2: F12 on a call site jumps to the definition. =====
# goto puts the caret at Col 1, before the indentation - F12 there asks the server for the definition of nothing, and
# the first run of this row (run 47709461171) failed for exactly that reason while hover and rename, which move the
# caret onto the identifier first, both passed. So the caret goes on the 'g' of greet, and the line and column are read
# off the fixture (see fixpos above) rather than written down here: the row is only as good as the line it sits on, and
# a written-down line is a copy of the fixture that goes stale without anything reding.
openfix
read -r GL GC <<<"$(fixpos 'greet("again")')"; read -r DL _ <<<"$(fixpos 'def greet(')"
if [ -n "$GL" ] && [ -n "$GC" ] && [ -n "$DL" ]; then
  caret_at "$GL" "$GC"
  D0=$(stlnr py2a); C0=$(status py2a | sed -E 's/.*Col ([0-9]+).*/\1/')
  if [ "$D0" = "$GL" ] && [ "$C0" = "$GC" ]; then
    $ADB shell input keyevent $F12; sleep 5
    D1=$(stlnr py2b)
    row PY2 "F12 on the call at Ln $D0 jumps to the definition (status 'Ln $D1', expect Ln $DL)" \
      "$(py2_ok "$D0" "$D1" "$GL" "$DL")" "py2a.xml py2b.xml"
  else
    precond PY2 "F12 on the call at Ln $GL jumps to the definition" "caret is at Ln '$D0' Col '$C0', need Ln $GL Col $GC (the 'g' of greet): the row never reached the behaviour it tests"
  fi
else
  precond PY2 "F12 on the call jumps to the definition" "the fixture carries no 'greet(\"again\")' line or no 'def greet(' line, so the caret has nowhere to go: the row never reached the behaviour it tests"
fi

# ===== PY2N: F12's empty result, both halves. "No definition found" must appear when there is no definition and must
# not appear when there is, and the second half is the negative control: a build that always shows the message passes
# case B and fails case A, so neither half can carry the row alone.
#
# The empty-result token is `hi` inside the string on line 3, not `x` on the x=1+2 line. F12 on `hi` returns empty
# because jedi 0.19.2 - the version the app pins - returns no definitions for tokens inside string literals; checked
# against that version. The assignment target `x` on line 11 is NOT a valid empty case: it resolves to itself at the
# same position, so a correct build would never show the message and the row would be red on a working product.
#
# Three things that make this row mean something. The message clears on the next ACTION_DOWN, so both dumps are taken
# before pressing anything else - a dump after another keystroke finds the message gone and the row asserts nothing.
# The "lsp: ready" line is checked against the whole logcat rather than the tail since the mark, because the server
# came up for PY1 and PY2 and a tail check would red a healthy run. And this row protects nothing between dispatches:
# python_lsp_rows.sh is reachable through the control-builds matrix but it does not run on push, so a row that only
# executes when someone dispatches a control build by hand is a demonstration, not protection.
markl
# The caret has to be ON the identifier, for the reason PY2 records above: goto puts it at Col 1, before the
# indentation, and F12 there asks the server for the definition of nothing. Run 47737975218 is what that looks
# like - the row recorded the editor correctly staying on the call and saying 'No definition found', then marked it
# FAIL for not jumping to the definition, which is the opposite of what its own name says. Both positions are read
# off the fixture, so the row says PRECONDITION when it cannot get there instead of reporting a product bug.
openfix
read -r ALN ACOL <<<"$(fixpos 'greet("again")')"; read -r BLN BCOL <<<"$(fixpos 'hi ')"
read -r DL _ <<<"$(fixpos 'def greet(')"
if [ -n "$ALN" ] && [ -n "$ACOL" ] && [ -n "$BLN" ] && [ -n "$BCOL" ] && [ -n "$DL" ]; then
  caret_at "$ALN" "$ACOL"
  A0=$(stlnr py2na); AC0=$(status py2na | sed -E 's/.*Col ([0-9]+).*/\1/')
  if [ "$A0" = "$ALN" ] && [ "$AC0" = "$ACOL" ]; then
    $ADB shell input keyevent $F12; sleep 5
    A1=$(stlnr py2nb); AMSG=$(texts py2nb | grep -qF 'No definition found' && echo yes || echo no)
    caret_at "$BLN" "$BCOL"
    B0=$(stlnr py2nc); $ADB shell input keyevent $F12; sleep 5
    B1=$(stlnr py2nd); BMSG=$(texts py2nd | grep -qF 'No definition found' && echo yes || echo no)
    READY2=$(grep -q 'lsp: ready' "$OUT/logcat-full.txt" && echo yes || echo no)
    PY2DEF=$([ "${D1:-}" = "$DL" ] && echo 1 || echo 0)
    row PY2N "F12 on the call at Ln $A0 jumps to Ln $A1 and shows 'No definition found': $AMSG (expect Ln $DL, no); F12 on 'hi' inside the string on Ln $B0 stays at Ln $B1 and shows it: $BMSG (expect no move, yes); server ready: $READY2; PY2's own jump landed on the definition: $PY2DEF" \
      "$(py2n_ok "$ALN" "$BLN" "$DL" "$READY2" "$PY2DEF" "$A0" "$A1" "$AMSG" "$B0" "$B1" "$BMSG")" "py2na.xml py2nb.xml py2nc.xml py2nd.xml"
  else
    precond PY2N "F12 on the call at Ln $ALN jumps to the definition and F12 inside the string on Ln $BLN does not" \
      "caret is at Ln '$A0' Col '$AC0', need Ln $ALN Col $ACOL (the 'g' of greet): the row never reached the behaviour it tests"
  fi
else
  precond PY2N "F12 on the call jumps to the definition and F12 inside the string does not" \
    "the fixture carries no 'greet(\"again\")' line, no 'def greet(' line or no 'hi ' line, so the caret has nowhere to go: the row never reached the behaviour it tests"
fi

# ===== PY3: Shift+F12 lists the references and Enter jumps to one. =====
# Same precondition as PY2, and it is the reason this row reported "palette did not open" on run
# 47709461171: with the caret at Col 1 the references of a builtin are an empty list, so there was no
# palette to open and Enter inserted a newline instead. The row now positions the caret and says
# PRECONDITION when it cannot, rather than reporting references as broken.
openfix
read -r RL RC <<<"$(fixpos 'greet("again")')"; read -r DL _ <<<"$(fixpos 'def greet(')"
read -r PL _ <<<"$(fixpos 'print(greet(')"
if [ -n "$RL" ] && [ -n "$RC" ] && [ -n "$DL" ] && [ -n "$PL" ]; then
  caret_at "$RL" "$RC"
  R0=$(stlnr py3a); RC0=$(status py3a | sed -E 's/.*Col ([0-9]+).*/\1/')
  if [ "$R0" = "$RL" ] && [ "$RC0" = "$RC" ]; then
    $ADB shell input keycombination $SHIFT $F12; sleep 6
    palwait py3b; PAL=$?; shot py3b
    key enter; sleep 3
    R1=$(stlnr py3c)
    row PY3 "Shift+F12 lists the references of 'greet' (palette open: $([ "$PAL" = 0 ] && echo yes || echo no)) and Enter jumps the caret from Ln $R0 to Ln $R1 (expect a reference line, $DL the definition or $PL the other call)" \
      "$(py3_ok "$R0" "$R1" "$RL" "$DL" "$PL")" "py3a.xml py3b.xml py3c.xml"
  else
    precond PY3 "Shift+F12 lists the references of 'greet' and Enter jumps to one" "caret is at Ln '$R0' Col '$RC0', need Ln $RL Col $RC (the 'g' of greet): the row never reached the behaviour it tests"
  fi
else
  precond PY3 "Shift+F12 lists the references of 'greet' and Enter jumps to one" "the fixture carries no 'greet(\"again\")' line, no 'def greet(' line or no 'print(greet(' line, so the caret has nowhere to go: the row never reached the behaviour it tests"
fi

# ===== PY4: F2 renames a local symbol. The verdict is the SAVED FILE, read before and after. =====
openfix; goto 1; right; right; right; right; sleep 1
B4=$(catfile); printf '%s\n' "$B4" > "$OUT/py4-before.py"
$ADB shell input keyevent $F2; sleep 3
texts py4a | grep -q 'Rename to' && PROMPT=yes || PROMPT=no
txt welcome; key enter; sleep 6
markl; ctrl s; sleep 4; SV4=$(save_wait pylsp.py)
F4=$(catfile); printf '%s\n' "$F4" > "$OUT/py4-saved.py"
row PY4 "F2 renames 'greet' to 'welcome' (prompt: $PROMPT) and Ctrl+S saves it: the before-file had 'greet' x$(occ "$B4" greet), the saved file has 'greet' x$(occ "$F4" greet) and 'welcome' x$(occ "$F4" welcome) (expect 0 and 3), and it is the before-file with nothing else changed; save: ${SV4#* }" \
  "$(both "$(py4_ok "$B4" "$F4" "$PROMPT")" "${SV4%% *}")" "py4a.xml py4-before.py py4-saved.py"

# ===== PY4C: the control. Rename, then rename back, and the file returns byte-identical. =====
openfix; goto 1; right; right; right; right; sleep 1
B4C=$(catfile)
$ADB shell input keyevent $F2; sleep 3; txt welcome; key enter; sleep 6; markl; ctrl s; sleep 4; SV4C1=$(save_wait pylsp.py)
I4C=$(catfile); printf '%s\n' "$I4C" > "$OUT/py4c-mid.py"
goto 1; right; right; right; right; sleep 1
$ADB shell input keyevent $F2; sleep 3; txt greet; key enter; sleep 6; markl; ctrl s; sleep 4; SV4C2=$(save_wait pylsp.py)
F4C=$(catfile); printf '%s\n' "$F4C" > "$OUT/py4c-saved.py"
res PY4C "the control: rename 'greet' to 'welcome' so the saved file is the original with all three occurrences renamed and is not the original, then rename back to 'greet' so it is byte-identical to the original ($(printf '%s' "$F4C" | wc -c | tr -d ' ') bytes, original $(printf '%s' "$B4C" | wc -c | tr -d ' ')); save 1: ${SV4C1#* }; save 2: ${SV4C2#* }" \
  "$(both "$(py4c_ok "$B4C" "$I4C" "$F4C")" "$(both "${SV4C1%% *}" "${SV4C2%% *}")")" "py4c-mid.py py4c-saved.py"

# ===== PY5: Alt+O lists the Python symbols and Enter jumps to the first one. =====
openfix; read -r XL _ <<<"$(fixpos 'x=1+2')"
if [ -n "$XL" ]; then
  goto "$XL"; sleep 1
  O0=$(stlnr py5a)
  altk o; sleep 2
  palwait py5b; PAL5=$?; shot py5b
  key enter; sleep 3
  O1=$(stlnr py5c)
  row PY5 "Alt+O lists the pylsp document symbols (palette open: $([ "$PAL5" = 0 ] && echo yes || echo no)) and Enter jumps the caret from Ln $O0 to Ln $O1 (expect Ln 1, the first symbol)" \
    "$(py5_ok "$O0" "$O1" "$XL" 1)" "py5a.xml py5b.xml py5c.xml"
else
  precond PY5 "Alt+O lists the symbols and Enter jumps to the first one" "the fixture carries no 'x=1+2' line for the caret to sit on: the row never reached the behaviour it tests"
fi

# ===== PY6: Alt+Shift+F formats. The verdict is the SAVED FILE, read before and after. =====
# The caret sits on the raw line for the same reason PY5's does, and it is read off the fixture: nothing here asserts
# the line, so a stale literal would only put the caret somewhere harmless - but it would still be a copy of the fixture.
openfix; read -r XL6 _ <<<"$(fixpos 'x=1+2')"; goto "${XL6:-1}"; sleep 1
B6=$(catfile); printf '%s\n' "$B6" > "$OUT/py6-before.py"
ashift f; sleep 6
markl; ctrl s; sleep 4; SV6=$(save_wait pylsp.py)
F6=$(catfile); printf '%s\n' "$F6" > "$OUT/py6-saved.py"
row PY6 "Alt+Shift+F + Ctrl+S: the raw line 'x=1+2' goes x$(printf '%s' "$B6" | grep -c '^x=1+2$') -> x$(printf '%s' "$F6" | grep -c '^x=1+2$'), 'x = 1 + 2' appears x$(printf '%s' "$F6" | grep -c '^x = 1 + 2$'), the ${#PY6_LONG}-char call statement was on one line x$(printf '%s' "$B6" | grep -cxF "$PY6_LONG") before and the saved file's longest line is $(py6_maxlen "$F6") chars (limit $PY6_MAX), the file went $(py6_lines "$B6") -> $(py6_lines "$F6") lines, the statement is intact after removing whitespace ($(py6_stmt "$F6")), and the code lines are untouched" \
  "$(both "$(py6_ok "$B6" "$F6")" "${SV6%% *}")" "py6-before.py py6-saved.py; save: ${SV6#* }"

# ===== PY6C: the control. A file that is already formatted must come back byte-identical. =====
# openfix closes the tab before it restarts AND asserts the close took, then asserts the buffer is the fixture it
# pushed, so a row that is not on its own document writes NO-SIGNAL instead of redding the product. Run 47737975218
# is what this row looked like before the close existed (250 bytes saved from a 140-byte before); run 47745004117 is
# what it looked like with the close assumed - 251 bytes saved from a 141-byte before, and PY6C FAIL on a build
# whose format path had done the right thing and said `op=format result=empty`.
openfix fmt; read -r XL6C _ <<<"$(fixpos 'x = 1 + 2')"; goto "${XL6C:-1}"; sleep 1
# The tab the row is about to read, printed so a close that did not take is visible in one dispatch instead of
# two: if the buffer is still PY6's document, this reads the tab the app kept rather than the one it opened.
T6C=$(texts py6c0 >/dev/null; grep -oE 'text="(● )?pylsp\.py"' "$OUT/py6c0.xml" | head -1 | sed 's/text="//;s/"$//')
B6C=$(catfile); printf '%s\n' "$B6C" > "$OUT/py6c-before.py"
ashift f; sleep 6
markl; ctrl s; sleep 4; SV6C=$(save_wait pylsp.py)
F6C=$(catfile); printf '%s\n' "$F6C" > "$OUT/py6c-after.py"
res PY6C "the control: an already-formatted file, Alt+Shift+F + Ctrl+S leaves it byte-identical ($(printf '%s' "$F6C" | wc -c | tr -d ' ') bytes, before $(printf '%s' "$B6C" | wc -c | tr -d ' ')); save: ${SV6C#* }" \
  "$(both "$(py6c_ok "$B6C" "$F6C")" "${SV6C%% *}")" "py6c-before.py py6c-after.py; tab: ${T6C:-none}"

# ===== PY7: the first language request after a cold start answers (server warm-up). =====
markl; openfix; goto 1; right; right; right; right; sleep 1
altk h
polltext py7b 25 'Say hello to name.'; WOK=$?
LT=$(logtail | grep -E 'lsp: (starting pylsp|ready)' | sed -E 's/.*(lsp: [a-z ]+).*/\1/' | tr '\n' ' ')
logtail | grep -q 'lsp: ready' && READY=yes || READY=no
row PY7 "cold start, then the first request is the hover: it answers (docstring shown: $([ "$WOK" = 0 ] && echo yes || echo no)) and the server logged: ${LT:-nothing}" \
  "$(py7_ok "$WOK" "$READY")" "py7b.xml; KeyPort lsp log lines: ${LT:-none}"

# ===== PY-ORGANIZE-IMPORTS / PY-INSERT-DOCSTRING / PY-RUN-NEAREST-TEST / PY-FORMAT-ON-SAVE =====
# Rows for the four Python features that landed on 2026-12-26 (main 584e5f39f, report 2026-12-26-584e5f3.md):
# the gate review found the new features had product code and JVM tests only, with no project row and no
# feature-inventory entry. Each row asserts the app's own log id or the saved file, never a toast.
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
palrun(){ # id  command  -> 0 when the palette opened and the command was submitted
  cshift p; sleep 2
  if palwait "$1"; then txt "$2"; sleep 1; key enter; sleep 2; return 0; fi
  key escape; return 1
}
openfile(){ # host-file  name-on-device  -> opens it from the Document picker as a fresh tab
  fixture_push "$1" "$2"
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///sdcard/Download/$2" >/dev/null 2>&1; sleep 2
  ctrl w; sleep 2; fresh
  ctrl o; sleep 4
  if ! picker_scroll_to "$2"; then
    tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Download$'; sleep 2
    picker_scroll_to "$2" || { echo "  picker NO-SIGNAL: $PICKER_WHY" >&2; return 1; }
  fi
  sleep 4; tapup; return 0
}

# PY-ORGANIZE-IMPORTS: the command sorts and de-dupes the import block; the proof is the saved file and the log id.
printf 'import sys\nimport os\nimport os\n\nprint(os.name, sys.version)\n' > "$OUT/imports.py"
if openfile "$OUT/imports.py" imports.py; then
  markl
  if palrun pyimp 'Python: Organize Imports'; then
    sleep 2; ctrl s; sleep 4
    FI=$($ADB exec-out cat /sdcard/Download/imports.py 2>/dev/null | tr -d '\r')
    printf '%s\n' "$FI" > "$OUT/imports-saved.py"
    ORG_LOG=$(logtail | grep -c 'imports.organize changed=true')
    ORG_OS=$(printf '%s\n' "$FI" | grep -c '^import os$')
    ORG_TOP=$(printf '%s\n' "$FI" | sed -n '1p;2p' | tr '\n' '|')
    row PY-ORGANIZE-IMPORTS "Organize Imports sorts and de-dupes the import block: imports.organize changed=true logged ($ORG_LOG), the saved file starts 'import os' then 'import sys' ('$ORG_TOP'), and carries one 'import os' ($ORG_OS)" \
      $([ "$ORG_LOG" -ge 1 ] && [ "$ORG_TOP" = 'import os|import sys|' ] && [ "$ORG_OS" = 1 ] && echo 1 || echo 0) "imports-saved.py"
  else
    nosig PY-ORGANIZE-IMPORTS "Organize Imports sorts and de-dupes the import block" "the palette did not open or the command row was not found, so nothing was typed"
  fi
else
  nosig PY-ORGANIZE-IMPORTS "Organize Imports sorts and de-dupes the import block" "the fixture did not open through the Document picker: $PICKER_WHY"
fi

# PY-INSERT-DOCSTRING: the caret on a def, the palette command, the saved file carries the skeleton.
openfix
read -r DGL _ <<<"$(fixpos 'def greet(')"
if [ -n "$DGL" ]; then
  goto "$DGL"; sleep 1; markl
  if palrun pydoc 'Python: Insert Docstring'; then
    sleep 2; ctrl s; sleep 4
    FD=$(catfile); printf '%s\n' "$FD" > "$OUT/docstring-saved.py"
    DOC_LOG=$(logtail | grep -c 'docstring.insert line=')
    DOC_TRI=$(printf '%s\n' "$FD" | grep -c '"""')
    row PY-INSERT-DOCSTRING "Insert Docstring writes the skeleton for the function under the caret: docstring.insert logged ($DOC_LOG) and the saved file carries a triple-quote docstring ($DOC_TRI)" \
      $([ "$DOC_LOG" -ge 1 ] && [ "$DOC_TRI" -ge 1 ] && echo 1 || echo 0) "docstring-saved.py"
  else
    nosig PY-INSERT-DOCSTRING "Insert Docstring writes the skeleton for the function under the caret" "the palette did not open or the command row was not found"
  fi
else
  nosig PY-INSERT-DOCSTRING "Insert Docstring writes the skeleton for the function under the caret" "the fixture carries no 'def greet(' line for the caret to sit on"
fi

# PY-RUN-NEAREST-TEST: a test function in the file, the palette command, the app names its pytest node id.
printf 'def test_add():\n    assert 1 + 1 == 2\n' > "$OUT/test_nearest.py"
if openfile "$OUT/test_nearest.py" test_nearest.py; then
  goto 1; sleep 1; markl
  if palrun pyt 'Python: Run Nearest Test'; then
    sleep 3
    RUNLINE=$(logtail | grep -o "test.run node='[^']*'" | tail -1)
    row PY-RUN-NEAREST-TEST "Run Nearest Test asks pytest for the enclosing test's node id: the app logged $RUNLINE" \
      $([ -n "$RUNLINE" ] && printf '%s' "$RUNLINE" | grep -q "test_add" && echo 1 || echo 0) "logcat-full.txt (test.run node= line)"
  else
    nosig PY-RUN-NEAREST-TEST "Run Nearest Test asks pytest for the enclosing test's node id" "the palette did not open or the command row was not found"
  fi
else
  nosig PY-RUN-NEAREST-TEST "Run Nearest Test asks pytest for the enclosing test's node id" "the fixture did not open through the Document picker: $PICKER_WHY"
fi

# PY-FORMAT-ON-SAVE: toggle the setting on, Ctrl+S on the raw fixture: formatter runs and the save lands.
openfix
read -r XLF _ <<<"$(fixpos 'x=1+2')"; goto "${XLF:-1}"; sleep 1
markl
if palrun pyfos 'File: Toggle Format on Save (Python)'; then
  sleep 1; FON=$(logtail | grep -o 'format.onSave enabled=[a-z]*' | tail -1)
  markl; ctrl s; sleep 6
  FF=$(catfile); printf '%s\n' "$FF" > "$OUT/fos-saved.py"
  FMTED=$(printf '%s' "$FF" | grep -c '^x = 1 + 2$')
  FLOG=$(logtail | grep -c 'op=format')
  res PY-FORMAT-ON-SAVE "Format on Save: the toggle logged '$FON', Ctrl+S on the raw fixture saved the formatted line (x = 1 + 2: $FMTED) and a format request was logged ($FLOG)" \
    $([ "$FON" = 'format.onSave enabled=true' ] && [ "$FMTED" -ge 1 ] && [ "$FLOG" -ge 1 ] && echo 1 || echo 0) "fos-saved.py"
  palrun pyfoso 'File: Toggle Format on Save (Python)' >/dev/null 2>&1
else
  nosig PY-FORMAT-ON-SAVE "Format on Save runs the formatter on save and still saves" "the palette did not open or the command row was not found"
fi

# conditional row: PYCTL - written only on the control build (LSP_OFF=1), where control_assert.py requires it; never due on a normal run
if [ "${LSP_OFF:-0}" = 1 ]; then
  # PYCTL MEASURES THE LEDGER, NOT A DOCUMENT. It is the only measuring row with no open of its own, so without this
  # it inherits whatever PY7's openfix left in SUBJECT - and a PY7 whose subject check failed would turn this control
  # into a NO-SIGNAL, which control_assert refuses on a red leg. Stated here rather than left to whatever ran last.
  SUBJECT=1; SUBJECT_WHY=
  CTRL_OK=1; [ "$ROWPASS" = 0 ] || CTRL_OK=0
  res PYCTL "control build (Python LSP off): all $ROWN F14 rows must go red (they passed: $ROWPASS)" $CTRL_OK \
    "a row that still passes on this build cannot go red on the bug it claims to catch"
fi
kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"

# THE SCRIPT STILL GATES THE RUN, BUT ONLY ON ROWS THAT MEASURED NOTHING. It used to end on an echo, so it
# exited 0 whatever the rows said: a run where seven of eight rows measured nothing was indistinguishable from a
# run where eight passed. The three verdicts that mean "nothing was measured" - NO-SIGNAL, INVALID and
# PRECONDITION - exit 2 here. A FAIL does not: that verdict belongs to the control assert, which counts rows.
# A failed PY0 is the one FAIL that explains all the others: the fixture never opened, so every row below it
# measured a screen that was not there. Run 47715576660 was six red text rows from one broken precondition, read
# as six product failures. PY0 red is a NO-SIGNAL for the leg, not a row verdict.
if grep -q "^| PY0 |.*| FAIL |" "$OUT/results.md"; then
  line="| PYSETUP | the fixture never opened through the SAF picker | NO-SIGNAL: PY0 failed, so every row below it measured nothing | py0.xml |"
  echo "$line" >> "$OUT/results.md"; echo "$line"
  echo "QA NO-SIGNAL: the fixture never opened; the seven rows below PY0 are not product findings on this build"
  exit 2
fi
# THE SCRIPT NO LONGER JUDGES A FAIL. It used to exit 1 on any FAIL row, which made it a second judge beside the
# control assert: both seam mutation legs have their rows right - rename-half (since deleted as identity) 10 PASS
# 1 FAIL, format-reflow 9 PASS 2 FAIL - and both jobs were red anyway on this gate, so a red:N leg could never pass
# while it existed.
# Rows are printed, the assert decides. The verdicts that mean "nothing was measured" - NO-SIGNAL, INVALID and
# PRECONDITION - still exit 2 below, because those are not row verdicts at all.
bad=0
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"; bad=2; fi
if grep -q "| INVALID |" "$OUT/results.md"; then echo "QA INVALID rows (no screen was obtained, so these rows measured nothing):"; grep "| INVALID |" "$OUT/results.md"; bad=2; fi
if grep -q "| PRECONDITION |" "$OUT/results.md"; then echo "QA PRECONDITION rows (the row ran but its setup did not hold, so it measured nothing):"; grep "| PRECONDITION |" "$OUT/results.md"; bad=2; fi
[ "$bad" = 0 ] || exit 2
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row"; exit 2; fi
exit 0
