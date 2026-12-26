#!/usr/bin/env bash
# table_selftest.sh - prove the aggregate's member row can go red about its own population.
#
# WHY THIS EXISTS
#   The aggregate compares each member's ledger against the ids its script declares. Until kp-153 that comparison ran
#   in a second pass and printed its verdict in a section BELOW the table, so a member that wrote 24 of its 27 rows
#   got a table row reading OK while the same step called it SHORT further down - and the row is what a reader looks
#   at. On 48718186345 the gap_rows member was exactly that. kp-153 moved the verdict into the row's POP cell.
#
#   Nothing guarded the property afterwards: a later edit to that table loop could put the lie back and the only
#   symptom would be a green run. This script runs the REAL block, extracted from the workflow, against fixture
#   ledgers, so the three readings the row has to produce are exercised on every push instead of on the run that
#   happens to have a short member.
#
# WHAT IT DOES NOT DO
#   It is not a second implementation of the comparison. The comparison is whatever the workflow block does; this
#   script only feeds it ledgers and reads the table it prints. The fixture scripts declare four ids each, and the
#   ledgers below carry three or four of them.
#
# USAGE
#   bash tools/qa/table_selftest.sh                  run from the repo root, against the real workflow
#   bash tools/qa/table_selftest.sh path/to/wf.yml   against another copy, which is how it is shown red on the block
#                                                    that preceded kp-153
# Exit 0 when every case behaves, 1 when one does not, 2 when the block could not be extracted or does not carry the
# POP cell - reaching nothing is not a pass.
set -u

SRC=${1:-.github/workflows/qa-full-gate.yml}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# ---- the real block, found by the step it belongs to ------------------------------------------------
start=$(grep -n '^ *- name: Aggregate (expected' "$SRC" | head -1 | cut -d: -f1)
if [ -z "${start:-}" ]; then
  echo "table_selftest: no '- name: Aggregate (expected' step in $SRC; the block this test exists for was not found"
  exit 2
fi
runline=$(awk -v s="$start" 'NR>s && $0 ~ /^ *run: \|$/ {print NR; exit}' "$SRC")
if [ -z "${runline:-}" ]; then
  echo "table_selftest: the aggregate step in $SRC has no 'run: |' block"
  exit 2
fi
# The body is indented two spaces past the `run:` key, and the file's own indentation is read rather than assumed.
indent=$(awk -v s="$runline" 'NR==s { match($0, /^ */); print RLENGTH }' "$SRC")
body=$((indent + 2))
awk -v s="$runline" -v n="$body" 'NR>s { if ($0 ~ "^ {"n"}") { sub("^ {"n"}",""); print } else if ($0 ~ /^[[:space:]]*$/) { print "" } else exit }' "$SRC" > "$tmp/step.sh"

# It has to be the block that judges population, and it has to have the POP cell the test reads.
grep -q 'row_population_check.py --index' "$tmp/step.sh" || { echo "table_selftest: the extracted block does not run row_population_check.py --index; it is not the block this test exists for"; exit 2; }
grep -q '^EXPECTED=' "$tmp/step.sh" || { echo "table_selftest: the extracted block has no EXPECTED= line to point at the fixture members"; exit 2; }

# The real list names 14 jobs whose ledgers do not exist here. The fixture members take their place.
sed -i 's/^EXPECTED=".*"$/EXPECTED="aa_rows.sh bb_rows.sh"/' "$tmp/step.sh"
grep -qx 'EXPECTED="aa_rows.sh bb_rows.sh"' "$tmp/step.sh" || { echo "table_selftest: EXPECTED could not be pointed at the fixture members"; exit 2; }

# ---- the fixture: two members, four declared ids each ----------------------------------------------
cp -r tools "$tmp/tools"
cat > "$tmp/tools/qa/aa_rows.sh" <<'EOS'
#!/usr/bin/env bash
OUT=${1:-out}
res() { echo "| $1 | $2 | PASS | e |" >> "$OUT/results.md"; }   # $2 in the row, so the fixture emitter reads the two arguments its call sites pass
res A1 "one"
res A2 "two"
res A3 "three"
res A4 "four"
EOS
sed 's/\bA\([1-4]\)\b/B\1/g' "$tmp/tools/qa/aa_rows.sh" > "$tmp/tools/qa/bb_rows.sh"
mkdir -p "$tmp/res/results-aa_rows.sh" "$tmp/res/results-bb_rows.sh"
HDR='| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |'
printf '%s\n| A1 | x | PASS | e |\n| A2 | x | PASS | e |\n| A3 | x | PASS | e |\n| A4 | x | PASS | e |\n\nTested build: run 42\n' "$HDR" > "$tmp/res/results-aa_rows.sh/results.md"
bb_short()   { printf '%s\n| B1 | x | PASS | e |\n| B2 | x | PASS | e |\n| B3 | x | PASS | e |\n\nTested build: run 42\n' "$HDR" > "$tmp/res/results-bb_rows.sh/results.md"; }
bb_complete(){ printf '%s\n| B1 | x | PASS | e |\n| B2 | x | PASS | e |\n| B3 | x | PASS | e |\n| B4 | x | PASS | e |\n\nTested build: run 42\n' "$HDR" > "$tmp/res/results-bb_rows.sh/results.md"; }

# ---- running the block, and reading the table it printed -------------------------------------------
run_block() { # sets RC and leaves $tmp/aggregate.md
  # THE OTHER THREE VERDICTS ARE SUCCESS FOR THE SAME REASON, AND IT IS ONE REASON THREE TIMES: the block reds on any
  # verdict that is not success, and a verdict that is absent is not success. host-checks joined the aggregate at kp-167;
  # self-tests-can-fail and one-candidate-or-refusal joined it after, each with its own arm that sets BAD on anything but
  # success. With any of the three unset, every case here becomes a reading about that verdict instead of about the
  # member's population cell - which is what happened when the two instrument verdicts landed: case 3 went red, because
  # two complete members exited 1 over a verdict this fixture never set. This test's subject is the POP cell.
  # host_gate_selftest.sh drives all three branches, in both directions and with each value absent.
  ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST=success SELFTEST=success CANDIDATE=success ENVREADS=success GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
  RC=$?
}
# THE POP CELL IS WHAT THE PATCH ADDED, SO ITS ABSENCE IS A FINDING ABOUT THE ROW, NOT A REASON TO STOP. On the block
# before kp-153 the table has no POP column at all and the row reads OK for a short member: that is the lie this test
# exists to catch, and it has to come out as a named failure rather than as "the test could not run".
pop_col=0; have_pop=0
find_pop_col() {
  pop_col=$(awk -F'|' 'NR==1 { for (i=1;i<=NF;i++) { g=$i; gsub(/^ +| +$/,"",g); if (g=="POP") { print i; exit } } }' "$tmp/aggregate.md")
  if [ -n "${pop_col:-}" ] && [ "$pop_col" != 0 ]; then have_pop=1; else have_pop=0; fi
}
cell() { # $1 job, $2 column
  awk -F'|' -v j="$1" -v c="$2" '$2 ~ "^ +"j" +$" { print $c; exit }' "$tmp/aggregate.md" | sed 's/^ *//;s/ *$//'
}
bad=0
ok()  { echo "  ok   $1"; }
nok() { echo "  FAIL $1"; bad=1; }

# Case 1: a member that wrote 3 of its 4 rows. The row must say so, and the step must exit non-zero.
bb_short; run_block; find_pop_col
[ "$RC" -ne 0 ] && ok "case 1: a short member exits non-zero ($RC)" || nok "case 1: a short member exited 0"
v=$(cell bb_rows.sh 3)
case "$v" in OK*) nok "case 1: the row's verdict reads '$v' for a member the step is failing";; *) ok "case 1: the row's verdict reads '$v'";; esac
if [ "$have_pop" = 1 ]; then
  p=$(cell bb_rows.sh "$pop_col")
  case "$p" in SHORT*) ok "case 1: the row's POP cell reads '$p'";; *) nok "case 1: the row's POP cell reads '$p', not SHORT";; esac
  grep -q 'bb_rows.sh population:' "$tmp/aggregate.md" && ok "case 1: the short member's checker output still follows the table" || nok "case 1: the short member's checker output is gone from the artifact"
else
  nok "case 1: the table has no POP column, so a short member's verdict is not in its row"
fi

# Case 2: a member that wrote nothing. Its row must name the absence in the POP cell, not leave it empty.
rm -rf "$tmp/res/results-bb_rows.sh"; run_block; find_pop_col
[ "$RC" -ne 0 ] && ok "case 2: a missing ledger exits non-zero ($RC)" || nok "case 2: a missing ledger exited 0"
if [ "$have_pop" = 1 ]; then
  p=$(cell bb_rows.sh "$pop_col")
  [ "$p" = "no ledger" ] && ok "case 2: the row's POP cell reads 'no ledger'" || nok "case 2: the row's POP cell reads '$p', not 'no ledger'"
else
  nok "case 2: the table has no POP column, so a member with no ledger gets no reading in its row"
fi

# Case 3: both members complete. This is the case that proves the change does not red everything.
mkdir -p "$tmp/res/results-bb_rows.sh"; bb_complete; run_block; find_pop_col
# SABOTAGE=1 makes this case's condition false, so mutation_harness.py can prove the file is able to fail.
[ "${SABOTAGE:-0}" != 1 ] && [ "$RC" -eq 0 ] && ok "case 3: two complete members exit 0" || nok "case 3: two complete members exited $RC"
if [ "$have_pop" = 1 ]; then
  # THE POPULATION PREFIX AND THE ASSERTING-COUNT SUFFIX ARE ASSERTED SEPARATELY, ON PURPOSE. Pinning the whole cell
  # reds this case the next time the cell carries one more dimension - which is exactly what happened when the POP cell
  # grew "(4 PASS)" - and the failure then reads like a population defect when it is a format defect. The prefix says
  # the member wrote every row it declared; the suffix says how many of those rows assert rather than sit MANUAL.
  for j in aa_rows.sh bb_rows.sh; do
    p=$(cell "$j" "$pop_col")
    case "$p" in "OK 4 of 4"*) ok "case 3: $j's population reads '$p'";; *) nok "case 3: $j's population reads '$p', not 'OK 4 of 4...'";; esac
    case "$p" in *"(4 PASS)") ok "case 3: $j's POP cell carries the asserting count '(4 PASS)'";; *) nok "case 3: $j's POP cell reads '$p', whose asserting count is not '(4 PASS)'";; esac
  done
else
  ok "case 3: the completeness direction does not depend on the POP cell"
fi

if [ "$bad" = 0 ]; then
  echo "table_selftest: all cases behaved"
  exit 0
fi
echo "table_selftest: see the FAIL lines above; the aggregate's member row does not report its own population"
exit 1
