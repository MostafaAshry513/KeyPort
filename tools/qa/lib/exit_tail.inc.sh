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
bad=0
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"; bad=2; fi
if grep -q "| INVALID |" "$OUT/results.md"; then echo "QA INVALID rows (no screen was obtained, so these rows measured nothing):"; grep "| INVALID |" "$OUT/results.md"; bad=2; fi
# A PRECONDITION row says the harness never reached the subject: the device had no KVM, adb never answered, the app
# never printed its status line, or sshd was not listening. It is not a product failure and it is not a pass - the run
# was never in a position to judge the build - so it exits 2 like the other "measured nothing" classes.
if grep -q "PRECONDITION:" "$OUT/results.md"; then echo "QA PRECONDITION rows (the harness never reached the subject, so these rows measured nothing):"; grep "PRECONDITION:" "$OUT/results.md"; bad=2; fi
[ "$bad" = 0 ] || exit 2
# A run that consists of nothing but MANUAL and NO-CONTROL rows cannot prove anything, whatever its exit status would
# otherwise be. Zero PASS rows is invalid, not green.
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row"; exit 2; fi
exit 0
