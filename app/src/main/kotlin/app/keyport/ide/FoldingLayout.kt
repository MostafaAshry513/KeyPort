package app.keyport.ide

import android.util.SparseArray
import io.github.rosemoe.sora.text.Content
import io.github.rosemoe.sora.text.ContentLine
import io.github.rosemoe.sora.util.IntPair
import io.github.rosemoe.sora.widget.CodeEditor
import io.github.rosemoe.sora.widget.layout.LineBreakLayout
import io.github.rosemoe.sora.widget.layout.Row
import io.github.rosemoe.sora.widget.layout.RowIterator

/**
 * KeyPort-owned layout with real code folding (no word wrap). A folded range [start, end] keeps line
 * `start` visible and hides lines start+1..end. Rows are the visible lines; every Layout method maps
 * row <-> line through the folded ranges. Text storage is untouched, so copy, search and undo see all text.
 * The only hook into Sora is CodeEditor.setLayoutFactory (see sora-editor/KEYPORT_CHANGES.md).
 */
class FoldingLayout(editor: CodeEditor, text: Content) : LineBreakLayout(editor, text) {
    private var starts = IntArray(0)
    private var ends = IntArray(0)

    private fun paneIsPrimary() = (editor as? KpEditor)?.primaryPane ?: true

    init { (editor.tag as? Doc)?.let { val f = it.foldsFor(paneIsPrimary()).copyOf(); if (f.isNotEmpty()) restore(f) } }

    // ---------------------------------------------------------------- fold state (all 0-based lines)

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

    fun lineOfRow(row: Int): Int {
        var line = row.coerceAtLeast(0)
        for (i in starts.indices) { if (line > starts[i]) line += ends[i] - starts[i] else break }
        return line.coerceIn(0, (text.lineCount - 1).coerceAtLeast(0))
    }

    /** Folds [start, end] (end > start). Overlapping folds: the new one replaces folds it contains and is ignored if inside an existing fold. */
    fun fold(start: Int, end: Int): Boolean {
        val last = text.lineCount - 1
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
        changed()
        return true
    }

    /** Unfolds the fold whose start is [line] or that hides [line]. Returns true if something opened. */
    fun unfoldAt(line: Int): Boolean {
        val i = starts.indices.firstOrNull { line >= starts[it] && line <= ends[it] } ?: return false
        removeAt(i)
        changed()
        return true
    }

    fun unfoldAll() { if (starts.isNotEmpty()) { starts = IntArray(0); ends = IntArray(0); changed() } }

    /** Opens whatever hides [line]; true if the layout changed. */
    fun reveal(line: Int): Boolean { var any = false; while (isHidden(line) && unfoldAt(line)) any = true; return any }

    private fun removeAt(i: Int) {
        starts = starts.filterIndexed { k, _ -> k != i }.toIntArray()
        ends = ends.filterIndexed { k, _ -> k != i }.toIntArray()
    }

    /** Called after every fold change so the owner can save [snapshot] per document. */
    var onChange: ((IntArray) -> Unit)? = null

    /** Folds as [start0, end0, start1, end1, ...]. */
    fun snapshot(): IntArray { val a = IntArray(starts.size * 2); for (i in starts.indices) { a[2 * i] = starts[i]; a[2 * i + 1] = ends[i] }; return a }

    /** Re-applies a saved snapshot (no onChange call). Invalid ranges are dropped. */
    fun restore(snap: IntArray) {
        starts = IntArray(0); ends = IntArray(0)
        val keepCb = onChange; onChange = null
        var i = 0
        while (i + 1 < snap.size) { if (snap[i + 1] < text.lineCount) fold(snap[i], snap[i + 1]); i += 2 }
        onChange = keepCb
        (editor.tag as? Doc)?.setFolds(paneIsPrimary(), snapshot())
        editor.postInvalidate()
    }

    private fun changed() {
        editor.postInvalidate()
        val snap = snapshot()
        (editor.tag as? Doc)?.setFolds(paneIsPrimary(), snap)
        onChange?.invoke(snap)
    }

    // ---------------------------------------------------------------- text edits keep folds consistent

    override fun afterInsert(content: Content, startLine: Int, startColumn: Int, endLine: Int, endColumn: Int, insertedContent: CharSequence) {
        super.afterInsert(content, startLine, startColumn, endLine, endColumn, insertedContent)
        val delta = endLine - startLine
        if (starts.isEmpty()) return
        if (delta == 0) {
            // edit inside a hidden line (replace-all, undo, rename, format): open that fold. Fold start line stays.
            if (isHidden(startLine)) { var j = 0; while (j < starts.size) { if (startLine > starts[j] && startLine <= ends[j]) removeAt(j) else j++ }; changed() }
            return
        }
        var i = 0
        while (i < starts.size) {
            if (startLine < starts[i]) { starts[i] += delta; ends[i] += delta; i++ }
            else if (startLine <= ends[i]) removeAt(i)   // newline inside or at the start line of a fold: open it
            else i++
        }
        changed()
    }

    override fun afterDelete(content: Content, startLine: Int, startColumn: Int, endLine: Int, endColumn: Int, deletedContent: CharSequence) {
        super.afterDelete(content, startLine, startColumn, endLine, endColumn, deletedContent)
        val delta = endLine - startLine
        if (starts.isEmpty()) return
        if (delta == 0) {
            if (isHidden(startLine)) { var j = 0; while (j < starts.size) { if (startLine > starts[j] && startLine <= ends[j]) removeAt(j) else j++ }; changed() }
            return
        }
        var i = 0
        while (i < starts.size) {
            if (endLine < starts[i]) { starts[i] -= delta; ends[i] -= delta; i++ }
            else if (startLine > ends[i]) i++
            else removeAt(i)
        }
        changed()
    }

    override fun reuse(text: Content) {
        starts = IntArray(0); ends = IntArray(0)
        super.reuse(text)
    }

    // ---------------------------------------------------------------- Layout contract: rows are visible lines

    override fun getRowCount(): Int = (text.lineCount - hiddenTotal).coerceAtLeast(1)

    override fun getLineNumberForRow(row: Int): Int = lineOfRow(row)

    override fun getRowAt(rowIndex: Int): Row = super.getRowAt(lineOfRow(rowIndex))

    override fun getRowIndexForPosition(index: Int): Int = rowOfLine(editor.text.indexer.getCharPosition(index).line)

    override fun getLayoutHeight(): Int = getRowCount() * editor.rowHeight

    override fun getRowCountForLine(line: Int): Int = if (isHidden(line)) 0 else 1

    override fun obtainRowIterator(initialRow: Int, preloadedLines: SparseArray<ContentLine>?): RowIterator {
        val self = this
        return object : RowIterator {
            private var cur = initialRow
            private val result = Row().also { it.isLeadingRow = true; it.isTrailingRow = true; it.startColumn = 0 }
            override fun next(): Row {
                if (!hasNext()) throw NoSuchElementException()
                val line = lineOfRow(cur)
                val l = preloadedLines?.get(line) ?: text.getLine(line)
                result.lineIndex = line
                result.endColumn = l.length
                result.inlayHints = self.getInlayHints(line)
                cur++
                return result
            }
            override fun hasNext() = cur >= 0 && cur < getRowCount()
            override fun reset() { cur = initialRow }
        }
    }

    override fun getCharPositionForLayoutOffset(xOffset: Float, yOffset: Float): Long {
        val row = (yOffset / editor.rowHeight).toInt().coerceIn(0, getRowCount() - 1)
        val line = lineOfRow(row)
        val tr = editor.renderer.createTextRow(row)
        return IntPair.pack(line, tr.getIndexForCursorOffset(xOffset))
    }

    override fun getCharLayoutOffset(line: Int, column: Int, dest: FloatArray?): FloatArray {
        val d = if (dest == null || dest.size < 2) FloatArray(2) else dest
        val row = rowOfLine(line)
        d[0] = editor.getRowBottom(row).toFloat()
        d[1] = editor.renderer.createTextRow(row).getCursorOffsetForIndex(column)
        return d
    }

    override fun getDownPosition(line: Int, column: Int): Long {
        val row = rowOfLine(line)
        if (row + 1 >= getRowCount()) return IntPair.pack(line, text.getColumnCount(line))
        val nl = lineOfRow(row + 1)
        return IntPair.pack(nl, minOf(column, text.getColumnCount(nl)))
    }

    override fun getUpPosition(line: Int, column: Int): Long {
        val row = rowOfLine(line)
        if (row - 1 < 0) return IntPair.pack(0, 0)
        val pl = lineOfRow(row - 1)
        return IntPair.pack(pl, minOf(column, text.getColumnCount(pl)))
    }

    companion object {
        /** Install on a KpEditor before text is set (or any time: the layout is rebuilt). */
        fun install(ed: CodeEditor) { ed.setLayoutFactory { e, t -> FoldingLayout(e, t) } }
    }
}
