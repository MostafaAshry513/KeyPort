# exit_chain.inc.sh - the one EXIT handler: flush the rows the ledger is missing, sweep the evidence, put the device
# back the way the script found it. Sourcing this file installs it; a script that has its own cleanup appends it with
# exit_trap_add instead of setting a trap of its own.
#
# WHY ONE HANDLER AND NOT TWENTY-THREE TRAPS. Twenty-three scripts write rows and move the emulator's geometry. Three
# restored the geometry and nothing else (gate_walk, term_probe_rows, fling_probe: `trap 'restorewm' EXIT`), so a stop
# left their declared ids unwritten and the sweep unrun. Eleven more set their own cleanup trap when logcat starts
# (`LOGPID=$!; trap 'kill "$LOGPID" ...' EXIT`), which REPLACES any handler installed before it - so a chain installed at
# the top of those files would be gone by the time the run reached its second row. The rest moved the geometry with no
# handler at all. gap_rows.sh carried the only full chain
# (`trap 'unrun_rows_on_exit "$?" "row_evidence_sweep; restorewm"' EXIT`) and this file is that chain, once.
#
# THE ORDER IS THE POINT AND NOTHING MAY SHORT-CIRCUIT IT: flush -> sweep -> restore. Each step runs whether or not the
# one before it succeeded, because the three answer three different questions and a stopped script needs all three
# answers. exit_chain_selftest.sh proves that with a flush that fails, a sweep that fails and a restore that fails.
#
# THE EXIT STATUS IS THE SCRIPT'S, NOT THE CHAIN'S. The handler returns 0 whatever its steps did: the script's own status
# is the run's status, and a handler that changed it would turn a stop into a verdict. That is also why the steps are
# called with `|| true` and never with `&&`.
#
# A SCRIPT THAT NEEDS ITS OWN ORDER keeps one implementation: exit_chain_run takes a step to run BEFORE the chain (r12's
# own rows-to-ledger copy has to land before the sweep reads the ledger) and EXIT_CHAIN_EXTRA for work that must run
# after it (killing a logcat reader, putting a language server back).

. "$(dirname "${BASH_SOURCE[0]}")/unrun_rows.inc.sh"          # unrun_rows_flush(): the declared ids the ledger is missing
. "$(dirname "${BASH_SOURCE[0]}")/row_evidence_sweep.inc.sh"  # row_evidence_sweep(): no row stands on bytes the run never wrote

_exit_chain_signo() { # $1 = a signal name: its number, for the 128+n status a shell reports
  case "$1" in
    SEGV) echo 11 ;; ABRT) echo 6 ;; TERM) echo 15 ;; INT) echo 2 ;; *) echo 0 ;;
  esac
}

exit_chain_restore() { # the geometry back: a script that defines restorewm gets it, one that does not has nothing to do
  declare -F restorewm >/dev/null || return 0
  restorewm
}

exit_chain_run() { # $1 = the script's exit status, $2 = a step that must run BEFORE the chain (optional)
  local st=${1:-0} first=${2:-}
  # EACH STEP RUNS FOR ITS OWN SAKE, and each failure is swallowed so the next step still runs.
  [ -n "$first" ] && { eval "$first" || true; }
  unrun_rows_on_exit "$st" "" || true
  row_evidence_sweep || true
  exit_chain_restore || true
  [ -n "${EXIT_CHAIN_EXTRA:-}" ] && { eval "$EXIT_CHAIN_EXTRA" || true; }
  return 0
}

exit_trap_add() { # $1 = a command to run at exit, appended AFTER the chain; the chain is never displaced
  local prev
  prev=$(trap -p EXIT | sed -n "s/^trap -- '\(.*\)' EXIT$/\1/p")
  case "$prev" in
    *"$1"*) return 0 ;;   # already there: a function that runs twice must not stack the same cleanup twice
  esac
  trap "${prev:+$prev; }$1" EXIT
}

# A DEATH BY SIGNAL IS ALSO AN EXIT, AND UNTIL THIS LINE IT WAS THE ONE EXIT THAT WROTE NOTHING.
# run 51932400213's land_keyboard_flow.sh job died with SIGSEGV (exit 139) part-way through its cold start: results.md
# held its header and no rows at all, because bash does not run the EXIT trap when a signal kills it. So the ledger said
# nothing - not "these five rows could not be measured", but nothing - and the gate read five declared ids that were
# never written as five rows that failed. A declared id with no row is the one state this whole library exists to
# prevent, and the exit that produces it most often was the one nobody had trapped.
#
# THE STATUS IS 128+THE SIGNAL, the number a shell reports for a signal death, so a flushed row's reason reads the same
# as the job's exit code and a reader can match them. Each trap runs the chain and then re-exits with that status:
# without the exit, bash would continue from where the signal arrived, which is a script resuming mid-row with a broken
# assumption. exit_chain_run already swallows each step's failure, so a flush that itself fails cannot loop here.
exit_chain_signal() { # $1 = the signal number
  local st=$((128 + ${1:-0}))
  trap - EXIT SEGV ABRT TERM INT
  exit_chain_run "$st" || true
  exit "$st"
}
for _sig in SEGV ABRT TERM INT; do
  trap "exit_chain_signal $(_exit_chain_signo $_sig)" "$_sig"
done
unset _sig

# INSTALLED ON SOURCE, so a script's change is one line. A script that installs a trap of its own after this line takes
# the chain out of the path - which is why the cleanup traps in this tree use exit_trap_add instead.
trap 'exit_chain_run "$?"' EXIT
