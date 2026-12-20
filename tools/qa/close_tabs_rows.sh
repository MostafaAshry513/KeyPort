#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort close-tabs rows: File: Close Other Tabs (Ctrl+Alt+W) and File: Close All Tabs close a SET of tabs, once.
# Usage: close_tabs_rows.sh app-debug.apk outdir
#
# Why this script exists. closeActive() closes one tab, and the strip offers a per-tab X: tidying eight tabs on a phone
# was seven taps, and a modified tab costs two because of the closeArmed guard. The bulk commands only earn their name if
# they close several tabs in ONE press and if the press that discards work is a second one, so these rows measure both
# halves.
#
# THE WARNING IS A ROW, NOT A COMMENT. CT-ARM presses the chord once with a modified tab among the victims and requires
# ALL THREE TABS STILL PRESENT: a command that closed on the first press would have discarded that buffer with no
# warning, and would fail here.
#
# THE STACK IS WHAT MAKES IT SAFE, SO IT IS MEASURED TOO. CT-CLOSED requires the two closed tabs to be gone and then
# requires Ctrl+Shift+T twice to bring BOTH back by name - a bulk close that did not go through the closed-tab stack
# would leave them gone and fail.
#
# CT-ALL requires Close All to leave a usable app: one fresh tab (TabClose.reseed), not an editor with no document
# behind it that refuses typing.
#
# NOT COVERED, and not claimed: the victim ORDER, the arm being voided by an edit, and the reseed rule are TabCloseTest's
# (JVM). This script measures the commands end to end on three fixture tabs.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump was
# never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only.

ROWS="CT-OPEN CT-ARM CT-CLOSED CT-ALL"
PROBE_ROWS="ENV-KVM ENV-ADB"
ALL_ROWS="$PROBE_ROWS $ROWS"

APK=$1; OUT=${2:-close-tabs-out}; PKG=app.keyport.ide

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"

# ready.inc.sh's fresh() CALLS texts(), status() AND tapt(). lib_closure_check named all three missing the hour this
# driver landed (54 findings, 4 new) - without them fresh()'s cold-start wait and welcome dismissal die on "command not
# found" and every row here reads NO-SIGNAL while looking like a product answer. Same shape as save_all_rows and reopen_rows.
texts()  { screen "$1"; }
ctrl()   { kc $CTRL ${K[$1]}; }   # ready.inc.sh's fresh() sends Ctrl+N through this; same body as reopen_rows and save_all_rows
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
declare -A K=([p]=44 [t]=48 [w]=51 [enter]=66)
kc()    { adb shell input keycombination "$@"; sleep 1; }
calt()  { kc $CTRL $ALT ${K[$1]}; }
cshift(){ kc $CTRL $SHIFT ${K[$1]}; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof $PKG >/dev/null; }
palcmd() { cshift p; txt "$1"; sleep 1; key enter; sleep 2; }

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
texts_of() { grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
prefix_of() { printf '%s' "$1" | cut -c1-8; }
editor_up() { printf '%s\n' "$1" | grep -qE 'Ln [0-9]+, Col'; }
has() { printf '%s\n' "$1" | grep -qF -- "$(prefix_of "$2")" && echo 1 || echo 0; }
openfile() { # name -> 0 when the editor is up with that file's tab; OPENDUMP names the dump that showed it
  local name=$1 u id i T
  u="content://com.android.externalstorage.documents/document/primary%3ADownload%2F$name"
  adb shell am start -a android.intent.action.VIEW -d "$u" -t text/plain \
    --grant-read-uri-permission --grant-write-uri-permission -n $PKG/.MainActivity >/dev/null 2>&1
  for i in $(seq 1 10); do
    sleep 1
    if dump_to "opened-a-$name" 2>/dev/null; then
      T=$(texts_of "opened-a-$name")
      if editor_up "$T" && [ "$(has "$T" "$name")" = 1 ]; then OPENDUMP="opened-a-$name"; return 0; fi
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
        if editor_up "$T" && [ "$(has "$T" "$name")" = 1 ]; then OPENDUMP="opened-b-$name"; return 0; fi
      fi
    done
  fi
  OPENDUMP="opened-a-$name"
  return 1
}

A=kp_close_a.txt; B=kp_close_b.txt; C=kp_close_c.txt
NONCE=$(date +%s)
seed "$A" "close_base_a"; seed "$B" "close_base_b"; seed "$C" "close_base_c"
fresh clear; sleep 2

# ---- CT-OPEN: three fixture tabs, and the FIRST one modified so the warning has something to warn about. C is opened
# ---- last, so it is the active tab and the one Close Others must keep.
if openfile "$A"; then txt "DIRTY$NONCE"; sleep 1; else OPEN_FAIL=1; fi
openfile "$B" || OPEN_FAIL=1
openfile "$C" || OPEN_FAIL=1
if [ -n "${OPEN_FAIL:-}" ]; then
  resn CT-OPEN "three fixture tabs open, the first one modified" \
    "not every fixture opened by VIEW intent or the MediaStore route, so Close Others has no set to close ($OPENDUMP.xml)"
else
  if S=$(rowdump CT-OPEN three "three fixture tabs"); then
    HA=$(has "$S" "$A"); HB=$(has "$S" "$B"); HC=$(has "$S" "$C")
    res CT-OPEN "three fixture tabs open, the first one modified" \
      $([ "$HA" = 1 ] && [ "$HB" = 1 ] && [ "$HC" = 1 ] && echo 1 || echo 0) \
      "tabs present: $A=$HA $B=$HB $C=$HC (C is active, so it is the one Close Others keeps); a marker was typed into $A, which is a victim; three.xml"
  fi
fi

# ---- CT-ARM: one press with a modified tab among the victims closes NOTHING. A command that closed on the first press
# ---- would have discarded that buffer without a warning.
calt w; sleep 2
if S=$(rowdump CT-ARM armed "the strip after one Ctrl+Alt+W"); then
  HA=$(has "$S" "$A"); HB=$(has "$S" "$B"); HC=$(has "$S" "$C")
  res CT-ARM "one press warns and closes nothing when a modified tab is in the way" \
    $([ "$HA" = 1 ] && [ "$HB" = 1 ] && [ "$HC" = 1 ] && echo 1 || echo 0) \
    "after one press: $A=$HA $B=$HB $C=$HC (all three must survive; a first press that closed would fail here); armed.xml"
fi

# ---- CT-CLOSED: the second press closes the other two and keeps the active tab, and the closed ones come back from the
# ---- stack - Ctrl+Shift+T twice must restore both by name.
calt w; sleep 2
if S=$(rowdump CT-CLOSED closed "the strip after the second Ctrl+Alt+W"); then
  HA=$(has "$S" "$A"); HB=$(has "$S" "$B"); HC=$(has "$S" "$C")
  cshift t; sleep 2; cshift t; sleep 2
  if S2=$(rowdump CT-CLOSED restored "the strip after two Ctrl+Shift+T"); then
    RA=$(has "$S2" "$A"); RB=$(has "$S2" "$B")
    res CT-CLOSED "the second press closes the others, keeps the active tab, and the stack restores them" \
      $([ "$HA" = 0 ] && [ "$HB" = 0 ] && [ "$HC" = 1 ] && [ "$RA" = 1 ] && [ "$RB" = 1 ] && echo 1 || echo 0) \
      "after the close: $A=$HA $B=$HB $C=$HC (only the active tab left); after two restores: $A=$RA $B=$RB (both back from the closed-tab stack); closed.xml restored.xml"
  fi
fi

# ---- CT-ALL: Close All Tabs leaves a usable app - one fresh tab, not an editor that refuses typing. Palette-only, as it
# ---- ships, so it is reached the way a user reaches it.
palcmd "File: Close All Tabs"
if S=$(rowdump CT-ALL all "the strip after Close All Tabs"); then
  HA=$(has "$S" "$A"); HB=$(has "$S" "$B"); HC=$(has "$S" "$C")
  NU=$(has "$S" "untitled.txt"); ED=$(editor_up "$S" && echo 1 || echo 0)
  res CT-ALL "Close All Tabs leaves one fresh tab to type in" \
    $([ "$HA" = 0 ] && [ "$HB" = 0 ] && [ "$HC" = 0 ] && [ "$NU" = 1 ] && [ "$ED" = 1 ] && echo 1 || echo 0) \
    "after Close All: $A=$HA $B=$HB $C=$HC (all closed); untitled tab=$NU; editor up=$ED (an empty window would read 0); all.xml"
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
