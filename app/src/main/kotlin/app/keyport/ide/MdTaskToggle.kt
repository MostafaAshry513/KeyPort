/*
 * Ticking a task item in the markdown preview. Pure Kotlin/JVM: no Compose, no Android.
 *
 * The pane draws a checkbox for a task item and knows which document line it came from; this turns that line
 * back into an edit. It refuses rather than guesses, because the caller writes the result into the open
 * buffer: a toggle that lands on the wrong line corrupts a document the reader is not looking at, and the
 * failure is silent.
 *
 *   val after = MdTaskToggle.toggle(buffer, item.line, item.checked) ?: return   // refused
 */
object MdTaskToggle {

    /** marker + one space run + the bracket: `- [ ]`, `* [x]`, `1. [X]`, indented for a nested item. */
    private val TASK = Regex("^([ \\t]*(?:[-*+]|[0-9]{1,9}[.)])[ \\t]+)\\[([ xX])\\]")

    /** a fence opener or closer, which is what makes a `- [ ]` inside a code block not a task item */
    private val FENCE = Regex("^[ \\t]{0,3}(```|~~~)")

    /**
     * The same [content] with the box on [line] flipped, or null when this line is not a task item the pane
     * could have drawn, or is not in the state [checked] says it is.
     *
     * Exactly one character changes; every other byte of the document comes back as it went in, line endings
     * included.
     */
    fun toggle(content: String, line: Int, checked: Boolean): String? {
        if (line < 0) return null
        var start = 0
        var n = 0
        while (n < line) {
            val nl = content.indexOf('\n', start)
            if (nl < 0) return null          // the document is shorter than the line the pane drew
            start = nl + 1
            n++
        }
        var end = content.indexOf('\n', start)
        if (end < 0) end = content.length
        val text = content.substring(start, end)

        // a fenced code block draws as code, so a box in it is text, not a control
        var fenced = false
        var at = 0
        var i = 0
        while (i < line) {
            val nl = content.indexOf('\n', at)
            if (nl < 0) break
            if (FENCE.containsMatchIn(content.substring(at, nl))) fenced = !fenced
            at = nl + 1
            i++
        }
        if (fenced) return null

        val m = TASK.find(text) ?: return null
        if ((m.groupValues[2] != " ") != checked) return null   // not the line the pane is drawing
        val col = start + m.groups[2]!!.range.first
        val now = if (checked) " " else "x"
        return content.substring(0, col) + now + content.substring(col + 1)
    }
}
