#!/usr/bin/env bash
# unrun_rows_selftest.sh - the stop-time flush: every id a script declares gets a row, and none is invented.
#
# WHY THE FIXTURE IS A SCRIPT AND NOT A LIST. The flush reads declarations from a script's own emitter call sites, so the
# thing worth testing is what it does with a script: which ids it finds, which it leaves alone, and what it writes in a
# cell whose feature text is built at run time. A test that handed it a list would prove nothing about the reader.
#
# Exit 0 when every case passes, 1 when any fails.
set -u
# SABOTAGE=1 PUTS BACK THE FAULTS THIS FILE EXISTS FOR, so the cases can be shown to fail rather than asserted to pass.
# It is a hook the harness passes into the subshell that runs the flush, not a redefinition here: the flush runs in its own
# shell, so an override in this one would never reach it - which is how the first cut of this switch looked like it worked
# while the cases it was meant to break were passing.
SABOTAGE_HOOK=""
if [ "${SABOTAGE:-0}" = 1 ]; then
  SABOTAGE_HOOK='unrun_rows_flush() { local why=${1:-sabotage} id feat
    while IFS=$'"'"'\t'"'"' read -r id feat; do
      [ -n "$id" ] || continue
      precondition_row "$id" "${feat:-\$DYN_FEATURE}" "not run: $why"
    done < <(python3 "$(dirname "${BASH_SOURCE[0]}")/../unrun_rows.py" --script "${UNRUN_SCRIPT:-$0}" --results "$OUT/results.md" 2>/dev/null)
  }'
fi
# THE SCRIPT'S OWN DIRECTORY, NOT $0's. Invoked as `bash unrun_rows_selftest.sh` from tools/qa, $0 carries no path, so
# dirname is '.' and `cd ./../..` lands ABOVE the repository: the test then reads files that are not there and reports
# nine failures that belong to the caller's shell rather than to the library. Measured 2026-12-27: 13 passed from the
# repo root, 4 passed / 9 failed from tools/qa, identically on main and on a patched tree - so it was never the patch.
# BASH_SOURCE names the file this test lives in, and the python call twenty lines above already relies on it.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
cd "$HERE/../.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

# A fixture script that declares three rows: two literal features and one built at run time.
# THE FIXTURE DEFINES ITS OWN EMITTER, because the reader finds declarations by looking for the functions whose body
# appends to results.md. That is also the real shape in several scripts, where resn is defined per script rather than
# taken from a lib, so this case is the one that matters: a script's own emitter has to declare its rows.
cat > "$tmp/fixture_rows.sh" <<'FIX'
emit_row() { echo "| $1 | $2 | PASS | $3 |" >> "$OUT/results.md"; }
# THE FIXTURE ASSIGNS THE VARIABLE IT READS. A test that reads a variable nothing assigns is not testing what its name
# says: the unassigned-reads check caught this one, and the case below is only about a feature built at run time because
# this line makes it one.
DYN_FEATURE="a feature built at run time"
emit_row AAA-ONE "the first feature, declared here" ev1
emit_row AAA-TWO "the second feature, declared here" ev2
emit_row AAA-DYN "$DYN_FEATURE" ev3
FIX
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n| AAA-ONE | the first feature, declared here | PASS | ev1 |\n' > "$tmp/results.md"

run_flush() { # $1 = results path, $2 = script path -> writes to $1, stdout/stderr captured
  OUT=$(dirname "$1") UNRUN_SCRIPT="$2" SABOTAGE_HOOK="$SABOTAGE_HOOK" bash -c '
    set -u
    . tools/qa/lib/unrun_rows.inc.sh
    [ -n "$SABOTAGE_HOOK" ] && eval "$SABOTAGE_HOOK"
    unrun_rows_flush "the fixture never opened" "sp.py open as a Python document"
  ' 2>&1
}

# THE READ IS CHECKED BEFORE THE NUMBER IS JUDGED. A results.md that was never written and one written with nothing in it
# both give `wc -l` 0, and the subtraction then reports a row count nobody read - a fixture passing on the silence of a
# file that was not there. The check sits between the read and the arithmetic, it names the file rather than the number,
# and a REAL zero still passes: a ledger holding only its two header lines is a written ledger with no rows, which is a
# different fact from a file that is missing. (This is the shape the verdict reading guard refuses in the row scripts; its
# two rule sets do not reach a self-test's own ledger under $tmp, which is why the check is here by hand.)
ledger_rows() { # $1 = a results.md : prints its row count, or fails saying which file could not be read
  local f=$1 n
  [ -s "$f" ] || { echo "results.md was never written: $f is missing or empty, so a row count taken from it would be the silence of a file that was not there"; return 1; }
  # TABLE ROWS, NOT LINES. The flush now writes a `UNRUN <id>` machine line per unwritten id outside the table, so a
  # line count would report the machine lines as rows - the same "table lines are not rows" mistake the arm summary made.
  # `^|` NOT `^| `: the separator row is written both ways in this tree (`| --- | --- |` and `|---|`), and a pattern that
  # needs the space counts the second spelling as a data row. Header + separator are the two lines subtracted.
    # GREP 1 IS A LEGITIMATE ZERO AND GREP 2 IS A REFUSAL, and this is the selftest's own reader: an unreadable
  # file has to red here, not read as a ledger with no rows.
  n=$(grep -c '^|' "$f" 2>/dev/null); rc=$?
  case $rc in
    0) ;;
    1) n=0 ;;
    *) printf 'results.md could not be read (%s, grep exit %s)\n' "$f" "$rc" >&2; return 1 ;;
  esac
  [ "$n" -ge 2 ] || { echo "results.md holds $n table line(s), fewer than the header every ledger carries, so it was not written by the flush"; return 1; }
  printf '%d' $((n - 2))
}

out=$(run_flush "$tmp/results.md" "$tmp/fixture_rows.sh")
if ! rows=$(ledger_rows "$tmp/results.md"); then
  fail=$((fail+1)); echo "  FAIL the ledger the flush wrote could not be read, so the row counts below were never taken"; rows=0
fi
check 'the row already in the ledger is not written twice' "[ \"\$(grep -c '| AAA-ONE |' \"$tmp/results.md\")\" = 1 ]"
check 'the two ids the ledger was missing are written'     "[ \"$rows\" = 3 ]"
check 'each missing id carries its own declared feature'   "grep -q '| AAA-TWO | the second feature, declared here | MANUAL | NO-SIGNAL: not run: the fixture never opened |' \"$tmp/results.md\""
check 'a feature built at run time falls back to the caller sentence, never to \$VAR' \
      "grep -q '| AAA-DYN | sp.py open as a Python document | MANUAL |' \"$tmp/results.md\" && ! grep -q 'DYN_FEATURE' \"$tmp/results.md\""
check 'the flush says how many rows it wrote'              "case \"\$out\" in *'unrun rows: 2 declared id(s)'*) : ;; *) false ;; esac"

# A LEDGER THAT IS NOT THERE: nothing to write, and no claim of completeness.
out2=$(run_flush "$tmp/no-such-results.md" "$tmp/fixture_rows.sh")
check 'a missing ledger writes nothing and says nothing'   "[ -z \"\$out2\" ]"

# A SCRIPT THE READER CANNOT READ IS NOT AN EMPTY SET OF MISSING ROWS.
out3=$(run_flush "$tmp/results.md" "$tmp/no-such-script.sh")
check 'a reader that cannot read the script says so'       "case \"\$out3\" in *'could not say which ids are missing'*) : ;; *) false ;; esac"

# A SCRIPT WITH NO DECLARATIONS IS ALSO NOT A CLEAN LEDGER.
printf 'echo nothing\n' > "$tmp/empty_rows.sh"
out4=$(run_flush "$tmp/results.md" "$tmp/empty_rows.sh")
check 'a script that declares nothing is reported, not passed' "case \"\$out4\" in *'could not say which ids are missing'*) : ;; *) false ;; esac"

# A FLUSHED ROW MUST NOT READ AS A PLAIN NO-SIGNAL: the trap names the status and the script, so a reader can tell a row
# that never ran from a row that ran and measured nothing.
mkdir -p "$tmp/t2"; printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$tmp/t2/results.md"
out5=$(OUT="$tmp/t2" UNRUN_SCRIPT="$tmp/fixture_rows.sh" bash -c '
  set -u
  . tools/qa/lib/unrun_rows.inc.sh
  UNRUN_WHY="the fixture never opened"
  trap "unrun_rows_on_exit \"\$?\"" EXIT
  exit 2
' 2>&1)
check 'the exit trap names the status and the script in the cell' \
      "grep -q 'exit status 2, from the EXIT trap in fixture_rows.sh' \"$tmp/t2/results.md\""
if ! rows5=$(ledger_rows "$tmp/t2/results.md"); then
  fail=$((fail+1)); echo "  FAIL the ledger the exit trap wrote could not be read, so its row count was never taken"; rows5=0
fi
check 'and every declared id is in that ledger' "[ \"$rows5\" = 3 ]"

# A REAL ZERO PASSES AND A MISSING FILE DOES NOT - the two facts the subtraction could not tell apart.
: > "$tmp/empty.md"; printf '| id | feature | result | evidence |\n|---|---|---|---|\n' > "$tmp/header-only.md"
check 'a ledger with only its header reads 0 rows, and that is a written ledger' '[ "$(ledger_rows "$tmp/header-only.md")" = 0 ]'
check 'a ledger that was never written fails the read and says so' \
      '! ledger_rows "$tmp/missing.md" >/dev/null 2>&1 && ledger_rows "$tmp/missing.md" 2>&1 | grep -q "results.md was never written"'
check 'and an empty file is refused as not written, not counted as zero rows' \
      '! ledger_rows "$tmp/empty.md" >/dev/null 2>&1'

# A ROW THE SCRIPT ITSELF DECLARES CONDITIONAL IS NOT ONE THIS RUN OWED. r11a_hunk_rows.sh marks its two control rows
# `# conditional row: ... written only on the control build`, row_population_check honours that marker, and this flush did
# not - so on every fix build the trap invented both and told the ledger the script had "stopped before this row ran"
# when it had run to its end. Two readers of one declaration, disagreeing; the script's own marker is the rule.
cat > "$tmp/cond_rows.sh" <<'FIX'
emit_row() { echo "| $1 | $2 | PASS | $3 |" >> "$OUT/results.md"; }
# conditional row: CCC-COND - written only on the control build (EXPECT=stub), where the control asserts it
emit_row CCC-KEEP "a row every build writes" ev1
emit_row CCC-COND "a row only the control build writes" ev2
FIX
mkdir -p "$tmp/t3"; printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$tmp/t3/results.md"
OUT="$tmp/t3" UNRUN_SCRIPT="$tmp/cond_rows.sh" bash -c '
  set -u
  . tools/qa/lib/unrun_rows.inc.sh
  unrun_rows_flush "the fixture never opened"
' >/dev/null 2>&1
check 'a row the script declares conditional is not invented by the flush' "! grep -q 'CCC-COND' \"$tmp/t3/results.md\""
check 'and the row it does declare is still written' "grep -q '| CCC-KEEP |' \"$tmp/t3/results.md\""

# A SCRIPT THAT FINISHED DID NOT STOP. The cell used to say "the script stopped before this row ran (exit status 0)" - a
# contradiction that reads as a crash when what happened is that the script ran to its end without writing an id.
mkdir -p "$tmp/t4"; printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$tmp/t4/results.md"
OUT="$tmp/t4" UNRUN_SCRIPT="$tmp/fixture_rows.sh" bash -c '
  set -u
  . tools/qa/lib/unrun_rows.inc.sh
  trap "unrun_rows_on_exit \"\$?\"" EXIT
  exit 0
' >/dev/null 2>&1
check 'a clean exit says the script finished without writing the row' "grep -q 'finished without writing this row' \"$tmp/t4/results.md\""
check 'and it does not claim the script stopped' "! grep -q 'stopped before this row ran' \"$tmp/t4/results.md\""

echo "unrun_rows selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
