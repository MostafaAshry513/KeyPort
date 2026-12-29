#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort reopen-closed rows: File: Reopen Closed File (Ctrl+Shift+T) puts a closed tab's BUFFER back.
# Usage: reopen_rows.sh app-debug.apk outdir
#
# Why this script exists. closeActive() takes two presses on a modified tab - the first arms it, the second discards -
# and the Doc it dropped was the only copy of the buffer: the file on disk still holds the pre-edit version, so a
# plain reopen-by-path cannot bring the edits back. Ctrl+Shift+T was unbound until this landed, and these rows are the
# only thing that shows the command restores a BUFFER rather than reopening a file.
#
# WHY A ROW THAT PASSES ON A PLAIN REOPEN WOULD MEASURE NOTHING. Every row here closes a tab and opens one again, and
# "a tab with a name came back" is exactly what a reopen-by-path produces. So the two claims that can tell them apart
# are asserted instead:
#   - the DIRTY MARK (the tab strip prefixes '\u25CF ' to a modified tab's name, Chrome.kt:222), and
#   - the CARET, which the buffer carries and a fresh document does not: the marker is typed and the caret moved down,
#     so a restored EMPTY document comes back at Ln 1, Col 1 and fails.
# RCLOSE-CLEAN is the control in the other direction: a clean tab must come back CLEAN, so a restore that painted the
# dirty mark on everything would fail here instead of passing RCLOSE-DIRTY. RCLOSE-EMPTY is the negative control for
# the command: on a strip it has proved empty, Ctrl+Shift+T must open nothing, and a command that fell back to
# reopening a path would open a tab and fail.
#
# THE STRIP IS A PRECONDITION, NOT AN ASSUMPTION. Run 50564000275 read "tabs before=1 after=2" in RCLOSE-EMPTY: the row
# required an empty strip, the strip still held a tab, and it measured a starting state it never established. So
# strip_reset() CLOSES AND THEN PROVES - the app's own empty state is no cursor in the status line, which is what
# closeActive leaves behind - and every row either starts from that proof or writes NO-SIGNAL naming what it saw. A row
# that begins from an unproven strip cannot measure anything.
#
# THE CARET IS A PRECONDITION TOO. On 50556391191 two Enters never landed, the buffer stayed one line, and RCLOSE-DIRTY
# failed a build that had restored that buffer's own caret. The fixture's line count is measured before a caret is
# asserted on it; a fixture that never reached the lines it needs is NO-SIGNAL, not a product red.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP - the shapes tools/qa/lib writes, so ledger_collect, manual_guard and the census
# read one vocabulary. A row that measured nothing is MANUAL with 'NO-SIGNAL:' at the front of its evidence; a row whose
# dump was never obtained is INVALID; both make the run exit 2 rather than green. Exit 1 is a product red only. Every
# row this script intends to write is listed in ROWS, the two harness rows its include writes are listed beside them,
# and the file carries a population line.
#
# The stack is capped at ten closes and refuses any buffer over a million characters (ClosedTabs.kt); these rows do not
# measure the cap, which is ClosedTabsTest's job.

ROWS="RCLOSE-ARM RCLOSE-DIRTY RCLOSE-CLEAN RCLOSE-EMPTY"
# THE HARNESS ROWS ARE PART OF THIS SCRIPT'S POPULATION. env_precondition kvm adb writes ENV-KVM and ENV-ADB into the
# same results.md, so a population line that counted only the feature rows read 4 declared against 6 written. The
# include is sourced as `$(dirname "$0")/lib/...` because that is the form row_population_check reads its mapping through.
PROBE_ROWS="ENV-KVM ENV-ADB"
ALL_ROWS="$PROBE_ROWS $ROWS"

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
APK=$(apk_arg "$@") || exit 2; OUT=${2:-reopen-out}; PKG=app.keyport.ide

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"

# ready.inc.sh's fresh() CALLS texts(), status() AND tapt(), AND THIS FILE DEFINED NONE OF THEM. Its own header says what
# it needs from the calling script: txt, ctrl, status and adb. Without them fresh()'s cold-start wait and its welcome
# dismissal both die on "command not found", exhaust their iterations, and return the sentence every row then quotes:
# "the app never reached the editor". lib_closure_check named it on 2026-12-20, after four NO-SIGNAL rows had been read
# as a product answer.
texts()  { screen "$1"; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tapt() { # dumpname ERE : tap the centre of the node whose text matches, 1 when it is there
  dump_to "$1" >/dev/null 2>&1 || return 1
  _anr_tap_text "$OUT/$1.xml" "$2" || return 1
  sleep 1.5; return 0; }
. "$(dirname "$0")/lib/rows.inc.sh"   # resn: the one shared NO-SIGNAL emitter, not a local copy
anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device

# THE APK IS INSTALLED HERE AND READ BACK, because a run whose app was never on the device measures whatever was in
# front of it. Run 50558854326 is the shape: ActivityManager logged "Invalid packageName: app.keyport.ide" and every
# START returned result code -92, START_NOT_INSTALLED; the dumps showed the launcher's home-screen menu and a browser
# searching for the typed marker, and eight rows reported NO-SIGNAL on a device with no app on it.
adb install -r -t "$APK" >/dev/null 2>&1
if ! adb shell pm list packages 2>/dev/null | tr -d '\r' | grep -qx "package:$PKG"; then
  echo "PRECONDITION FAILED: adb install -r -t reported no error but pm list packages does not carry $PKG, so every row below would have measured whatever was in front instead of the app" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null
  exit 2
fi
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
. "$(dirname "$0")/lib/env_precondition.inc.sh"
env_precondition kvm adb || { kill $LCPID 2>/dev/null; exit 2; }

CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; kc $CTRL "$k"; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; kc $CTRL $SHIFT "$k"; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
alive() { adb shell pidof $PKG >/dev/null; }

screen() { dump_to "$1" || return 1; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
rowdump() { # id dumpname what -> the screen's text on stdout, or the row written INVALID and a non-zero status
  local id=$1 name=$2 what=$3 t
  dump_row "$id"
  if t=$(screen "$name"); then printf '%s\n' "$t"; return 0; fi
  resx "$id" "$what" "$name" "$(dump_reason)"
  return 1; }
resx() { # id what dumpname reason -> the screen was never obtained
  local r=INVALID
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | INVALID: the dump $3 could not be certified - $4 |" >> "$OUT/results.md"; echo "$1 $r $3 $4"; row_window_close; }

# The status line's caret, 'Ln 3, Col 1', as the editor prints it. Empty when the status bar is not on screen - which is
# also the app's own statement that no document is open, because closeActive clears it when the last tab goes.
caret_of() { printf '%s\n' "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tabs_named() { printf '%s\n' "$1" | grep -o 'untitled\.txt' | wc -l; }
dirty_tab() { printf '%s\n' "$1" | grep -qxF -- '● untitled.txt' && echo 1 || echo 0; }
has_doc() { [ -n "$(caret_of "$1")" ]; }
lines_of() { local c l; c=$(caret_of "$1"); l=${c#Ln }; l=${l%%,*}; case "$l" in ''|*[!0-9]*) echo 0;; *) echo "$l";; esac; }

# CLOSE UNTIL THE APP SAYS THERE IS NOTHING OPEN, THEN PROVE IT. Two Ctrl+W per tab (arm, then discard) is the close
# path a user has; the loop re-reads the screen after every press instead of assuming how many tabs there were, and it
# gives up with a reason rather than returning on hope.
STRIP_DUMP=""; STRIP_WHY=""
strip_reset() {
  local i=0 S
  while [ "$i" -lt 12 ]; do
    if dump_to "strip-$i" 2>/dev/null; then
      S=$(screen "strip-$i" 2>/dev/null) || S=""
      STRIP_DUMP="strip-$i"
      if [ -n "$S" ] && ! has_doc "$S"; then return 0; fi
      STRIP_WHY="the strip still shows a document: caret '$(caret_of "$S")', tabs named untitled.txt=$(tabs_named "$S")"
    else
      STRIP_WHY="the dump that would prove the strip empty was never certified: $(dump_reason)"
      STRIP_DUMP="strip-$i"
    fi
    ctrl w; sleep 0.8
    i=$((i+1))
  done
  return 1
}

fresh clear; sleep 2
NONCE=$(date +%s)

# ---- RCLOSE-ARM: the first Ctrl+W on a modified tab must NOT close it. A build that closed on the first press would
# ---- discard the buffer with no warning, and this row is what says the guard ran before the close it guards.
if ! strip_reset; then
  resn RCLOSE-ARM "one Ctrl+W on a modified tab arms it instead of discarding" \
    "the strip could not be emptied before this row, so a close here would not be the close it measures: $STRIP_WHY ($STRIP_DUMP.xml)"
else
  ctrl n; sleep 1
  txt "RCLOSE$NONCE"; sleep 1
  key enter; key enter; sleep 1
  if S=$(rowdump RCLOSE-ARM arm "the tab with a marker typed into it"); then
    BEFORE=$(caret_of "$S")
    if [ "$(lines_of "$S")" -lt 3 ]; then
      # A second way to move the caret down, so one input path failing does not decide the run.
      kc $CTRL 66; kc $CTRL 66; sleep 1
      if S=$(rowdump RCLOSE-ARM arm1b "the fixture after two Insert Line Below chords"); then
        BEFORE=$(caret_of "$S")
      else
        S=""; BEFORE=""
      fi
    fi
    if [ -n "$S" ]; then
      ctrl w; sleep 1
      if S2=$(rowdump RCLOSE-ARM arm2 "the tab after one Ctrl+W"); then
        res RCLOSE-ARM "one Ctrl+W on a modified tab arms it instead of discarding" \
          $([ "$(dirty_tab "$S2")" = 1 ] && [ -n "$BEFORE" ] && echo 1 || echo 0) \
          "caret before close '$BEFORE'; tab after one Ctrl+W: dirty=$([ "$(dirty_tab "$S2")" = 1 ] && echo yes || echo no); arm.xml arm2.xml"
      fi
    fi
  fi
fi

# ---- RCLOSE-DIRTY: the second Ctrl+W discards; Ctrl+Shift+T must bring the BUFFER back - dirty, and with its caret
# ---- where the close left it. A restored empty document reads Ln 1, Col 1, so the caret is what separates a restored
# ---- buffer from a fresh tab. Both preconditions are measured: the tab this row is about (the one RCLOSE-ARM left, still
# ---- armed) and the fixture's own line count.
if S=$(rowdump RCLOSE-DIRTY gone "the second Ctrl+W discards the tab"); then
  GONE=$(tabs_named "$S")
  if [ "$GONE" != 1 ]; then
    resn RCLOSE-DIRTY "Ctrl+Shift+T brings the discarded buffer back at the caret it was closed at" \
      "this row is about the one tab RCLOSE-ARM left open, and the strip showed $GONE of them, so the close below would not be that tab's (gone.xml)"
  elif [ "$(lines_of "$S")" -lt 3 ]; then
    resn RCLOSE-DIRTY "Ctrl+Shift+T brings the discarded buffer back at the caret it was closed at" \
      "the fixture never reached three lines, so there is no line-3 caret to assert: the caret before the close was '$(caret_of "$S")' and neither two Enters nor two Insert-Line-Below chords moved it; the row measured its own setup, not the restore (gone.xml)"
  else
    WANT=$(caret_of "$S")
    cshift t; sleep 2
    key right; sleep 1
    # The Right press moves the caret one column, so the recorded caret or the one to its right is what a restore that
    # kept the position can show - and either is a world away from the Ln 1, Col 1 a fresh document reads.
    WANT_NEXT=""
    if [ -n "$WANT" ]; then
      wl=${WANT%%Col*}; wc=${WANT##*Col }
      case "$wc" in ''|*[!0-9]*) ;; *) WANT_NEXT="${wl}Col $((wc + 1))";; esac
    fi
    if S2=$(rowdump RCLOSE-DIRTY back "Ctrl+Shift+T restores the closed buffer"); then
      AFTER=$(caret_of "$S2")
      res RCLOSE-DIRTY "Ctrl+Shift+T brings the discarded buffer back, still dirty, at the caret it was closed at" \
        $([ "$GONE" = 1 ] && [ "$(dirty_tab "$S2")" = 1 ] && { [ "$AFTER" = "$WANT" ] || { [ -n "$WANT_NEXT" ] && [ "$AFTER" = "$WANT_NEXT" ]; }; } && echo 1 || echo 0) \
        "tab present before restore=$GONE (0 = the discard really removed it); caret before the close '$WANT'; after restore dirty=$([ "$(dirty_tab "$S2")" = 1 ] && echo yes || echo no), caret '$AFTER' (a restored empty document reads Ln 1, Col 1); gone.xml back.xml"
    fi
  fi
fi

# ---- RCLOSE-CLEAN: the control in the other direction, on a strip of its own. A clean tab closed once and restored must
# ---- come back CLEAN - the dirty mark in RCLOSE-DIRTY has to be the entry's, not something the restore paints.
if ! strip_reset; then
  resn RCLOSE-CLEAN "a clean tab comes back clean, so the dirty mark in RCLOSE-DIRTY is the entry's" \
    "the strip could not be emptied before this row, so the tab it restores would not be the only one on screen: $STRIP_WHY ($STRIP_DUMP.xml)"
else
  ctrl n; sleep 1
  if S=$(rowdump RCLOSE-CLEAN clean0 "a fresh clean tab on an empty strip"); then
    ctrl w; sleep 1
    if S1=$(rowdump RCLOSE-CLEAN clean1 "the clean tab after one Ctrl+W"); then
      CLEAN_GONE=$(tabs_named "$S1")
      cshift t; sleep 2
      if S2=$(rowdump RCLOSE-CLEAN clean2 "the clean tab after Ctrl+Shift+T"); then
        res RCLOSE-CLEAN "a clean tab comes back clean, so the dirty mark in RCLOSE-DIRTY is the entry's" \
          $([ "$CLEAN_GONE" = 0 ] && [ "$(tabs_named "$S2")" = 1 ] && [ "$(dirty_tab "$S2")" = 0 ] && echo 1 || echo 0) \
          "tabs before the restore=$CLEAN_GONE; after restore tabs=$(tabs_named "$S2") (the strip was proved empty first, so 1 is the restored tab alone) dirty=$([ "$(dirty_tab "$S2")" = 1 ] && echo yes || echo no); clean1.xml clean2.xml"
      fi
    fi
  fi
fi

# ---- RCLOSE-EMPTY: the negative control. Both entries above have been consumed, and the strip is proved empty before the
# ---- chord, so a tab afterwards can only have come from the command - a fallback to reopening a path would open one.
if ! strip_reset; then
  resn RCLOSE-EMPTY "with nothing remembered, Ctrl+Shift+T opens nothing" \
    "the strip could not be emptied before the chord, so a tab afterwards could not be attributed to the command: $STRIP_WHY ($STRIP_DUMP.xml)"
else
  if S=$(rowdump RCLOSE-EMPTY empty0 "the empty editor before the chord"); then
    N0=$(tabs_named "$S"); C0=$(caret_of "$S")
    cshift t; sleep 2
    if S1=$(rowdump RCLOSE-EMPTY empty1 "the editor after Ctrl+Shift+T with nothing remembered"); then
      N1=$(tabs_named "$S1"); C1=$(caret_of "$S1")
      res RCLOSE-EMPTY "with nothing remembered, Ctrl+Shift+T opens nothing" \
        $([ "$N1" = "$N0" ] && [ "$C1" = "$C0" ] && echo 1 || echo 0) \
        "tabs before=$N0 after=$N1; caret before '$C0' after '$C1'; empty0.xml empty1.xml"
    fi
  fi
fi

kill $LCPID 2>/dev/null

MISSING=0
for r in $ALL_ROWS; do
  grep -q "| $r |" "$OUT/results.md" || { echo "| $r | declared, never written | SKIP | the run ended before this row; see the rows above it |" >> "$OUT/results.md"; MISSING=$((MISSING+1)); row_window_close; }
done
written=$(grep -cE '^\| [^|]+ \| [^|]* \| (PASS|FAIL|MANUAL|SKIP) \|' "$OUT/results.md" || true)
{ echo; echo "Declared rows: $(echo $ALL_ROWS | wc -w) ($(echo $ROWS | wc -w) feature, $(echo $PROBE_ROWS | wc -w) harness); written: $written; skipped: $MISSING; invalid: $(grep -c '| INVALID |' "$OUT/results.md" || true)"; } >> "$OUT/results.md"
if grep -q '| INVALID |' "$OUT/results.md"; then
  { echo; echo "INVALID rows - the screen was never obtained, so these rows measured nothing (not a product failure):"
    grep '| INVALID |' "$OUT/results.md" | sed -E 's/^\| ([^ ]+) \|.*\| INVALID \| (.*) \|$/  \1 - \2/'; } >> "$OUT/results.md"
fi
cat "$OUT/results.md"

DUMPLOG=${DUMP_STATS:-$OUT/dump-stats.txt}
LAUNDER=0
if [ -s "$DUMPLOG" ]; then
  for r in $(grep 'outcome=FAIL' "$DUMPLOG" 2>/dev/null | sed 's/^row=\([^ ]*\).*/\1/' | sort -u); do
    if grep -qE "^\| $r \| .* \| (PASS|FAIL) \|" "$OUT/results.md"; then
      LAUNDER=$((LAUNDER+1))
      sed -i -E "s/^\| $r \| (.*) \| (PASS|FAIL) \| (.*) \|$/| $r | \1 | INVALID | a verdict was computed from a dump the helper could not certify; see dump-stats.txt |/" "$OUT/results.md"
    fi
  done
fi
if [ "$LAUNDER" -gt 0 ]; then
  { echo; echo "INVALID RUN: $LAUNDER row(s) carried a verdict computed from a dump the helper could not certify; they are rewritten INVALID above. $(dump_stats)"; } | tee -a "$OUT/results.md"
  exit 2
fi
# A LEDGER THAT WAS NEVER WRITTEN IS NOT A LEDGER WITH NO FAILURES. grep -c prints 0 and exits 1 on a missing file, and
# the `|| true` below keeps that 0, so `[ "$BAD" = 0 ]` passed on a run whose results.md did not exist: the guard that
# exists to catch a failure was certifying a run that wrote nothing. The file is proven before its counts are read, and a
# missing one is the same verdict as a ledger of rows that measured nothing - exit 2, with the sentence that says so.
if [ ! -s "$OUT/results.md" ]; then
  echo "NO LEDGER: $OUT/results.md was never written or is empty, so there is nothing to count; this run measured nothing and is not a run with no failures"
  exit 2
fi
BAD=$(grep -c '| FAIL |' "$OUT/results.md" || true)
EMPTY=$(grep -cE '\| SKIP \||\| MANUAL \| NO-SIGNAL:|\| INVALID \|' "$OUT/results.md" || true)
echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY"
[ "$BAD" = 0 ] || exit 1
[ "$EMPTY" = 0 ] || exit 2
