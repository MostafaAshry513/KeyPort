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
    private val st = FoldState()
    private var starts: IntArray get() = st.starts; set(v) { st.starts = v }
    private var ends: IntArray get() = st.ends; set(v) { st.ends = v }

    private fun paneIsPrimary() = (editor as? KpEditor)?.primaryPane ?: true

    init { (editor.tag as? Doc)?.let { val f = it.foldsFor(paneIsPrimary()).copyOf(); if (f.isNotEmpty()) restore(f) } }

    // ---------------------------------------------------------------- fold state (all 0-based lines), see FoldState

    val ranges: List<FoldRange> get() = st.ranges
    val hiddenTotal: Int get() = st.hiddenTotal
    fun isHidden(line: Int) = st.isHidden(line)
    fun isFoldedStart(line: Int) = st.isFoldedStart(line)
    fun rowOfLine(line: Int): Int = st.rowOfLine(line)
    fun lineOfRow(row: Int): Int = st.lineOfRow(row, text.lineCount)

    fun fold(start: Int, end: Int): Boolean { if (!st.fold(start, end, text.lineCount)) return false; changed(); (editor as? KpEditor)?.dropHiddenExtras(); return true }
    fun unfoldAt(line: Int): Boolean { if (!st.unfoldAt(line)) return false; changed(); return true }
    fun unfoldAll() { if (st.unfoldAll()) changed() }
    fun reveal(line: Int): Boolean { val r = st.reveal(line); if (r) changed(); return r }

    /** Called after every fold change so the owner can save [snapshot] per document. */
    var onChange: ((IntArray) -> Unit)? = null

    fun snapshot(): IntArray = st.snapshot()

    /** Re-applies a saved snapshot (no onChange call). Invalid ranges are dropped. */
    fun restore(snap: IntArray) {
        st.restore(snap, text.lineCount)
        (editor.tag as? Doc)?.setFolds(paneIsPrimary(), snapshot())
        editor.postInvalidate()
    }

    private val perfLog = (editor.context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0

    private fun changed() {
        // Debug builds only: this formats four stack frames on every fold change, and a release build pays for
        // it on every one of them. Same gate as the perf lines in KpEditor and MainActivity.
        if (perfLog) android.util.Log.i("KeyPort", "fold-changed folds=${st.ranges.size} by=${Throwable().stackTrace.drop(1).take(4).joinToString(" < ") { it.methodName + ":" + it.lineNumber }}")
        editor.postInvalidate()
        val snap = snapshot()
        (editor.tag as? Doc)?.setFolds(paneIsPrimary(), snap)
        onChange?.invoke(snap)
    }

    // ---------------------------------------------------------------- text edits keep folds consistent

    override fun afterInsert(content: Content, startLine: Int, startColumn: Int, endLine: Int, endColumn: Int, insertedContent: CharSequence) {
        super.afterInsert(content, startLine, startColumn, endLine, endColumn, insertedContent)
        if (st.onInsert(startLine, endLine)) changed()
    }

    override fun afterDelete(content: Content, startLine: Int, startColumn: Int, endLine: Int, endColumn: Int, deletedContent: CharSequence) {
        super.afterDelete(content, startLine, startColumn, endLine, endColumn, deletedContent)
        if (st.onDelete(startLine, endLine)) changed()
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
