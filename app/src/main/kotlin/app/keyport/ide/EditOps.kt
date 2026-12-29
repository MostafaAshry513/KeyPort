package app.keyport.ide

import io.github.rosemoe.sora.widget.CodeEditor
import java.math.BigDecimal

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
        // SEVERAL CARETS COMMENT EVERY LINE THEY TOUCH, in one batch - the same delegation the case, token and indent
        // commands use. The block-delimiter path above stays on the primary: see CommentAll's note.
        if (ed is KpEditor && ed.extras.isNotEmpty()) return ed.commentAll(p)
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

    /**
     * Copy the selected text immediately after itself, keep the copy selected, and leave the whole edit as one undo
     * step. With no selection, select the word under the caret first (main's ed.selectWord path) and duplicate that;
     * only when the caret is not on a word is there nothing to copy, and then this returns false and changes nothing.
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
        // Snapshot the copy's end before the insert: the live cursor moves as text is inserted, so reading it back
        // would aim the selection at the text AFTER the copy instead of at the copy itself.
        val atLine = cur.rightLine
        val atCol = cur.rightColumn
        t.insert(atLine, atCol, sel)
        val endLine = atLine + nl
        val endCol = if (nl == 0) atCol + sel.length else sel.substringAfterLast('\n').length
        ed.setSelectionRegion(atLine, atCol, endLine, endCol)
        ed.ensureSelectionVisible()
        return true
    }

    /** Shift+Alt+Up: copy the line(s) above, caret stays on the upper copy. */
    fun duplicateUp(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        val block = (a..b).joinToString("\n") { t.getLineString(it) }
        t.insert(a, 0, block + "\n")
        ed.setSelectionRegion(a, 0, b, ed.len(b))
    }

    /** Ctrl+Enter / Ctrl+Shift+Enter: open an empty line below or above, keep indentation. */
    fun insertLine(ed: CodeEditor, below: Boolean) {
        // SEVERAL CARETS OPEN A LINE UNDER EACH OF THEM, in one batch - the same delegation the case, token, indent and
        // comment commands use, so the single-caret path below is unchanged.
        if (ed is KpEditor && ed.extras.isNotEmpty()) { ed.insertLineAll(below); return }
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

    /**
     * Edit: Sort Lines by Length - shortest first, with the document's own order deciding a tie.
     *
     * A word list or a list of paths sorted by length is what a reader wants when they are looking for the outlier (the
     * line that is far too long, or the one that is suspiciously short), and counting characters by eye is not a phone
     * activity. The sort is STABLE on purpose: two lines of the same length keep the order they were in, so running it
     * twice gives the same answer and a reader can still find their place. Indentation travels with its line, the same
     * rule the alphabetical sort follows.
     */
    fun sortLinesByLength(ed: CodeEditor) = sortLinesByLength(ed, false)

    /**
     * The same sort with a direction, because every other sort in the palette has both: `Sort Lines Ascending` and
     * `Descending`, `Numerically Ascending` and `Descending`, and length was the one that only went one way. A reader
     * sorting a list of names by length wants the longest first as often as the shortest.
     */
    fun sortLinesByLength(ed: CodeEditor, desc: Boolean) {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b <= a) return
        val lines = (a..b).map { t.getLineString(it) }
        // THE ORDERING IS A FUNCTION NOW, so both directions have an ordering test without an editor: [LengthSort] holds
        // the rule (stable, so equal lengths keep their order) and this only applies it.
        val sorted = LengthSort.sort(lines, desc) ?: return
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), sorted.joinToString("\n"))
        t.endBatchEdit()
        ed.setSelectionRegion(a, 0, b, ed.len(b))
    }

    /**
     * Pure sort used by [sortLines]: case does not decide the order, and the exact text decides a tie.
     *
     * ORDINAL SORTING PUTS `Zebra` BEFORE `apple`, which is right for bytes and wrong for a reader sorting a word list, an
     * import block or a set of labels - the one thing anyone sorts by hand. So the comparison key is the lower-cased line
     * (a no-op for scripts without case, Arabic included) and the original text breaks a tie, which keeps two lines that
     * differ only in case in a fixed order rather than whichever the sort happened to leave. Descending is that same order
     * reversed, so pressing the other sort command twice returns exactly the list you started from.
     *
     * THE KEY IS COMPUTED ONCE PER LINE, not inside the comparator: lower-casing on every comparison turns a sort of a large
     * selection into thousands of string allocations.
     *
     * INDENTATION TRAVELS WITH ITS LINE, which is what "sort these lines" means and what every editor does; a block whose
     * meaning depends on its indentation (a function body) is not a block to sort, and no comparator can know that.
     */
    fun sortBlock(lines: List<String>, desc: Boolean): List<String> {
        val keyed = lines.map { it to it.lowercase() }
        val order = if (desc) {
            compareByDescending<Pair<String, String>> { it.second }.thenByDescending { it.first }
        } else {
            compareBy<Pair<String, String>> { it.second }.thenBy { it.first }
        }
        return keyed.sortedWith(order).map { it.first }
    }

    private val NUMERIC_LINE = Regex("^[+-]?(?:\\d+(?:\\.\\d*)?|\\.\\d+)$")

    /** The decimal value of a line that is ONLY a number (surrounding spaces allowed), or null for anything else. */
    private fun numericValue(line: String): BigDecimal? {
        val t = line.trim()
        if (!NUMERIC_LINE.matches(t)) return null
        return runCatching { BigDecimal(t) }.getOrNull()
    }

    /**
     * Numeric-aware line sort: lines that are only a decimal number are ordered by VALUE (BigDecimal, so 10 after 2
     * and long integers compare exactly), and they come before the lines that are not numbers; those keep the Sort
     * Lines case-insensitive text order (exact text breaks a tie), reversed when [desc]. Every key is computed once.
     */
    fun sortBlockNumeric(lines: List<String>, desc: Boolean): List<String> {
        val keyed = lines.map { Triple(it, numericValue(it), it.lowercase()) }
        val numbers = keyed.filter { it.second != null }.sortedWith(
            (if (desc) compareByDescending<Triple<String, BigDecimal?, String>> { it.second!! }.thenByDescending { it.first }
             else compareBy<Triple<String, BigDecimal?, String>> { it.second!! }.thenBy { it.first }),
        )
        val words = keyed.filter { it.second == null }.sortedWith(
            (if (desc) compareByDescending<Triple<String, BigDecimal?, String>> { it.third }.thenByDescending { it.first }
             else compareBy<Triple<String, BigDecimal?, String>> { it.third }.thenBy { it.first }),
        )
        return (numbers + words).map { it.first }
    }

    /**
     * Sort the selected lines numerically, or the whole document when nothing is selected (the Sort Lines scope rule;
     * a final newline's empty last line is not a line to sort). One batch edit, the block is selected afterwards, and
     * an order already correct is left alone.
     */
    fun sortLinesNumeric(ed: CodeEditor, desc: Boolean) {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b <= a) return
        val lines = (a..b).map { t.getLineString(it) }
        val sorted = sortBlockNumeric(lines, desc)
        if (sorted == lines) return
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), sorted.joinToString("\n"))
        t.endBatchEdit()
        ed.setSelectionRegion(a, 0, b, sorted.last().length)
    }

    /**
     * Edit: Strip ANSI Escape Codes - remove terminal colour/control sequences from the selection when one exists, or
     * from the whole document otherwise. One batch edit and one undo; the selection is kept (shrunk by what was
     * removed), and with no selection the caret stays at the same text position after the stripped prefix. Returns
     * the number of sequences removed so the caller can say "nothing to strip" rather than change quietly.
     */
    fun stripAnsi(ed: CodeEditor): Int {
        val t = ed.text
        val c = ed.cursor
        if (c.isSelected) {
            val start = c.left
            val raw = t.subSequence(start, c.right).toString()
            val (out, n) = AnsiText.strip(raw)
            if (n == 0) return 0
            t.beginBatchEdit()
            t.replace(start, c.right, out)
            t.endBatchEdit()
            // The cursor itself may have been moved by the replace; the selection's start is the offset captured before it.
            val a = t.indexer.getCharPosition(start)
            val b = t.indexer.getCharPosition(start + out.length)
            ed.setSelectionRegion(a.line, a.column, b.line, b.column)
            return n
        }
        val raw = t.toString()
        val (out, n) = AnsiText.strip(raw)
        if (n == 0) return 0
        val (prefix, _) = AnsiText.strip(raw.substring(0, c.left))
        t.beginBatchEdit()
        t.replace(0, t.length, out)
        t.endBatchEdit()
        val p = t.indexer.getCharPosition(prefix.length)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        return n
    }

    /**
     * Edit: Format JSON / Minify JSON - rewrite the selection when one exists, otherwise the whole document, through
     * the chosen strict JSON printer (null on any error leaves the buffer alone). One batch replace and one undo;
     * the selection stays on the rewritten text, or the caret goes to 0:0 after whole-document rewriting. Returns
     * false when the text is not valid JSON.
     */
    fun formatJson(ed: CodeEditor): Boolean = rewriteJson(ed) { JsonFormat.format(it) }

    fun minifyJson(ed: CodeEditor): Boolean = rewriteJson(ed) { JsonFormat.minify(it) }

    private fun rewriteJson(ed: CodeEditor, transform: (String) -> String?): Boolean {
        val t = ed.text
        val c = ed.cursor
        if (c.isSelected) {
            val start = c.left
            val out = transform(t.subSequence(start, c.right).toString()) ?: return false
            t.beginBatchEdit()
            t.replace(start, c.right, out)
            t.endBatchEdit()
            val a = t.indexer.getCharPosition(start)
            val b = t.indexer.getCharPosition(start + out.length)
            ed.setSelectionRegion(a.line, a.column, b.line, b.column)
        } else {
            val out = transform(t.toString()) ?: return false
            t.beginBatchEdit()
            t.replace(0, t.length, out)
            t.endBatchEdit()
            ed.setSelectionRegion(0, 0, 0, 0)
        }
        ed.ensureSelectionVisible()
        return true
    }

    /**
     * Replace the selection (or insert at the caret when nothing is selected) with [text], put the caret after it,
     * scroll it into view and keep the edit in one undo batch. Empty [text] is refused (returns false) so a caller
     * cannot silently change nothing.
     */
    fun insertAtCaret(ed: CodeEditor, text: String): Boolean {
        if (text.isEmpty()) return false
        val t = ed.text
        val c = ed.cursor
        val start = c.left
        val end = if (c.isSelected) c.right else c.left
        t.beginBatchEdit()
        t.replace(start, end, text)
        t.endBatchEdit()
        val p = t.indexer.getCharPosition(start + text.length)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        ed.ensureSelectionVisible()
        return true
    }

    /**
     * Edit: Base64 Encode / Decode - apply the transform to the selection, or to the word under the caret when
     * nothing is selected (MultiOps.wordAt's boundary). The input is read and transformed BEFORE the selection is
     * changed, so an invalid decode leaves the selection and buffer exactly as they were. One batch replace and one
     * undo; the result stays selected.
     */
    fun base64Encode(ed: CodeEditor): Boolean = transformToken(ed) { Base64Text.encode(it) }

    fun base64Decode(ed: CodeEditor): Boolean = transformToken(ed) { Base64Text.decode(it) }

    /** Edit: JSON Escape / Unescape String - the selection (or word at caret) through [JsonText]. */
    fun jsonEscape(ed: CodeEditor): Boolean = transformToken(ed) { JsonText.escape(it) }

    fun jsonUnescape(ed: CodeEditor): Boolean = transformToken(ed) { JsonText.unescape(it) }

    /** Edit: URL Encode / Decode - the selection (or word at caret) through [UrlText]'s RFC 3986 percent-codec. */
    fun urlEncode(ed: CodeEditor): Boolean = transformToken(ed) { UrlText.encode(it) }

    fun urlDecode(ed: CodeEditor): Boolean = transformToken(ed) { UrlText.decode(it) }

    private fun transformToken(ed: CodeEditor, f: (String) -> String?): Boolean {
        if (ed is KpEditor && ed.extras.isNotEmpty()) return ed.transformTokenAll(f)
        val t = ed.text
        val c = ed.cursor
        val a: Int
        val b: Int
        if (c.isSelected) {
            a = c.left; b = c.right
        } else {
            val r = MultiOps.wordAt(t.toString(), c.left) ?: return false
            a = r.first; b = r.second
        }
        val sel = t.subSequence(a, b).toString()
        val out = f(sel) ?: return false
        if (out == sel) return true
        t.beginBatchEdit()
        t.replace(a, b, out)
        t.endBatchEdit()
        val pa = t.indexer.getCharPosition(a)
        val pb = t.indexer.getCharPosition(a + out.length)
        ed.setSelectionRegion(pa.line, pa.column, pb.line, pb.column)
        ed.ensureSelectionVisible()
        return true
    }

    /**
     * Edit: Toggle Final Newline - add a newline after the last line when the document lacks one, or remove the one
     * final newline when it has it. Only the newline at the very end is touched (blank lines before it stay), one
     * batch edit and one undo. Returns true when a newline was removed, false when one was added.
     */
    fun toggleFinalNewline(ed: CodeEditor): Boolean {
        val t = ed.text
        val had = t.length > 0 && t[t.length - 1] == '\n'
        t.beginBatchEdit()
        try {
            if (had) {
                val last = t.lineCount - 1
                val prev = last - 1
                t.delete(prev, t.getColumnCount(prev), last, 0)
            } else {
                val l = t.lineCount - 1
                t.insert(l, t.getColumnCount(l), "\n")
            }
        } finally {
            t.endBatchEdit()
        }
        ed.ensureSelectionVisible()
        return had
    }

    /**
     * Edit: Unwrap Surrounding Brackets or Quotes - remove the pair that encloses the selection or the caret through
     * [UnwrapText.unwrap], keeping everything between it, in one batch edit and one undo. The result is selected (a
     * bare caret stays a bare caret where the pair was). Returns false and touches nothing when no pair surrounds the
     * selection, so the caller can say so instead of pretending an edit happened.
     */
    fun unwrapSurrounding(ed: CodeEditor): Boolean {
        val c = ed.cursor
        val text = ed.text.toString()
        // A BARE CARET INSIDE A WORD ASKS FOR THAT WORD'S PAIR. Adjacent characters alone would only ever answer an
        // empty pair, the one case a person can already fix with a single backspace; the caret in the middle of
        // `"abc"` is the case that needs a command, so the word under the caret is tried when the caret is not
        // itself sitting between a pair.
        val e = UnwrapText.unwrap(text, c.left, c.right)
            ?: if (c.left == c.right) {
                val w = MultiOps.wordAt(text, c.left) ?: return false
                UnwrapText.unwrap(text, w.first, w.second) ?: return false
            } else return false
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(e.replaceStart, e.replaceEnd, e.replacement)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(e.selStart)
        val q = t.indexer.getCharPosition(e.selEnd)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        return true
    }

    /**
     * Edit: Unwrap a JSON Array into Lines - the selected JSON array of strings becomes one item per line, in one batch
     * edit and one undo, with the result selected.
     *
     * RETURNS THE REASON when it refuses, and null when it succeeded: a command that answers only "no" leaves the reader
     * guessing which of the five rules they broke, and a caller that cannot see the reason cannot say it. The buffer is
     * not touched on a refusal - the check happens before any edit - so a refusal can never read as a silent no-op.
     */
    fun unwrapJsonArray(ed: CodeEditor): String? {
        val c = ed.cursor
        if (!c.isSelected) return "select the JSON array first"
        // THE RANGE IS READ BEFORE THE EDIT, NOT AFTER IT. The editor's cursor follows the replace, so reading c.left
        // afterwards answers where the caret ENDED UP, not where the selection started - the first cut of this did that
        // and asked for a line past the end of the document.
        val start = c.left
        val end = c.right
        val outcome = JsonLines.unwrapOrWhy(ed.text.substring(start, end))
        val out = outcome.lines ?: return outcome.reason ?: "not a JSON array of strings"
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        // THE END OF THE REPLACEMENT IS COMPUTED FROM THE REPLACEMENT, NOT FROM AN OFFSET INTO THE TEXT. A selection
        // that ran to the end of the document made `c.left + out.length` equal the text length, and getCharPosition
        // refuses that index - the command crashed on exactly the case a reader meets most (the array is the last thing
        // in the file).
        val p = t.indexer.getCharPosition(start)
        val parts = out.split('\n')
        val endLine = p.line + parts.size - 1
        val endCol = if (parts.size == 1) p.column + out.length else parts.last().length
        ed.setSelectionRegion(p.line, p.column, endLine, endCol)
        ed.ensureSelectionVisible()
        return null
    }

    /**
     * Edit: Sort Lines Naturally - the alphabetical sort's scope rule (the selection, or the whole document with a final
     * empty line left alone) with [NaturalSort]'s order, so `item2` comes before `item10`. One batch edit and one undo,
     * the block stays selected, and a block that is already in that order is left alone.
     */
    fun sortLinesNatural(ed: CodeEditor) {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b <= a) return
        val lines = (a..b).map { t.getLineString(it) }
        val sorted = NaturalSort.sort(lines)
        if (sorted == lines) return
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), sorted.joinToString("\n"))
        t.endBatchEdit()
        ed.setSelectionRegion(a, 0, b, sorted.last().length)
    }

    /** Reversed line order, nothing else changed: what "reverse these lines" means. */
    fun reverseBlock(lines: List<String>): List<String> = lines.reversed()

    /**
     * Reverse the selected lines, or the whole document when nothing is selected (the Sort Lines scope rule; a final
     * newline's empty last line is not a line to move). One batch edit and the block stays selected afterwards, so a
     * second run returns the original order. A single line (or a block that reads the same reversed) is left alone.
     */
    fun reverseLines(ed: CodeEditor) {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b <= a) return
        val lines = (a..b).map { t.getLineString(it) }
        val reversed = reverseBlock(lines)
        if (reversed == lines) return
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), reversed.joinToString("\n"))
        t.endBatchEdit()
        ed.setSelectionRegion(a, 0, b, reversed.last().length)
    }

    /**
     * Remove duplicate lines, keeping the first occurrence of each and the order the lines came in.
     *
     * EXACT LINE TEXT IS THE KEY, case and indentation included: `A` and `a`, or a line indented four spaces and the
     * same line at column zero, can mean different things in source, and a cleanup command must not delete one of them.
     * Duplicate blank lines are duplicates too and collapse to one, which is the same rule with no exception to explain.
     */
    fun dedupeBlock(lines: List<String>): List<String> {
        val seen = HashSet<String>()
        return lines.filter { seen.add(it) }
    }

    /**
     * Remove duplicate lines from the selected lines, or the whole document when nothing is selected (the same scope
     * rule as Sort Lines; a final newline's empty last line is not a line to dedupe). One undo step, and the kept block
     * is selected afterwards so a second press is a no-op on what is now unique. Returns how many lines went away.
     */
    fun removeDuplicateLines(ed: CodeEditor): Int {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b < a) return 0
        val lines = (a..b).map { t.getLineString(it) }
        val kept = dedupeBlock(lines)
        if (kept.size == lines.size) return 0
        t.beginBatchEdit()
        t.replace(a, 0, b, ed.len(b), kept.joinToString("\n"))
        t.endBatchEdit()
        val last = a + kept.size - 1
        ed.setSelectionRegion(a, 0, last, kept.last().length)
        return lines.size - kept.size
    }

    /**
     * Remove every blank line (empty or only spaces/tabs) from the selected lines, or the whole document when nothing
     * is selected - the same scope rule as Sort Lines and Remove Duplicate Lines, and a final newline's empty last line
     * is not a line to remove. Runs of blank lines are deleted WITH their line breaks so nothing is left behind; a run
     * that reaches the end of the file also takes the newline before it, so the file does not keep a trailing blank
     * line. One undo step; returns how many lines went away.
     */
    fun removeBlankLines(ed: CodeEditor): Int {
        val t = ed.text
        var (a, b) = ed.range()
        if (!ed.cursor.isSelected) {
            a = 0; b = t.lineCount - 1
            if (b > a && t.getLineString(b).isEmpty()) b--
        }
        if (b < a) return 0
        val runs = ArrayList<IntRange>()
        var i = a
        while (i <= b) {
            if (!t.getLineString(i).isBlank()) { i++; continue }
            val first = i
            while (i <= b && t.getLineString(i).isBlank()) i++
            runs.add(first until i)
        }
        if (runs.isEmpty()) return 0
        var n = 0
        t.beginBatchEdit()
        try {
            for (r in runs.asReversed()) {
                if (r.last >= t.lineCount - 1) {
                    if (r.first > 0) t.delete(r.first - 1, ed.len(r.first - 1), r.last, ed.len(r.last))
                    else t.delete(0, 0, r.last, ed.len(r.last))
                } else t.delete(r.first, 0, r.last + 1, 0)
                n += r.count()
            }
        } finally {
            t.endBatchEdit()
        }
        return n
    }

    /** Upper or lower case for the selection, or the word at the caret. */
    fun changeCase(ed: CodeEditor, upper: Boolean) {
        // SEVERAL CARETS GO THROUGH THE BATCH PATH; one caret keeps the single-edit path below, which is main's.
        if (ed is KpEditor && ed.extras.isNotEmpty()) { ed.transformCaseAll(if (upper) 0 else 1); return }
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
     * Swap the case of every cased character, leaving spaces, digits, punctuation and uncased scripts exactly as they
     * are. One character maps to one character (Char case mapping), so offsets in a selection do not move.
     */
    fun toggleCaseText(text: String): String = buildString(text.length) {
        for (c in text) when {
            c.isUpperCase() || c.isTitleCase() -> append(c.lowercaseChar())
            c.isLowerCase() -> append(c.uppercaseChar())
            else -> append(c)
        }
    }

    /**
     * Capitalize each whitespace-separated word: the first letter of every word upper case, the other letters lower
     * case, whitespace kept as typed (`HELLO wORLD` -> `Hello World`, `don't STOP` -> `Don't Stop`). Punctuation other
     * than whitespace does not start a new word, so `foo-bar` -> `Foo-bar` and `a1b` -> `A1b`.
     */
    fun capitalizeWordsText(text: String): String = buildString(text.length) {
        var atStart = true
        for (c in text) {
            if (c.isWhitespace()) { append(c); atStart = true; continue }
            if (atStart && c.isLetter()) { append(c.uppercaseChar()) } else { append(c.lowercaseChar()) }
            atStart = false
        }
    }

    /** Capitalize each word in the selection, or the word at the caret when nothing is selected. One undo step. */
    fun capitalizeWords(ed: CodeEditor) {
        if (ed is KpEditor && ed.extras.isNotEmpty()) { ed.transformCaseAll(3); return }
        val c = ed.cursor
        if (!c.isSelected) ed.selectWord(c.leftLine, c.leftColumn)
        val c2 = ed.cursor
        if (!c2.isSelected) return
        val sel = ed.text.substring(c2.left, c2.right)
        val out = capitalizeWordsText(sel)
        if (out == sel) return
        val (l1, c1, l2, cc2) = listOf(c2.leftLine, c2.leftColumn, c2.rightLine, c2.rightColumn)
        ed.text.replace(l1, c1, l2, cc2, out)
        val last = out.substringAfterLast('\n')
        val endCol = if (l1 == l2) c1 + out.length else last.length
        ed.setSelectionRegion(l1, c1, l2, endCol)
    }

    /** Toggle the case of the selection, or the word at the caret when nothing is selected. One undo step. */
    fun toggleCase(ed: CodeEditor) {
        if (ed is KpEditor && ed.extras.isNotEmpty()) { ed.transformCaseAll(2); return }
        val c = ed.cursor
        if (!c.isSelected) ed.selectWord(c.leftLine, c.leftColumn)
        val c2 = ed.cursor
        if (!c2.isSelected) return
        val sel = ed.text.substring(c2.left, c2.right)
        val out = toggleCaseText(sel)
        if (out == sel) return
        val (l1, c1, l2, cc2) = listOf(c2.leftLine, c2.leftColumn, c2.rightLine, c2.rightColumn)
        ed.text.replace(l1, c1, l2, cc2, out)
        val last = out.substringAfterLast('\n')
        val endCol = if (l1 == l2) c1 + out.length else last.length
        ed.setSelectionRegion(l1, c1, l2, endCol)
    }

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

    /**
     * Trim spaces/tabs at the end of the selected lines, or just the caret's line when nothing is selected - the
     * selection-scoped sibling of [trimTrailing], which always rewrote the whole document. A selection ending at
     * column 0 of a later line does not take that line (the EditOps.range rule). One batch edit, one undo; returns
     * how many lines changed.
     */
    fun trimTrailingSelection(ed: CodeEditor): Int {
        val (a, b) = ed.range()
        val t = ed.text
        var n = 0
        t.beginBatchEdit()
        try {
            for (l in a..b) {
                val s = t.getLineString(l)
                val e = s.trimEnd(' ', '\t').length
                if (e < s.length) { t.delete(l, e, l, s.length); n++ }
            }
        } finally {
            t.endBatchEdit()
        }
        return n
    }

    /**
     * Convert every line's indentation to spaces or to tabs, as one undo step. Only the lines that change are written, so
     * a file that is already in the asked-for shape is left alone - and only the leading run is rewritten, which is what
     * keeps alignment, trailing whitespace and tabs inside literals exactly as they were.
     */
    fun convertIndent(ed: CodeEditor, toSpaces: Boolean, width: Int): Int {
        val t = ed.text
        var n = 0
        t.beginBatchEdit()
        try {
            for (l in 0 until t.lineCount) {
                val s = t.getLineString(l)
                val to = IndentConvert.rewrite(s, toSpaces, width) ?: continue
                t.replace(l, 0, l, IndentConvert.leading(s).length, to)
                n++
            }
        } finally {
            t.endBatchEdit()
        }
        return n
    }

    /**
     * Convert the indentation of ONLY the lines the selection touches, one undo step - the caret's line when nothing is
     * selected. Same line boundary as every other line command here: a selection ending at column 0 of a later line does
     * not take that line with it. Everything the whole-document converter leaves alone (alignment inside a line, trailing
     * whitespace, tabs in literals) is left alone here too, and a so-far-unselected part of the file keeps its bytes.
     */
    fun convertIndentSelection(ed: CodeEditor, toSpaces: Boolean, width: Int): Int {
        val t = ed.text
        val (a, b) = ed.range()
        var n = 0
        t.beginBatchEdit()
        try {
            for (l in a..b) {
                val s = t.getLineString(l)
                val to = IndentConvert.rewrite(s, toSpaces, width) ?: continue
                t.replace(l, 0, l, IndentConvert.leading(s).length, to)
                n++
            }
        } finally {
            t.endBatchEdit()
        }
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
        // SEVERAL CARETS INDENT EVERY LINE THEY TOUCH, in one batch - the same delegation the case and token transforms
        // use, so the single-caret path below is unchanged.
        if (ed is KpEditor && ed.extras.isNotEmpty()) { ed.indentAll(out); return }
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

    /**
     * Edit: Select to End of Line - select from the caret to the end of its line (not the line break). The phone has
     * no Shift+End, and dragging a selection handle to the end of a long line is the gesture this command replaces.
     */
    fun selectToLineEnd(ed: CodeEditor) {
        val c = ed.cursor
        ed.setSelectionRegion(c.leftLine, c.leftColumn, c.leftLine, ed.text.getColumnCount(c.leftLine))
    }

    /** Edit: Select to Start of Line - the same selection from the caret back to column 0. */
    fun selectToLineStart(ed: CodeEditor) {
        val c = ed.cursor
        ed.setSelectionRegion(c.leftLine, c.leftColumn, c.leftLine, 0)
    }

    /** Edit: Select to Start of File - select from the caret back to the first character of the document. */
    fun selectToFileStart(ed: CodeEditor) {
        val c = ed.cursor
        ed.setSelectionRegion(c.leftLine, c.leftColumn, 0, 0)
        ed.ensureSelectionVisible()
    }

    /** Edit: Select to End of File - select from the caret to the end of the last line (no trailing empty line added). */
    fun selectToFileEnd(ed: CodeEditor) {
        val c = ed.cursor
        val t = ed.text
        val last = t.lineCount - 1
        ed.setSelectionRegion(c.leftLine, c.leftColumn, last, t.getColumnCount(last))
        ed.ensureSelectionVisible()
    }

    /**
     * Edit: Select to Matching Bracket - with the caret on or just beside a bracket, select the whole bracket pair
     * including both brackets (using BracketTools.matchAt's adjacent-bracket rule and the same comment mask Jump to
     * Matching Bracket uses). Returns false and leaves the selection alone when no matching bracket is there.
     */
    fun selectToMatchingBracket(ed: CodeEditor): Boolean {
        val t = ed.text
        val m = BracketTools.matchAt(t.toString(), ed.cursor.left) ?: return false
        val a = minOf(m.first, m.second)
        val b = maxOf(m.first, m.second) + 1
        val p = t.indexer.getCharPosition(a)
        val q = t.indexer.getCharPosition(b)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        return true
    }

    /**
     * Edit: Select Word at Caret - select the word the caret is in or touches on its left ([MultiOps.wordAt]'s rule,
     * the same one Copy Word and Select All Occurrences use), without the awkward long-press selection gesture.
     * Returns false and leaves the selection alone when the caret is over whitespace/punctuation.
     */
    fun selectWordAt(ed: CodeEditor): Boolean {
        val t = ed.text
        val r = MultiOps.wordAt(t.toString(), ed.cursor.left) ?: return false
        val a = t.indexer.getCharPosition(r.first)
        val b = t.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(a.line, a.column, b.line, b.column)
        ed.ensureSelectionVisible()
        return true
    }

    /** Go: Go to Start of Line - collapse the caret at column 0 of its line (the Home key a phone lacks). */
    fun moveToLineStart(ed: CodeEditor) {
        val c = ed.cursor
        ed.setSelectionRegion(c.leftLine, 0, c.leftLine, 0)
        ed.ensureSelectionVisible()
    }

    /** Go: Go to End of Line - collapse the caret after the last character of its line (the End key a phone lacks). */
    fun moveToLineEnd(ed: CodeEditor) {
        val c = ed.cursor
        val end = ed.text.getColumnCount(c.leftLine)
        ed.setSelectionRegion(c.leftLine, end, c.leftLine, end)
        ed.ensureSelectionVisible()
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
}
