package app.keyport.ide

/**
 * Duplicate or delete the paragraph at the caret, on top of [Paragraph.range].
 *
 * Selecting a paragraph is one thing; repeating a template block or dropping a paragraph on a phone is the same
 * handle-dragging problem plus a second one - the blank line that separates paragraphs has to be put back or taken away
 * by hand, and a delete that leaves two blank lines behind leaves a hole in the note.
 *
 *  - DUPLICATE inserts a copy of the paragraph after it, separated by one blank line, and selects the copy so the
 *    reader can edit it straight away.
 *  - DELETE removes the paragraph AND the blank-line separator that followed it, so the paragraphs around it close up
 *    the way a reader means; at the end of the document only the newline before it goes.
 *
 * A caret on a blank line answers null (there is no paragraph there) and the caller says so.
 */
object ParagraphOps {
    data class Edit(val start: Int, val end: Int, val text: String, val selStart: Int, val selEnd: Int)

    fun duplicate(content: String, offset: Int): Edit? {
        val r = Paragraph.range(content, offset) ?: return null
        val body = content.substring(r.first, r.second)
        return Edit(r.second, r.second, "\n\n" + body, r.second + 2, r.second + 2 + body.length)
    }

    fun delete(content: String, offset: Int): Edit? {
        val r = Paragraph.range(content, offset) ?: return null
        var start = r.first
        var end = r.second
        // Take the separator with it: two newlines when a blank line follows, one when the next line is text.
        if (end + 1 < content.length && content[end] == '\n' && content[end + 1] == '\n') end += 2
        else if (end < content.length && content[end] == '\n') end += 1
        // THE LAST PARAGRAPH HAS ITS SEPARATOR IN FRONT OF IT. Nothing but whitespace after it means the blank line that
        // separated it is above, so that goes too - otherwise deleting the closing paragraph of a note leaves the hole
        // the delete was meant to close.
        if (content.substring(end).isBlank()) {
            var k = 0
            while (k < 2 && start > 0 && content[start - 1] == '\n') { start--; k++ }
        }
        return Edit(start, end, "", start, start)
    }
}
