#!/usr/bin/env bash
# host_gate_selftest.sh - prove the aggregate reds when the host-checks job does not pass, and only then.
#
# WHY THIS EXISTS
#   host_all.py's 49 text-side checks lived only in qa-host.yml, which runs on push and pull_request, so a
#   workflow_dispatch gate never ran them: on 2026-12-11 the push on 21c7c50e was red over the emitter arity while the
#   gate on the same sha was green, and eleven green tables that night had certified a subset of the suite. The fix puts
#   host-checks in the gate graph, but a job in the graph is not a job that decides: the aggregate has to read its result
#   and red on anything but success. That is a property of a shell block, and a property nobody exercises is a claim.
#
# WHAT IT DOES
#   It runs the REAL aggregate block, extracted from the workflow by the step it belongs to, against a fixture with one
#   complete member - so the block reaches its W14 line and would otherwise be green - and reads what it printed. Three
#   readings, and the middle one is the reason the file exists:
#     HOST=success -> exit 0, and the W14 line carries host-checks:ok
#     HOST=failure -> non-zero, the W14 line carries host-checks:failed, and the artifact carries the HOST-CHECKS line
#     HOST unset   -> non-zero, the W14 line carries host-checks:missing, because a job that never reported is not a pass
#
#   This is the same pattern as table_selftest.sh and it is deliberately not a second implementation of the verdict: the
#   verdict is whatever the workflow block does. Only the fixture is here.
#
# WHAT IT DOES NOT DO
#   It cannot prove that GitHub passes needs.host-checks.result into HOST. That is workflow wiring, and only a run proves
#   a run: one full gate on a scratch commit with a host check deliberately broken is the other half, and it is a run
#   rather than a fixture on purpose.
#
# USAGE
#   bash tools/qa/host_gate_selftest.sh                  against the real workflow
#   bash tools/qa/host_gate_selftest.sh path/to/wf.yml   against another copy, which is how it is shown red on the
#                                                        aggregate block that did not carry the host-checks branch
# Exit 0 when every case behaves, 1 when one does not, 2 when the block could not be extracted or does not read HOST -
# reaching nothing is not a pass.
set -u

SRC=${1:-.github/workflows/qa-full-gate.yml}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

start=$(grep -n '^ *- name: Aggregate (expected' "$SRC" | head -1 | cut -d: -f1)
if [ -z "${start:-}" ]; then
  echo "host_gate_selftest: no '- name: Aggregate (expected' step in $SRC; the block this test exists for was not found"
  exit 2
fi
name_line=$start
runline=$(awk -v s="$start" 'NR>s && $0 ~ /^ *run: \|$/ {print NR; exit}' "$SRC")
if [ -z "${runline:-}" ]; then
  echo "host_gate_selftest: the aggregate step in $SRC has no 'run: |' block"
  exit 2
fi
indent=$(awk -v s="$runline" 'NR==s { match($0, /^ */); print RLENGTH }' "$SRC")
body=$((indent + 2))
awk -v s="$runline" -v n="$body" 'NR>s { if ($0 ~ "^ {"n"}") { sub("^ {"n"}",""); print } else if ($0 ~ /^[[:space:]]*$/) { print "" } else exit }' "$SRC" > "$tmp/step.sh"

grep -q 'row_population_check.py --index' "$tmp/step.sh" || { echo "host_gate_selftest: the extracted block does not run row_population_check.py --index; it is not the aggregate block"; exit 2; }
# THE STEP HAS TO RUN WHATEVER THE STEP ABOVE IT DID, AND THAT IS A PROPERTY OF THE STEP, NOT OF ITS SCRIPT. Run
# 51894428011 is the proof: the evidence-token step above the aggregate redded, the aggregate step was skipped, no table
# was written, and the run page showed a red aggregate that had read no job's result - gate-static's failure among them.
# Every case below drives the script, so none of them can see this; the header is where it lives.
awk -v s="$name_line" 'NR>=s && NR<=s+12' "$SRC" | grep -q 'if: always()' || {
  echo "host_gate_selftest: the aggregate step in $SRC does not carry 'if: always()', so a red check above it skips the"
  echo "  one step that reads every other job's result: the run's verdict would be red for a reason the aggregate never saw"
  exit 1
}
# THE HOST READING IS THE SUBJECT. A block that never reads HOST cannot red on it, and this test has to say so as a
# named failure about the block rather than pass because the fixture happened to be green.
if ! grep -q 'HOST' "$tmp/step.sh"; then
  echo "host_gate_selftest: the aggregate block does not read HOST at all, so the host-checks job cannot decide the gate"
  exit 1
fi
grep -q '^EXPECTED=' "$tmp/step.sh" || { echo "host_gate_selftest: the extracted block has no EXPECTED= line to point at the fixture member"; exit 2; }
sed -i 's/^EXPECTED=".*"$/EXPECTED="aa_rows.sh"/' "$tmp/step.sh"
grep -qx 'EXPECTED="aa_rows.sh"' "$tmp/step.sh" || { echo "host_gate_selftest: EXPECTED could not be pointed at the fixture member"; exit 2; }

# ---- the fixture: one member, four declared ids, all four in its ledger ------------------------------
cp -r tools "$tmp/tools"
cat > "$tmp/tools/qa/aa_rows.sh" <<'EOS'
#!/usr/bin/env bash
OUT=${1:-out}
res() { echo "| $1 | $2 | PASS | e |" >> "$OUT/results.md"; }
res A1 "one"
res A2 "two"
res A3 "three"
res A4 "four"
EOS
mkdir -p "$tmp/res/results-aa_rows.sh"
printf '%s\n| A1 | x | PASS | e |\n| A2 | x | PASS | e |\n| A3 | x | PASS | e |\n| A4 | x | PASS | e |\n\nTested build: run 42\n' \
  '| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |' > "$tmp/res/results-aa_rows.sh/results.md"

run_block() { # $1 = the HOST value, or the word unset ; sets RC, leaves $tmp/aggregate.md and $tmp/step.log
  # SELFTEST and CANDIDATE are the instrument's own two verdicts, which the aggregate carries beside HOST. They are
  # passed as success here so each case is a reading about the branch it names; the two cases at the end drive them.
  if [ "$1" = unset ]; then
    ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success SELFTEST=success CANDIDATE=success ENVREADS=success GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
  else
    ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST="$1" SELFTEST=success CANDIDATE=success ENVREADS=success GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
  fi
  RC=$?
}
# THE JOB THAT IS IN needs: AND NOT IN THE RUN. Every case above passes all three of the new results, so none of them can
# tell "the aggregate reads env-reads" from "the aggregate ignores it". This one leaves ENVREADS unset - a job that never
# ran, or that the aggregate stopped needing - and requires a red, because a gate cannot be green on a leg it never read.
run_missing_job() {
  ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST=success SELFTEST=success CANDIDATE=success \
      GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
}

w14() { grep -m1 '^W14-REGRESSION:' "$tmp/aggregate.md" 2>/dev/null; }
bad=0
ok()  { echo "  ok   $1"; }
nok() { echo "  FAIL $1"; bad=1; }

# Case 1: the host suite passed. The block has to be green, and the W14 line has to say so rather than stay silent.
run_block success
# SABOTAGE=1 makes this case's condition false, so mutation_harness.py can prove the file is able to fail.
[ "${SABOTAGE:-0}" != 1 ] && [ "$RC" -eq 0 ] && ok "case 1: HOST=success exits 0 ($RC)" || nok "case 1: HOST=success exited $RC, so a passing host suite reds the gate"
case "$(w14)" in
  *host-checks:ok*) ok "case 1: the W14 line carries host-checks:ok" ;;
  *) nok "case 1: the W14 line does not carry host-checks:ok: $(w14 | cut -c1-160)" ;;
esac

# Case 2: the host suite failed. This is the reading the whole job exists for - the members are all complete, so the
# only thing that can red this run is the host branch, and it has to name itself.
run_block failure
[ "$RC" -ne 0 ] && ok "case 2: HOST=failure exits non-zero ($RC)" || nok "case 2: HOST=failure exited 0, so a red host suite leaves the gate green"
case "$(w14)" in
  *host-checks:failed*) ok "case 2: the W14 line names host-checks:failed" ;;
  *) nok "case 2: the W14 line does not name host-checks:failed: $(w14 | cut -c1-160)" ;;
esac
grep -q '^HOST-CHECKS: failure' "$tmp/aggregate.md" 2>/dev/null && ok "case 2: the artifact carries the HOST-CHECKS line naming the failure" || nok "case 2: the artifact has no HOST-CHECKS line, so the reader sees a red table with no reason for it"

# Case 2b: the job was CANCELLED. It started and stopped without a verdict - its own wall on a busy box is the usual
# cause - and the gate has to say "not judged" rather than either "failed" (which sends a reader to a check that never
# ran) or "missing" (which hides that it did start). Run 50891024823 is the case: host-checks was cancelled at 20m15s
# against a 20-minute wall and the artifact read "the 49 text-side checks did not pass on this tree".
run_block cancelled
[ "$RC" -ne 0 ] && ok "case 2b: HOST=cancelled exits non-zero ($RC)" || nok "case 2b: HOST=cancelled exited 0, so an unjudged leg leaves the gate green"
case "$(w14)" in
  *host-checks:not-judged*) ok "case 2b: the W14 line names host-checks:not-judged" ;;
  *) nok "case 2b: the W14 line does not name host-checks:not-judged: $(w14 | cut -c1-160)" ;;
esac
grep -q '^HOST-CHECKS: not judged' "$tmp/aggregate.md" 2>/dev/null && ok "case 2b: the artifact says not judged and not failed" || nok "case 2b: the artifact does not carry the not-judged sentence, so a cancelled leg still reads as a red check"

# Case 3: the job never reported - skipped, or removed from needs. Silence is not a pass, and this is the
# case that catches a workflow edit that drops host-checks from the aggregate's needs while leaving the branch in place.
run_block unset
[ "$RC" -ne 0 ] && ok "case 3: no HOST at all exits non-zero ($RC)" || nok "case 3: a missing host result exited 0, so a job that never ran counts as one that passed"
case "$(w14)" in
  *host-checks:missing*) ok "case 3: the W14 line names host-checks:missing" ;;
  *) nok "case 3: the W14 line does not name host-checks:missing: $(w14 | cut -c1-160)" ;;
esac

# Case 4 and 5: the instrument's own two verdicts, each its own token in the same line. A red has to name which one, and
# a missing value is not a pass - the same three-way reading the host branch gets.
for pair in "SELFTEST self-tests-can-fail" "CANDIDATE one-candidate-or-refusal"; do
  var=${pair%% *}; tok=${pair##* }
  ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST=success SELFTEST=success CANDIDATE=success ENVREADS=success GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
  rc_ok=$?
  [ "$rc_ok" -eq 0 ] && ok "case $tok: all three instrument verdicts success exits 0" || nok "case $tok: all success exited $rc_ok"
  if [ "$var" = SELFTEST ]; then
    ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST=success SELFTEST=failure CANDIDATE=success ENVREADS=success GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
  else
    ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST=success SELFTEST=success CANDIDATE=failure ENVREADS=success GATESTATIC=success ENTRYCOMMIT=success GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
  fi
  rc_bad=$?
  [ "$rc_bad" -ne 0 ] && ok "case $tok: $var=failure exits non-zero ($rc_bad)" || nok "case $tok: $var=failure exited 0"
  case "$(w14)" in
    *"$tok:failed"*) ok "case $tok: the W14 line names $tok:failed" ;;
    *) nok "case $tok: the W14 line does not name $tok:failed: $(w14 | cut -c1-160)" ;;
  esac
done

if [ "$bad" = 0 ]; then
# THE SKIPPED JOB IS NOT A FAILED JOB, AND THE ARTIFACT HAS TO SAY SO. Run 51906059155 printed
# "gate-entry-commit: skipped - the checks in that job did not pass on this tree" for a job that never ran: a reader
# told "did not pass" goes looking for a failing check that does not exist. Red either way; the word is what the next
# person acts on, so the word is asserted.
run_skipped_job() {
  ( cd "$tmp" && BUILD_RUN=42 POST=green POSTRESULT=success HOST=success SELFTEST=success CANDIDATE=success \
      ENVREADS=success GATESTATIC=success ENTRYCOMMIT=skipped GITHUB_STEP_SUMMARY="$tmp/summary.md" bash step.sh > "$tmp/step.log" 2>&1 )
}

# THE MISSING-JOB CASE, and it is the one that proves this patch changed anything: with env-reads absent the aggregate
# has to red, and the artifact has to say which leg was never read rather than staying silent about it.
run_missing_job
RC2=$?
[ "${SABOTAGE:-0}" != 1 ] && [ "$RC2" -ne 0 ] && ok "case missing-job: a job in needs: that reported nothing exits non-zero ($RC2)" || nok "case missing-job: a job in needs: that reported nothing exited $RC2, so an unread leg leaves the gate green"
grep -q 'env-reads:missing' "$tmp/aggregate.md" 2>/dev/null && ok "case missing-job: the artifact names env-reads:missing" || nok "case missing-job: the artifact does not name env-reads:missing"
run_skipped_job
RC3=$?
[ "${SABOTAGE:-0}" != 1 ] && [ "$RC3" -ne 0 ] && ok "case skipped-job: a job that was skipped exits non-zero ($RC3)" || nok "case skipped-job: a skipped job exited $RC3, so an unrun leg leaves the gate green"
# THE PATTERN IS 'not-judged' AND NOT THE WHOLE TOKEN. A fixed string that extends a string a row already greps for is
# the prefix hazard grep_prefix_check.py exists for: term_probe_rows.sh types "gate" into a terminal and counts it, so
# any pattern of mine starting with "gate" would make that row's own count select more than it says.
grep -q 'not-judged' "$tmp/aggregate.md" 2>/dev/null && ok "case skipped-job: the artifact says not-judged, not failed" || nok "case skipped-job: the artifact does not say not-judged"
grep -q 'the job was skipped' "$tmp/aggregate.md" 2>/dev/null && ok "case skipped-job: and the sentence says it was skipped" || nok "case skipped-job: the sentence does not say the job was skipped"

  echo "host_gate_selftest: all cases behaved"
  exit 0
fi
echo "host_gate_selftest: see the FAIL lines above; the aggregate does not red on the host-checks result"
exit 1
