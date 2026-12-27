package app.keyport.ide

/**
 * What indentation a file already uses, read from the file's own lines.
 *
 * THE SETTINGS ARE ONE ANSWER FOR EVERY FILE, AND FILES DISAGREE WITH IT. `tabSize` and `insertSpaces` describe the app,
 * not the document: open a project that indents its JavaScript with two spaces, press Tab once, and the line you added
 * is the only one indented by four - the file's shape broke on the first keystroke that was not a paste, and nothing had
 * told you which shape the file was in. This reads that shape off the text so the reader can be told and can adopt it.
 *
 * IT DOES NOT GUESS. [detect] answers null when the evidence is thin or contradictory (no indented line at all, or a
 * width that no rule explains), because a wrong answer here silently changes every file the editor touches, and "not
 * clear" is a thing a caller can say. [MIN_WIDTH] and [MAX_WIDTH] are the range a unit can be: one space is alignment
 * rather than indentation, and past eight a narrower level was missed.
 */
object IndentDetect {
    /** The smallest and largest indent this detector will call a unit. */
    const val MIN_WIDTH = 2
    const val MAX_WIDTH = 8

    /** A file's own indentation. [width] is 1 for tabs, since a tab is one character; [unit] is what to type. */
    data class Guess(val tabs: Boolean, val width: Int) {
        val unit: String get() = if (tabs) "\t" else " ".repeat(width)
    }

    /**
     * Read the indentation off [text]. Tabs win when more lines start with one than with spaces, because a space-led
     * line inside a tab-indented file is usually a paste; a tie goes to spaces, the commoner answer and the one whose
     * width can be checked against the other lines. Blank lines are ignored, and so is whether a line is code or a
     * comment - a comment follows the block it explains.
     */
    fun detect(text: String): Guess? {
        var tabLines = 0
        val indents = ArrayList<Int>()
        for (line in text.lineSequence()) {
            if (line.isBlank()) continue
            val lead = line.takeWhile { it == ' ' || it == '\t' }
            if (lead.isEmpty()) continue
            if (lead[0] == '\t') tabLines++ else indents.add(lead.length)
        }
        if (tabLines > indents.size) return Guess(tabs = true, width = 1)
        if (indents.isEmpty()) return null
        val usable = indents.filter { it in 1..MAX_WIDTH * 3 }
        if (usable.isEmpty()) return null
        // ALIGNMENT IS NOT A LEVEL, AND THE COMMON DIVISOR ALONE CANNOT TELL THEM APART. `call(` followed by an argument
        // lined up under its bracket puts a 6 in a 4-space file, and the divisor of {4, 6, 4} is 2 - a file that indents
        // with four would be read as two. So the most common indent decides what a level looks like, a line that is not
        // a multiple of it does not vote, and the unit is the common divisor of the lines that were left. On a tie the
        // smallest indent is the anchor, which is the level a file has most of.
        val anchor = usable.groupingBy { it }.eachCount().entries
            .sortedWith(compareByDescending<Map.Entry<Int, Int>> { it.value }.thenBy { it.key })
            .first().key
        val levels = usable.filter { it % anchor == 0 }
        // THE VOTERS HAVE TO BE THE FILE, NOT A FEW LINES OF IT. When most indented lines are off the anchor's grid the
        // file does not have one step - it has alignment this rule cannot read - and "not clear" is the answer. A file
        // with a single indented line is the one case where one line is all the evidence there is, and it is used.
        if (levels.size < 2 && usable.size > 1) return null
        if (levels.size * 2 < usable.size) return null
        var width = levels[0]
        for (v in levels) width = gcd(width, v)
        if (width !in MIN_WIDTH..MAX_WIDTH) return null
        return Guess(tabs = false, width = width)
    }

    private fun gcd(a: Int, b: Int): Int {
        var x = a
        var y = b
        while (y != 0) { val t = y; y = x % y; x = t }
        return if (x == 0) 1 else x
    }
}
