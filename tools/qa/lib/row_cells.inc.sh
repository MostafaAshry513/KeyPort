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

# EVERY FILE A CELL NAMES MUST EXIST, AND BE NON-EMPTY, WHEN THE VERDICT IS WRITTEN. A row whose evidence names a file it never wrote
# is not evidence: on 2026-12-13 the nine-row certificate was checked against sixteen artifacts by hand partly because an evidence cell
# is a free-text string that nothing verifies. This gate reads the names back. A token with a slash is a device path (or a path inside
# the app) and is skipped; a token with a glob is a family of files and is skipped; a token that looks like a ledger file must be a
# non-empty file in $OUT or the row is not allowed to stand on it.
# PUNCTUATION IS NOT PART OF A FILE NAME, AND PROSE IS NOT A CLAIM THAT THIS RUN WROTE A FILE. Two false reds on 2026-12-13 came from
# the opposite readings: "(scrolled.xml" was read as a file name with a bracket in it, and a device path big-<tag>.txt named in a cell
# - the fact the row was reporting - was read as an output this run should have written. So a token is stripped of everything that is
# not a name character at both ends before it is matched, and when a script declares ROW_OUTPUTS the gate checks only those names: a
# file mentioned in prose is not a claim, while a declared dump that is missing still reds the row.
# ROW_OUTPUTS IS OPTIONAL, SO THE LIB SAYS SO. :49 reads $ROW_OUTPUTS inside `[ -n "${ROW_OUTPUTS:-}" ]`, and the guard
# above a read is the lib stating that a caller may not set it - but unassigned_reads_check.py can only see a default on the
# same line, so it reported the read in every one of the thirty-odd scripts that source this file: one line, 26 findings.
# Declaring the default here makes the lib's intent checkable instead of implicit, and clears all 26 without touching a row.
ROW_OUTPUTS=${ROW_OUTPUTS:-}

# CRASH_WHY IS THE READER'S WORD AND A CALLER MAY NOT HAVE SOURCED THE READER. This file puts it in a cell's evidence, so a
# script that sources this emitter without lib/anr.inc.sh would expand an unset name - unassigned_reads_check.py is right
# about that, and the answer is not to make every caller adopt the reader: it is to say here that the name is optional.
CRASH_WHY=${CRASH_WHY:-}

# A CITATION THAT PARSES IS THE LEAST THE CELL CAN CLAIM. Kept beside the tokeniser because it is the tokeniser's question:
# is this name a reading, or a file something stopped writing halfway. python3 is already how every row reads a dump.
row_cell_parses_xml() { # file -> 0 when the file is well-formed XML
  python3 -c 'import sys, xml.etree.ElementTree as E; E.parse(sys.argv[1])' "$1" >/dev/null 2>&1
}

# A RUN THAT LOSES ITS DEVICE SAYS SO ONCE, IN A FILE THE SUMMARY CAN READ. The writer can only mark the moment; a results
# file that lists the rows it did not measure is the runner's statement, and this is what gives it one to make. Written
# once per run, with the time and the first row that found the device gone, so a reader of results.md can tell a complete
# run of failures from a run that stopped being able to measure anything.
row_device_lost() { # row-id
  [ -n "${OUT:-}" ] && [ -d "$OUT" ] || return 0
  [ -e "$OUT/device-lost.txt" ] && return 0
  printf '# written by lib/row_cells.inc.sh\n%s row=%s the device was not reachable when this row wrote its verdict\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" > "$OUT/device-lost.txt" 2>/dev/null || true
  # AND THE LEDGER ITSELF SAYS IT, AS A COMMENT SO NO COUNTER READS IT. A results.md whose last rows are all NO-SIGNAL still
  # looks like a run that finished; this line states, in the artifact, that the rows below it were not measured - which is
  # the difference between a run that failed and a run that stopped being able to look. It is an HTML comment because every
  # reader here parses table rows, so it cannot be mistaken for a verdict or counted as one.
  printf '<!-- device lost at %s at row %s: the rows after this one in this script were not measured -->\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" >> "$OUT/results.md" 2>/dev/null || true
  echo "DEVICE LOST at row $1: the rest of this script was not measured" >&2
}

# A SCREENSHOT OR A SCREENCAP BUFFER THAT WAS CUT OFF MID-WRITE IS NOT A READING, AND -s CANNOT TELL. Both formats carry
# their own completeness proof, so the writer asks for it: a raw screencap is a 12-byte width/height/format header and four
# bytes per pixel, so its length is exact; a PNG has a signature, an IHDR whose dimensions are stated, and an IEND that must
# be the last chunk. Measured in the gate: 192 .png and 32 .raw citations, none of which -s could check beyond "has bytes".
row_cell_raw_ok() { # file -> 0 when the screencap buffer is complete
  python3 - "$1" <<'PYRAW'
import struct, sys
try:
    d = open(sys.argv[1], "rb").read()
except OSError:
    sys.exit(1)
if len(d) < 16:
    sys.exit(1)
w, h, _fmt = struct.unpack("<III", d[:12])
if not (0 < w <= 20000 and 0 < h <= 20000):
    sys.exit(1)
sys.exit(0 if len(d) == 12 + w * h * 4 else 1)
PYRAW
}

row_cell_png_ok() { # file -> 0 when the PNG is complete to its IEND
  python3 - "$1" <<'PYPNG'
import struct, sys
try:
    d = open(sys.argv[1], "rb").read()
except OSError:
    sys.exit(1)
if not d.startswith(b"\x89PNG\r\n\x1a\n") or len(d) < 33:
    sys.exit(1)
if d[12:16] != b"IHDR":
    sys.exit(1)
w, h = struct.unpack(">II", d[16:24])
if not (0 < w <= 20000 and 0 < h <= 20000):
    sys.exit(1)
sys.exit(0 if d[-8:-4] == b"IEND" else 1)
PYPNG
}

row_evidence_missing() { # evidence text : sets ROW_EVIDENCE_MISSING to a comma list, returns 0 when nothing is missing
  local tok t
  ROW_EVIDENCE_MISSING=""
  ROW_EVIDENCE_GLOBS=""
  ROW_EVIDENCE_DEVICE=""

  # A NAME INSIDE QUOTES IS SOMETHING THE ROW READ, NOT A FILE THE ROW STANDS ON. Run 50792902840's R11A-PART-STAGE
  # measured PASS - "index blob equals the expected four lines byte for byte=1; git status reads 'MM notes.txt'" - and
  # this function tokenised the cell, found notes.txt, looked for it in $OUT, did not find it, and rewrote the row to
  # NO-SIGNAL. notes.txt is a line of porcelain output the row quoted; three more rows lost their verdicts the same way
  # in that run (R11A-NEW-STAGE from FAIL, R11A-PART-CTL, R11A-PART-NEW).
  #
  # THE RULE THAT FAILED: any word in a cell that ends in a file extension was treated as a citation. The rule now is
  # that a citation is a name the row wrote as its own, OUTSIDE quotes - a quoted name is a reading of something else,
  # which is exactly what a row's evidence is full of. This is the harness's own syntax, not a heuristic about content:
  # the cell quotes what it saw with ' or ", and it cites what it stands on without them.
  local scan
  scan=$(printf '%s' "$1" | sed "s/'[^']*'/ /g; s/\"[^\"]*\"/ /g")
  for tok in $scan; do
    # THE LEADING SLASH IS READ BEFORE IT IS STRIPPED, because stripping it is what turned a device path into a relative
    # one: the sed below removes the leading non-name character, so /sdcard/u.xml became sdcard/u.xml and was then looked
    # for under $OUT. The absolute form is the tell, and it is read here, off the token as the cell wrote it.
    # A PATH UNDER $OUT IS A HOST OUTPUT EVEN WHEN IT IS ABSOLUTE, and it usually is: a cell written "$OUT/foo.txt" inside
    # double quotes is expanded before this function sees it, so the token arrives as /tmp/run-123/foo.txt. Treating every
    # absolute path as a device path would have waved exactly the files this check exists for through the gate, so the
    # run's own directory is recognised first and its prefix dropped.
    case "$tok" in
      "${OUT:-/nonexistent-out}/"*) tok=${tok#"${OUT}/"} ;;
    esac
    case "$tok" in
      /*) ROW_EVIDENCE_DEVICE="${ROW_EVIDENCE_DEVICE}${ROW_EVIDENCE_DEVICE:+, }$tok"; continue ;;
    esac
    # A HOST OUTPUT CITED WITH ITS OWN PREFIX IS THE SAME CITATION. A row that writes "$OUT/foo.txt" into its cell is naming
    # the file a bare foo.txt names; without this the token arrived as OUT/foo.txt and was looked for under $OUT/OUT/. The
    # prefix is dropped and nothing else changes - the file still has to exist, which is the check three cells in
    # completion_ime_rows were bypassing when the slash skip waved them through.
    case "$tok" in
      '$OUT/'*) tok=${tok#'$OUT/'} ;;
      '${OUT}/'*) tok=${tok#'${OUT}/'} ;;
    esac
    t=$(printf '%s' "$tok" | sed 's/^[^A-Za-z0-9_.-]*//; s/[^A-Za-z0-9_.-]*$//')
    [ -n "$t" ] || continue
    # A DECLARED DEVICE PATH IS NOT CHECKED HERE, AND THE DECLARATION IS THE ROW'S OWN. files/settings.json cannot be told
    # from gap/results.md by looking at the string - assuming otherwise is how the slash skip got written - so the row that
    # read a name off the phone says so: ROW_DEVICE_FILES="files/settings.json" before its call. There is no shared list to
    # append to and no default: a row that declares nothing has every name checked, and the declared names are printed in
    # the failure message under ROW_EVIDENCE_DEVICE so a reader sees what the cell stood on that no host check can open.
    if [ -n "${ROW_DEVICE_FILES:-}" ]; then
      case " $ROW_DEVICE_FILES " in
        *" $t "*) ROW_EVIDENCE_DEVICE="${ROW_EVIDENCE_DEVICE}${ROW_EVIDENCE_DEVICE:+, }$t (declared a device path by ROW_DEVICE_FILES)"; continue ;;
      esac
    fi
    case "$t" in
      # A PATH IS NOT ONE THING. This line was `*/*) continue`, so any name with a slash in it was skipped - the same free
      # pass the glob line used to be, one case up. Two different names were being treated as one: a DEVICE path, which is
      # where the row wrote on the phone and never a host output this run has to contain ("/sdcard/u.xml", "/data/local/tmp/x"),
      # and a RELATIVE path, which is an output this run wrote in a subdirectory of $OUT ("sub/x.xml") and is exactly as
      # checkable as a bare name. An absolute path is recorded as what it is - a device path - so a reader can see the row
      # stands on something no host check can open; a relative one is checked below like every other citation.
      */*) ;;
      # A GLOB IS NOT A CITATION, AND IT USED TO BE A FREE PASS. This line was `*'*'*) continue`, so a cell naming
      # picker-folder*.xml was skipped whether or not one byte was written, and a cell made only of globs would have
      # passed against an empty output directory - the same defect as a check satisfied by the thing it exists to rule
      # out, sitting inside the gate that is supposed to catch it. It is now a failure with its own reason: the cell has
      # to name the file the run wrote. Across this tree exactly one cell used a glob, so the cost of the rule is one
      # cell saying what it meant.
      # ONLY A FILENAME GLOB IS REFUSED. A '*' inside prose - "~$((ATT*6))s", a wildcard in a sentence - is not a claim
      # about a file, and refusing it would red a row for the way it worded its evidence. A token that carries a '*' AND
      # ends in one of the extensions below is a glob over this run's outputs, and that is what may not stand.
      *'*'*.xml|*'*'*.png|*'*'*.txt|*'*'*.md|*'*'*.raw|*'*'*.json)
        ROW_EVIDENCE_GLOBS="${ROW_EVIDENCE_GLOBS}${ROW_EVIDENCE_GLOBS:+, }$t"; continue ;;
      *.xml|*.png|*.txt|*.md|*.raw|*.json) ;;
      *) continue ;;
    esac
    if [ -n "${ROW_OUTPUTS:-}" ]; then
      case " $ROW_OUTPUTS " in *" $t "*) ;; *) continue ;; esac
    fi
    # A FILE THAT EXISTS IS NOT A READING. -s asks whether bytes were written, and a uiautomator dump killed mid-write
    # leaves a file with a few hundred bytes and no closing tag - a dump this row cites as what it saw, which no reader can
    # parse. The check is now what the cell claims: an .xml citation has to parse as XML. The other extensions keep the
    # -s test, because a PNG or a log has no such structure to appeal to.
    if [ ! -s "${OUT:-}/$t" ]; then
      ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t"
    else
      case "$t" in
        *.xml) row_cell_parses_xml "${OUT:-}/$t" || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t (written, but does not parse as XML - a dump cut off mid-write)" ;;
        *.raw) row_cell_raw_ok "${OUT:-}/$t" || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t (written, but its length is not 12 + width*height*4 - a screencap cut off mid-write)" ;;
        *.png) row_cell_png_ok "${OUT:-}/$t" || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t (written, but not a complete PNG - signature, IHDR or the trailing IEND is wrong)" ;;
      esac
    fi
  done
  # THE DEVICE PATHS TRAVEL WITH THE REASON, so a cell that fails says both what was missing and what it was standing on
  # that this run could not check at all.
  if [ -n "${ROW_EVIDENCE_DEVICE:-}" ] && [ -n "$ROW_EVIDENCE_MISSING" ]; then
    ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING} [also cited, device paths this run cannot open: ${ROW_EVIDENCE_DEVICE}]"
  fi
  # THE GLOB TOKENS ARE ADDED TO THE MISSING LIST SO THE ROW FAILS AND THE CELL NAMES THEM, and the count travels so a
  # reader can see how many tokens were refused rather than only which files were absent.
  [ -z "$ROW_EVIDENCE_GLOBS" ] || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }${ROW_EVIDENCE_GLOBS} (a glob is not a citation: name the file this run wrote)"
  [ -z "$ROW_EVIDENCE_MISSING" ]
}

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
row_guard_fail() {
  local rc=0
  alive || rc=$?
  if [ "$rc" = 127 ]; then
    ROW_GUARD_WHY="harness: $(basename "$0") does not define alive(), so the guard cannot tell a dead app from a missing helper"
    return 0
  fi
  [ "$rc" = 0 ] && return 1
  ROW_GUARD_WHY="app not running"; return 0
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
    if crashed "${ROWLOG:-}"; then
      r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"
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
    if crashed "${ROWLOG:-}"; then r=FAIL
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
logcap_why() { # -> nothing when the capture has lines; else the sentence a NO-SIGNAL row carries
  [ -s "${OUT:?OUT is not set}/logcat-full.txt" ] && return 0
  printf '%s' "the logcat capture wrote nothing to logcat-full.txt, so this row had no log to read and a zero here would mean the instrument did not run, not that the app logged nothing"
}
