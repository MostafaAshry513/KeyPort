# row_window.inc.sh - the ledger's window cursor, closed by the emitter that writes the row.
#
# WHY THIS IS A LIB AND NOT A LINE IN EACH SCRIPT
#   crashed() reads only the part of the log written while the current row was running, and the start of that window is
#   ROWLOG - the log's length when the previous row ended. Run 48225957126 is what happens without it: one ANR at 04:59:53
#   marked every row after it FAIL, including rows whose own evidence read "no crash, no new ANR", and six good readings
#   became FAILs.
#
#   The caret arm's move out of run_f01_f22.sh lost two preamble blocks that nobody noticed for a night, and this cursor is
#   the same kind of thing: a run-level variable maintained as a side effect of something else. So it is not remembered, it
#   is closed by the emitter itself. A script that writes its rows through lib/rows.inc.sh or lib/row_cells.inc.sh gets the
#   window without doing anything, and cannot forget it.
#
# WHAT IT IS NOT
#   Not a timer and not a filter: it moves to the end of the log as it stands when the row was written, so whatever the row
#   caused - including a crash - stays inside that row's window and cannot reach the next one.

ROWLOG=${ROWLOG:-0}

row_window_close() { # the log's length at the end of the row just written: where the next row's window starts
  local n
  # THE LOG IS THE DRIVER'S TO CREATE, AND THIS SAYS SO WITHOUT COMPLAINING. A row script starts the capture; a driver that
  # never did has no window to move, and the redirect below printed "No such file or directory" on every row it was asked
  # for - noise that reads like a harness fault on a run where nothing was wrong. No file means no window: the cursor stays
  # where it was, which is the same answer the unreadable case gives.
  local log="${OUT:-}/logcat-full.txt"
  [ -f "$log" ] || return 0
  n=$(wc -l < "$log" 2>/dev/null) || return 0    # an unreadable log leaves the cursor where it was
  [ -n "$n" ] || return 0                                            # rather than resetting it to zero, which would hand the
  ROWLOG=$(( n + 0 ))                                                # next row the whole log - the defect this exists for
}
