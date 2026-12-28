#!/usr/bin/env bash
# row_sweep_selftest.sh - the walk's two guards, measured on the host: a leftover row script is found and stopped, and a
# nested run is bounded by a ceiling instead of by trust. No device, no adb.
#
# WHY THE SUBJECT IS A REAL PROCESS AND NOT A MOCK. The sweep's whole question is "is something else driving this device
# right now", and a mock answers a question about the mock. So the case starts a real `*_rows.sh` that sleeps, requires
# the sweep to see it, and requires it to be gone afterwards - which is the property the walk depends on and the one a
# stub cannot show.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
. tools/qa/lib/row_sweep.inc.sh

fails=0
case_() { # name expected actual
  if [ "$2" = "$3" ]; then printf '  PASS  %s\n' "$1"
  else printf '  FAIL  %s   expected %s, got %s\n' "$1" "$2" "$3"; fails=$((fails + 1)); fi
}
# SABOTAGE=1 flips the one case that proves a leftover is seen at all, so mutation_harness.py has a switch it can throw
# to show this file would say so if the sweep went blind.
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo 1; }

# A SLEEPER THAT TAKES ITS OWN CHILD WITH IT. A plain `sleep 60` under a killed wrapper leaves the sleep behind as an
# orphan, which would make this test the thing the sweep exists to clean; the fake holds its child and kills it on TERM.
mkfake() {
  cat > "$1" <<'FAKE'
#!/usr/bin/env bash
trap 'kill "$child" 2>/dev/null; exit 0' TERM INT
sleep 60 & child=$!
wait "$child"
FAKE
}

d=$(mktemp -d 2>/dev/null) || d=""
if [ -z "$d" ] || [ ! -d "$d" ]; then
  echo "row_sweep_selftest: no temporary directory could be created, so this run had nowhere to write and measured nothing" >&2
  exit 2
fi
trap 'rm -rf "$d"' EXIT

# 1. a quiet machine: nothing to stop, and the sweep says so rather than claiming a kill it did not make.
row_sweep; case_ 'nothing running: the sweep reports nothing to stop' 0 "$?"
case_ 'and it names no pid' '' "$ROW_SWEPT"

# 2. a leftover row script is seen. The name matters: the pattern is the row scripts the walk runs, so a differently
# named sleeper must not be swept - that is case 3.
mkfake "$d/zz_leftover_rows.sh"
bash "$d/zz_leftover_rows.sh" & LEFT=$!
sleep 0.5
found=$(row_sweep_pids | grep -c "^${LEFT}$")
case_ 'a leftover row script is seen by the sweep' "$(sab)" "$found"
row_sweep; case_ 'and the sweep stops it' 1 "$?"
sleep 0.3
if kill -0 "$LEFT" 2>/dev/null; then gone=0; else gone=1; fi
case_ 'the leftover is gone after the sweep' 1 "$gone"
wait "$LEFT" 2>/dev/null

# 3. the pattern is the row scripts, not every process: a sleeper with another name is left alone.
mkfake "$d/zz_sleeper.sh"
bash "$d/zz_sleeper.sh" & OTHER=$!
sleep 0.5
case_ 'a process that is not a row script is not swept' 0 "$(row_sweep_pids | grep -c "^${OTHER}$")"
kill -TERM "$OTHER" 2>/dev/null; wait "$OTHER" 2>/dev/null

# 4. the bounded run keeps the script's own status and says how it ended.
printf '#!/usr/bin/env bash\nexit 3\n' > "$d/zz_exit_rows.sh"
ROW_RUN_T=30 row_run_bounded "$d/zz_exit_rows.sh" apk "$d/exit"; rc=$?
case_ "a script's own status comes back unchanged" 3 "$rc"
case_ 'and the state is ok' 'ok' "$ROW_RUN_STATE"

# 5. and a script that hangs is stopped by the ceiling rather than by the walk's patience.
mkfake "$d/zz_hang_rows.sh"
ROW_RUN_T=2 row_run_bounded "$d/zz_hang_rows.sh" apk "$d/hang"; rc=$?
case_ 'a hanging script is stopped by the ceiling (124)' 124 "$rc"
case_ 'and the state is timeout, not a verdict on the script' 'timeout' "$ROW_RUN_STATE"
case_ 'the log the walk reads is still written' 1 "$([ -f "$d/hang.log" ] && echo 1 || echo 0)"

# 6. the row that stops a step names the process it found, with its argv - a pid alone is resolved after the process is gone.
mkfake "$d/zz_named_rows.sh"
bash "$d/zz_named_rows.sh" & NAMED=$!
sleep 0.5
case_ 'the sweep names what it found, with the script'"'"'s own name and not only a pid' 1 \
  "$(row_sweep_names | grep -c "^${NAMED}: .*zz_named_rows\.sh")"
row_sweep >/dev/null 2>&1 || true
wait "$NAMED" 2>/dev/null

# 7. THE CASE THE WALK LEAKED ON. A leg at f64ce393 left tablet_rows.sh running for 24 minutes with ppid 1 against a
# 900s ceiling: the walk was stopped, timeout died with it, and the script it had wrapped was reparented to init. The same
# leg left four adb logcat readers from earlier legs, two of them appending to one file - so what a row script forks is
# part of the same question. This case stops the runner the way a cancelled job does (TERM to the runner, not to the
# script) while a row script is holding a reader, and requires BOTH the script and the reader to have stopped.
#
# JUDGED ON PIDS, NEVER ON COMMAND LINES. A filter that counts a script by name also counts the shell whose argv contains
# that name - that is how an earlier version of this case red on the fixed lib and reported the test's own process.
# A ZOMBIE COUNTS AS STOPPED: its pid is still in the table but nothing is running, and it is reaped by init once the
# runner that was its parent is gone.
cat > "$d/zz_fork_rows.sh" <<'FORK'
#!/usr/bin/env bash
echo $$ > "$FORK_SELF"
sleep 60 & echo $! > "$FORK_KID"
wait
FORK
chmod +x "$d/zz_fork_rows.sh"
FORK_SELF="$d/f7.self"; FORK_KID="$d/f7.kid"; export FORK_SELF FORK_KID
rm -f "$FORK_SELF" "$FORK_KID"
( . tools/qa/lib/row_sweep.inc.sh
  trap 'row_kill_child; exit 143' TERM INT HUP
  row_run_bounded "$d/zz_fork_rows.sh" apk "$d/fork" ) >/dev/null 2>&1 &
RUNNER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$FORK_KID" ] && break; sleep 0.3; done
fself=$(cat "$FORK_SELF" 2>/dev/null); fkid=$(cat "$FORK_KID" 2>/dev/null)
kill -TERM "$RUNNER" 2>/dev/null
sleep 2
stops() { local st; st=$(ps -o stat= -p "${1:-0}" 2>/dev/null | tr -d ' '); [ -z "$st" ] && return 0; case "$st" in Z*) return 0 ;; esac; return 1; }
case_ 'the row script the runner started has stopped after the runner is TERMed' 'stopped' "$(stops "$fself" && echo stopped || echo running)"
case_ 'and the reader it forked stopped with it' 'stopped' "$(stops "$fkid" && echo stopped || echo running)"
wait "$RUNNER" 2>/dev/null
kill -9 "$fself" "$fkid" 2>/dev/null

# 8. AND THE TRAP MUST NOT TOUCH THE NORMAL PATH: a clean run still returns the script's own status and its EXIT chain
# still runs. A TERM/INT handler is the kind of thing that quietly turns a green run into 143.
printf '#!/usr/bin/env bash\nexit 0\n' > "$d/zz_clean_rows.sh"; chmod +x "$d/zz_clean_rows.sh"
clean=$( ( . tools/qa/lib/exit_chain.inc.sh
           . tools/qa/lib/row_sweep.inc.sh
           trap 'row_kill_child; exit 143' TERM INT HUP
           unrun_rows_on_exit() { echo flush > "$d/chain"; }
           row_evidence_sweep() { :; }
           row_run_bounded "$d/zz_clean_rows.sh" apk "$d/clean"; echo "rc=$?" ) 2>/dev/null )
case_ 'a clean run under the trap still returns the script'"'"'s own status' 'rc=0' "$clean"
case_ 'and the EXIT chain still ran' 'flush' "$(cat "$d/chain" 2>/dev/null)"

# NOTHING THIS FILE STARTED OUTLIVES IT. A case that leaves a sleeper behind would make the next run's first case read
# a machine that is not quiet, and the walk's own guard would have to clear a process a test made.
row_sweep >/dev/null 2>&1 || true

if [ "$fails" = 0 ]; then printf 'row sweep self-test: %d case(s) passed\n' 15
else printf 'row sweep self-test: %d case(s) wrong\n' "$fails"; exit 1; fi
