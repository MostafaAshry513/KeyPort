package app.keyport.ide

/**
 * The headings of a note as an indented outline, for a commit message, a summary or a message to a colleague.
 *
 * The headings are already in the file, but getting them OUT of it on a phone means scrolling and retyping each one.
 * The outline keeps the document's own order and indents by level (two spaces per level below the first), so the shape
 * of the note survives the copy without the `#` markers getting in the way of what a reader will paste it into.
 *
 * ATX headings only (`#` through `######`, up to three leading spaces), and a heading inside a fenced code block is not
 * a heading - the fence scan is the shared [MdLineScan], the same one the heading cycle and the heading navigation read.
 * A note with no headings answers null so the caller can say there is nothing to copy.
 */
object MdOutline {
    private val ATX = Regex("^([ \\t]{0,3})(#{1,6})[ \\t]+(.*)$")

    /** [level] is 1-6; [text] is the heading's own text with the marker and any closing hashes removed. */
    data class Heading(val level: Int, val text: String)

    fun headings(source: String): List<Heading>? {
        val starts = MdLineScan.starts(source)
        val fenced = MdLineScan.fenced(source, starts)
        val out = ArrayList<Heading>()
        for (l in starts.indices) {
            if (fenced[l]) continue
            val m = ATX.find(MdLineScan.body(source, starts, l)) ?: continue
            val text = m.groupValues[3].trim().trimEnd('#').trim()
            if (text.isEmpty()) continue
            out.add(Heading(m.groupValues[2].length, text))
        }
        return if (out.isEmpty()) null else out
    }

    /** The outline as text: one heading per line, indented two spaces per level below the shallowest one present. */
    fun outline(list: List<Heading>): String {
        val base = list.minOf { it.level }
        return list.joinToString("\n") { h -> "  ".repeat((h.level - base).coerceAtLeast(0)) + h.text }
    }
}
