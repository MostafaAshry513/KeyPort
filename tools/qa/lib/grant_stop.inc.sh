# grant_stop.inc.sh - the run that never got its folder grant says so, counts what it wrote, and answers 2.
#
# WHY THIS IS A LIB AND NOT FOUR LINES IN THE LEG. When the picker never lands the folder, folder_open_rows.sh writes ten
# NO-SIGNAL rows and then has to say, in one sentence, that the run measured nothing - and it used to end that path with
# `exit 0`, which skips lib/exit_tail.inc.sh and tells a caller the opposite of what the ledger says. The sentence and the
# count are the whole repair, so they live where a host test can drive them: the leg cannot be run without a device, and a
# fixture that runs once in somebody's shell is not a test.
#
# THE COUNT IS READ OFF THE LEDGER, NOT ASSUMED. How many rows abstained depends on how far the leg got before the grant
# failed - FO-OPEN and FO-FILE always, the eight tree rows always, and a future row that changes that list must not have to
# change this number.
#
# WHAT IT SOURCES AND WHY. resn is the NO-SIGNAL emitter, and it lives in lib/rows.inc.sh. This file called it without
# sourcing it, which resolves at run time only because every caller happens to source rows.inc.sh first - a lib that
# depends on its caller is the same defect as a row that borrows a sibling's function, and helper_defs_check read it as an
# undeclared dependency on the push that landed it. So the dependency is declared here, in the file whose whole purpose is
# to be shared. Sourcing is idempotent: a caller that already sourced rows.inc.sh gets the same definitions again.
. "$(dirname "${BASH_SOURCE[0]}")/rows.inc.sh"   # resn(): the NO-SIGNAL emitter this file writes its rows through

# THE RETURN IS 2 AND NOT AN EXIT. A lib that exits ends its caller's process from underneath it, and the caller still has
# to stop its logcat and print the ledger; so this returns the code and the leg exits with it.
grant_stop() { # $1 = the reason (may be empty), $2 = the pass that produced it, $3.. = the row ids that abstain
  local why=${1:-} pass=${2:-the picker pass} n
  shift 2 2>/dev/null || shift $#
  # A REASON THAT IS EMPTY IS NOT A REASON, AND "SOMETHING WENT WRONG" IS NOT ONE EITHER. The pass that returned without a
  # sentence is named, because the reader of a log with no reason wants to know which step to look at - and the name is the
  # one thing this file can know for certain.
  [ -n "$why" ] || why="NOT-NAMED: $pass returned without a reason, so the screen it stopped on is not named"
  local r
  for r in "$@"; do
    resn "$r" "the claim this cell makes about the product" "not run: the project folder was never granted, so no tree was on screen: $why"
  done
  n=$(grep -c 'NO-SIGNAL' "${OUT:-}/results.md" 2>/dev/null || true); n=${n:-0}
  printf 'QA EXIT 2: this run measured nothing - %s row(s) in the ledger are NO-SIGNAL because the folder grant never landed, and no row was written for the subject. Why: %s. The ledger is %s/results.md; the exit is 2 because the code reports whether the run measured, not what it found.\n' \
    "$n" "$why" "${OUT:-}"
  return 2
}
