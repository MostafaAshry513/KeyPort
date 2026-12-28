package app.keyport.ide

/**
 * Remove the indentation every line shares, so a block pasted out of a function body lands at column 0.
 *
 * `Outdent` removes one indent LEVEL from the lines under the caret, which is the editing move; this is the paste move: a
 * block copied from inside a `def` arrives with four or eight spaces on every line, and the reader wants the block itself,
 * not the indentation of the place it came from.
 *
 * THE COMMON PREFIX IS THE LONGEST RUN OF WHITESPACE EVERY NON-BLANK LINE STARTS WITH, compared as text - so a block that
 * mixes tabs and spaces only loses what they truly share, and a block where one line starts at column 0 loses nothing
 * (there is no common indent, and the answer is null rather than a rewrite). Blank lines are left exactly as they are:
 * they carry no indentation to remove, and trimming them would change the block's shape.
 */
object CommonIndent {
    fun remove(text: String): String? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        val bodies = lines.filter { it.isNotBlank() }
        if (bodies.isEmpty()) return null
        var prefix = bodies.first().takeWhile { it == ' ' || it == '\t' }
        for (b in bodies) {
            var k = 0
            while (k < prefix.length && k < b.length && b[k] == prefix[k]) k++
            prefix = prefix.substring(0, k)
            if (prefix.isEmpty()) return null
        }
        if (prefix.isEmpty()) return null
        return lines.joinToString("\n") { l -> if (l.isBlank()) l else l.substring(prefix.length) }
    }
}
