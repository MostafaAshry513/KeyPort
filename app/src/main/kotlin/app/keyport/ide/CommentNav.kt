package app.keyport.ide

/**
 * The next or previous line that is a comment, so a reader can walk the commentary of a file instead of scrolling it.
 *
 * THE FILE THAT IS MOSTLY EXPLANATION. A well-commented module has a header block, a paragraph before every function and
 * a note wherever something is surprising; finding them by scrolling on a phone is one long drag, and `Go: Next Symbol`
 * jumps to the code, not to what was written about it.
 *
 * WHAT COUNTS AS A COMMENT, AND WHY THE TABLE DECIDES. The line prefix comes from [CommentSyntax] - the same table the
 * comment commands use - so a language that gains a prefix gains this too, and a language with no line prefix (HTML,
 * Markdown, CSS) is answered by its BLOCK delimiters instead: a line that starts with `<--`-style opener, or with the
 * conventional `*` continuation, is a comment line. A language with neither has no comments to walk and answers null.
 *
 * THE SEARCH STARTS AT THE NEXT LINE, NOT AT THIS ONE. A caret already sitting on a comment must move to the NEXT
 * comment when the reader asks for the next one, or the command does nothing and looks broken. It does not wrap: a
 * reader at the last comment who asks for the next one is done, and wrapping would silently send them back to the top.
 */
object CommentNav {
    /** The line of the next (or previous) comment after [from], or null when there is none. */
    fun step(text: String, from: Int, forward: Boolean, scope: String?): Int? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        if (lines.isEmpty()) return null
        val line = CommentSyntax.linePrefix(scope)
        val block = CommentSyntax.block(scope)
        if (line == null && block == null) return null
        fun isComment(s: String): Boolean {
            val t = s.trimStart()
            if (t.isEmpty()) return false
            if (line != null && t.startsWith(line.trim())) return true
            if (block != null) {
                val open = block.first.trim()
                val close = block.second.trim()
                if (open.isNotEmpty() && t.startsWith(open)) return true
                if (t.startsWith("*") && !t.startsWith("*/")) return true
                if (close.isNotEmpty() && t.startsWith(close)) return true
            }
            return false
        }
        if (forward) {
            var i = from + 1
            while (i < lines.size) { if (isComment(lines[i])) return i; i++ }
        } else {
            var i = minOf(from - 1, lines.size - 1)
            while (i >= 0) { if (isComment(lines[i])) return i; i-- }
        }
        return null
    }
}
