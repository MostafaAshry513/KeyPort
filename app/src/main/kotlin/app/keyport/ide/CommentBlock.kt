package app.keyport.ide

/**
 * The run of comment lines the caret is in, so the whole note can be selected in one move.
 *
 * THE BLOCK, NOT THE LINE. A docstring, a header or a paragraph of explanation is several lines, and copying it means
 * dragging two selection handles to exactly the first and last one - on a phone, in a file that scrolls under the finger.
 * The caret is already in the block; this answers its bounds.
 *
 * THE RUN IS CONTIGUOUS COMMENT LINES, and a blank line ends it. A blank line between two paragraphs is the paragraph
 * break, and including it would select the next paragraph as well; excluding it is what makes the command's answer the
 * block the reader is looking at.
 *
 * A CARET OUTSIDE ANY COMMENT ANSWERS NULL, and so does a language with no comment: there is no block to select, and the
 * caller says so rather than selecting the line the caret happens to be on.
 */
object CommentBlock {
    /** [first,last] line numbers of the comment run containing [line], or null when [line] is not a comment line. */
    fun range(text: String, line: Int, scope: String?): Pair<Int, Int>? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        if (line !in lines.indices) return null
        if (!CommentLines.isComment(lines[line], scope)) return null
        var first = line
        while (first > 0 && CommentLines.isComment(lines[first - 1], scope)) first--
        var last = line
        while (last + 1 < lines.size && CommentLines.isComment(lines[last + 1], scope)) last++
        return first to last
    }
}
