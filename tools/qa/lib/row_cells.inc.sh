# row_cells.inc.sh - the cell sanitiser, and the two writers ten gate members carried identically.
#
# WHY THIS EXISTS
#   A results.md row is pipe-delimited, and both readers that decide anything - the gate's aggregate and
#   gate_entry_check - split it on pipes. A row that interpolates captured device text into a cell can therefore shift
#   its own columns and its neighbours' with one pipe character from the device: the row does not merely fail to be read,
#   it moves the verdict and the evidence of the row it belongs to. The mechanism was proved on GAP-FS-REVOKE, where a
#   captured shell error carrying a pipe produced a seven-field line where a well-formed row has six.
#
#   The fix belongs in the writer, where the cell is assembled, and not at 175 call sites. Ten of the gate's thirteen
#   members carried the same res() and resm() bodies word for word, so those two live here now and the members source
#   this file. The members whose writers carry logic of their own - qa_touch's app_guard, caret_rows' precondition
#   guard, pal_rail's own resn - keep their bodies and call row_flatten() themselves: a semantic change must not ride a
#   patch about column integrity.
#
#   NOT TREE-WIDE. Only the thirteen members the gate runs are wired here. run_f01_f22.sh holds 61 of the unsanitised
#   call sites and is outside the gate; its rows get this when its arms join, and lib/rows.inc.sh is left untouched so
#   the two non-gated scripts that source it behave exactly as they did.
#
# CONTRACT
#   row_flatten TEXT     sets ROWCELL to TEXT with every '|' replaced by '/' and every newline by a space.
#                        It sets a variable instead of printing, so a writer can flatten three cells without three
#                        subshells per row.
#   res / resm           the two writers ten members carried, with the three cells flattened at assembly.

# THE RULE LIVES IN ITS OWN FILE so a script that keeps its own writer can apply it without adopting this one: 111 local
# writer definitions across 63 scripts did not check that a cited artifact exists, so a row could pass on a file the run
# never wrote. row_evidence_missing() is defined there, once, and sourced here.
. "$(dirname "${BASH_SOURCE[0]}")/row_evidence.inc.sh"

# row_flatten() LIVES IN row_cell_text.inc.sh, because rows.inc.sh's resn needs the same sanitiser and must not
# inherit res() and resm() to get it. Sourced here so every script that sources this file keeps the function.
. "$(dirname "${BASH_SOURCE[0]}")/row_cell_text.inc.sh"
# THE INPUT WATCH TRAVELS WITH THE WRITER, so a script gets it by sourcing the writer it already sources. It shadows
# `adb` and passes everything through unchanged except `shell input`, which it records and - when the device refuses to
# parse it - hands to res() below as an instrument fault. See lib/input_checked.inc.sh for why 931 call sites are not
# edited one by one, and for the transparency this owes them.
. "$(dirname "${BASH_SOURCE[0]}")/input_checked.inc.sh"

# EVERY EMITTER MARKS ITS OWN ROW. A script that wants the written-ids set defines mark_written after sourcing this file; one that
# does not gets the no-op in row_cell_text.inc.sh, which is where it is defined and the only place it is defined. The writers
# call it themselves so the guarantee stops depending on each call site remembering to, which is how run 49109478633 lost a
# row: a branch fell through and nothing noticed.

# FRESH_FAILED IS THE READER'S NAME AND A CALLER MAY NOT HAVE SOURCED ready.inc.sh. res() and resm() both turn a cold start
# that never arrived into NO-SIGNAL by reading it, and unassigned_reads_check is right that a script sourcing this file
# without lib/ready.inc.sh reads a name nothing assigns. The answer is the same ruling rows.inc.sh already carries for
# CRASH_WHY: say here that the name is optional, rather than make every caller adopt a reader it does not otherwise need.
FRESH_FAILED=${FRESH_FAILED:-}

# TWO HALVES OF THE GUARD ARE NOT ABOUT THE ROW'S OWN FACTS, so they are hooks rather than conditions baked into the writers.
# A script may define either one after sourcing this file; the defaults reproduce what these writers did before the hooks.
#
# row_guard_fail   0 = red this row and use ROW_GUARD_WHY as its sentence; 1 = the guard has nothing to say.
#                  The default is the app-liveness check these writers have always carried. qa_touch's is app_guard:
#                  "the app was launched in this row's window and is gone" is a measurement, while an app that was never
#                  running here is the harness's business, and a shared emitter without this hook could only choose one.
# row_post_write   the step after the row is written. The default closes the shared window (ROWLOG is where crashed()
#                  starts reading). A script that keeps a second cursor of its own - qa_touch's win_advance moves WIN_MARK
#                  as well, and every winlines() count reads it - needs this one instead.
# ROW_GUARD_WHY IS THE HOOK'S SENTENCE AND A CALLER MAY NOT SET IT: same rule as CRASH_WHY a few lines above. A script that
# defines row_guard_fail, returns 0 and forgets to write the reason would otherwise die on an unbound name under set -u -
# which several scripts in this tree run under - instead of writing a row.
ROW_GUARD_WHY=${ROW_GUARD_WHY:-}
# A GUARD THAT CANNOT RUN ITS OWN CHECK MUST NOT REPORT ON ITS SUBJECT. On 2026-12-14 r07_rows.sh did not define alive(), so
# bash answered "alive: command not found" (status 127), `&&` short-circuited, and the guard wrote the sentence a dead app
# writes: six rows that had typed into a live editor were published FAIL "app not running" over evidence showing the editor
# responding - run 49340527279. QA reproduced it offline and measured the two cases side by side: a missing helper and a
# genuinely dead app produced BYTE-IDENTICAL rows, so the ledger could not tell an instrument fault from a product fault.
# BASH ALREADY DISTINGUISHED THEM AND THE CODE THREW IT AWAY. 127 is "that name does not resolve", which is the driver never
# supplying a helper its lib calls; any other non-zero status is the app not being there. The sentence names the DRIVER and
# the HELPER, so a reader opens the right file, and res/resm write NO-SIGNAL for it instead of FAIL.
#
# THIS PAIR BELONGS TO THE GATE-CORRECTNESS LANE. row_guard_fail and row_crash_fail decide whether a row's evidence can
# be trusted, and every row that writes a cell goes through them, so they are the twenty lines two lanes kept meeting in:
# one landing added the ROW_NO_DEVICE branch above, the other added the declare -F crash guard below, in the same commit's
# worth of context. A change to either function is asked for, not patched across: send it to the lane that owns the guard
# protocol with the reason, and it lands there with its own cases. Everything else in this file is fair game.
row_guard_fail() {
  local rc=0
  # A ROW WITH NO APP UNDER TEST IS A THIRD STATE, NOT A DEAD APP. release_rows.sh reads the release pipeline and never
  # starts KeyPort; its alive() answered "not running", which is true and useless - a reader sees "app not running" in a
  # cell and has to know the row has no device to read it correctly. A driver declares ROW_NO_DEVICE=1 and the sentence
  # says which fact it is, so the same emitter cannot answer two questions with one phrase.
  if [ "${ROW_NO_DEVICE:-0}" = 1 ]; then
    ROW_GUARD_WHY="no device: this row does not run the app, so the app's state is not part of its evidence"
    return 0
  fi
  alive || rc=$?
  if [ "$rc" = 127 ]; then
    ROW_GUARD_WHY="harness: $(basename "$0") does not define alive(), so the guard cannot tell a dead app from a missing helper"
    return 0
  fi
  [ "$rc" = 0 ] && return 1
  ROW_GUARD_WHY="app not running"; return 0
}

# THE CRASH CHECK HAD NO 127 PROTOCOL, AND THE GUARD ABOVE IT DID. row_guard_fail reads bash's own 127 as "that name does
# not resolve" and writes NO-SIGNAL for a driver that never supplied alive(); crashed() was called bare, so a driver that
# never supplied it got "crashed: command not found" at verdict time, the `if` took the false branch, and the row went on to
# write its verdict as though no crash had been looked for - the empty comparison this file's own header calls the defect.
# Same protocol, same place: 127 is the harness, every other status is an answer.
row_crash_fail() { # 0 when the crash check could not be trusted, 1 when it answered
  local rc=0
  if [ "${ROW_NO_DEVICE:-0}" = 1 ]; then
    ROW_CRASH_WHY="no device: this row does not run the app, so there is no window to read for a crash"
    return 0
  fi
  # A DRIVER THAT NEVER SUPPLIED crashed() IS A DRIVER THAT CHOSE NOT TO, and `declare -F` is how this file says so to a
  # reader - the same way it asks about row_window_close and rows.inc.sh asks about alive(). The 127 branch below stays:
  # it covers a name that resolves to something that is not a function.
  if declare -F crashed >/dev/null 2>&1; then
    crashed "${ROWLOG:-}" || rc=$?
  else
    rc=127
  fi
  if [ "$rc" = 127 ]; then
    ROW_CRASH_WHY="harness: $(basename "$0") does not define crashed(), so this row's crash check could not run"
    return 0
  fi
  if [ "$rc" = 0 ]; then ROW_CRASH_WHY="crash in logcat"; return 0; fi
  ROW_CRASH_WHY=""; return 1
}

row_post_write() {
  # A MISSING HELPER HERE IS SILENT RATHER THAN WRONG, AND SILENCE IS WORSE. row_window_close() ends the logcat window that
  # crashed() reads; a driver that never supplied it got "row_window_close: command not found" on stderr, no window closed,
  # and not one row changed colour - nothing red, nothing said. It is said once per run, on stderr and in a file beside the
  # ledger, so a run whose window never closed is visible without reading bash's own noise.
  if ! declare -F row_window_close >/dev/null 2>&1; then
    if [ -z "${ROW_POST_WRITE_SAID:-}" ]; then
      ROW_POST_WRITE_SAID=1
      printf '%s\n' "harness: $(basename "$0") does not define row_window_close(), so no row's log window was closed and this run's crash checks read a window that never ends" >&2
      printf '%s\n' "harness: $(basename "$0") does not define row_window_close()" >> "${OUT:-.}/harness-faults.txt" 2>/dev/null || true
    fi
    return 0
  fi
  row_window_close
}

res() { # id feature ok evidence
  # A ROW WHOSE OWN KEYSTROKES THE DEVICE REFUSED HAS NOT MEASURED ANYTHING. lib/input_checked.inc.sh sets this when an
  # `adb shell input` came back 255 with the device's parse exception: no event was sent, so whatever the row read
  # afterwards is a screen nobody keyed. It outranks every other branch here because the command, the rc and the device's
  # own words are the whole finding, and a verdict without them is the silence this file exists to end.
  if [ -n "${INPUT_REFUSED_WHY:-}" ]; then
    row_flatten "$1"; local ir0=$ROWCELL
    row_flatten "$2"; local fr0=$ROWCELL
    row_flatten "$INPUT_REFUSED_WHY (${INPUT_REFUSED})"; local er0=$ROWCELL
    echo "| $ir0 | $fr0 | NO-SIGNAL | $er0 |" >> "$OUT/results.md"; echo "$1 NO-SIGNAL"; mark_written "$1"; row_post_write; return
  fi
  # A ROW AFTER A COLD START THAT NEVER ARRIVED HAS NO READING. fresh() sets FRESH_FAILED when it gives up, and this turns
  # it into NO-SIGNAL rather than a verdict about a screen that was never ready - the caller does not have to remember to
  # check, which is the whole reason the guard lives in the emitter.
  if [ -n "${FRESH_FAILED:-}" ]; then
    row_flatten "$1"; local i0=$ROWCELL
    row_flatten "$2"; local f0=$ROWCELL
    row_flatten "$FRESH_FAILED"; local e0=$ROWCELL
    echo "| $i0 | $f0 | NO-SIGNAL | $e0 |" >> "$OUT/results.md"; echo "$1 NO-SIGNAL"; mark_written "$1"; row_post_write; return
  fi
  # A ROW THAT COULD NOT READ THE SCREEN HAS NOT MEASURED ANYTHING. lib/dump.inc.sh's dump() sets dump_reason when it fails,
  # and the emitter abstains on it, so the row does not have to remember to check - the read that failed is the thing that
  # speaks, not a cell somebody filled in. A guard that depends on the writer remembering is an agreement; this one is not,
  # because every script that reads a dump through the helper inherits it.
  if [ "${SABOTAGE_DUMP_ABSTAIN:-0}" != 1 ] && [ -n "${DUMP_REASON:-}" ]; then
    row_flatten "$1"; local dr_i=$ROWCELL
    row_flatten "$2"; local dr_f=$ROWCELL
    row_flatten "the screen could not be read: $DUMP_REASON"; local dr_e=$ROWCELL
    echo "| $dr_i | $dr_f | NO-SIGNAL | $dr_e |" >> "$OUT/results.md"; echo "$1 NO-SIGNAL"; mark_written "$1"; row_post_write; return
  fi
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  # THE GENERAL NET UNDER THE GUARD: a row whose evidence carries the shell's own fault sentence is an instrument fault, not a
  # product verdict. Bash carries on after a missing command, so the fault surfaces as whatever the row happened to conclude -
  # "app not running" was one, and there will be others. The sentence is unambiguous and it is already in the cell.
  case "$4" in
    *"command not found"*|*"unbound variable"*)
      r=NO-SIGNAL; set -- "$1" "$2" 0 "NO-SIGNAL: the row's own evidence carries a shell fault (${4}), so this is an instrument fault and not a verdict about the app" ;;
  esac
  # THE EVIDENCE IS CHECKED BEFORE THE VERDICT IS WRITTEN. A row cannot stand on a file that does not exist, whatever its measurement
  # said, and the FAIL says which names are missing so the fault is the cell's rather than the product's.
  if ! row_evidence_missing "$4"; then
    # A ROW WHOSE OWN CELL SAYS "HARNESS: NOT A PRODUCT FINDING" MUST NOT BE WRITTEN FAIL. Gate 49368943197 wrote GAP-TERM-BASIC FAIL
    # beside exactly that sentence: the measurement said fail, the evidence files that would show why were never written, and
    # the row reddened the gate as a product failure it had itself disowned. It is NO-SIGNAL now, the measurement's own verdict
    # stays in the cell so nothing is hidden, and an undeclared NO-SIGNAL still reds through the allowance check.
    local measured=$r
    [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  # THE SAME RULE AS resn BELOW: a device that is gone is not an app that died. Run 49091197253 lost emulator-5554 mid-run and its
  # row was written FAIL with NO-SIGNAL evidence. When adb cannot see the device the row keeps the verdict its measurement gave; the
  # app-death and crash checks only run against a reachable device.
  # ROW_EXPECT_DEAD=1 IS THE ONE EXEMPTION, AND IT IS FOR A ROW THAT RECORDS THE DEATH ITSELF. The override below is what caught
  # run 49091197253's vanished emulator and what turns a real app death into a red, so it stays for every asserting row. But
  # PERSIST-KILL-KIND is written immediately after `am force-stop`, so the app is dead by design there and the check reads its own
  # cause as a failure - run 49101011184's only FAIL row. The flag is set around that one emitter and nowhere else.
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
    if row_guard_fail; then
      case "$ROW_GUARD_WHY" in
        harness:*) r=NO-SIGNAL; set -- "$1" "$2" 0 "NO-SIGNAL: ${ROW_GUARD_WHY}; $4" ;;
        *) r=FAIL; set -- "$1" "$2" 0 "${ROW_GUARD_WHY}; $4" ;;
      esac
    fi
    # NO WINDOW IS NO-SIGNAL, NOT FAIL. FAIL asserts the app crashed; a row whose reader was given no window has no grounds
    # for that claim, and a status naming something the instrument did not measure is the defect this whole sequence is
    # about. The reason names what was missing so the row is fixable rather than merely quiet.
    if row_crash_fail; then
      case "${ROW_CRASH_WHY:-}" in
        harness:*) r=NO-SIGNAL; set -- "$1" "$2" 0 "NO-SIGNAL: ${ROW_CRASH_WHY}; $4" ;;
        *) r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4" ;;
      esac
    elif [ "${CRASH_KIND:-}" = nowindow ]; then
      r=NO-SIGNAL; set -- "$1" "$2" 0 "NO-SIGNAL: this row's crash check had no log window (${CRASH_WHY}); $4"
    fi
  else
    # A DEVICE THAT IS GONE AT VERDICT TIME DID NOT GIVE THIS ROW ITS VERDICT. The branch above is the reachable case and
    # keeps the row's own reading; this branch is the one that was missing, and it is why a run whose emulator died wrote
    # five FAILs about the product - accept_rows' results.md read "0 PASS, 5 FAIL, 0 NO-SIGNAL" with an empty status line,
    # which is a verdict produced by having nothing to read one from. Whatever the row concluded, it concluded it about a
    # device it could no longer see, so the verdict is NO-SIGNAL and the row's own conclusion travels in the cell rather
    # than in the status column. ROW_EXPECT_DEAD is exempt: that row records a death it caused itself.
    local measured=$r
    r=NO-SIGNAL; set -- "$1" "$2" 0 "NO-SIGNAL: the device was not reachable when this row wrote its verdict (adb get-state failed), so this row's measurement was not read from it; the row's own conclusion was ${measured}${4:+; its cell read: $4}"
    row_device_lost "$1"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$4"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r $4"; mark_written "$1"; row_post_write; }

# res_srv: A ROW WHOSE SUBJECT IS THE SERVER, WRITTEN WITHOUT THE APP GUARD. Rows that measure the runner's own git repo
# run before the app is installed (gitcmd's fixture row, and the two r11a fixture rows), and res() cannot write them: it
# gates on pidof, so on run 50735754406 the r11a fixture rows read FAIL "app not running" for a condition that had passed,
# and its evidence check refuses a name the run never wrote, which a cell citing a file inside the server repo always is.
# This writer keeps the two checks that still apply to such a row - the shell-fault net and the evidence check - and drops
# the app and device guards, because the app is not its subject. The readings still have to reach the artifact: the caller
# writes them to a file in $OUT and names it, so a reader can open the bytes the verdict came from.
res_srv() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  case "$4" in
    *"command not found"*|*"unbound variable"*)
      r=NO-SIGNAL; set -- "$1" "$2" 0 "NO-SIGNAL: the row's own evidence carries a shell fault (${4}), so this is an instrument fault and not a verdict about the server" ;;
  esac
  if ! row_evidence_missing "$4"; then
    local measured=$r
    [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$4"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r $4"; mark_written "$1"; row_post_write; }

resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death.
  if [ -n "${FRESH_FAILED:-}" ]; then
    row_flatten "$1"; local i0=$ROWCELL
    row_flatten "$2"; local f0=$ROWCELL
    row_flatten "$FRESH_FAILED"; local e0=$ROWCELL
    echo "| $i0 | $f0 | NO-SIGNAL | $e0 |" >> "$OUT/results.md"; echo "$1 NO-SIGNAL"; mark_written "$1"; row_post_write; return
  fi
  local r=MANUAL
  # ROW_EXPECT_DEAD=1 for a recording row written while the app is meant to be dead (see the note in res above).
  # AND A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, the same rule res and lib/rows.inc.sh's resn already carry: run
  # 49091197253 lost emulator-5554 mid-run and its row was written FAIL with NO-SIGNAL evidence. resm was guarded only by
  # ROW_EXPECT_DEAD, so a lost device still produced a product-looking red through this body.
  # resm IS LEFT ALONE ON PURPOSE. A MANUAL row is not a verdict about the product, it is a frame a person judges, and the
  # frame may have been captured before the device went - turning it into NO-SIGNAL would throw away a reading that exists.
  # The dead-device rule belongs to res(), where the status column claims the app was measured.
  if [ "${ROW_EXPECT_DEAD:-0}" != 1 ] && adb get-state >/dev/null 2>&1; then
    if row_guard_fail; then
      case "$ROW_GUARD_WHY" in
        harness:*) r=NO-SIGNAL; set -- "$1" "$2" "$3" "NO-SIGNAL: ${ROW_GUARD_WHY}; $4" ;;
        *) r=FAIL ;;
      esac
    fi
    if row_crash_fail; then
      case "${ROW_CRASH_WHY:-}" in
        harness:*) r=NO-SIGNAL; set -- "$1" "$2" "$3" "NO-SIGNAL: ${ROW_CRASH_WHY}; $4" ;;
        *) r=FAIL ;;
      esac
    elif [ "${CRASH_KIND:-}" = nowindow ]; then r=NO-SIGNAL; set -- "$1" "$2" "$3" "NO-SIGNAL: this row's crash check had no log window (${CRASH_WHY}); $4"; fi
  fi
  if ! row_evidence_missing "$4"; then
    set -- "$1" "$2" "$3" "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty. Not a product finding.]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$4"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r $4"; mark_written "$1"; row_post_write; }

# THE WINDOW IS CLOSED BY THE EMITTER. See lib/row_window.inc.sh: ROWLOG is where crashed() starts reading, and a row that
# writes without closing it hands the next row the whole log, which is run 48225957126.
. "$(dirname "${BASH_SOURCE[0]}")/row_window.inc.sh"

# WHICH ADB THIS RUN MEASURED, WRITTEN ONCE PER OUTPUT DIRECTORY. Every row in this tree reads its verdict out of adb's
# own output, and the capture idiom assumes adb puts each line in the file as it is logged: logcat flushes after every
# message when it is blocking, which is its default (logcat.cpp:1052, `if (blocking && output_file_ == stdout)
# fflush(stdout);`), and the adb client fflushes each chunk it copies to stdout (commandline.cpp:389-391). That is a fact
# about a binary, so the run records which binary it was: the version goes beside the results, once, however many scripts
# share the output directory. Written per script it would be ninety-one copies of the same line and still say nothing
# about the run, which is why the marker file, not the call site, is what makes it once.
qa_adb_version() {
  [ -n "${OUT:-}" ] && [ -d "$OUT" ] || return 0
  [ -e "$OUT/adb-version.txt" ] && return 0
  { printf '# recorded by %s at %s\n' "${0##*/}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    # `command adb`, NOT `adb`, AND NOT `command -v adb`. This file sources lib/input_checked.inc.sh, which defines a shell
    # function named adb, so `command -v adb` answers yes on a machine with no adb binary at all - and the line it then
    # records is that wrapper's "command not found". A record of which binary measured the run cannot be a record of a
    # function that was not there: only the binary's own answer counts.
    if command adb version > "$OUT/.adb-version.tmp" 2>&1; then head -2 "$OUT/.adb-version.tmp"
    else printf 'adb: no binary answered `adb version` in this job\n'; fi
    rm -f "$OUT/.adb-version.tmp"
  } > "$OUT/adb-version.txt" 2>/dev/null || true
}
qa_adb_version

# THE CAPTURE IS THE INSTRUMENT, AND A DEAD INSTRUMENT IS NOT A QUIET APP. Every log-derived count in this tree reads
# $OUT/logcat-full.txt through a command that tolerates a missing file (`2>/dev/null` or `|| true`), so a capture that
# never wrote a line gives 0 for every pattern - and a row that passes on "no new ANR" or "no keymap line" then reports
# the app quiet when nothing was listening. logcap_why prints the sentence such a row must carry instead of a verdict, and
# prints nothing when the capture has lines. It is a predicate rather than a writer so a script keeps its own emitter:
# the verdict branch is the caller's, the fact is this one.
# logcount PATTERN FILE -> the number of lines in FILE matching PATTERN, and nothing else.
#
# THE READ AND THE COUNT ARE SEPARATE ANSWERS, WHICH IS THE WHOLE POINT OF THIS FUNCTION. `N=$(grep -c ... || true)` makes
# a file that cannot be read indistinguishable from a file with no match: both arrive as 0, and a row whose verdict is a
# difference of two such counts passes when both reads failed - two failures cancel to the exact value it passes on. That
# shape was found 58 times in this suite, in 20 scripts.
#
# So: a readable file answers its count with status 0, including the count 0, which is a real reading. A file that cannot
# be read answers nothing and returns 2, and a caller that does not handle 2 is a caller that will still swallow it - so
# every call site keeps the status and writes a NO-SIGNAL naming the file, the way R09-REPLACE-AGAIN-CONTROL does.
logcount() { # $1 pattern, $2 file, [$3 = -E for an ERE] -> count on stdout, 0; nothing on stdout, 2 when unreadable
  local pat=$1 file=$2 mode=${3:-} n rc
  [ -n "$file" ] || return 2
  [ -r "$file" ] || return 2
  n=$(grep -c $mode -- "$pat" "$file" 2>/dev/null); rc=$?
  case $rc in
    0|1) printf '%s' "$n"; return 0 ;;   # 1 is grep's "no match", which is a real zero
    *)   return 2 ;;                     # anything else is the read failing, and it is not a zero
  esac
}

logcap_why() { # -> nothing when the capture has lines; else the sentence a NO-SIGNAL row carries
  [ -s "${OUT:?OUT is not set}/logcat-full.txt" ] && return 0
  printf '%s' "the logcat capture wrote nothing to logcat-full.txt, so this row had no log to read and a zero here would mean the instrument did not run, not that the app logged nothing"
}

# ---- the four request states, for every leg that reads an op= line ------------------------------------------------
# A LEG THAT SEES NO op= LINE HAS LEARNED ONE OF TWO THINGS, and it used to report them as one: the command never sent a
# request, or the request went out and nothing came back. The first hardware reading of the references surface was void
# because a leg could not tell those apart. The app already distinguishes them itself: lspPython logs
# result=nodoc|noeditor|unsupported|nostart before it stages anything, then stages, then sends, then logs the outcome.
op_state() { # $1 = op name, $2 = the capture file -> nocapture | nosend | noanswer | error | answer
  local op=$1 file=$2 line staged
  [ -s "$file" ] || { printf 'nocapture'; return 0; }
  line=$(grep -o "op=$op [^\"]*" "$file" 2>/dev/null | tail -1)
  staged=$(grep -c 'lsp.stage wrote' "$file" 2>/dev/null); staged=${staged:-0}
  if [ -z "$line" ]; then
    if [ "${staged:-0}" -eq 0 ]; then printf 'nosend'; else printf 'noanswer'; fi
    return 0
  fi
  case "$(printf '%s' "$line" | grep -o ' result=[^ ]*' | tail -1 | cut -d= -f2)" in
    error) printf 'error' ;;
    *)     printf 'answer' ;;
  esac
}

op_state_sentence() { # $1 = a state from op_state, $2 = the op name -> the sentence a cell carries for it
  case "$1" in
    nocapture) printf 'the logcat capture wrote nothing to logcat-full.txt, so this row had no log to read and this is not a reading of the product' ;;
    nosend)    printf 'the request was never sent: the app logged no op=%s line and no stage line, so the command stopped before the send' "$2" ;;
    noanswer)  printf 'the request was sent and no answer was logged: the app staged the document and logged no op=%s line in the window, which is not the same evidence as a request that was never sent' "$2" ;;
    error)     printf 'the server failed and said so: op=%s result=error, with its message in the detail field' "$2" ;;
    *)         printf 'the app logged an answer for op=%s' "$2" ;;
  esac
}
