#!/usr/bin/env bash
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
#   - the CARET LINE, which the buffer carries and a fresh document does not: the marker is typed on line 1 and two
#     Enters leave the caret on line 3, so a restored EMPTY document would come back on Ln 1 and fail.
# RCLOSE-CLEAN is the control in the other direction: a clean tab must come back CLEAN, so a restore that painted the
# dirty mark on everything would fail here instead of passing RCLOSE-DIRTY. RCLOSE-EMPTY is the negative control for
# the command itself: with nothing remembered, Ctrl+Shift+T must open nothing, and a command that fell back to
# reopening a path would add a tab and fail.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP - the shapes tools/qa/lib/row_cells.inc.sh writes, so ledger_collect, manual_guard
# and the census read one vocabulary. A row that measured nothing is MANUAL with 'NO-SIGNAL:' at the front of its
# evidence; a row whose dump was never obtained is INVALID; both make the run exit 2 rather than green. The run exits 1
# only for a red that is the product's. Every row this script intends to write is listed in ROWS, a row that never got
# written becomes a SKIP with a reason, and the file carries a population line.
#
# The stack is capped at ten closes and refuses any buffer over a million characters (ClosedTabs.kt); these rows do not
# measure the cap, which is ClosedTabsTest's job - a device row for it would be ten closes of ceremony for something a
# pure test asserts exactly.

ROWS="RCLOSE-ARM RCLOSE-DIRTY RCLOSE-CLEAN RCLOSE-EMPTY"
# THE HARNESS ROWS ARE PART OF THIS SCRIPT'S POPULATION. env_precondition kvm adb writes ENV-KVM and ENV-ADB
# into the same results.md, so a population line that counted only the feature rows read 4 declared against 6
# written - the defect row_population_check names from the other side. They are listed here, and the include is
# sourced as `$(dirname "$0")/lib/...` because that is the form the checker reads the probe mapping through.
PROBE_ROWS="ENV-KVM ENV-ADB"
ALL_ROWS="$PROBE_ROWS $ROWS"

APK=$1; OUT=${2:-reopen-out}; PKG=app.keyport.ide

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
declare -A K=([n]=42 [t]=48 [w]=51 [right]=22)
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl()  { kc $CTRL ${K[$1]}; }
cshift(){ kc $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof $PKG >/dev/null; }

# The screen as text nodes, one per line. A row's every claim is read from here, and a dump that was not certified
# never reaches a claim: rowdump writes the row INVALID and returns non-zero.
screen() { dump_to "$1" || return 1; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
rowdump() { # id dumpname what -> the screen's text on stdout, or the row written INVALID and a non-zero status
  local id=$1 name=$2 what=$3 t
  dump_row "$id"
  if t=$(screen "$name"); then printf '%s\n' "$t"; return 0; fi
  resx "$id" "$what" "$name" "$(dump_reason)"
  return 1; }

# INVALID IS ITS OWN VERDICT, and it is written here rather than sourced: row_cells.inc.sh carries res and resn, and a
# script that calls a resx it never defined ends the block with "command not found" instead of failing (helper_defs_check
# says exactly that). Same body as term_text_rows.sh's, for the same reason.
# resn IS DEFINED HERE, not sourced: row_cells.inc.sh carries res and resm, and a script that calls a resn it never
# defined ends its block with "command not found" instead of writing a NO-SIGNAL row (helper_defs_check says so). Same
# body as term_text_rows.sh's.
resn() { # id what reason -> the row measured nothing; this is NOT a product failure and NOT a pass
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || { dump_last_ok && r=FAIL; }; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $3 |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL: $3"; row_window_close; }
resx() { # id what dumpname reason -> the screen was never obtained
  local r=INVALID
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | INVALID: the dump $3 could not be certified - $4 |" >> "$OUT/results.md"; echo "$1 $r $3 $4"; row_window_close; }

# The status line's caret, 'Ln 3, Col 1', as the editor prints it. Empty when the status bar is not on screen.
caret_of() { printf '%s\n' "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# How many tab-strip entries carry this name, dirty mark or not. Counted with -o because the strip is one node per tab.
tabs_named() { printf '%s\n' "$1" | grep -o 'untitled\.txt' | wc -l; }
dirty_tab() { printf '%s\n' "$1" | grep -qxF -- '● untitled.txt' && echo 1 || echo 0; }

# A strip reset between rows. Every reopen row counts the tabs it made, and the row before it leaves one behind: without
# this, RCLOSE-CLEAN saw two tabs - the dirty one RCLOSE-DIRTY restored and its own clean one - and failed on a strip
# that was correct (run 50556391191, clean2.xml). Two Ctrl+W per tab (arm, then discard) closes whatever is open.
strip_reset() {
  local i=0
  while [ "$i" -lt 8 ]; do ctrl w; sleep 0.6; i=$((i+1)); done
  sleep 1
}
# THE CARET THE ROWS ASSERT IS A PRECONDITION, NOT A WISH. Two Enters on a fresh tab are supposed to leave the caret on
# line 3, and on 50556391191 they did not land at all: the buffer stayed one line and RCLOSE-DIRTY read Ln 1 Col 17 and
# failed a build that had restored exactly the caret it was given. So the fixture is built, then MEASURED, and a row
# whose fixture never reached the lines it needs says NO-SIGNAL with the caret it got instead of judging the product.
three_lines() { # -> 0 when the buffer behind the given dump has at least three lines
  local c l
  c=$(caret_of "$1"); l=${c#Ln }; l=${l%%,*}
  [ -n "$l" ] && [ "$l" -ge 3 ] 2>/dev/null
}
fresh clear; sleep 2

# ---- RCLOSE-ARM: the first Ctrl+W on a modified tab must NOT close it. A build that closed on the first press would
# ---- discard the buffer with no warning, and this row is what says the guard ran before the close it guards.
NONCE=$(date +%s)
strip_reset
ctrl n; sleep 1
txt "RCLOSE$NONCE"; sleep 1
key enter; key enter; sleep 1
if S=$(rowdump RCLOSE-ARM arm "one Ctrl+W on a modified tab leaves it open"); then
  BEFORE=$(caret_of "$S")
  if ! three_lines "$S"; then
    # A second way to move the caret down, so one input path failing does not decide the run.
    kc $CTRL 66; kc $CTRL 66; sleep 1
    if S=$(rowdump RCLOSE-ARM arm1b "the fixture after two more line inserts"); then
      BEFORE=$(caret_of "$S")
    else
      S=""; BEFORE=""   # rowdump wrote this row INVALID; the close below would judge a screen it never read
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

# ---- RCLOSE-DIRTY: the second Ctrl+W discards; Ctrl+Shift+T must bring the BUFFER back - dirty, and with its caret
# ---- where the close left it. A restored empty document reads Ln 1 Col 1, so the caret is what separates a restored
# ---- buffer from a fresh tab; the fixture's own line count is asserted first so the row cannot fail on its own setup.
if S=$(rowdump RCLOSE-DIRTY gone "the second Ctrl+W discards the tab"); then
  GONE=$(tabs_named "$S")
  if ! three_lines "$S"; then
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
        $([ "$GONE" = 0 ] && [ "$(dirty_tab "$S2")" = 1 ] && { [ "$AFTER" = "$WANT" ] || { [ -n "$WANT_NEXT" ] && [ "$AFTER" = "$WANT_NEXT" ]; }; } && echo 1 || echo 0) \
        "tab present before restore=$GONE (0 = the discard really removed it); caret before the close '$WANT'; after restore dirty=$([ "$(dirty_tab "$S2")" = 1 ] && echo yes || echo no), caret '$AFTER' (a restored empty document reads Ln 1, Col 1); gone.xml back.xml"
    fi
  fi
fi

# ---- RCLOSE-CLEAN: the control in the other direction, on a strip of its own. A clean tab closed once and restored must
# ---- come back CLEAN - the dirty mark in RCLOSE-DIRTY has to be the entry's, not something the restore paints.
strip_reset
ctrl n; sleep 1
if S=$(rowdump RCLOSE-CLEAN clean0 "a fresh clean tab on an empty strip"); then
  ctrl w; sleep 1
  if S1=$(rowdump RCLOSE-CLEAN clean1 "the clean tab after one Ctrl+W"); then
    CLEAN_GONE=$(tabs_named "$S1")
    cshift t; sleep 2
    if S2=$(rowdump RCLOSE-CLEAN clean2 "the clean tab after Ctrl+Shift+T"); then
      res RCLOSE-CLEAN "a clean tab comes back clean, so the dirty mark in RCLOSE-DIRTY is the entry's" \
        $([ "$CLEAN_GONE" = 0 ] && [ "$(tabs_named "$S2")" = 1 ] && [ "$(dirty_tab "$S2")" = 0 ] && echo 1 || echo 0) \
        "tabs before the restore=$CLEAN_GONE; after restore tabs=$(tabs_named "$S2") (the strip was reset first, so 1 is the restored tab alone) dirty=$([ "$(dirty_tab "$S2")" = 1 ] && echo yes || echo no); clean1.xml clean2.xml"
    fi
  fi
fi

# ---- RCLOSE-EMPTY: the negative control. Both entries above have been consumed, so the stack is empty and the chord
# ---- must open nothing. A command that fell back to reopening a path - the shortcut this feature exists to replace -
# ---- would add a tab here and fail.
if S=$(rowdump RCLOSE-EMPTY empty0 "the screen before a chord with nothing remembered"); then
  N0=$(tabs_named "$S"); C0=$(caret_of "$S")
  cshift t; sleep 2
  if S1=$(rowdump RCLOSE-EMPTY empty1 "the screen after Ctrl+Shift+T with nothing remembered"); then
    N1=$(tabs_named "$S1"); C1=$(caret_of "$S1")
    res RCLOSE-EMPTY "with nothing remembered, Ctrl+Shift+T opens nothing" \
      $([ "$N1" = "$N0" ] && [ "$C1" = "$C0" ] && echo 1 || echo 0) \
      "tabs before=$N0 after=$N1; caret before '$C0' after '$C1'; empty0.xml empty1.xml"
  fi
fi

kill $LCPID 2>/dev/null

# POPULATION, stated before the verdicts are read.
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

# A dump failure voids only its own row (rowdump writes it INVALID). What voids the RUN is a verdict computed from a
# screen the helper could not certify - the backstop for a row added later that reads a dump outside rowdump.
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
BAD=$(grep -c '| FAIL |' "$OUT/results.md" || true)
EMPTY=$(grep -cE '\| SKIP \||\| MANUAL \| NO-SIGNAL:|\| INVALID \|' "$OUT/results.md" || true)
echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY"
[ "$BAD" = 0 ] || exit 1
[ "$EMPTY" = 0 ] || exit 2
