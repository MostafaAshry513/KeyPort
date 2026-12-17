#!/usr/bin/env bash
# THE FRAMEWORK'S TIMEOUT LINE IS THIS APP'S ONLY IF IT SAYS SO, proved against the ONE pair of fixture lines the Python
# reader is proved against (anr_stallwatch.py's self-test reads the same two files). Two hand-written fixtures are how two
# readers drift apart; one pair read by both is how they stay together.
set -u
here=$(cd "$(dirname "$0")" && pwd)
PKG=app.keyport.ide
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
. "$here/lib/anr.inc.sh"
# THE PREDICATE COMES FROM ITS OWN FILE, like run_f01_f22.sh takes it: lib/anr.inc.sh does not source anr_fw.inc.sh, so
# the four gate members that source anr.inc.sh keep their bytes and no gate entry re-stales.
. "$here/lib/anr_fw.inc.sh"
# SABOTAGE=1 PUTS THE PRE-PATCH READER BACK: the predicate used to accept any "Input dispatching timed out" line, which
# is how another process's timeout became this row's PASS. The cases that require a line naming neither the package
# nor its pids to count for nothing must then red; a self-test that stays green with the defect restored proves
# nothing, which is what the sabotage-switch check exists to enforce.
[ "${SABOTAGE:-0}" = 1 ] && anr_fw_names_app() { return 0; }
fails=0; total=0
chk() { total=$((total+1)); if [ "$2" = 1 ]; then printf 'PASS %s\n' "$1"; else printf 'FAIL %s\n' "$1"; fails=$((fails+1)); fi; }
verdict() { "$@" >/dev/null 2>&1 && echo 1 || echo 0; }
# PAYLOAD kind=synthetic assumption="the framework draws the timeout line with the package in parentheses, so one line naming app.keyport.ide and one naming com.other.app are enough to prove attribution (lifted from anr_stallwatch.py's self-test, 2026-12-16)"
ANR_FW_OWNED='12-12 02:35:00.000  900  900 W InputDispatcher: Input dispatching timed out (Waiting because the touched window has not finished processing the input events, app.keyport.ide/com.keyport.MainActivity)'
ANR_FW_OTHER='12-12 02:35:00.000  900  900 W InputDispatcher: Input dispatching timed out (Waiting because ... com.other.app/com.other.Main)'
owned=$ANR_FW_OWNED
other=$ANR_FW_OTHER
chk "the line naming app.keyport.ide counts as this app's" "$(verdict anr_fw_names_app "$owned" "$PKG" "")"
chk "the line naming com.other.app does not count" "$([ "$(verdict anr_fw_names_app "$other" "$PKG" "")" = 0 ] && echo 1 || echo 0)"
chk "a line naming this app's pid counts even without the package name" "$(verdict anr_fw_names_app '12-12 02:35:00.000 32237 32237 W InputDispatcher: Input dispatching timed out (Waiting)' "$PKG" '32237')"
chk "a line naming neither counts for nothing" "$([ "$(verdict anr_fw_names_app '12-12 02:35:00.000  900  900 W InputDispatcher: Input dispatching timed out (Waiting)' "$PKG" '32237')" = 0 ] && echo 1 || echo 0)"
chk "an empty line counts for nothing" "$([ "$(verdict anr_fw_names_app '' "$PKG" "")" = 0 ] && echo 1 || echo 0)"
# THE TWO READERS OVER A LOG THAT HOLDS BOTH LINES: the owned one comes back, the other one never does.
{ printf '%s\n' "$other"; printf '%s\n' "$owned"; } > "$OUT/logcat-full.txt"
got=$(anr_fw_owned 0 "" | wc -l | tr -d ' ')
chk "the owned reader returns exactly one line from a log holding both" "$([ "$got" = 1 ] && echo 1 || echo 0)"
chk "the owned reader returns the app's line, not the other one" "$([ "$(anr_fw_owned 0 "")" = "$owned" ] && echo 1 || echo 0)"
chk "the unowned reader returns the other process's line, for the evidence" "$([ "$(anr_fw_unowned_last 0 "")" = "$other" ] && echo 1 || echo 0)"
: > "$OUT/logcat-full.txt"
chk "an empty log yields no owned line" "$([ -z "$(anr_fw_owned 0 "")" ] && echo 1 || echo 0)"
chk "an empty log yields no unowned line" "$([ -z "$(anr_fw_unowned_last 0 "")" ] && echo 1 || echo 0)"
if [ "$fails" = 0 ]; then printf 'anr_fw_selftest: %d of %d as expected\n' "$total" "$total"; exit 0; fi
printf 'anr_fw_selftest: %d of %d wrong\n' "$fails" "$total"; exit 1
