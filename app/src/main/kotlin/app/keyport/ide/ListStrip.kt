package app.keyport.ide

/**
 * Take the bullet or number off every selected line, keeping the lines and their indentation.
 *
 * THE INVERSE OF `Convert Selection to a List`, AND THE PASTE THAT NEEDS IT. A list copied out of a note arrives as
 * `- one`, `- two` or `1. one`, `2. two`; pasted into prose, a table cell or a commit message, the markers are noise. On a
 * phone the fix is a caret at the start of each line and two deletes.
 *
 * THE INDENTATION STAYS AND THE MARKER GOES, which is the difference between this and re-indenting: a nested list loses
 * its bullets and keeps its structure, so the text still reads as the block it was. A line with no marker is left exactly
 * as it is - a paragraph inside a list is common, and stripping it would be inventing an edit.
 *
 * WHAT COUNTS AS A MARKER: `-`, `*` or `+` followed by a space, or digits followed by `.` or `)` and a space - the two
 * forms the list commands write. A hyphen inside a word (`well-known`), a `*` used as emphasis and a number in a sentence
 * (`3.5 kg`) are not at the start of the line's text and are untouched.
 *
 * A TASK BOX IS PART OF THE MARKER, NOT CONTENT. `- [ ] item` and `- [x] item` strip to `item`: the box says the line is
 * a task, which is a property of the list rather than of the text, and a reader taking the markers off a task list wants
 * the items. This was a consequence of the first version's regex rather than a decision; it is a decision now, and the
 * test says so.
 *
 * Nothing stripped answers null, and the caller refuses instead of writing an identical buffer.
 */
object ListStrip {
    private val MARKER = Regex("^([ \\t]*)(?:[-*+]|[0-9]{1,9}[.)])[ \\t]+(?:\\[[ xX]\\][ \\t]*)?")

    fun strip(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        val out = text.split("\n").map { line ->
            if (line.isBlank()) return@map line
            val m = MARKER.find(line) ?: return@map line
            changed = true
            m.groupValues[1] + line.substring(m.value.length)
        }
        return if (changed) out.joinToString("\n") else null
    }
}
