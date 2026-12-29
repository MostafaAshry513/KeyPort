# row_sweep.inc.sh - stop the row scripts a previous step left running, and bound the one this step starts.
#
# WHY A SWEEP AND NOT A WAIT. gate_walk runs eight row scripts one after another against one emulator, and the row
# scripts fork: a dump reader, a logcat reader, a nested helper. A script that ends - by its own exit, by a timeout, by
# a signal - does not necessarily take the processes it forked with it, and those keep driving the device while the next
# script's rows are being written. A row written on a device two scripts are driving is not a measurement of the app; it
# is a measurement of the race. The walk cannot tell those apart after the fact, so it stops the leftovers first and says
# which step ran on a device it had to clear.
#
# WHY A BOUNDED RUN AND NOT A TRUSTED ONE. The nested runs were plain `bash "$s"` with no ceiling: a row script that hung
# took the whole walk with it, and the run objects that hung tonight (50579941679 at 48m, 50584317662 at 15m35s,
# 50585868478 at 30m09s, 50588965711 at 28m46s) each froze with no log blob published. The adb calls inside those scripts
# are bounded now, but a bound on each call is not a bound on the script, so the script is bounded too - TERM first, KILL
# after a grace period, and the state the run ended in is named rather than inferred from a status nobody decodes.
#
# THE EXIT STATUS IS THE SCRIPT'S. row_run_bounded returns what the script returned, so a caller keeps judging the row by
# the script's own status; ROW_RUN_STATE says how it got there. A timeout is 124 (137 when the KILL was needed) and that
# is not a FAIL of the script's subject - it is a NO-SIGNAL, and the caller decides which row says so.

# The row scripts a walk runs: <name>_rows.sh, matched on the process args, excluding this walk and its own children.
row_sweep_pids() {
  ps -ef 2>/dev/null | grep '[r]ows\.sh' | grep -v 'gate_walk' | awk '{print $2}'
}

# row_sweep_names: the same processes as "pid: argv", so a row can name what it found instead of a bare pid. A pid alone
# is a number a reader has to go and resolve after the process is gone; the argv is the thing that says which script was
# pressing the device, and it is what the reader needs while deciding whether the run it is looking at measured the app.
row_sweep_names() {
  ps -eo pid=,args= 2>/dev/null | grep '[r]ows\.sh' | grep -v 'gate_walk' | sed 's/^ *\([0-9][0-9]*\) */\1: /'
}

# row_sweep: stop them. 0 = there was nothing to stop. 1 = something was running and is now gone; ROW_SWEPT names the pids.
# A process that survives SIGTERM gets SIGKILL after the grace period - a reader blocked on a device read does not always
# act on TERM, and leaving it running is the contamination this function exists to end.
row_sweep() {
  local pids alive i
  ROW_SWEPT=""
  pids=$(row_sweep_pids)
  [ -n "$pids" ] || return 0
  ROW_SWEPT=$(printf '%s' "$pids" | tr '\n' ' ' | sed 's/ $//')
  kill -TERM $pids 2>/dev/null || true
  alive=$pids
  for i in 1 2 3 4 5; do
    sleep 1
    alive=$(row_sweep_pids)
    [ -n "$alive" ] || break
  done
  [ -n "$alive" ] && kill -KILL $alive 2>/dev/null
  return 1
}

ROW_RUN_T=${ROW_RUN_T:-900}
ROW_RUN_STATE=""

# row_run_bounded <script> <apk> <outdir>: run it under a ceiling, keep its own status, name how it ended in ROW_RUN_STATE
# (ok | timeout | killed). The log goes to <outdir>.log, which is where the walk already read it from.
#
# THE CEILING IS A CHILD OF THE WALK, SO THE WALK HAS TO BE ABLE TO TAKE IT DOWN. On 28 Dec a leg at f64ce393 left
# `bash tools/qa/tablet_rows.sh .../reg-tablet_rows` running for 24 minutes with ppid 1 against a 900s ceiling: the walk
# was stopped, timeout died with it, the script it had wrapped was reparented to init, and from that moment nothing held a
# ceiling or a TERM. A ceiling enforced by a child of the thing being killed is not a ceiling. So the script is started in
# a session of its own (setsid), the id of that session is kept in ROW_CHILD_PGID, and row_kill_child() can take the whole
# group down - including the logcat readers a row script forks, which is what the same leg left four of.
#
# WHAT THIS DOES NOT COVER: a SIGKILL of the walk with no TERM first. Nothing inside the walk survives that, and the
# defence there is the next leg's row_sweep at the start, which is what stops a survivor before it writes a row.
ROW_CHILD_PGID=""

# row_kill_child: KILL the group of the script this walk started, if there is one. KILL and not TERM, because this runs in
# the walk's own TERM/INT handler and a script blocked in an adb read does not always act on TERM.
row_kill_child() {
  [ -n "${ROW_CHILD_PGID:-}" ] || return 0
  # NO `--` HERE: bash reads `kill -KILL -- -1234` as pid -1234 and answers "No such process", so the group
  # kill that this function exists for silently does nothing and the script survives - which is exactly the
  # leak it was written to stop. `-1234` after the signal is the process group, and that is what is sent.
  kill -KILL "-$ROW_CHILD_PGID" 2>/dev/null || kill -KILL "$ROW_CHILD_PGID" 2>/dev/null
  ROW_CHILD_PGID=""
  return 0
}

# ROW_RUN_SECS is what the last bounded script actually took, so a caller can print it beside the ceiling. The walk used to
# report only a total, and a total cannot show which script ate the ceiling: on a solo leg at ROW_RUN_T=1800 one script can
# take all of it and the summary reads the same as eight scripts sharing it fairly.
ROW_RUN_SECS=""

row_run_bounded() {
  local s=$1 a=$2 o=$3 rc=0 _t0 _t1
  ROW_RUN_STATE=""
  _t0=$(date +%s)
  if command -v setsid >/dev/null 2>&1; then
    setsid timeout --signal=TERM --kill-after=30 "$ROW_RUN_T" bash "$s" "$a" "$o" > "$o.log" 2>&1 &
  else
    timeout --signal=TERM --kill-after=30 "$ROW_RUN_T" bash "$s" "$a" "$o" > "$o.log" 2>&1 &
  fi
  ROW_CHILD_PGID=$!
  wait "$ROW_CHILD_PGID" 2>/dev/null; rc=$?
  ROW_CHILD_PGID=""
  _t1=$(date +%s)
  ROW_RUN_SECS=$(( _t1 - _t0 ))
  case "$rc" in
    124|137) ROW_RUN_STATE="timeout" ;;
    143)     ROW_RUN_STATE="killed" ;;
    *)       ROW_RUN_STATE="ok" ;;
  esac
  # PER SCRIPT, NOT JUST THE TOTAL. The line goes to stderr so it never lands inside a row's own results.md, and it names
  # the ceiling beside the elapsed time so "which script ate it" is answerable from the log alone.
  printf 'row_run_bounded: %s %ss of %ss ceiling (%s)\n' "$(basename "$s")" "$ROW_RUN_SECS" "$ROW_RUN_T" "$ROW_RUN_STATE" >&2
  return "$rc"
}
