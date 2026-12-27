#!/usr/bin/env bash
# input_checked_selftest.sh - the input watch is transparent, narrow, and says which command it is talking about.
#
# THREE THINGS ARE PROVEN HERE, in the order the patch was allowed:
#   1. TRANSPARENCY. Every case runs the same command with the wrapper and without it (`command adb`, the real binary)
#      and requires stdout, stderr and exit status byte-identical. A wrapper over 931 call sites that changes one exit
#      status would turn them into 931 differently-broken sites, and nobody would see it.
#   2. NARROWNESS. Only rc 255 with the device's own parse exception is REFUSED. A transient non-zero is recorded and
#      named and flips nothing, because 445 of the unchecked sites are retry loops that recover.
#   3. THE WRITER'S REFUSAL NAMES THE COMMAND. A row written through res() after a refused command is NO-SIGNAL, and its
#      evidence carries the command, the rc and the device's words - not "an input command was refused".
#
# The fake device answers by the command it is given, and the case that must be able to fail is the last one: with the
# refusal branch deleted from res(), the same run writes a verdict instead, and this test says so.

set -u
ROOT=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/out"
cat > "$TMP/bin/adb" <<'SH'
#!/usr/bin/env bash
case "$*" in
  *"keycombination"*)
     n=0; seen=0
     for a in "$@"; do
       if [ "$seen" = 1 ]; then n=$((n+1)); fi
       if [ "$a" = "keycombination" ]; then seen=1; fi
     done
     if [ "$n" -lt 2 ]; then echo "java.lang.IllegalArgumentException: KeyCombination must contain at least 2 keys" >&2; echo "partial"; exit 255; fi
     echo "sent"; exit 0 ;;
  *"input text"*)        echo "java.lang.IllegalArgumentException: text takes one argument" >&2; exit 255 ;;
  *"keyevent $KC_RIGHT"*)       echo "sent"; echo "a warning on stderr" >&2; exit 0 ;;
  *transient*)           echo "flaky" >&2; exit 1 ;;
  *devices*)             echo "List of devices attached"; exit 0 ;;
  *logcat*)              echo "streamed"; exit 0 ;;
  *)                     echo "adb-fallback"; exit 0 ;;
esac
SH
chmod +x "$TMP/bin/adb"
PATH="$TMP/bin:$PATH"; export PATH
OUT=$TMP/out; export OUT
# THE CODES ARE NAMED, NOT TYPED. `right` is DPAD_RIGHT (22). The refused case sends a keycombination of ONE key and 22 is
# the key the device rejects, so the value is the subject of the test - but a bare number at every call site is exactly
# what the keycode check exists to stop, so the code is written once here under the name the other rows use.
declare -A K=([right]=22)
KC_RIGHT=${K[right]}
export KC_RIGHT

# THE SABOTAGE SWITCH. SABOTAGE=1 turns the watch off for the whole run, so the case that requires a refused command to
# read NO-SIGNAL writes PASS and this file exits 1. A self-test whose cases cannot be flipped is a green that proves
# nothing, and every other shell self-test in this tree has the same switch.
if [ "${SABOTAGE:-0}" = 1 ]; then KP_INPUT_WATCH_OFF=1; fi
export KP_INPUT_WATCH_OFF

. "$ROOT/lib/input_checked.inc.sh" "$ROOT/lib/row_evidence.inc.sh"

PASS=0; FAILED=0
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$(dirname "$0")/lib/doc_open.inc.sh"   # PKG: anr_frame_re() builds its pattern from the package name
. "$(dirname "$0")/lib/anr.inc.sh"      # crashed()/_anr_tap_text(): what row_cells.inc.sh and screen.inc.sh call
. "$(dirname "$0")/lib/dump.inc.sh"   # DUMP_REASON: row_cells.inc.sh reads the reason dump() left behind, so the lib that assigns it is sourced here too
ok() { if [ "$2" = 1 ]; then printf '  ok   %s\n' "$1"; PASS=$((PASS+1)); else printf '  FAIL %s - %s\n' "$1" "$3"; FAILED=$((FAILED+1)); fi; }

same() { # args -> 1 when the wrapper's streams and status equal the real binary's
  local o1=$TMP/o1 e1=$TMP/e1 o2=$TMP/o2 e2=$TMP/e2 r1 r2
  adb "$@" >"$o1" 2>"$e1"; r1=$?
  command adb "$@" >"$o2" 2>"$e2"; r2=$?
  cmp -s "$o1" "$o2" && cmp -s "$e1" "$e2" && [ "$r1" = "$r2" ]
}

# --- 1. transparency, on each shape the tree actually sends ---------------------------------------------------------
same shell input keycombination $KC_RIGHT; ok 'a refused command: stdout, stderr and rc identical' "$([ $? = 0 ] && echo 1 || echo 0)" "streams or status differ"
same shell input keyevent $KC_RIGHT;      ok 'a successful input: stdout, stderr and rc identical' "$([ $? = 0 ] && echo 1 || echo 0)" "streams or status differ"
same shell input transient;        ok 'a transient failure: stdout, stderr and rc identical' "$([ $? = 0 ] && echo 1 || echo 0)" "streams or status differ"
same devices;                      ok 'a non-input command: passed through untouched' "$([ $? = 0 ] && echo 1 || echo 0)" "streams or status differ"
same logcat -v threadtime;         ok 'a streaming command: passed through untouched' "$([ $? = 0 ] && echo 1 || echo 0)" "streams or status differ"
same -s emulator-5554 shell input keyevent $KC_RIGHT
ok 'a serial in the argv: still an input command, still identical' "$([ $? = 0 ] && echo 1 || echo 0)" "streams or status differ"

# --- 2. narrowness --------------------------------------------------------------------------------------------------
ok 'the refused command set INPUT_REFUSED with the device words' \
   "$(case "$INPUT_REFUSED" in *'rc=255'*"keycombination $KC_RIGHT"*'KeyCombination must contain at least 2 keys'*) echo 1;; *) echo 0;; esac)" \
   "INPUT_REFUSED='$INPUT_REFUSED'"
ok 'the transient failure did NOT set it' "$(case "$INPUT_REFUSED" in *transient*) echo 0;; *) echo 1;; esac)" "INPUT_REFUSED='$INPUT_REFUSED'"
ok 'the failures file holds the transient and not the success' \
   "$([ -f "$OUT/input-failures.txt" ] && grep -q transient "$OUT/input-failures.txt" && ! grep -q 'keyevent 22' "$OUT/input-failures.txt" && echo 1 || echo 0)" \
   "file: $(cat "$OUT/input-failures.txt" 2>/dev/null | tr '\n' ' ')"

# --- 3. the single-argument spelling is caught too -------------------------------------------------------------------
# A FRESH SUBSHELL, because the first refusal wins in one process: unsetting the name in a subshell inherits the parent's
# copy, so the state is reset before the lib is sourced again.
( INPUT_REFUSED=""; INPUT_REFUSED_WHY=""; INPUT_FAILED=0
  . "$ROOT/lib/input_checked.inc.sh" "$ROOT/lib/row_evidence.inc.sh"
  adb shell "input text 'x'" >/dev/null 2>&1
  printf '%s' "$INPUT_REFUSED" > "$TMP/ref-one-arg" )
ok 'the one-argument spelling `adb shell "input text ..."` is checked' \
   "$(grep -q 'input text' "$TMP/ref-one-arg" && echo 1 || echo 0)" "INPUT_REFUSED='$(cat "$TMP/ref-one-arg")'"

# --- 4. the writer's refusal, through the real emitter --------------------------------------------------------------
wd="$TMP/writer"; mkdir -p "$wd"; : > "$wd/results.md"; : > "$wd/logcat-full.txt"
cat > "$wd/run.sh" <<'EOS'
set -u
OUT="$1"
. "tools/qa/lib/row_cells.inc.sh"
alive() { return 0; }; crashed() { return 1; }
adb shell input keycombination $KC_RIGHT >/dev/null 2>&1 || true
res A-ROW "a feature" 1 "everything looked right"
EOS
( cd "$ROOT/../.." && PATH="$TMP/bin:$PATH" bash "$wd/run.sh" "$wd" >/dev/null 2>&1 )
row=$(grep '^| A-ROW ' "$wd/results.md" 2>/dev/null | head -1)
ok 'a row after a refused command is NO-SIGNAL, not PASS' "$(printf '%s' "$row" | grep -q '| NO-SIGNAL |' && echo 1 || echo 0)" "row: ${row:-missing}"
ok 'its evidence names the command, the rc and the device words' \
   "$(printf '%s' "$row" | grep -q "keycombination $KC_RIGHT" && printf '%s' "$row" | grep -q 'rc=255' && printf '%s' "$row" | grep -q 'KeyCombination must contain at least 2 keys' && echo 1 || echo 0)" \
   "row: ${row:-missing}"

# --- 5. the control: with the refusal branch gone, the same run writes a verdict --------------------------------------
cd2="$TMP/control"; mkdir -p "$cd2/lib"; : > "$cd2/results.md"; : > "$cd2/logcat-full.txt"
python3 - "$ROOT/lib/row_cells.inc.sh" "$cd2/lib/row_cells.inc.sh" <<'PYX'
import sys
s=open(sys.argv[1]).read()
i=s.find('  if [ -n "${INPUT_REFUSED_WHY:-}" ]; then')
j=s.find('  # A ROW AFTER A COLD START THAT NEVER ARRIVED HAS NO READING.')
assert i>0 and j>i, 'the refusal branch was not found to delete'
open(sys.argv[2],'w').write(s[:i]+s[j:])
PYX
cp "$ROOT/lib/row_cell_text.inc.sh" "$ROOT/lib/input_checked.inc.sh" "$ROOT/lib/row_evidence.inc.sh" "$cd2/lib/"
cat > "$cd2/run.sh" <<'EOS'
set -u
OUT="$1"
. "./lib/row_cells.inc.sh"
alive() { return 0; }; crashed() { return 1; }
adb shell input keycombination $KC_RIGHT >/dev/null 2>&1 || true
res A-ROW "a feature" 1 "everything looked right"
EOS
( cd "$cd2" && PATH="$TMP/bin:$PATH" bash run.sh "$cd2" >/dev/null 2>&1 )
crow=$(grep '^| A-ROW ' "$cd2/results.md" 2>/dev/null | head -1)
ok 'the control (refusal branch deleted) writes PASS - so the branch is what changes the verdict' \
   "$(printf '%s' "$crow" | grep -q '| PASS |' && echo 1 || echo 0)" "control row: ${crow:-missing}"

echo "input_checked self-test: $PASS passed, $FAILED failed"
[ "$FAILED" = 0 ]
