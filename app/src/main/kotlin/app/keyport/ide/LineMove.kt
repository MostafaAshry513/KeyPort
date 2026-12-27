package app.keyport.ide

/**
 * Moving lines one step, for one caret or for many: which lines travel, and where each one lands.
 *
 * THE ORDERING IS THE WHOLE PROBLEM WITH SEVERAL CARETS, and it is why this is a pure function with its own tests rather than a
 * loop over the carets. Two carets on adjacent lines are a BLOCK: moving down, the pair keeps its own order and swaps with the line
 * below it - a per-caret loop would have the lower line move first and then the upper one move into the hole it left, which both
 * scrambles the pair and puts the caret on text it never selected. Two carets separated by untouched lines are two independent
 * moves, and neither may see the other's offsets, so the runs are found first and each run moves as one.
 *
 * THE EDGES REFUSE rather than wrap, and a run that cannot move leaves every caret in it where it was - the same answer the
 * single-caret command gives at the top and bottom of a file. [Plan.changed] is what the caller checks to know nothing moved.
 */
object LineMove {
    /** The lines after the move, and where each moved line went. */
    data class Plan(val lines: List<String>, val moved: Map<Int, Int>, val changed: Boolean)

    fun plan(lines: List<String>, moving: Set<Int>, down: Boolean): Plan {
        if (lines.isEmpty() || moving.isEmpty()) return Plan(lines, emptyMap(), false)
        val runs = runs(moving.filter { it in lines.indices }.sorted(), lines.size)
        if (runs.isEmpty()) return Plan(lines, emptyMap(), false)
        val out = lines.toMutableList()
        val moved = HashMap<Int, Int>()
        // BOTTOM-UP FOR DOWN AND TOP-DOWN FOR UP: each run has to see the lines as they were before its own swap, and in this
        // order a run's neighbours are still where the indices say they are.
        val order = if (down) runs.asReversed() else runs
        for (r in order) {
            if (down) {
                val below = r.last + 1
                if (below > out.lastIndex) continue          // the run is at the end: it stays, and so do its carets
                val carried = out[below]
                for (i in r.last downTo r.first) out[i + 1] = out[i]
                out[r.first] = carried
                for (i in r) moved[i] = i + 1
            } else {
                val above = r.first - 1
                if (above < 0) continue                      // the run is at the top
                val carried = out[above]
                for (i in r.first..r.last) out[i - 1] = out[i]
                out[r.last] = carried
                for (i in r) moved[i] = i - 1
            }
        }
        return Plan(out, moved, moved.isNotEmpty())
    }

    /** Contiguous runs of [sorted] indices: a run is what moves as one block. */
    private fun runs(sorted: List<Int>, size: Int): List<IntRange> {
        if (sorted.isEmpty()) return emptyList()
        val out = ArrayList<IntRange>()
        var start = sorted[0]
        var prev = sorted[0]
        for (k in 1 until sorted.size) {
            val v = sorted[k]
            if (v == prev + 1) { prev = v; continue }
            out.add(start..prev)
            start = v; prev = v
        }
        out.add(start..prev)
        return out.filter { it.first in 0 until size && it.last in 0 until size }
    }
}
