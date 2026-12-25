# THE END-OF-RUN VERDICT, IN ONE PLACE.
#
# restore_enc_rows.sh and run_f01_f22.sh used to carry a copy of this each. The executable lines were identical and
# the comments had drifted, which is the shape that ends with two tails that disagree: a verdict class added to one
# and not the other is a green waiting to happen in every script that keeps the copy nobody edited. This file is the
# one copy. A script sources it at the end of its run, after printing results.md, and keeps no copy of its own - if a
# class needs a new refusal, it is added here once.
#
# EXIT STATUS. 0 for a run that reached a verdict, and 2 for a run that measured nothing - settled 01:35 (census
# addendum: the harness was built to detect failures, not its own silence). A FAIL row is a result, not an exit code:
# a mutation leg asks for one, and a script that fails its own job here cannot serve one, so control_assert.py is the
# only judge of whether a red was the right red (GATE 20). A NO-SIGNAL row, or a MANUAL row whose evidence carries
# NO-SIGNAL, is not a product failure and never a pass: the run is invalid. Enforced here, in the script's own gate,
# because a workflow shell line is exactly what did not run on qa-control-builds. A script that writes SKIP rows gets
# the same treatment for a skip its declared population does not expect: no PASS row means exit 2 on the line below.
# An INVALID row is the same family as NO-SIGNAL one layer out: the row ran, but its screen was never obtained, so it
# measured nothing. It must never pass a run, and it gets its own message because "the device never gave a screen" and
# "a condition was never seen" send a reader to different places. Checked here, not only in the script that writes it:
# a verdict class that one tail knows about is a green waiting to happen in every other script.
# WHICH BRANCH MADE THIS RUN INVALID, RECORDED AS IT HAPPENS. The exit at the bottom used to be a bare test with the reason
# assumed to be above it in the log - and one path (a NO-SIGNAL allowance reader that returns nothing) reached it with a
# blank line and nothing else, so a job ended in exit 2 with a passing row as its last line. Every branch now says what it
# knows, and the exit prints the collected sentences before it leaves.
bad=0
BAD_WHY=""
note_bad() { bad=2; BAD_WHY="${BAD_WHY}${BAD_WHY:+; }$1"; }
# A NO-SIGNAL ROW CAN BE DECLARED, AND THE DECLARATION HAS TO REACH THIS EXIT. The gate's aggregate honours a script's
# own `# no-signal allowed:` lines through allowance_check.py, and this tail refused every NO-SIGNAL row without knowing
# the grammar existed - so a tail-sourcing script with a declared gap could not be green: one reader said the row was
# bought and this one exited 2 over it. The grammar is not repeated here. The tail asks the reader the aggregate asks,
# and only the one question its exit depends on: is every NO-SIGNAL row in this ledger bought by a live declaration of
# THIS script, by exact id? A declaration buys its row, not the script - one declared gap beside one undeclared
# NO-SIGNAL still exits 2, and a declaration for a different id or an expired one buys nothing.
#
# QA_TAIL_SCRIPT is the script whose declarations count, and it defaults to $0. It exists because verdict_selftest.sh
# runs this tail as an extracted copy, where $0 is the copy and not the script that wrote the ledger.
QA_ALLOWANCE=tools/qa/allowance_check.py
if [ -f "$(dirname "${BASH_SOURCE[0]}")/../allowance_check.py" ]; then
  QA_ALLOWANCE=$(dirname "${BASH_SOURCE[0]}")/../allowance_check.py
fi
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then
  echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"
  if [ ! -f "$QA_ALLOWANCE" ]; then
    echo "QA: the NO-SIGNAL rows above cannot be judged - the allowance reader $QA_ALLOWANCE is not on this tree, so no declaration can be honoured and this run measured nothing"
    note_bad "the NO-SIGNAL allowance reader $QA_ALLOWANCE is not on this tree"
  elif _unbought=$(python3 "$QA_ALLOWANCE" --unbought --script "${QA_TAIL_SCRIPT:-$0}" --results "$OUT/results.md" 2>&1); then
    echo "QA: every NO-SIGNAL row above is declared by ${QA_TAIL_SCRIPT:-$0} with a live \`# no-signal allowed:\` line, by exact id; the declaration buys the row, not the script"
  else
    # AN EMPTY ANSWER IS A FINDING, NOT A VERDICT. If the reader produces nothing - not installed, crashed before its
    # first line, a python3 that failed silently - the echo printed a blank line and the exit at the bottom left no trace
    # of why. That is the one path that could end a green run with nothing to read.
    if [ -n "$(printf '%s' "$_unbought" | tr -d '[:space:]')" ]; then
      echo "$_unbought"
      note_bad "the NO-SIGNAL allowance reader $QA_ALLOWANCE judged rows above as unbought"
    else
      echo "QA: the NO-SIGNAL allowance reader $QA_ALLOWANCE returned nothing at all - no verdict, no reason, no line - so the rows above cannot be judged, and this is the reader's silence rather than the rows'"
      note_bad "the NO-SIGNAL allowance reader $QA_ALLOWANCE returned nothing at all"
    fi
  fi
fi
if grep -q "| INVALID |" "$OUT/results.md"; then echo "QA INVALID rows (no screen was obtained, so these rows measured nothing):"; grep "| INVALID |" "$OUT/results.md"; note_bad "INVALID row(s): the screen was never obtained"; fi
# A PRECONDITION row says the harness never reached the subject: the device had no KVM, adb never answered, the app
# never printed its status line, or sshd was not listening. It is not a product failure and it is not a pass - the run
# was never in a position to judge the build - so it exits 2 like the other "measured nothing" classes.
if grep -q "PRECONDITION:" "$OUT/results.md"; then echo "QA PRECONDITION rows (the harness never reached the subject, so these rows measured nothing):"; grep "PRECONDITION:" "$OUT/results.md"; note_bad "PRECONDITION row(s): the harness never reached the subject"; fi
# THE CODE REPORTS MEASUREMENT, NOT FINDINGS, AND A FAIL DOES NOT DRIVE IT. This branch used to exit 1 when a FAIL row sat
# beside rows that measured nothing, on the reasoning that a red is a positive finding and silence is not. That is wrong one
# layer out: if a FAIL drives the member's code here, it drives it in every case, and GATE 20 falls with it - a mutation leg
# asks for a red row and a script that exits 1 kills its own job before control_assert can rule. The member's exit says
# whether the instrument measured; the FAIL is reported by the ledger, by this line, and by the aggregate, which is where the
# product's verdict is judged. So both facts are printed and the code stays 2.
if [ "$bad" = 2 ] && grep -q "| FAIL |" "$OUT/results.md"; then
  echo "QA: this run holds a FAIL row AND rows that measured nothing (both listed above). The exit is 2 because the code reports measurement, not findings: the FAIL is in the ledger and the aggregate reds on it, and no FAIL row is excused by this line."
fi
if [ "$bad" != 0 ]; then
  echo "QA EXIT 2: this run measured nothing. Why: ${BAD_WHY:-a branch set the flag without recording a reason}. The ledger is $OUT/results.md; the exit is 2 because the code reports measurement, not findings."
  exit 2
fi
# A run that consists of nothing but MANUAL and NO-CONTROL rows cannot prove anything, whatever its exit status would
# otherwise be. Zero PASS rows is invalid, not green.
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row - every row is MANUAL, NO-CONTROL, or there are none at all, so nothing was proved. The ledger is $OUT/results.md, and the exit is 2 for the same reason: it reports measurement, not findings."; exit 2; fi
exit 0
