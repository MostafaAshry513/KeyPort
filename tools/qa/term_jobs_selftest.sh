#!/usr/bin/env bash
# Device-free self-test for tools/qa/lib/term_jobs.inc.sh. Run: bash tools/qa/term_jobs_selftest.sh
set -u
. "$(dirname "$0")/lib/term_jobs.inc.sh"
bad=0; n=0
# SABOTAGE=1 FLIPS ONE CASE'S EXPECTATION, and that is the point: tools/qa/mutation_harness.py runs every self-test with
# the switch and requires it to fail. A self-test that cannot be made to fail has not been shown to test anything - it
# passes whether or not the predicate works.
WANT=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT=0; fi
ck() { n=$((n+1)); if [ "$2" = "$3" ]; then printf '%-52s expect %s got %s  PASS\n' "$1" "$2" "$3"; else printf '%-52s expect %s got %s  FAIL\n' "$1" "$2" "$3"; bad=$((bad+1)); fi; }

# PAYLOAD kind=synthetic assumption="a backgrounded job is listed by jobs as [1] + Running followed by the command it is running"
RUN=$'keyport$ sleep 30 &\n[1] 1234\nkeyport$ jobs\n[1] + Running                    sleep 30\nkeyport$ '
# PAYLOAD kind=synthetic assumption="Ctrl+Z on a foreground sleep prints ^Z and jobs then lists the job as [1] + Stopped (signal) with its command"
STOP=$'keyport$ sleep 30\n^Z\n[1] + Stopped (signal)           sleep 30\nkeyport$ jobs\n[1] + Stopped (signal)           sleep 30\nkeyport$ '
# PAYLOAD kind=synthetic assumption="a shell without job control answers cmd: not found for jobs and prints no job number, which is what tj_nojobcontrol_ok reads"
NOJC=$'keyport$ sleep 30 &\nsh: sleep: not found\nkeyport$ jobs\njobs: not found\nkeyport$ '

ck "running: job listed as Running"        "$WANT" "$(tj_running_ok "$RUN")"
ck "running: a stopped job is not Running" 0 "$(tj_running_ok "$STOP")"
ck "running: jobs not found is not Running" 0 "$(tj_running_ok "$NOJC")"
ck "stopped: Ctrl+Z left the job Stopped"  1 "$(tj_stopped_ok "$STOP")"
ck "stopped: a Running job is not Stopped" 0 "$(tj_stopped_ok "$RUN")"
# PAYLOAD kind=synthetic assumption="jobs output that says Stopped with no job number is not a stopped job, which is the state a shell without job control can reach by printing the word alone"
ck "stopped: no job number, no verdict"    0 "$(tj_stopped_ok $'keyport$ jobs\nStopped\nkeyport$ ')"
ck "no job control: names it"              1 "$(tj_nojobcontrol_ok "$NOJC")"
ck "no job control: not on a working shell" 0 "$(tj_nojobcontrol_ok "$RUN")"
# The word "Stopped" in unrelated output must not carry the row: the job number and the command are the claim.
# PAYLOAD kind=synthetic assumption="a shell that echoes the word Stopped without a job number and without a command is not a stopped job, so the row must not take it as one"
ck "stopped: unrelated 'Stopped' text"     0 "$(tj_stopped_ok $'keyport$ echo Stopped\nStopped\nkeyport$ ')"

echo "checks $n, failed $bad"
[ "$bad" = 0 ]
