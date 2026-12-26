package app.keyport.ide

/** Pure text edit: replace [start,end) with [insert], then put caret/selection at [selStart,selEnd]. */
data class TextEdit(val start: Int, val end: Int, val insert: String, val selStart: Int, val selEnd: Int = selStart) {
    fun apply(text: String): String = text.substring(0, start) + insert + text.substring(end)
}

/** Bracket match / jump / auto-close / surround as pure functions over text. */
object BracketTools {
    private const val OPEN = "([{"
    private const val CLOSE = ")]}"
    private const val QUOTES = "\"'`"

    /**
     * One scan, two answers. Every character is CODE, inside a STRING, or inside a COMMENT, and the two masks below are
     * two readings of that one walk: [codeMask] is "neither of the other two", [commentMask] is "inside a comment".
     *
     * They are one scan because the hard part is shared: whether a line-comment marker starts a comment depends on
     * whether a string is open, and whether a block-comment opener starts one depends on the same thing, so a second
     * scanner would be a second chance to get the ordering wrong. codeMask's answers are unchanged - a character is code
     * exactly when it is neither.
     */
    private const val CODE = 0
    private const val STRING = 1
    private const val COMMENT = 2

    private fun kinds(text: String, lineComments: List<String>, blockComments: Boolean): ByteArray {
        val n = text.length
        val k = ByteArray(n) { CODE.toByte() }
        var i = 0
        while (i < n) {
            val c = text[i]
            if (blockComments && c == '/' && i + 1 < n && text[i + 1] == '*') {
                val e = text.indexOf("*/", i + 2).let { if (it < 0) n else it + 2 }
                for (x in i until e) k[x] = COMMENT.toByte()
                i = e; continue
            }
            val lc = lineComments.firstOrNull { text.startsWith(it, i) }
            if (lc != null) {
                val e = text.indexOf('\n', i).let { if (it < 0) n else it }
                for (x in i until e) k[x] = COMMENT.toByte()
                i = e; continue
            }
            if (c in QUOTES) {
                val lineEnd = text.indexOf('\n', i).let { if (it < 0) n else it }
                var j = i + 1
                var close = -1
                // A template literal may span lines but not a blank line: a stray backtick must not hide the rest of the file.
                val limit = if (c == '`') text.indexOf("\n\n", i).let { b -> if (b < 0) n else b } else lineEnd
                while (j < limit) {
                    if (text[j] == '\\') { j += 2; continue }
                    if (text[j] == c) { close = j; break }
                    j++
                }
                // lifetimes / apostrophes: single quote only counts as a char literal if short
                if (c == '\'' && (close < 0 || !(close == i + 2 || text.getOrNull(i + 1) == '\\'))) { i++; continue }
                if (close < 0) { i++; continue }
                for (x in i..close) k[x] = STRING.toByte()
                i = close + 1; continue
            }
            i++
        }
        return k
    }

    /** true for chars that are real code (not inside string/comment). */
    fun codeMask(text: String, lineComments: List<String> = listOf("//"), blockComments: Boolean = true): BooleanArray {
        val k = kinds(text, lineComments, blockComments)
        return BooleanArray(text.length) { k[it] == CODE.toByte() }
    }

    /**
     * true for chars that sit inside a comment, and nowhere else. A string is NOT a comment here: `"http://x"` is code
     * with a string in it, which is the case a naive stripper gets wrong.
     */
    fun commentMask(text: String, lineComments: List<String> = listOf("//"), blockComments: Boolean = true): BooleanArray {
        val k = kinds(text, lineComments, blockComments)
        return BooleanArray(text.length) { k[it] == COMMENT.toByte() }
    }

    /**
     * [text] with every comment character replaced by a space, newlines kept. THE LENGTH IS UNCHANGED, so an offset in
     * the answer is an offset in the original and nothing has to be translated back.
     */
    fun stripComments(text: String): String {
        val inComment = commentMask(text)
        if (inComment.none { it }) return text
        val b = StringBuilder(text)
        for (i in text.indices) if (inComment[i] && text[i] != '\n') b.setCharAt(i, ' ')
        return b.toString()
    }

    /**
     * Offset just past the top-level `{...}` or `[...]` value in [text], or -1 when there is no such value or it is not
     * closed. Brackets inside strings are not structure, so the walk reads the same scan the masks read - with no comment
     * syntax by default, because the caller here is the JSON checker and in JSON a comment is content, not a comment.
     *
     * It exists so a checker can ask "is there anything after the value", which org.json does not answer: nextValue()
     * returns the first value and stops, and a tokener with no position leaves no way to say where the rest begins.
     */
    fun endOfTopLevelValue(text: String, lineComments: List<String> = emptyList(), blockComments: Boolean = false): Int {
        val k = kinds(text, lineComments, blockComments)
        var start = -1
        for (i in text.indices) {
            if (k[i] != CODE.toByte()) continue
            if (text[i] == '{' || text[i] == '[') { start = i; break }
            if (!text[i].isWhitespace()) return -1
        }
        if (start < 0) return -1
        var depth = 0
        for (i in start until text.length) {
            if (k[i] != CODE.toByte()) continue
            when (text[i]) {
                '{', '[' -> depth++
                '}', ']' -> { depth--; if (depth == 0) return i + 1 }
            }
        }
        return -1
    }

    /** Index of the bracket matching the one at [pos], or null. */
    fun findMatch(text: String, pos: Int, mask: BooleanArray = codeMask(text)): Int? {
        if (pos !in text.indices || !mask[pos]) return null
        val c = text[pos]
        val o = OPEN.indexOf(c)
        if (o >= 0) {
            var d = 0
            for (i in pos until text.length) {
                if (!mask[i]) continue
                if (text[i] == c) d++ else if (text[i] == CLOSE[o]) { d--; if (d == 0) return i }
            }
            return null
        }
        val k = CLOSE.indexOf(c)
        if (k >= 0) {
            var d = 0
            for (i in pos downTo 0) {
                if (!mask[i]) continue
                if (text[i] == c) d++ else if (text[i] == OPEN[k]) { d--; if (d == 0) return i }
            }
        }
        return null
    }

    /** Bracket adjacent to caret (char after caret first, then before) and its match: (bracketPos, matchPos). */
    fun matchAt(text: String, caret: Int): Pair<Int, Int>? {
        val mask = codeMask(text)
        for (p in intArrayOf(caret, caret - 1)) {
            if (p in text.indices && (text[p] in OPEN || text[p] in CLOSE)) {
                val m = findMatch(text, p, mask)
                if (m != null) return p to m
            }
        }
        return null
    }

    /**
     * Caret position to jump to for "go to matching bracket", keeping the side of the bracket the caret is on: a caret
     * just after "(" lands just after ")", and a caret just before "(" lands just before ")".
     *
     * The side, not the direction of the match. Keying on `m > p` made the round trip asymmetric - on "x(ab)" a caret
     * between "(" and "a" (index 2) went to 5 and came back to 1, one column left of where it started, so a second
     * Ctrl+Shift+\ did not return the user to where the first one found them (QA measured Ln 1 Col 3 -> Col 6 -> Col 2
     * on build f0136c1d, and this function reproduces it exactly).
     */
    fun jumpTarget(text: String, caret: Int): Int? {
        val (p, m) = matchAt(text, caret) ?: return null
        return if (caret > p) m + 1 else m
    }

    /** Index of the innermost unclosed opening bracket before caret (for "select enclosing"). */
    fun enclosing(text: String, caret: Int): Pair<Int, Int>? {
        val mask = codeMask(text)
        val stack = ArrayDeque<Int>()
        for (i in 0 until minOf(caret, text.length)) {
            if (!mask[i]) continue
            if (text[i] in OPEN) stack.addLast(i)
            else if (text[i] in CLOSE && stack.isNotEmpty() && OPEN.indexOf(text[stack.last()]) == CLOSE.indexOf(text[i])) stack.removeLast()
        }
        while (stack.isNotEmpty()) {
            val o = stack.removeLast()
            val c = findMatch(text, o, mask)
            if (c != null && c >= caret) return o to c
        }
        return null
    }

    private fun isWordChar(c: Char) = c.isLetterOrDigit() || c == '_'

    /**
     * Typing a character that is already the one after the caret skips over it instead of inserting a second copy: the
     * skip is what makes an auto-inserted closer usable, and the character after the caret being the same one is the
     * whole of the decision.
     *
     * It has its own entry point because a closing quote is typed from INSIDE a string, which is exactly where the
     * caller's "do not pair inside a string" check stops it: the skip has to be asked for before that check, or the
     * branch below can never run for a quote. It ran as a branch of [autoClose] alone until 2026-12-23, and typing
     * `print("A")` saved `print("A""` - every literal gained a quote, and the SyntaxError blamed the user's own line.
     */
    fun typeOver(text: String, caret: Int, typed: Char): TextEdit? =
        if ((typed in CLOSE || typed in QUOTES) && text.getOrNull(caret) == typed) TextEdit(caret, caret, "", caret + 1)
        else null

    /** Edit for typing [typed] at caret with no selection; null = let the editor insert it normally. */
    fun autoClose(text: String, caret: Int, typed: Char): TextEdit? {
        val next = text.getOrNull(caret)
        val prev = text.getOrNull(caret - 1)
        typeOver(text, caret, typed)?.let { return it }
        if (typed in QUOTES) {
            if (prev != null && (isWordChar(prev) || prev == typed)) return null // apostrophe / """ start
            if (next != null && isWordChar(next)) return null
            return TextEdit(caret, caret, "$typed$typed", caret + 1)
        }
        val o = OPEN.indexOf(typed)
        if (o >= 0) {
            if (next != null && !next.isWhitespace() && next !in CLOSE && next != ',' && next != ';') return null
            return TextEdit(caret, caret, "$typed${CLOSE[o]}", caret + 1)
        }
        return null
    }

    /** Backspace between an empty pair "()" deletes both. */
    fun backspace(text: String, caret: Int): TextEdit? {
        val p = text.getOrNull(caret - 1) ?: return null
        val n = text.getOrNull(caret) ?: return null
        val ok = (OPEN.indexOf(p).let { it >= 0 && CLOSE[it] == n }) || (p in QUOTES && p == n)
        return if (ok) TextEdit(caret - 1, caret + 1, "", caret - 1) else null
    }

    /** Wrap selection when typing an opener or quote; selection stays on the inner text. */
    fun surround(text: String, selStart: Int, selEnd: Int, typed: Char): TextEdit? {
        if (selStart >= selEnd) return null
        val o = OPEN.indexOf(typed)
        val close = when { o >= 0 -> CLOSE[o]; typed in QUOTES -> typed; else -> return null }
        val inner = text.substring(selStart, selEnd)
        return TextEdit(selStart, selEnd, "$typed$inner$close", selStart + 1, selEnd + 1)
    }

    /** Enter between {} / () / [] : put the closer on its own line, caret on an indented middle line. */
    fun enterBetween(text: String, caret: Int, indentUnit: String = "    "): TextEdit? {
        val p = text.getOrNull(caret - 1) ?: return null
        val n = text.getOrNull(caret) ?: return null
        val o = OPEN.indexOf(p)
        if (o < 0 || CLOSE[o] != n) return null
        val ls = text.lastIndexOf('\n', caret - 1) + 1
        val indent = text.substring(ls, caret).takeWhile { it == ' ' || it == '\t' }
        val ins = "\n$indent$indentUnit\n$indent"
        return TextEdit(caret, caret, ins, caret + 1 + indent.length + indentUnit.length)
    }

    /**
     * Range to select for "select enclosing brackets", growing on each call: the inside of the innermost pair,
     * then the pair with its brackets, then the next pair out. Returns (start,end) or null.
     */
    fun selectEnclosing(text: String, selStart: Int, selEnd: Int, mask: BooleanArray = codeMask(text)): Pair<Int, Int>? {
        val (o, c) = enclosingIn(text, selStart, selEnd, mask) ?: return null
        return if (selStart == o + 1 && selEnd == c) o to c + 1 else o + 1 to c
    }

    private fun enclosingIn(text: String, caret: Int, end: Int, mask: BooleanArray): Pair<Int, Int>? {
        val stack = ArrayDeque<Int>()
        for (i in 0 until minOf(caret, text.length)) {
            if (!mask[i]) continue
            if (text[i] in OPEN) stack.addLast(i)
            else if (text[i] in CLOSE && stack.isNotEmpty() && OPEN.indexOf(text[stack.last()]) == CLOSE.indexOf(text[i])) stack.removeLast()
        }
        while (stack.isNotEmpty()) {
            val o = stack.removeLast()
            val c = findMatch(text, o, mask)
            if (c != null && c >= end) return o to c
        }
        return null
    }
}
