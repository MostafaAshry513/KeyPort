package app.keyport.ide

/**
 * Duplicate the block of lines a selection spans, putting the copies directly below it.
 *
 * THE EDIT THAT IS THREE MOVES ON A PHONE. `Duplicate Line` copies the CARET's line and `Duplicate Selection` copies the
 * selected TEXT in place - so a reader who has three lines selected and wants them again underneath has to copy, move the
 * caret past the block, and paste, and the paste lands wherever the caret was rather than under the block.
 *
 * THE PLAN IS ONE REPLACEMENT, DESCRIBED AGAINST THE ORIGINAL TEXT. [plan] answers the range of the block and the text
 * that replaces it: the block itself, a newline, and the block again. The caller applies it in one batch edit, which is
 * one undo, and then selects the copy - so a second run duplicates the copy, which is what a reader pressing the command
 * twice means.
 *
 * A range that is not a range - first after last, or either end outside the document - answers null, and the caller
 * refuses instead of editing something it did not understand.
 */
object LineDuplicate {
    /** [start,end) replaced by [text]; the copy is the second half of [text]. */
    data class Plan(val start: Int, val end: Int, val text: String, val copyStart: Int, val copyEnd: Int)

    fun plan(content: String, firstLine: Int, lastLine: Int): Plan? {
        if (content.isEmpty()) return null
        if (firstLine < 0 || lastLine < firstLine) return null
        val lines = content.split("\n")
        if (lastLine >= lines.size) return null
        var start = 0
        for (k in 0 until firstLine) start += lines[k].length + 1
        var end = start
        for (k in firstLine..lastLine) end += lines[k].length + if (k < lastLine) 1 else 0
        val block = content.substring(start, end)
        val text = block + "\n" + block
        return Plan(start, end, text, start + block.length + 1, start + text.length)
    }
}
