package app.keyport.ide

/** What a diff row is: unchanged context, a line only the buffer has, a line only HEAD has, or a git note. */
enum class DiffKind { CONTEXT, ADDED, REMOVED, NOTE }

/**
 * One drawn row of the working-tree diff. Line numbers are 1-based and match the editor's own counting;
 * a row carries the number of the side it belongs to, so an added line has no old number and a removed line
 * has no new one.
 */
data class DiffRow(val oldLine: Int?, val newLine: Int?, val kind: DiffKind, val text: String) {
    /** The marker column, as git writes it: '+' added, '-' removed, '\' a note, ' ' context. */
    val marker: Char
        get() = when (kind) {
            DiffKind.ADDED -> '+'
            DiffKind.REMOVED -> '-'
            DiffKind.NOTE -> '\\'
            else -> ' '
        }

    val changed: Boolean get() = kind == DiffKind.ADDED || kind == DiffKind.REMOVED
}

/** Everything the pane needs: the rows, the +/- counts, and why the list may be empty or cut short. */
class WorkingDiff(
    val rows: List<DiffRow>,
    val added: Int = 0,
    val removed: Int = 0,
    val newFile: Boolean = false,
    val binary: Boolean = false,
    val note: String = "",
) {
    val empty: Boolean get() = rows.isEmpty()

    /** Where the view sits: the change block under a row, as 1-based (index, count) plus the rows it covers. */
    data class Block(val index: Int, val count: Int, val rows: IntRange)

    /** The change block under [top], or null when [top] is on context between two blocks. */
    fun blockAt(top: Int): Block? {
        val s = changeStarts()
        val i = s.indexOfLast { it <= top }
        if (i < 0) return null
        var end = s[i]
        while (end + 1 < rows.size && rows[end + 1].changed) end++
        return if (top <= end) Block(i + 1, s.size, s[i]..end) else null
    }

    /**
     * The new-file line a staging command anchors [b] on: its first added line, or the line before a block that only
     * deletes, which has no new lines of its own. That line is what [GitPatch.hunkIndexForNewLine] matches against
     * the hunks `git diff -U0` numbers, so the pane and the index agree on which change the reader is looking at.
     */
    fun anchorOf(b: Block): Int {
        rows[b.rows.first].newLine?.let { return it }
        for (i in b.rows.first - 1 downTo 0) rows[i].newLine?.let { return it + 1 }
        return 1
    }

    /** Index of the first row of every change block, top to bottom: what n and N jump between. */
    fun changeStarts(): List<Int> = rows.indices.filter { i -> rows[i].changed && (i == 0 || !rows[i - 1].changed) }

    /** The change block below [from], or above it when [forward] is false; wraps around at either end. Null when nothing changed. */
    fun nextChange(from: Int, forward: Boolean = true): Int? {
        val s = changeStarts()
        if (s.isEmpty()) return null
        return if (forward) s.firstOrNull { it > from } ?: s.first()
        else s.lastOrNull { it < from } ?: s.last()
    }
}

/**
 * Builds the working-tree diff of a buffer against the text git has in HEAD.
 *
 * [base] is HEAD's text; null means the path is not in HEAD at all (a new file), so every line shows as added.
 * Change blocks come from [LineDiff], the same LCS the gutter marks use, so the pane and the gutter never disagree.
 * The rows are what `git diff -U<context>` prints, minus the file header: context lines around each block, the old
 * lines of a block, then its new lines, with git's "\ No newline at end of file" note where a side has no final newline.
 */
object WorkingDiffBuilder {
    const val DEFAULT_CONTEXT = 3

    /** Rows past this are dropped: a 200k-line rewrite must not build a 200k-row list for the UI to draw. */
    const val MAX_ROWS = 20_000

    /** Git calls a blob binary when a NUL shows up early; the pane has nothing line by line to say about it. */
    private const val BINARY_SCAN = 8000

    fun build(base: String?, buffer: String, context: Int = DEFAULT_CONTEXT): WorkingDiff {
        val newFile = base == null
        val baseText = base ?: ""
        if (isBinary(baseText) || isBinary(buffer)) {
            return WorkingDiff(emptyList(), binary = true, newFile = newFile, note = "Binary file: no text diff")
        }
        val (oldLines, oldEol) = split(baseText)
        val (newLines, newEol) = split(buffer)
        var hunks = LineDiff.hunks(oldLines, newLines)
        if (hunks.isEmpty() && oldEol != newEol && newLines.isNotEmpty()) {
            // Only the final newline differs. Git still shows the last line as removed and put back.
            hunks = listOf(GitHunk(newStart = newLines.size, newCount = 1, oldCount = 1))
        }
        if (hunks.isEmpty()) {
            return WorkingDiff(emptyList(), newFile = newFile, note = if (newFile) "New file with no lines yet" else "No changes vs HEAD")
        }

        val ctx = context.coerceAtLeast(0)
        val rows = ArrayList<DiffRow>()
        var added = 0
        var removed = 0
        var delta = 0   // oldCount - newCount over the blocks already walked: old index = new index + delta
        var i = 0
        while (i < hunks.size) {
            // Blocks closer together than two context windows share one group, so their context is drawn once.
            var end = i
            while (end + 1 < hunks.size) {
                val gap = hunks[end + 1].newStart - (hunks[end].newStart + hunks[end].newCount)
                if (gap <= 2 * ctx) end++ else break
            }
            var cursor = (hunks[i].newStart - 1 - ctx).coerceAtLeast(0)
            for (k in i..end) {
                val h = hunks[k]
                val newStart0 = h.newStart - 1
                while (cursor < newStart0) {
                    rows.add(DiffRow(cursor + delta + 1, cursor + 1, DiffKind.CONTEXT, newLines.getOrElse(cursor) { "" }))
                    cursor++
                }
                val oldStart0 = newStart0 + delta
                for (t in 0 until h.oldCount) {
                    val oi = oldStart0 + t
                    rows.add(DiffRow(oi + 1, null, DiffKind.REMOVED, oldLines.getOrElse(oi) { "" }))
                }
                // A note only follows a line that is actually shown: an empty side has nothing to end without a newline.
                if (!oldEol && oldLines.isNotEmpty() && oldStart0 + h.oldCount == oldLines.size) rows.add(noEolNote())
                for (t in 0 until h.newCount) {
                    val ni = newStart0 + t
                    rows.add(DiffRow(null, ni + 1, DiffKind.ADDED, newLines.getOrElse(ni) { "" }))
                }
                if (!newEol && newLines.isNotEmpty() && newStart0 + h.newCount == newLines.size) rows.add(noEolNote())
                delta += h.oldCount - h.newCount
                cursor = newStart0 + h.newCount
                added += h.newCount
                removed += h.oldCount
            }
            val stop = (cursor + ctx).coerceAtMost(newLines.size)
            while (cursor < stop) {
                rows.add(DiffRow(cursor + delta + 1, cursor + 1, DiffKind.CONTEXT, newLines.getOrElse(cursor) { "" }))
                cursor++
            }
            i = end + 1
        }

        if (rows.size > MAX_ROWS) {
            val kept = rows.subList(0, MAX_ROWS).toList()
            return WorkingDiff(kept, added, removed, newFile, note = "Showing the first $MAX_ROWS of ${rows.size} rows")
        }
        return WorkingDiff(rows, added, removed, newFile)
    }

    // The backslash is the marker column, as git prints it: the text itself carries no prefix.
    private fun noEolNote() = DiffRow(null, null, DiffKind.NOTE, "No newline at end of file")

    private fun isBinary(text: String): Boolean {
        val n = minOf(text.length, BINARY_SCAN)
        for (i in 0 until n) if (text[i] == '\u0000') return true
        return false
    }

    /**
     * Lines as the editor counts them: CRLF and lone CR become LF first, so a CRLF file in git does not show every
     * line changed, and a final newline does not add an empty last line. The flag says whether the text ended with one.
     */
    fun split(text: String): Pair<List<String>, Boolean> {
        val t = text.replace("\r\n", "\n").replace('\r', '\n')
        if (t.isEmpty()) return emptyList<String>() to false
        val eol = t.endsWith("\n")
        val all = t.split("\n")
        return (if (eol) all.dropLast(1) else all) to eol
    }
}
