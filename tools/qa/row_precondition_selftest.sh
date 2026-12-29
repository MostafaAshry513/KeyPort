#!/usr/bin/env bash
# row_precondition_selftest.sh - the shared "could not reach its subject" row, tested on the four callers' own text.
#
# WHY IT TAKES THE BODIES FROM THE SCRIPTS. The point of lib/row_precondition.inc.sh is that the row shape is shared while
# the sentence stays the caller's. A test that retyped the sentence would pass after the caller's sentence changed, so each
# case extracts the function from the script's own file and runs that: the assertions below are about what the scripts in
# this tree write today, not about a copy of them.
#
# Exit 0 when every case passes, 1 when any fails.
set -u
cd "$(dirname "$0")/../.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { # description, command
  if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi
}
extract() { # file function -> the definition, by brace count, from the file itself
  python3 - "$1" "$2" <<'PY'
import re, sys
txt = open(sys.argv[1]).read()
m = re.search(r'(?m)^' + re.escape(sys.argv[2]) + r'\(\)\s*\{', txt)
if not m: sys.exit(1)
i = m.end() - 1; d = 0
for j in range(i, len(txt)):
    if txt[j] == '{': d += 1
    elif txt[j] == '}':
        d -= 1
        if d == 0:
            print(txt[m.start():j+1]); break
PY
}

# ---- 1. fold_mc_rows' res: "no document was open", the row the deletion batch leans on -------------------------------
d="$tmp/fold"; mkdir -p "$d"; : > "$d/results.md"; : > "$d/logcat-full.txt"
body=$(extract tools/qa/fold_mc_rows.sh res) || body=""
check "fold_mc_rows' res is the one in the file and it goes through precondition_row" 'printf "%s" "$body" | grep -q "precondition_row"'
printf '%s\n' "$body" > "$d/body.sh"
# SABOTAGE=1 RESTORES THE SHAPE THIS FILE EXISTS TO CATCH: the caller's own sentence is replaced by a different one,
# so the row the library writes is no longer the caller's and the assertion below must go red. The mutation harness
# needs every self-test to have a case that can be flipped - without one its green says nothing, which is what
# "no sabotage switch: this self-test has no case that can be flipped" reported for this file on run 49271441383.
DOCW_SABOTAGE=""; [ "${SABOTAGE:-0}" = 1 ] && DOCW_SABOTAGE="a sentence that is not the caller's"
cat > "$d/run.sh" <<EOS
set -u
OUT="$d"
. tools/qa/lib/row_precondition.inc.sh
alive() { return 0; }
crashed() { return 1; }
. "$d/body.sh"
DOCW="${DOCW_SABOTAGE:-the project did not open}"
res SP15 "a feature" 1 "see sp15.png"
EOS
# THE EVIDENCE FILE THE ROW NAMES EXISTS, so the case tests the sentence and not the missing-evidence marker:
# precondition_row appends that marker to any reason naming a file this run never wrote, and sp15.png is the
# artifact this case cites, and it is a real PNG because the evidence check reads the signature, the IHDR and
# the trailing IEND before it calls a file written. Without it the row is the right shape with a marker on it, and the assertion below
# would be measuring the marker instead of the caller's sentence.
printf %s "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==" | base64 -d > "$d/sp15.png"
bash "$d/run.sh" >/dev/null 2>&1
fold_row=$(grep '^| SP15 ' "$d/results.md" 2>/dev/null | head -1)
check "fold_mc_rows writes MANUAL NO-SIGNAL with its own sentence (row: ${fold_row:-missing})" \
  '[ "$fold_row" = "| SP15 | a feature | MANUAL | NO-SIGNAL: no document was open in the fixture (the project did not open), so this row measured nothing; see sp15.png |" ]'
check "and it is still one row of six fields" '[ "$(awk -F"|" "/^\\| SP15 /{print NF}" "$d/results.md")" = 6 ]'

# ---- 2. caret_rows: its rows go through the shared emitter, and it defines none of its own -----------------------------
# This case used to extract caret_rows' resn and assert its sentence. That body is gone (it now calls lib/rows.inc.sh's resn,
# which does the same work and two things more), so the case asserts the property that replaced it: the file defines no resn
# and sources the library that provides one. A fixture that kept extracting the old body would fail for the wrong reason.
# A COUNT THAT CANNOT BE READ IS NOT ZERO, AND HERE ZERO IS THE PASSING ANSWER. `|| true` on the grep left an empty count,
# `${caret_defines:-0}` turned it into 0, and `[ 0 = 0 ]` passed - so the self-test that exists to prove caret_rows defines
# no resn of its own would go green with caret_rows.sh unreadable. The read now keeps its failure: an empty count is named
# "unread" and neither check can pass on it.
caret_defines=$(grep -c '^resn()' tools/qa/caret_rows.sh 2>/dev/null)
caret_sources=$(grep -c '^[[:space:]]*\..*lib/rows.inc.sh' tools/qa/caret_rows.sh 2>/dev/null)
check "caret_rows defines no resn of its own (found ${caret_defines:-unread})" '[ "${caret_defines:-unread}" = 0 ]'
check "and it sources lib/rows.inc.sh, which provides one (found ${caret_sources:-unread})" '[ "${caret_sources:-unread}" = 1 ]'

# ---- 3. qa_touch's resn and resnc: MANUAL, and a harness-caused crash still reds --------------------------------------
d="$tmp/touch"; mkdir -p "$d"; : > "$d/results.md"; : > "$d/logcat-full.txt"
for fn in resn resnc; do
  body=$(extract tools/qa/qa_touch.sh "$fn") || body=""
  check "qa_touch's $fn is the one in the file and it goes through precondition_row" 'printf "%s" "$body" | grep -q "precondition_row"'
  printf '%s\n' "$body" > "$d/body-$fn.sh"
done
cat > "$d/run.sh" <<EOS
set -u
OUT="$d"
. tools/qa/lib/row_precondition.inc.sh
app_guard() { return 0; }
crash=1
crashed() { return \$crash; }
precondition_close() { win_advance; }
win_advance() { :; }
. "$d/body-resn.sh"
. "$d/body-resnc.sh"
resn Q1 "a feature" 0 "the flow never got as far"
crash=0
resnc Q2 "a feature" "the harness never launched the app"
EOS
bash "$d/run.sh" >/dev/null 2>&1
q1=$(grep '^| Q1 ' "$d/results.md" 2>/dev/null | head -1); q2=$(grep '^| Q2 ' "$d/results.md" 2>/dev/null | head -1)
check "qa_touch's resn is MANUAL with its reason (row: ${q1:-missing})" \
  '[ "$q1" = "| Q1 | a feature | MANUAL | NO-SIGNAL: the flow never got as far |" ]'
check "qa_touch's resnc keeps its crash FAIL and still says NO-SIGNAL (row: ${q2:-missing})" \
  '[ "$q2" = "| Q2 | a feature | FAIL | NO-SIGNAL: the harness never launched the app |" ]'

# ---- 4. persist_rows' resn: its own verdict, its own written-id set -------------------------------------------------
d="$tmp/persist"; mkdir -p "$d"; : > "$d/results.md"; : > "$d/logcat-full.txt"
body=$(extract tools/qa/persist_rows.sh resn) || body=""
check "persist_rows' resn is the one in the file and it goes through precondition_row" 'printf "%s" "$body" | grep -q "precondition_row"'
printf '%s\n' "$body" > "$d/body.sh"
cat > "$d/run.sh" <<EOS
set -u
OUT="$d"
. tools/qa/lib/row_precondition.inc.sh
WROTE=""
mark_written() { WROTE="\$WROTE\$1 "; }
adb() { return 0; }
alive() { return 0; }
crashed() { return 1; }
. "$d/body.sh"
resn P1 "a feature" "waiting on id=tab-save"
printf '%s' "\$WROTE" > "$d/wrote.txt"
EOS
bash "$d/run.sh" >/dev/null 2>&1
p1=$(grep '^| P1 ' "$d/results.md" 2>/dev/null | head -1)
check "persist_rows writes MANUAL with its waiting reason (row: ${p1:-missing})" \
  '[ "$p1" = "| P1 | a feature | MANUAL | NO-SIGNAL: waiting on id=tab-save |" ]'
check "and the row reaches this script's own mark_written (wrote: $(cat "$d/wrote.txt" 2>/dev/null))" \
  '[ "$(cat "$d/wrote.txt" 2>/dev/null)" = "P1 " ]'

# ---- 5. the hook itself: flattening, and the close a script may take over ---------------------------------------------
d="$tmp/hook"; mkdir -p "$d"; : > "$d/results.md"; : > "$d/logcat-full.txt"
cat > "$d/run.sh" <<EOS
set -u
OUT="$d"
. tools/qa/lib/row_precondition.inc.sh
closed=default
precondition_close() { closed=own; }
precondition_row H1 "a | feature" "captured | pipe"
precondition_row H2 "a feature" "\$(printf 'captured\nnewline')"
precondition_row H3 "a feature" "nothing to measure" FAIL
printf '%s\n' "\$closed" > "$d/closed.txt"
EOS
bash "$d/run.sh" >/dev/null 2>&1
check "a pipe in the feature and the reason still makes six fields" '[ "$(awk -F"|" "/^\\| H1 /{print NF}" "$d/results.md")" = 6 ]'
check "a newline in the reason does not become a second ledger line (three calls, $(grep -c "" "$d/results.md") line(s))" '[ "$(grep -c "" "$d/results.md")" = 3 ]'
check "the verdict argument is honoured and the evidence still says NO-SIGNAL" 'grep -q "^| H3 | a feature | FAIL | NO-SIGNAL: nothing to measure |$" "$d/results.md"'
check "a caller's own precondition_close runs instead of the default (closed: $(cat "$d/closed.txt" 2>/dev/null))" '[ "$(cat "$d/closed.txt" 2>/dev/null)" = "own" ]'

echo "row_precondition_selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
