package app.keyport.ide

/**
 * Stepping through a document's problems, for Alt+F8 and Alt+Shift+F8.
 *
 * WHY THE STEP IS PURE AND TESTED ON THE DESKTOP. Everything else in this feature is wiring: a key reaching the
 * activity, the caret being moved, a status line being written. The part that can be wrong in a way a device row would
 * report as "the caret went somewhere odd" is which problem is next, what wraps and what an empty list does, so that
 * part lives here and the JVM tests cover it.
 */
data class ProblemStep(val diag: Diag, val ordinal: Int, val total: Int)

object Problems {
    /**
     * The problem after ([line], [col]) in reading order, or before it when [forward] is false.
     *
     * Wraps in both directions: after the last problem comes the first, and before the first comes the last, which is
     * what a keyboard step does everywhere else in this app. [list] is not assumed to be sorted; problems at the same
     * position keep the order they arrived in, so the same list always steps the same way.
     */
    fun next(list: List<Diag>, line: Int, col: Int, forward: Boolean): ProblemStep? {
        if (list.isEmpty()) return null
        val sorted = list.sortedWith(compareBy<Diag>({ it.line }, { it.col }))
        if (forward) {
            val i = sorted.indexOfFirst { it.line > line || (it.line == line && it.col > col) }
            val k = if (i >= 0) i else 0
            return ProblemStep(sorted[k], k + 1, sorted.size)
        }
        val i = sorted.indexOfLast { it.line < line || (it.line == line && it.col < col) }
        val k = if (i >= 0) i else sorted.size - 1
        return ProblemStep(sorted[k], k + 1, sorted.size)
    }
}
