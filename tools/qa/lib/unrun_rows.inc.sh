# unrun_rows.inc.sh - one NO-SIGNAL row for every id a script declares, when the script stops before writing it.
#
# WHY THIS IS SHARED AND NOT A LIST. Four scripts stop early - a failed fixture, a device that is not there, a
# document that is not open - and each writes NO-SIGNAL rows for a hand-kept list of ids. Every id the list forgot
# never reaches the ledger at all, and a row that never runs is not a measurement: row_population_check reads it as
# "declared, never emitted", and a reader scanning results.md sees a table that simply has no line for it. On run
# 51894428011 the four stops left 82 declared ids unwritten, and completion_ime_rows.sh's own list of eighteen was
# six short (ACCEPT-DOTENV-SCOPE, ACCEPT-PALETTE-RANK, ACCEPT-PALETTE-RANK-CTRL, ACCEPT-PY-SIG-CTRL,
# ACCEPT-PY-SIG-PATH, ACCEPT-PY-SIG-ROOT).
#
# THE DECLARATIONS ARE READ, NOT KEPT. unrun_rows.py parses the script's emitter call sites with the same reader
# row_population_check uses to call a row missing, so the stop and the checker cannot disagree about what the script
# declares. A second list here would be a second opinion, and it would rot the same way the hand lists did.
#
# CONTRACT
#   unrun_rows_flush REASON [FALLBACK_FEATURE]
#       writes "| ID | FEATURE | MANUAL | NO-SIGNAL: not run: REASON |" for every id the script declares and the
#       ledger does not hold, echoing the count. The feature comes from the row's own call site; when that text is
#       built at run time (a variable), FALLBACK_FEATURE is used instead, so a ledger cell never carries "$VAR".
#       UNRUN_SCRIPT overrides which script's declarations are read (default $0).
#       Returns 0 whether or not anything was missing: a stop must not fail because the flush had nothing to do.
. "$(dirname "${BASH_SOURCE[0]}")/row_precondition.inc.sh"
. "$(dirname "${BASH_SOURCE[0]}")/row_evidence_sweep.inc.sh"   # row_evidence_sweep(): no row stands on bytes this run never wrote   # precondition_row(): the row shape a stop writes
# A FLUSHED ROW MUST NOT READ AS A PLAIN NO-SIGNAL. A row that ran and measured nothing, and a row that never ran at
# all, are different facts about a run: the first says the subject was there and unreadable, the second says the script
# died before its subject was ever in front of it. So the trap does not pass a bare reason - it names the exit status and
# the script it came from, and the cell carries all three: that the row never ran, why the script stopped, and where.
# The caller's own sentence still leads when it has one (a document that was not open, a fixture that never built),
# because that sentence is the precondition; the status and the script are appended to it.
unrun_rows_on_exit() { # $1 = the exit status; $2 = the script's own trap commands, run after the flush
  local st=${1:-0} chain=${2:-}
  # A SCRIPT THAT FINISHED DID NOT STOP, AND THE CELL MUST NOT SAY IT DID. The old sentence was
  # "the script stopped before this row ran (exit status 0)" - a contradiction that reads to anyone scanning the ledger
  # as a crash, when what happened is that the script ran to its end and never wrote an id its own call sites declare.
  # The two are different facts and the reader of a cell needs to be told which one it has.
  local why
  if [ -n "${UNRUN_WHY:-}" ]; then
    # THE DEFAULT STAYS ON THE READ: a script that never sets UNRUN_WHY must not abort under set -u, and
    # unassigned_reads_check reds a bare $UNRUN_WHY in a library every row script sources. It did, on this line.
    why="${UNRUN_WHY:-} (exit status $st, from the EXIT trap in $(basename "${UNRUN_SCRIPT:-$0}"))"
  elif [ "$st" = 0 ]; then
    why="the script finished without writing this row: the id is declared at a call site this build did not reach, and the script names no condition for it (exit status 0, from the EXIT trap in $(basename "${UNRUN_SCRIPT:-$0}"))"
  else
    why="the script stopped before this row ran (exit status $st, from the EXIT trap in $(basename "${UNRUN_SCRIPT:-$0}"))"
  fi
  unrun_rows_flush "$why"
  [ -n "$chain" ] && eval "$chain"
  return 0
}

unrun_rows_flush() {
  local why=${1:-the script stopped before this row ran} fallback=${2:-} id feat n=0 rc=0 reader
  [ -n "${OUT:-}" ] && [ -f "$OUT/results.md" ] || return 0
  reader="$(dirname "${BASH_SOURCE[0]}")/../unrun_rows.py"
  while IFS=$'\t' read -r id feat; do
    [ -n "$id" ] || continue
    precondition_row "$id" "${feat:-${fallback:-$id}}" "not run: $why"
    # A MACHINE LINE PER UNRUN ID, BECAUSE A READER THAT MATCHES A SENTENCE IS READING PROSE. The arm summary used to
    # look for "exited before this row ran" and the ledger that opened this item says "ended (exit 2) before this cell
    # ran" - two sentences for one fact, so the summary counted zero on the very run that motivated it. The sentence
    # stays for the person reading the cell; this line is the field they read. Outside the table on purpose, so a
    # markdown renderer ignores it and a concatenated aggregate keeps it.
    printf 'UNRUN %s\n' "$id" >> "$OUT/results.md"
    n=$((n + 1))
  done < <(python3 "$reader" --script "${UNRUN_SCRIPT:-$0}" --results "$OUT/results.md" 2>"$OUT/unrun-rows.err")
  rc=$?
  # AN EMPTY ANSWER IS A FINDING, NOT A CLEAN LEDGER. If the reader failed, the loop above wrote nothing and this
  # function would report "0 rows", which reads exactly like "every declared row was already there".
  if [ "$rc" != 0 ] || [ -s "$OUT/unrun-rows.err" ]; then
    echo "unrun rows: the reader could not say which ids are missing ($(tr '\n' ' ' < "$OUT/unrun-rows.err")), so the ledger below is not known to be complete" >&2
    return 0
  fi
  [ "$n" -gt 0 ] && echo "unrun rows: $n declared id(s) this script had not written are now NO-SIGNAL - $why" >&2
  return 0
}
