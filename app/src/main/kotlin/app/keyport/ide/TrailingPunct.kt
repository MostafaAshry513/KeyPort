package app.keyport.ide

/**
 * Drop the punctuation at the end of every selected line, keeping the line's own trailing whitespace.
 *
 * THE PASTE THAT ARRIVES AS A COLUMN. A column copied out of a spreadsheet, a `SELECT` result or a CSV arrives with a
 * comma or a semicolon at the end of every line, because that is what a delimited file is. Pasted into prose, a list of
 * names or a Markdown paragraph, every one of those marks is wrong - and on a phone the fix is a caret at the end of
 * each line and a delete.
 *
 * ONLY THE ENDS OF LINES ARE TOUCHED, AND ONLY THE PUNCTUATION RUN THERE. `,`, `;`, `:` and `.` are removed from the end
 * of each line, in a run, so `a,;` becomes `a`. The line's trailing WHITESPACE is kept - it is the line's shape, and a
 * command that also ate the spaces would be `Trim Trailing Whitespace`, which already exists and says what it does. The
 * punctuation is stripped from the text before that whitespace, which is why `a. ` becomes `a ` and not `a.` with a
 * stray space.
 *
 * A MARK INSIDE THE LINE IS NOT A TRAILING MARK: `a, b` keeps its comma, because the comma is between two items rather
 * than at the end of one. Nothing removed answers null, so the caller refuses instead of writing an identical buffer.
 */
object TrailingPunct {
    private val MARKS = setOf(',', ';', ':', '.')

    fun trim(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        val out = text.split("\n").map { line ->
            val body = line.trimEnd()
            val tail = line.substring(body.length)
            var end = body.length
            while (end > 0 && body[end - 1] in MARKS) end--
            if (end == body.length) line else { changed = true; body.substring(0, end) + tail }
        }
        return if (changed) out.joinToString("\n") else null
    }
}
