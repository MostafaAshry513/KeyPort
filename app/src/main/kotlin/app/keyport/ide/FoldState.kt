package app.keyport.ide

/**
 * Pure fold bookkeeping (no Android types), used by FoldingLayout and unit tested on the JVM.
 * A fold [start, end] keeps line `start` visible and hides start+1..end. Lines are 0-based.
 * Folds are kept sorted by start and never nest in the stored list (a new outer fold replaces inner ones).
 */
class FoldState {
    var starts = IntArray(0)
    var ends = IntArray(0)

    val isEmpty: Boolean get() = starts.isEmpty()
    val ranges: List<FoldRange> get() = starts.indices.map { FoldRange(starts[it], ends[it]) }
    val hiddenTotal: Int get() { var n = 0; for (i in starts.indices) n += ends[i] - starts[i]; return n }

    fun isHidden(line: Int): Boolean { for (i in starts.indices) if (line > starts[i] && line <= ends[i]) return true; return false }
    fun isFoldedStart(line: Int) = starts.any { it == line }

    /** Visible row that shows [line] (a hidden line maps to its fold start). */
    fun rowOfLine(line: Int): Int {
        var l = line
        for (i in starts.indices) if (l > starts[i] && l <= ends[i]) { l = starts[i]; break }
        var hidden = 0
        for (i in starts.indices) if (ends[i] < l) hidden += ends[i] - starts[i]
        return l - hidden
    }

    fun lineOfRow(row: Int, lineCount: Int): Int {
        var line = row.coerceAtLeast(0)
        for (i in starts.indices) { if (line > starts[i]) line += ends[i] - starts[i] else break }
        return line.coerceIn(0, (lineCount - 1).coerceAtLeast(0))
    }

    /** Folds [start, end]. A new fold replaces folds it contains and is ignored when inside an existing fold. */
    fun fold(start: Int, end: Int, lineCount: Int): Boolean {
        val last = lineCount - 1
        val s = start.coerceIn(0, last); val e = end.coerceIn(0, last)
        if (e <= s) return false
        if (starts.indices.any { s >= starts[it] && e <= ends[it] }) return false
        val keep = starts.indices.filter { !(starts[it] >= s && ends[it] <= e) }
        val ns = ArrayList<Int>(); val ne = ArrayList<Int>()
        for (i in keep) { ns.add(starts[i]); ne.add(ends[i]) }
        ns.add(s); ne.add(e)
        val order = ns.indices.sortedBy { ns[it] }
        starts = IntArray(order.size) { ns[order[it]] }
        ends = IntArray(order.size) { ne[order[it]] }
        return true
    }

    /** Unfolds the fold whose start is [line] or that hides [line]. */
    fun unfoldAt(line: Int): Boolean {
        val i = starts.indices.firstOrNull { line >= starts[it] && line <= ends[it] } ?: return false
        removeAt(i)
        return true
    }

    fun unfoldAll(): Boolean { if (starts.isEmpty()) return false; starts = IntArray(0); ends = IntArray(0); return true }

    /** Opens whatever hides [line]; true if anything changed. */
    fun reveal(line: Int): Boolean { var any = false; while (isHidden(line) && unfoldAt(line)) any = true; return any }

    fun removeAt(i: Int) {
        starts = starts.filterIndexed { k, _ -> k != i }.toIntArray()
        ends = ends.filterIndexed { k, _ -> k != i }.toIntArray()
    }

    private fun openHidden(line: Int): Boolean {
        var any = false
        var j = 0
        while (j < starts.size) { if (line > starts[j] && line <= ends[j]) { removeAt(j); any = true } else j++ }
        return any
    }

    /** Text inserted from (startLine) to (endLine). Returns true when folds changed. */
    fun onInsert(startLine: Int, endLine: Int): Boolean {
        if (starts.isEmpty()) return false
        val delta = endLine - startLine
        if (delta == 0) return openHidden(startLine)   // edit inside a hidden line opens it; the start line keeps its fold
        var i = 0
        while (i < starts.size) {
            if (startLine < starts[i]) { starts[i] += delta; ends[i] += delta; i++ }
            else if (startLine <= ends[i]) removeAt(i)   // newline inside or at the start line of a fold opens it
            else i++
        }
        return true
    }

    /** Text deleted from (startLine) to (endLine). Returns true when folds changed. */
    fun onDelete(startLine: Int, endLine: Int): Boolean {
        if (starts.isEmpty()) return false
        val delta = endLine - startLine
        if (delta == 0) return openHidden(startLine)
        var i = 0
        while (i < starts.size) {
            if (endLine < starts[i]) { starts[i] -= delta; ends[i] -= delta; i++ }
            else if (startLine > ends[i]) i++
            else removeAt(i)
        }
        return true
    }

    /** Folds as [start0, end0, start1, end1, ...]. */
    fun snapshot(): IntArray { val a = IntArray(starts.size * 2); for (i in starts.indices) { a[2 * i] = starts[i]; a[2 * i + 1] = ends[i] }; return a }

    /** Re-applies a saved snapshot. Ranges past the end of the text are dropped. */
    fun restore(snap: IntArray, lineCount: Int) {
        starts = IntArray(0); ends = IntArray(0)
        var i = 0
        while (i + 1 < snap.size) { if (snap[i + 1] < lineCount) fold(snap[i], snap[i + 1], lineCount); i += 2 }
    }
}
