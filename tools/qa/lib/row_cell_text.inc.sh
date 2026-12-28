# row_cell_text.inc.sh - row_flatten(), the one cell sanitiser, where both writer libraries can reach it.
#
# WHY IT IS ITS OWN FILE AND NOT PART OF row_cells.inc.sh. A results.md row is pipe-delimited and both readers that decide
# anything split it on pipes, so a '|' or a newline interpolated into a cell shifts that row's columns and its neighbours'.
# Two libraries write rows: row_cells.inc.sh (res, resm) and rows.inc.sh (resn). row_flatten lived in row_cells.inc.sh, so
# rows.inc.sh's resn wrote its cells raw - which is the hole this file closes. Sourcing row_cells.inc.sh from rows.inc.sh
# would have closed it by also DEFINING res() and resm() in every script that sources rows.inc.sh: a script that asked for
# the NO-SIGNAL emitter would silently gain two others, which is a semantic change riding a sanitiser fix. So the sanitiser
# moves down into its own file, and each writer library sources this one and nothing else from the other.
#
# CONTRACT
#   row_flatten TEXT   sets ROWCELL to TEXT with every '|' replaced by '/' and every newline by a space. It sets a variable
# mark_written ID   the hook every emitter calls once it has written a row. It is a no-op here, and it is defined HERE
#                   and nowhere else: row_cells.inc.sh, rows.inc.sh and row_precondition.inc.sh each carried an identical
#                   copy, so whichever include a script sourced last owned the name - harmless while all three were empty,
#                   and a silent decision about whether the hook runs the moment one of them implements it. Every writer
#                   library sources this file for row_flatten, so this is the one place all of them already agree on. A
#                   script that tracks written ids still defines mark_written after sourcing its writer, which overrides
#                   this one; that is the contract, and it now has a single default to override.
#                      instead of printing, so a writer can flatten three cells without three subshells per row.

row_flatten() { ROWCELL=${1//|//}; ROWCELL=${ROWCELL//$'\n'/ }; }

# THE ONE DEFINITION. See the contract above: three identical copies lived in three includes and whichever came last owned
# the name. A script that tracks written ids defines its own mark_written after sourcing its writer, which overrides this.
mark_written() { :; }
