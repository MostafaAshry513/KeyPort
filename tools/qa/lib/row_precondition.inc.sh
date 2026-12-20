# row_precondition.inc.sh - the row a script writes when it could not reach its subject, with that script's own sentence.
#
# WHY THIS IS SHARED. Four scripts express the same fact in four spellings: fold_mc_rows' DOCW ("no document was open in the
# fixture"), caret_rows' precondition_unmet() and its SAF_* reasons, qa_touch's resnc ("the harness caused it"), and
# persist_rows' waiting()/blocked_all() ("not run: the session stopped at ..."). Every one of them means "this row measured
# nothing, and here is why", and every one wrote the row itself: the same four-column line, the same MANUAL verdict, the same
# NO-SIGNAL prefix, the same window close, copied. The copies are what a deletion batch cannot touch, because the row shape
# is only as good as the copy that is left - so the shape lives here once and the callers keep only their sentences.
#
# WHAT IT IS NOT. It is not a verdict. A row that could not reach its subject is MANUAL; the caller that has a measurement
# anyway (an app that died, a crash inside the row's window) computes its own verdict and passes it as the fourth argument,
# and the evidence still says NO-SIGNAL because the row still measured nothing about the feature. app_guard's FAIL and
# persist_rows' ROW_EXPECT_DEAD stay in their own scripts: the first is a death turned into a red, the second is an
# exemption from a check, and neither is a row shape.
#
# CONTRACT
#   precondition_row ID FEATURE REASON [VERDICT]
#       writes "| ID | FEATURE | VERDICT | NO-SIGNAL: REASON |" to $OUT/results.md with all three cells flattened, echoes
#       "ID VERDICT NO-SIGNAL" to stdout, marks the id written and closes the row's window. VERDICT defaults to MANUAL.
#   precondition_close   the post-write step. The default closes the shared window; a script with its own cursor (qa_touch's
#                        win_advance, which moves a log mark as well as the window) defines its own after sourcing this file.
#   mark_written         the no-op from row_cell_text.inc.sh, defined there once for all three writer libraries: a script that
#                        tracks written ids defines its own after sourcing this file.

. "$(dirname "${BASH_SOURCE[0]}")/row_cell_text.inc.sh"   # row_flatten
. "$(dirname "${BASH_SOURCE[0]}")/row_window.inc.sh"      # row_window_close

precondition_close() { row_window_close; }

precondition_row() { # id feature reason [verdict]
  local v=${4:-MANUAL}
  row_flatten "$1"; local i=$ROWCELL
  row_flatten "$2"; local f=$ROWCELL
  row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $v | $e |" >> "$OUT/results.md"
  echo "$1 $v NO-SIGNAL"
  mark_written "$1"
  precondition_close
}
