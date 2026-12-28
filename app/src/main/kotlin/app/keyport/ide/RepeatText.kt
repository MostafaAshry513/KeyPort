package app.keyport.ide

/**
 * The selected text repeated N more times, for the fixture, the test table or the line of dashes a reader would otherwise
 * type by hand.
 *
 * "Duplicate Selection" makes ONE copy and that is the common case; this is the other one - twelve rows of the same
 * template, a separator long enough to cover a title - where pressing the one-copy command eleven times is the whole cost.
 *
 * The count is the number of COPIES, so `n = 3` gives the original plus three (four runs in all), which is what "duplicate
 * it three times" means to a reader. Everything is one edit against the original text, so the caller applies it as one
 * undo and the whole run is selected afterwards.
 */
object RepeatText {
    /** The most copies one command will make, so a mistyped count cannot fill the buffer. */
    const val MAX = 50

    data class Edit(val start: Int, val end: Int, val text: String, val selStart: Int, val selEnd: Int)

    fun plan(content: String, start: Int, end: Int, copies: Int): Edit? {
        val s = start.coerceIn(0, content.length)
        val e = end.coerceIn(0, content.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        if (a == b) return null
        val n = copies.coerceIn(1, MAX)
        val sel = content.substring(a, b)
        val out = sel.repeat(n + 1)
        return Edit(a, b, out, a, a + out.length)
    }
}
