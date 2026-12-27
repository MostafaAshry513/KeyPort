package app.keyport.ide

import io.github.rosemoe.sora.widget.CodeEditor

/** VS Code style line commands, all keyboard driven. Each edit is one undo step. */
object EditOps {
    /** The line-comment prefix, or null when the language has none. The table lives in [CommentSyntax]. */
    fun commentPrefix(scope: String?): String? = CommentSyntax.linePrefix(scope)

    private fun CodeEditor.range(): Pair<Int, Int> {
        val c = cursor
        val a = minOf(c.leftLine, c.rightLine)
        var b = maxOf(c.leftLine, c.rightLine)
        // A selection that ends at column 0 of a later line does not include that line.
        if (b > a && c.isSelected && (if (c.rightLine >= c.leftLine) c.rightColumn else c.leftColumn) == 0) b--
        return a to b
    }

    private fun CodeEditor.len(l: Int) = text.getColumnCount(l)

    fun toggleComment(ed: CodeEditor, scope: String?): Boolean {
        val p = commentPrefix(scope)
        if (p == null) {
            // NO LINE PREFIX, BUT A COMMENT ALL THE SAME: HTML, XML, Markdown and CSS. Ctrl+/ used to answer false here,
            // so the one comment chord in the app did nothing in a .html or .css file and said nothing about why.
            val b = CommentSyntax.block(scope) ?: return false
            return toggleBlock(ed, b.first, b.second)
        }
        val (a, b) = ed.range()
        val t = ed.text
        val lines = (a..b).filter { t.getLineString(it).isNotBlank() }
        if (lines.isEmpty()) return true
        val bare = p.trim()
        val all = lines.all { t.getLineString(it).trimStart().startsWith(bare) }
        t.beginBatchEdit()
        if (all) {
            for (l in lines) {
                val s = t.getLineString(l)
                val i = s.indexOf(bare)
                val end = if (s.startsWith(" ", i + bare.length)) i + bare.length + 1 else i + bare.length
                t.delete(l, i, l, end)
            }
        } else {
            val col = lines.minOf { l -> t.getLineString(l).let { it.length - it.trimStart().length } }
            for (l in lines) t.insert(l, col, p)
        }
        t.endBatchEdit()
        return true
    }

    /**
     * The dedicated block-comment command (Shift+Alt+A). Ctrl+/ still prefers a line prefix where the language has one,
     * so this is the only route to `/* */` in a C-family file and to `<!-- -->` in HTML, XML and Markdown.
     */
    fun toggleBlockComment(ed: CodeEditor, scope: String?): Boolean {
        val b = CommentSyntax.block(scope) ?: return false
        return toggleBlock(ed, b.first, b.second)
    }

    /**
     * Wraps the selected lines in block delimiters, or takes them out when they are already wrapped. One undo step.
     *
     * A SELECTION THAT IS ONLY HALF WRAPPED GOES ONE WAY AND ONLY ONE WAY: it becomes fully wrapped. The two ends are
     * handled separately - an opener is added only when the first selected line has none, and a closer only when the
     * last has none - so a selection whose first line already carries `<!--` gets the closer it is missing instead of a
     * second opener in front of the first. Taking markers out happens only when both ends are present, which is the
     * only state the row can be sure is a wrap it made.
     *
     * WHAT THIS CANNOT TELL. A line that merely begins with the marker as text - `<!--` inside a Markdown code fence,
     * an HTML example in a document about HTML - is indistinguishable from a wrapped line here, because the file's text
     * is all there is to read: this works on lines, not on a parse tree. Such a line is treated as wrapped and its
     * markers are removed. Naming it is the honest option; pretending the check is a parser is not.
     */
    private fun toggleBlock(ed: CodeEditor, open: String, close: String): Boolean {
        val (a, b) = ed.range()
        val t = ed.text
        val first = t.getLineString(a)
        val last = t.getLineString(b)
        val indent = first.length - first.trimStart().length
        val hasOpen = first.trimStart().startsWith(open)
        val hasClose = last.trimEnd().endsWith(close)
        t.beginBatchEdit()
        if (hasOpen && hasClose) {
            val i = first.indexOf(open)
            if (i >= 0) {
                val after = if (i + open.length < first.length && first[i + open.length] == ' ') i + open.length + 1 else i + open.length
                t.delete(a, i, a, after)
            }
            val ln = t.getLineString(b)
            val j = ln.lastIndexOf(close)
            if (j >= 0) {
                val from = if (j > 0 && ln[j - 1] == ' ') j - 1 else j
                t.delete(b, from, b, j + close.length)
            }
        } else {
            if (!hasOpen) t.insert(a, indent, open)
            if (!hasClose) t.insert(b, t.getColumnCount(b), close)
        }
        t.endBatchEdit()
        return true
    }

    fun moveLines(ed: CodeEditor, dir: Int) {
        val (a, b) = ed.range()
        val t = ed.text
        if (dir < 0) {
            if (a == 0) return
            val above = t.getLineString(a - 1)
            t.beginBatchEdit()
            t.delete(a - 1, 0, a, 0)
            t.insert(b - 1, ed.len(b - 1), "\n" + above)
            t.endBatchEdit()
            ed.setSelectionRegion(a - 1, 0, b - 1, ed.len(b - 1))
        } else {
            if (b >= t.lineCount - 1) return
            val below = t.getLineString(b + 1)
            t.beginBatchEdit()
            t.delete(b, ed.len(b), b + 1, ed.len(b + 1))
            t.insert(a, 0, below + "\n")
            t.endBatchEdit()
            ed.setSelectionRegion(a + 1, 0, b + 1, ed.len(b + 1))
        }
    }

    fun duplicate(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        val block = (a..b).joinToString("\n") { t.getLineString(it) }
        t.insert(b, ed.len(b), "\n" + block)
        val n = b - a + 1
        ed.setSelectionRegion(a + n, 0, b + n, ed.len(b + n))
    }

    /** Shift+Alt+Up: copy the line(s) above, caret stays on the upper copy. */
    fun duplicateUp(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        val block = (a..b).joinToString("\n") { t.getLineString(it) }
        t.insert(a, 0, block + "\n")
        ed.setSelectionRegion(a, 0, b, ed.len(b))
    }

    /**
     * Shift+Alt+D: duplicate the selected text in place, leaving the selection on the copy.
     *
     * THIS IS NOT [duplicate] WITH A DIFFERENT ARGUMENT. That one copies whole LINES, because its chord is a line
     * command. A selection in the middle of a line - the argument list of a call, a list literal, one clause of a long
     * condition - is what a person duplicates while editing, and copying the lines it sits in is not the same edit. The
     * copy goes immediately after the selection and the selection moves onto the copy, so pressing the chord twice
     * doubles and then quadruples, which is what makes it a repeatable edit rather than a one-shot paste. With nothing
     * selected it takes the word at the caret first, the same fallback [changeCase] makes, so the chord is never a
     * silent no-op; when there is no word there either, it returns false and the caller has nothing to claim.
     */
    fun duplicateSelection(ed: CodeEditor): Boolean {
        val c = ed.cursor
        if (!c.isSelected) ed.selectWord(c.leftLine, c.leftColumn)
        val cur = ed.cursor
        if (!cur.isSelected) return false
        val t = ed.text
        val sel = t.substring(cur.left, cur.right)
        if (sel.isEmpty()) return false
        val nl = sel.count { it == '\n' }
        // THE INSERT MOVES THE CURSOR, SO THE COPY'S START IS TAKEN BEFORE IT. Main's body read `cur.rightLine/rightColumn`
        // after the insert, so the selection landed on the text AFTER the copy (" bet" of "alphaalpha beta") and a multi-line
        // selection asked for a line past the end (`Line 3 out of bounds`). DuplicateSelectionTest caught both; the contract is
        // main's (word at caret, Shift+Alt+D), only the coordinates are taken before the edit.
        val startLine = cur.rightLine
        val startCol = cur.rightColumn
        t.insert(startLine, startCol, sel)
        val endLine = startLine + nl
        val endCol = if (nl == 0) startCol + sel.length else sel.substringAfterLast('\n').length
        ed.setSelectionRegion(startLine, startCol, endLine, endCol)
        return true
    }

    /** Ctrl+Enter / Ctrl+Shift+Enter: open an empty line below or above, keep indentation. */
    fun insertLine(ed: CodeEditor, below: Boolean) {
        val (a, b) = ed.range()
        val t = ed.text
        val ref = if (below) b else a
        val s = t.getLineString(ref)
        val ind = s.takeWhile { it == ' ' || it == '\t' }
        if (below) {
            t.insert(ref, ed.len(ref), "\n" + ind)
            ed.setSelection(ref + 1, ind.length)
        } else {
            t.insert(ref, 0, ind + "\n")
            ed.setSelection(ref, ind.length)
        }
    }

    /** Join the selected lines (or the caret line with the next one) into one. */
    fun joinLines(ed: CodeEditor) {
        var (a, b) = ed.range()
        val t = ed.text
        if (a == b) { if (b >= t.lineCount - 1) return; b = a + 1 }
        val joined = (a..b).mapIndexed { i, l -> val s = t.getLineString(l); if (i == 0) s.trimEnd() else s.trim() }
            .filter { it.isNotEmpty() }.joinToString(" ")
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), joined)
        t.endBatchEdit()
        ed.setSelection(a, joined.length)
    }

    /** Sort the selected lines (whole document when nothing is selected). */
    fun sortLines(ed: CodeEditor, desc: Boolean) {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            // A final newline leaves an empty last line: it stays put, it is not a line to sort.
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b <= a) return
        val lines = (a..b).map { t.getLineString(it) }
        val sorted = sortBlock(lines, desc)
        if (sorted == lines) return
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), sorted.joinToString("\n"))
        t.endBatchEdit()
        ed.setSelectionRegion(a, 0, b, ed.len(b))
    }

    /** Pure sort used by [sortLines]. */
    fun sortBlock(lines: List<String>, desc: Boolean): List<String> =
        if (desc) lines.sortedDescending() else lines.sorted()

    /** Upper or lower case for the selection, or the word at the caret. */
    fun changeCase(ed: CodeEditor, upper: Boolean) {
        val c = ed.cursor
        if (!c.isSelected) ed.selectWord(c.leftLine, c.leftColumn)
        val c2 = ed.cursor
        if (!c2.isSelected) return
        val sel = ed.text.substring(c2.left, c2.right)
        val out = recase(sel, upper) ?: return
        val l1 = c2.leftLine; val c1 = c2.leftColumn; val l2 = c2.rightLine
        ed.text.replace(l1, c1, l2, c2.rightColumn, out)
        ed.setSelectionRegion(l1, c1, l2, recaseEndColumn(l1, c1, l2, out))
    }

    /**
     * THE TEXT A CASE TRANSFORM WOULD PRODUCE, or null when it would change nothing.
     *
     * The null is load-bearing: changeCase returns on it, so pressing Ctrl+Shift+U on text that is already uppercase
     * writes nothing and opens no undo step. A user who presses it twice and then undoes once expects to be back where
     * they started, not to have to undo twice.
     *
     * LOCALE-INVARIANT ON PURPOSE. Kotlin's uppercase()/lowercase() with no argument use Locale.ROOT, so an 'i'
     * becomes 'I' on a Turkish phone as well. Passing Locale.getDefault() would make the same key produce different
     * text on different devices, and the dotless-i case would turn a variable name into one that no longer matches
     * itself. That is why this is a function with a test rather than an expression inside changeCase.
     */
    fun recase(sel: String, upper: Boolean): String? {
        val out = if (upper) sel.uppercase() else sel.lowercase()
        return if (out == sel) null else out
    }

    /**
     * WHERE THE CARET LANDS AFTER A CASE TRANSFORM: past the text on one line, at the end of the last line across
     * lines. A transform that spans lines cannot use c1 + out.length, because out then contains newlines and the
     * caret would land past the end of the last line instead of at it.
     */
    fun recaseEndColumn(l1: Int, c1: Int, l2: Int, out: String): Int =
        if (l1 == l2) c1 + out.length else out.substringAfterLast('\n').length

    /** Remove spaces and tabs at the end of every line. One undo step. */
    fun trimTrailing(ed: CodeEditor): Int {
        val t = ed.text
        var n = 0
        t.beginBatchEdit()
        for (l in 0 until t.lineCount) {
            val s = t.getLineString(l)
            val e = s.trimEnd(' ', '\t').length
            if (e < s.length) { t.delete(l, e, l, s.length); n++ }
        }
        t.endBatchEdit()
        return n
    }

    fun deleteLines(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        when {
            b < t.lineCount - 1 -> t.delete(a, 0, b + 1, 0)
            a > 0 -> t.delete(a - 1, ed.len(a - 1), b, ed.len(b))
            else -> t.delete(0, 0, b, ed.len(b))
        }
    }

    fun indent(ed: CodeEditor, out: Boolean) {
        val (a, b) = ed.range()
        val t = ed.text
        t.beginBatchEdit()
        for (l in a..b) {
            if (!out) { if (t.getLineString(l).isNotEmpty()) t.insert(l, 0, IndentStyle.unit) }
            else {
                val n = IndentStyle.outdentChars(t.getLineString(l))
                if (n > 0) t.delete(l, 0, l, n)
            }
        }
        t.endBatchEdit()
    }

    fun selectLine(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        if (b < t.lineCount - 1) ed.setSelectionRegion(a, 0, b + 1, 0) else ed.setSelectionRegion(a, 0, b, ed.len(b))
    }

    /** Ctrl+D: select the word, then each next occurrence (wraps). Single selection, not multi-cursor. */
    fun selectNext(ed: CodeEditor) {
        val c = ed.cursor
        if (!c.isSelected) {
            ed.selectWord(c.leftLine, c.leftColumn)
            return
        }
        val t = ed.text
        val needle = t.substring(c.left, c.right)
        if (needle.isEmpty()) return
        val all = t.toString()
        var i = all.indexOf(needle, c.right)
        if (i < 0) i = all.indexOf(needle)
        if (i < 0) return
        val s = t.indexer.getCharPosition(i)
        val e = t.indexer.getCharPosition(i + needle.length)
        ed.setSelectionRegion(s.line, s.column, e.line, e.column)
        ed.ensureSelectionVisible()
    }
}
