#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort save-all rows: File: Save All (Ctrl+Alt+S) saves every modified tab, not only the one in front.
# Usage: save_all_rows.sh app-debug.apk outdir
#
# Why this script exists. save() takes the active document, and autosave on a focus change skips remote tabs, read-only
# tabs and unwritable ones in silence, so with several tabs open a user had to visit each one. The command is only
# worth anything if it reaches the tab that is NOT in front, so that is what these rows measure: two fixture files are
# opened, a marker is typed into each, and after ONE chord BOTH files on disk must carry their marker.
#
# HOW THE BUFFER IS READ WITHOUT AN ACCESSIBILITY NODE. The code editor exposes no text node (only the terminal does), so
# every claim here is read from the FILE: type a marker, run the command, then adb exec-out cat the bytes back. A save
# writes whatever the buffer holds, so the file is a witness of the buffer - and the background tab's file is the one
# that proves the command walked the tabs.
#
# THE CONTROLS. SA2-SKIPS-UNTITLED types into an untitled buffer and requires it to stay DIRTY after Save All: a buffer
# with no name is skipped, never named and never saved to a guessed path. SA2-NOOP runs the command again with nothing
# modified and requires the bytes on disk to be identical, so a Save All that rewrote files regardless of their state
# would fail there.
#
# NOT COVERED, and not claimed: the remote mtime skip, the read-only and unwritable reasons, and the summary wording are
# asserted in SaveAllTest (JVM), not here - this script has no server and no read-only fixture. What it measures is the
# command end to end on two local tabs and one untitled buffer.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump was
# never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only.

ROWS="SA2-OPEN SA2-SAVES-ALL SA2-SKIPS-UNTITLED SA2-NOOP"
# THE HARNESS ROWS ARE PART OF THIS SCRIPT'S POPULATION, and the include is sourced as `$(dirname "$0")/lib/...`
# because that is the form row_population_check reads its probe mapping through.
PROBE_ROWS="ENV-KVM ENV-ADB"
ALL_ROWS="$PROBE_ROWS $ROWS"

APK=$1; OUT=${2:-save-all-out}; PKG=app.keyport.ide

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"

# ready.inc.sh's fresh() CALLS texts(), status() AND tapt(), AND THIS DRIVER DEFINED NONE OF THEM - lib_closure_check
# named it the hour it landed (53 findings, 3 new, all here). Without them fresh()'s cold-start wait and its welcome
# dismissal die on "command not found", exhaust their iterations and return the sentence every row then quotes, so every
# row in this file would have read NO-SIGNAL and looked like a product answer. Same shape as the reopen_rows fix: the
# driver supplies what the lib it sources needs.
texts()  { screen "$1"; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tapt() { # dumpname ERE : tap the centre of the node whose text matches, 1 when it is there
  dump_to "$1" >/dev/null 2>&1 || return 1
  _anr_tap_text "$OUT/$1.xml" "$2" || return 1
  sleep 1.5; return 0; }

. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"   # resn: the one shared NO-SIGNAL emitter, not a local copy
anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
. "$(dirname "$0")/lib/env_precondition.inc.sh"
env_precondition kvm adb || { kill $LCPID 2>/dev/null; exit 2; }

CTRL=113; SHIFT=59; ALT=57
declare -A K=([p]=44 [s]=47 [n]=42 [w]=51 [enter]=66)
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl()  { kc $CTRL ${K[$1]}; }
calt()  { kc $CTRL $ALT ${K[$1]}; }
cshift(){ kc $CTRL $SHIFT ${K[$1]}; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof $PKG >/dev/null; }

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

seed() { adb shell "printf '%s' '$2' > /sdcard/Download/$1"; sleep 1; }
disk() { adb exec-out cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
texts_of() { grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
prefix_of() { printf '%s' "$1" | cut -c1-8; }   # the strip truncates a long name with an ellipsis
editor_up() { printf '%s\n' "$1" | grep -qE 'Ln [0-9]+, Col'; }
named_tab() { printf '%s\n' "$1" | grep -qF -- "$(prefix_of "$2")"; }
dirty_tab() { printf '%s\n' "$1" | grep -qF -- "● $(prefix_of "$2")" && echo 1 || echo 0; }
# Opening is waited for and checked, the lesson from the revert rows: an intent that never lands must not become a
# verdict about a screen the row did not ask for.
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

A=kp_save_a.txt; B=kp_save_b.txt; BASE_A=kp_save_base_a; BASE_B=kp_save_base_b
NONCE=$(date +%s)
seed "$A" "$BASE_A"; seed "$B" "$BASE_B"
fresh clear; sleep 2

# ---- SA2-OPEN: two fixture files open, each with a marker typed into it. Without both tabs on screen the next row
# ---- would be measuring one tab and calling it a walk.
if ! openfile "$A"; then
  resn SA2-OPEN "two fixture files open with a marker in each" \
    "the first fixture never opened: neither the VIEW intent nor the MediaStore route put it on screen ($OPENDUMP.xml)"
else
  MA="MA$NONCE"; txt "$MA"; sleep 1
  if ! openfile "$B"; then
    resn SA2-OPEN "two fixture files open with a marker in each" \
      "the first fixture opened but the second never did, so Save All could not be shown to walk two tabs ($OPENDUMP.xml)"
  else
    MB="MB$NONCE"; txt "$MB"; sleep 1
    if S=$(rowdump SA2-OPEN two "both fixture tabs open"); then
      TA=$(named_tab "$S" "$A" && echo 1 || echo 0); TB=$(named_tab "$S" "$B" && echo 1 || echo 0)
      res SA2-OPEN "two fixture files open, a marker typed into each" \
        $([ "$TA" = 1 ] && [ "$TB" = 1 ] && echo 1 || echo 0) \
        "tab for $A=$TA, tab for $B=$TB; markers '$MA' and '$MB' typed; the second file is the active tab; two.xml"
    fi
  fi
fi

# ---- SA2-SAVES-ALL: one chord, and BOTH files on disk carry their marker. The file behind the active tab is the whole
# ---- point: saving only the tab in front would leave it without its marker.
calt s; sleep 3
DA=$(disk "$A"); DB=$(disk "$B")
case "$DA" in *"$MA"*) OKA=1;; *) OKA=0;; esac
case "$DB" in *"$MB"*) OKB=1;; *) OKB=0;; esac
res SA2-SAVES-ALL "one Ctrl+Alt+S saves every modified tab, not only the one in front" \
  $([ "$OKA" = 1 ] && [ "$OKB" = 1 ] && echo 1 || echo 0) \
  "file $A on disk='$DA' holds its marker=$OKA; file $B (the active tab)='$DB' holds its marker=$OKB; the background tab is $A"

# ---- SA2-SKIPS-UNTITLED: a buffer with no name is skipped, not named and not saved. Its dirty mark must survive the
# ---- command, and no new file may appear on disk for it.
ctrl n; sleep 1
MU="MU$NONCE"; txt "$MU"; sleep 1
if S=$(rowdump SA2-SKIPS-UNTITLED untitled "an untitled buffer with text in it"); then
  D0=$(dirty_tab "$S" untitled.txt)
  calt s; sleep 3
  if S1=$(rowdump SA2-SKIPS-UNTITLED untitled2 "the untitled buffer after Save All"); then
    D1=$(dirty_tab "$S1" untitled.txt)
    NAMED=$(adb shell "ls /sdcard/Download/ 2>/dev/null | grep -c 'untitled'" | tr -d '\r')
    res SA2-SKIPS-UNTITLED "an untitled buffer is skipped and left dirty, never named" \
      $([ "$D0" = 1 ] && [ "$D1" = 1 ] && [ "${NAMED:-0}" = 0 ] && echo 1 || echo 0) \
      "untitled tab dirty before=$D0 after=$D1 (a buffer saved to a guessed name would have gone clean); files named untitled* in Downloads=${NAMED:-?}; untitled.xml untitled2.xml"
  fi
fi

# ---- SA2-NOOP: with nothing modified, the command must not rewrite anything. Both files are read again and must be
# ---- byte-identical, so a Save All that saved regardless of state would fail here.
calt s; sleep 3
DA2=$(disk "$A"); DB2=$(disk "$B")
res SA2-NOOP "with nothing modified, Save All writes nothing" \
  $([ "$DA2" = "$DA" ] && [ "$DB2" = "$DB" ] && echo 1 || echo 0) \
  "$A unchanged=$([ "$DA2" = "$DA" ] && echo yes || echo no); $B unchanged=$([ "$DB2" = "$DB" ] && echo yes || echo no)"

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
