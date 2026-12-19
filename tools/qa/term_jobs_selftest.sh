#!/usr/bin/env bash
# Device-free self-test for tools/qa/lib/term_jobs.inc.sh. Run: bash tools/qa/term_jobs_selftest.sh
set -u
. "$(dirname "$0")/lib/term_jobs.inc.sh"
bad=0; n=0
ck() { n=$((n+1)); if [ "$2" = "$3" ]; then printf '%-52s expect %s got %s  PASS\n' "$1" "$2" "$3"; else printf '%-52s expect %s got %s  FAIL\n' "$1" "$2" "$3"; bad=$((bad+1)); fi; }

RUN=$'keyport$ sleep 30 &\n[1] 1234\nkeyport$ jobs\n[1] + Running                    sleep 30\nkeyport$ '
STOP=$'keyport$ sleep 30\n^Z\n[1] + Stopped (signal)           sleep 30\nkeyport$ jobs\n[1] + Stopped (signal)           sleep 30\nkeyport$ '
NOJC=$'keyport$ sleep 30 &\nsh: sleep: not found\nkeyport$ jobs\njobs: not found\nkeyport$ '

ck "running: job listed as Running"        1 "$(tj_running_ok "$RUN")"
ck "running: a stopped job is not Running" 0 "$(tj_running_ok "$STOP")"
ck "running: jobs not found is not Running" 0 "$(tj_running_ok "$NOJC")"
ck "stopped: Ctrl+Z left the job Stopped"  1 "$(tj_stopped_ok "$STOP")"
ck "stopped: a Running job is not Stopped" 0 "$(tj_stopped_ok "$RUN")"
ck "stopped: no job number, no verdict"    0 "$(tj_stopped_ok $'keyport$ jobs\nStopped\nkeyport$ ')"
ck "no job control: names it"              1 "$(tj_nojobcontrol_ok "$NOJC")"
ck "no job control: not on a working shell" 0 "$(tj_nojobcontrol_ok "$RUN")"
# The word "Stopped" in unrelated output must not carry the row: the job number and the command are the claim.
ck "stopped: unrelated 'Stopped' text"     0 "$(tj_stopped_ok $'keyport$ echo Stopped\nStopped\nkeyport$ ')"

echo "checks $n, failed $bad"
[ "$bad" = 0 ]
