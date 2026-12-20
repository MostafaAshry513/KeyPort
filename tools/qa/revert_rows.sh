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
# so no dump can show what the buffer holds. Every claim here is read from the FILE instead: after the revert the tab is
# saved with Ctrl+S and the bytes are read back off the device with adb exec-out cat. If the buffer holds the disk
# text, the file after the save is exactly the fixture; if it still holds the edits, the marker is in the file. That is
# a claim about the buffer, not about a tab being on screen, and REVERT-ARM is the control that keeps it honest - the
# same save on an armed-but-not-reverted tab writes the marker, so REVERT-DONE cannot pass by saving something that
# was never reverted.
#
# REVERT-REFUSE is the second control: an untitled tab has no file, so the command must refuse and leave the buffer
# alone - the tab is still there and still dirty after two runs, which a refusal that quietly reverted would fail.
#
# NOT COVERED, and not claimed: the caret clamp and the refusal reasons for read-only, unwritable and remote tabs are
# asserted in RevertTest (JVM), not here; the arm being voided by an edit after the warning is also RevertTest's. This
# script measures the command end to end on a device, not every branch of it.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump
# was never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only. Every row this
# script intends to write is listed in ROWS, and the file carries a population line.

ROWS="REVERT-OPEN REVERT-ARM REVERT-DONE REVERT-REFUSE"
# THE HARNESS ROWS ARE PART OF THIS SCRIPT'S POPULATION. env_precondition kvm adb writes ENV-KVM and ENV-ADB
# into the same results.md, so a population line that counted only the feature rows read 4 declared against 6
# written - the defect row_population_check names from the other side. They are listed here, and the include is
# sourced as `$(dirname "$0")/lib/...` because that is the form the checker reads the probe mapping through.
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
resx() { # id what dumpname reason -> the screen was never obtained
  local r=INVALID
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | INVALID: the dump $3 could not be certified - $4 |" >> "$OUT/results.md"; echo "$1 $r $3 $4"; row_window_close; }

# The fixture lives in the shared Downloads folder and is opened by a VIEW intent, the same way anr_stall_cell.sh opens
# one: the app's manifest takes content:// text files, and the grants make the tab savable so the buffer can be read back.
seed() { adb shell "printf '%s' '$2' > /sdcard/Download/$1"; sleep 1; }
disk() { adb exec-out cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
openfile() {
  adb shell am start -a android.intent.action.VIEW \
    -d "content://com.android.externalstorage.documents/document/primary%3ADownload%2F$1" \
    -t text/plain --grant-read-uri-permission --grant-write-uri-permission -n $PKG/.MainActivity >/dev/null 2>&1
  sleep 3; }
tab_of() { printf '%s\n' "$1" | grep -oE "(● )?$2" | head -1; }   # the tab strip's entry for this file, dirty mark included
dirty_of() { case "$1" in "● "*) echo 1;; *) echo 0;; esac; }

A=kp_revert_a.txt; B=kp_revert_b.txt; BASE_A=kp_revert_base_a; BASE_B=kp_revert_base_b
NONCE=$(date +%s)
seed "$A" "$BASE_A"; seed "$B" "$BASE_B"

fresh clear; sleep 2

# ---- REVERT-OPEN: the route. The file opens in a tab and the disk really holds the fixture - without both, every row
# ---- below would be judging a save of something that was never opened.
openfile "$A"
if S=$(rowdump REVERT-OPEN open "$A opens in a tab"); then
  T=$(tab_of "$S" "$A"); D=$(disk "$A")
  res REVERT-OPEN "$A opens in a tab and the disk holds the fixture" \
    $([ -n "$T" ] && [ "$D" = "$BASE_A" ] && echo 1 || echo 0) \
    "tab='$T'; disk='$D' expected '$BASE_A'; open.xml"
fi

# ---- REVERT-ARM: one run warns and changes NOTHING. Two readings, and the pair with REVERT-DONE is what discriminates:
# ---- this row alone cannot tell "armed" from "did nothing at all" - both leave the buffer alone - so it is written to
# ---- catch the one failure it can see, a command that reverts on the FIRST run without warning. It reads the tab's
# ---- dirty mark straight after the run (a revert would have cleared it) and then saves and finds the marker on disk.
txt "MARK$NONCE"; sleep 1
if S=$(rowdump REVERT-ARM typed "the marker typed into the tab"); then
  DIRTY_BEFORE=$(dirty_of "$(tab_of "$S" "$A")")
  palette_cmd 'Revert'
  if S1=$(rowdump REVERT-ARM armed "the tab right after one run"); then
    DIRTY_AFTER=$(dirty_of "$(tab_of "$S1" "$A")")
    ctrl s; sleep 2
    D=$(disk "$A")
    case "$D" in
      *"MARK$NONCE"*) ARM_OK=1;;
      *) ARM_OK=0;;
    esac
    res REVERT-ARM "one run of the command warns and leaves the buffer alone" \
      $([ "$DIRTY_BEFORE" = 1 ] && [ "$DIRTY_AFTER" = 1 ] && [ "$ARM_OK" = 1 ] && echo 1 || echo 0) \
      "tab dirty before the run=$DIRTY_BEFORE, right after it=$DIRTY_AFTER (a first run that reverted would clear it); file after a save contains the marker=$([ "$ARM_OK" = 1 ] && echo yes || echo no); disk='$D'; typed.xml armed.xml"
  fi
fi

# ---- REVERT-DONE: the second run reverts. The same save now writes exactly the fixture, which is the disk text coming
# ---- back into the buffer; REVERT-ARM is what makes this a claim about the revert rather than about saving.
openfile "$B"
if S=$(rowdump REVERT-DONE openb "$B opens in a tab"); then
  txt "MARK$NONCE"; sleep 1
  palette_cmd 'Revert'; palette_cmd 'Revert'
  ctrl s; sleep 2
  D=$(disk "$B")
  res REVERT-DONE "two runs bring the disk text back into the buffer" \
    $([ "$D" = "$BASE_B" ] && echo 1 || echo 0) \
    "file after two runs and a save='$D' expected exactly '$BASE_B'; a buffer that still held the marker would have written it; openb.xml"
fi

# ---- REVERT-REFUSE: an untitled tab has no file, so the command must refuse rather than throw the text away. The tab
# ---- is still there and still dirty after two runs; a refusal that reverted anything would clear the dirty mark.
ctrl n; sleep 1
txt "REFUSE$NONCE"; sleep 1
if S=$(rowdump REVERT-REFUSE untitled "an untitled tab with text in it"); then
  D0=$(dirty_of "$(tab_of "$S" untitled.txt)")
  palette_cmd 'Revert'; palette_cmd 'Revert'
  if S2=$(rowdump REVERT-REFUSE untitled2 "the untitled tab after two runs"); then
    D1=$(dirty_of "$(tab_of "$S2" untitled.txt)")
    res REVERT-REFUSE "an untitled tab is refused and keeps its text" \
      $([ "$D0" = 1 ] && [ "$D1" = 1 ] && echo 1 || echo 0) \
      "tab dirty before=$D0 after two runs=$D1 (a revert that went ahead would have left it clean or empty); untitled.xml untitled2.xml"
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
