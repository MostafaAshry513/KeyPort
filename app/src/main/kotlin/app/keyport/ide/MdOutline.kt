package app.keyport.ide

/**
 * TWO QUESTIONS ABOUT A NOTE'S HEADINGS, both answered here because both are the same parse: what to COPY out of the
 * document, and where in the PANE each heading sits so a row can jump there. The merge kept both, because each side had
 * landed one of them.
 *
 * COPYING. The headings are already in the file, but getting them OUT of it on a phone means scrolling and retyping each
 * one. ATX headings only, a heading inside a fenced code block is not a heading (the shared [MdLineScan] fence scan), and
 * a note with no headings answers null so the caller can say there is nothing to copy.
 *
 * JUMPING. `Go: Outline` used to jump the EDITOR: with the preview open the editor is behind the pane. There the unit is
 * the PANE'S ITEM INDEX, not the source line - a code block before a heading is one item and several lines - so handing
 * `jumpTo` a line number would land on a heading that is not the one the row named.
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



    /** One heading: the pane item it is drawn as, its level, and its text with the inline marks flattened out. */
    data class Entry(val index: Int, val level: Int, val text: String)

    /** The headings in document order, each with the index `MdPreviewView.Controller.jumpTo` expects. */
    fun entries(items: List<MdItem>): List<Entry> = items.mapIndexedNotNull { i, item ->
        if (item is MdItem.Heading) Entry(i, item.level, text(item.pieces)) else null
    }

    /** A heading's pieces as one line: the marks are how it is drawn, not part of what it says. */
    fun text(pieces: List<MdPiece>): String = pieces.joinToString("") { it.text }.trim()

    /** Indentation for a level, so `##` sits under `#`. A level below one cannot indent backwards. */
    fun indent(level: Int): Int = (level - 1).coerceAtLeast(0)
}
