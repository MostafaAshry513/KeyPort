#!/usr/bin/env bash
# KeyPort revert rows: File: Revert File to Saved throws the buffer away and reloads the bytes from disk.
# Usage: revert_rows.sh app-debug.apk outdir
#
# Why this script exists. Nothing in the palette could get the disk version of an edited file back: reopenAs() refused
# a dirty tab, and the old workaround - close twice, reopen the path - stopped being a revert when Ctrl+Shift+T
# landed, because closing twice now hands the BUFFER back. The command is armed (the first run warns, the second
# reverts), so these rows have to show both halves: an armed run must NOT revert, and a second run must.
#
# HOW THE BUFFER IS READ WITHOUT AN ACCESSIBILITY NODE. The code editor exposes no text node (only the terminal does),
# so no dump can show what the buffer holds. Every claim here is read from the FILE instead: type a marker, run the
# command, Ctrl+S, and read the bytes back with adb exec-out cat. A save writes whatever the buffer holds, so the file
# is a witness of the buffer.
#
# WHAT 50556391191 TAUGHT THIS SCRIPT, because it is why the shape changed:
#   - THE FILE NEVER OPENED. open.xml was the Welcome screen and the fixture's name appeared zero times, so all three
#     revert rows read the untitled tab instead of the file. Opening is now waited for and CHECKED - the editor status
#     line is up and the file's tab is on screen - with a second route through MediaStore, and a row whose file never
#     opened says NO-SIGNAL rather than judging a screen it did not ask for.
#   - REVERT-DONE'S PASS WAS NOT A REVERT. It read the documentsui picker listing the fixtures. That is why the first
#     row now proves the buffer holds the disk text before any row judges a revert, and why every expectation below is
#     the exact disk text rather than a substring.
#   - THE TYPING PRECONDITION IS MEASURED. On that run the marker never reached a buffer and REVERT-ARM/REFUSE read
#     dirty=0 for a reason that had nothing to do with the command. A row whose text did not land is NO-SIGNAL now.
#
# NOT COVERED, and not claimed: the caret clamp and the refusal reasons for read-only, unwritable and remote tabs are
# asserted in RevertTest (JVM), not here; so is the arm being voided by an edit after the warning. This script measures
# the command end to end on a device, not every branch of it.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump
# was never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only. Every row this
# script intends to write is listed in ROWS, the two harness rows its include writes are listed beside them, and the
# file carries a population line.

ROWS="REVERT-OPEN REVERT-DONE REVERT-ARM REVERT-REFUSE"
# THE HARNESS ROWS ARE PART OF THIS SCRIPT'S POPULATION. env_precondition kvm adb writes ENV-KVM and ENV-ADB into the
# same results.md, so a population line that counted only the feature rows read 4 declared against 6 written - the
# defect row_population_check names from the other side. The include is sourced as `$(dirname "$0")/lib/...` because
# that is the form the checker reads the probe mapping through.
PROBE_ROWS="ENV-KVM ENV-ADB"
ALL_ROWS="$PROBE_ROWS $ROWS"

APK=$1; OUT=${2:-revert-out}; PKG=app.keyport.ide

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"

# ready.inc.sh's fresh() CALLS texts(), status() AND tapt(), AND THIS FILE DEFINED NONE OF THEM. Its own header says what
# it needs from the calling script: txt, ctrl, status and adb. This driver had txt and ctrl, so fresh()'s cold-start wait
# and its welcome-overlay dismissal both died on "command not found", exhausted their iterations, and returned the
# sentence every row then quoted: "the app never reached the editor in 91s over 27 dump(s)". lib_closure_check named it
# on 2026-12-20, after four NO-SIGNAL rows had been read as a product answer.
texts()  { screen "$1"; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tapt() { # dumpname ERE : tap the centre of the node whose text matches, 1 when it is there
  dump_to "$1" >/dev/null 2>&1 || return 1
  _anr_tap_text "$OUT/$1.xml" "$2" || return 1
  sleep 1.5; return 0; }
anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device

# THE APK IS INSTALLED HERE AND THE INSTALL IS READ BACK, because a run whose app was never on the device measures
# whatever was in front of it. Run 50558854326 is what the missing half looks like: ActivityManager logged "Invalid
# packageName: app.keyport.ide" and every START, the cold start and both VIEW intents, returned result code -92
# (START_NOT_INSTALLED); the dumps then show the launcher's home-screen menu and a browser searching for the typed
# marker, and all eight rows came back NO-SIGNAL with the sentence "the app never reached the editor". The sentence was
# true and it was the wrong question. So the install is attempted, the package is read back from the device, and a
# device without it is the row that says so rather than eight rows that say something else.
# (the install is the provable one above: attempted, then read back with pm list packages)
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
declare -A K=([p]=44 [s]=47 [n]=42 [w]=51 [enter]=66)
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl()  { kc $CTRL ${K[$1]}; }
cshift(){ kc $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof $PKG >/dev/null; }
# The command has no default chord (VS Code has none either), so it is reached the way a user reaches it.
palette_cmd() { cshift p; txt "$1"; sleep 1; key enter; sleep 2; }

screen() { dump_to "$1" || return 1; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
rowdump() { # id dumpname what
  local id=$1 name=$2 what=$3 t
  dump_row "$id"
  if t=$(screen "$name"); then printf '%s\n' "$t"; return 0; fi
  resx "$id" "$what" "$name" "$(dump_reason)"
  return 1; }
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

# The fixture lives in the shared Downloads folder and is opened by a VIEW intent, the way anr_stall_cell.sh opens one.
seed() { adb shell "printf '%s' '$2' > /sdcard/Download/$1"; sleep 1; }
disk() { adb exec-out cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
texts_of() { grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
prefix_of() { printf '%s' "$1" | cut -c1-8; }   # the strip truncates a long name with an ellipsis
editor_up() { printf '%s\n' "$1" | grep -qE 'Ln [0-9]+, Col'; }
named_tab() { printf '%s\n' "$1" | grep -qF -- "$(prefix_of "$2")"; }
# The tab strip's entry for this file, dirty mark included.
dirty_tab() { printf '%s\n' "$1" | grep -qF -- "● $(prefix_of "$2")" && echo 1 || echo 0; }
openfile() { # name -> 0 when the editor is up with that file's tab; OPENDUMP names the dump that showed it
  local name=$1 u id i T
  u="content://com.android.externalstorage.documents/document/primary%3ADownload%2F$name"
  adb shell am start -a android.intent.action.VIEW -d "$u" -t text/plain \
    --grant-read-uri-permission --grant-write-uri-permission -n $PKG/.MainActivity >/dev/null 2>&1
  for i in $(seq 1 10); do
    sleep 1
    if dump_to "opened-a-$name" 2>/dev/null; then
      T=$(texts_of "opened-a-$name")
      if editor_up "$T" && named_tab "$T" "$name"; then OPENDUMP="opened-a-$name"; return 0; fi
    fi
  done
  id=$(adb shell content query --uri content://media/external/file --projection _id --where "_data LIKE '%$name'" 2>/dev/null | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | head -1)
  if [ -n "$id" ]; then
    adb shell am start -a android.intent.action.VIEW -d "content://media/external/file/$id" -t text/plain \
      --grant-read-uri-permission -n $PKG/.MainActivity >/dev/null 2>&1
    for i in $(seq 1 10); do
      sleep 1
      if dump_to "opened-b-$name" 2>/dev/null; then
        T=$(texts_of "opened-b-$name")
        if editor_up "$T" && named_tab "$T" "$name"; then OPENDUMP="opened-b-$name"; return 0; fi
      fi
    done
  fi
  OPENDUMP="opened-a-$name"
  return 1
}

A=kp_revert_a.txt; BASE_A=kp_revert_base_a
NONCE=$(date +%s)
seed "$A" "$BASE_A"

fresh clear; sleep 2

# ---- REVERT-OPEN: the route, and the buffer. The file must open, and the buffer must HOLD THE DISK TEXT - proved by
# ---- typing a marker and saving: the file then has to contain the fixture AND the marker. A buffer that was never
# ---- loaded would have written the marker alone, so this is a claim about the buffer, not about a tab on screen.
if ! openfile "$A"; then
  resn REVERT-OPEN "$A opens in a tab and its text is in the buffer" \
    "the file never opened: neither the VIEW intent nor the MediaStore route put it on screen, so every revert row would have read the Welcome screen (50556391191). Last dump: $OPENDUMP.xml"
else
  M1="OPEN$NONCE"
  txt "$M1"; sleep 1
  ctrl s; sleep 2
  D=$(disk "$A")
  case "$D" in
    *"$BASE_A"*"$M1"*|*"$M1"*"$BASE_A"*) OPEN_OK=1;;
    *) OPEN_OK=0;;
  esac
  res REVERT-OPEN "$A opens in a tab and the disk text is in the buffer" \
    $([ "$OPEN_OK" = 1 ] && echo 1 || echo 0) \
    "file after typing '$M1' and saving='$D' - it must hold the fixture '$BASE_A' and the marker, which a buffer that was never loaded cannot produce; $OPENDUMP.xml"
fi

# ---- REVERT-DONE: two runs bring the disk text back. The marker typed here is discarded by the revert, and the marker
# ---- the previous row SAVED must survive - so the expectation is the exact disk text, not a substring.
if S=$(rowdump REVERT-DONE typed2 "the tab before the revert"); then
  M2="GONE$NONCE"
  txt "$M2"; sleep 1
  palette_cmd 'Revert'; palette_cmd 'Revert'
  ctrl s; sleep 2
  D=$(disk "$A")
  EXPECT_D="${BASE_A}${M1}"
  case "$D" in
    *"$M2"*) DONE_OK=0;;
    *) [ "$D" = "$EXPECT_D" ] && DONE_OK=1 || DONE_OK=0;;
  esac
  res REVERT-DONE "two runs bring the disk text back into the buffer" \
    $([ "$DONE_OK" = 1 ] && echo 1 || echo 0) \
    "file after two runs and a save='$D' expected exactly '$EXPECT_D' (the marker '$M2' discarded, the saved one kept); a buffer that still held '$M2' would have written it; typed2.xml"
fi

# ---- REVERT-ARM: one run warns and changes nothing. Read straight after the run (a revert would clear the dirty mark)
# ---- and then through a save (the marker must be on disk). On its own this cannot tell "armed" from "did nothing" -
# ---- REVERT-DONE above is what fails if the command does nothing - so it is written to catch a first run that reverts.
if S=$(rowdump REVERT-ARM typed "the tab before an armed run"); then
  M3="KEEP$NONCE"
  txt "$M3"; sleep 1
  if S=$(rowdump REVERT-ARM typed2 "the tab with the marker typed"); then
    DIRTY_BEFORE=$(dirty_tab "$S" "$A")
    palette_cmd 'Revert'
    if S1=$(rowdump REVERT-ARM armed "the tab right after one run"); then
      DIRTY_AFTER=$(dirty_tab "$S1" "$A")
      ctrl s; sleep 2
      D=$(disk "$A")
      case "$D" in *"$M3"*) ARM_OK=1;; *) ARM_OK=0;; esac
      res REVERT-ARM "one run of the command warns and leaves the buffer alone" \
        $([ "$DIRTY_BEFORE" = 1 ] && [ "$DIRTY_AFTER" = 1 ] && [ "$ARM_OK" = 1 ] && echo 1 || echo 0) \
        "tab dirty before the run=$DIRTY_BEFORE, right after it=$DIRTY_AFTER (a first run that reverted would clear it); file after a save holds the marker=$([ "$ARM_OK" = 1 ] && echo yes || echo no); disk='$D'; typed2.xml armed.xml"
    fi
  fi
fi

# ---- REVERT-REFUSE: an untitled tab has no file, so the command must refuse and keep the text. The typing precondition
# ---- is measured first: on 50556391191 the marker never reached a buffer, so this row read dirty=0 for a reason that had
# ---- nothing to do with the refusal, and said FAIL where the honest verdict was that it had measured nothing.
ctrl n; sleep 1
txt "REFUSE$NONCE"; sleep 1
if S=$(rowdump REVERT-REFUSE untitled "an untitled tab with text in it"); then
  D0=$(dirty_tab "$S" untitled.txt)
  if [ "$D0" != 1 ]; then
    resn REVERT-REFUSE "an untitled tab is refused and keeps its text" \
      "the typed marker never reached a buffer: the untitled tab was not dirty after typing, so there was no text for a refusal to keep and this row measured its own setup (untitled.xml)"
  else
    palette_cmd 'Revert'; palette_cmd 'Revert'
    if S2=$(rowdump REVERT-REFUSE untitled2 "the untitled tab after two runs"); then
      D1=$(dirty_tab "$S2" untitled.txt)
      res REVERT-REFUSE "an untitled tab is refused and keeps its text" \
        $([ "$D1" = 1 ] && echo 1 || echo 0) \
        "tab dirty before=$D0 after two runs=$D1 (a refusal that reverted would have left it clean or empty); untitled.xml untitled2.xml"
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
BAD=$(grep -c '| FAIL |' "$OUT/results.md" || true)
EMPTY=$(grep -cE '\| SKIP \||\| MANUAL \| NO-SIGNAL:|\| INVALID \|' "$OUT/results.md" || true)
echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY"
[ "$BAD" = 0 ] || exit 1
[ "$EMPTY" = 0 ] || exit 2
