package app.keyport.ide

/**
 * FINDING TEXT IN A PREVIEW THAT IS NOT ON SCREEN.
 *
 * The pane draws a window of the document - a 300 KB README is a few dozen items at a time - so searching what is drawn
 * would answer "no results" for everything below the fold. The search runs over the model instead: every item already
 * carries its text, whether or not it has ever been composed.
 *
 * A HIT NAMES AN ITEM AND A RANGE, which is what the two consumers need: the range is what the pane paints, and the item
 * is what it scrolls to. Nothing here draws, so the part that can be wrong in a way a reader notices - a match reported
 * at the wrong offset, a wrap that skips the first hit - is measurable without a device.
 */
object MdFind {

    /** Where a match is: the item's index in the model, and the range inside that item's text. */
    data class Hit(val item: Int, val start: Int, val end: Int)

    /**
     * The text an item is searched as.
     *
     * THE TEXT THE READER SEES, not the markdown: a paragraph's pieces are its styled runs, and joining them gives the
     * words without the asterisks that made them bold. An image contributes its alt text, because that is the only text
     * a reader has for it. A rule and a pending slice contribute nothing - there is nothing to find in them.
     */
    fun textOf(item: MdItem): String = when (item) {
        is MdItem.Heading -> item.pieces.joinToString("") { it.text }
        is MdItem.Para -> item.pieces.joinToString("") { it.text }
        is MdItem.Bullet -> item.pieces.joinToString("") { it.text }
        is MdItem.Checkbox -> item.pieces.joinToString("") { it.text }
        is MdItem.TableRow -> item.cells.joinToString(" | ") { cell -> cell.joinToString("") { it.text } }
        is MdItem.Code -> item.code
        is MdItem.Image -> item.alt
        is MdItem.Rule -> ""
        is MdItem.Pending -> ""
    }

    /**
     * Every occurrence of [query], in document order, case-insensitively.
     *
     * ALL OF THEM, INCLUDING SEVERAL IN ONE ITEM: a search that reported one hit per item would make the count wrong
     * and would make "next" land on an item rather than on a match. An empty or blank query has no hits - a search for
     * nothing is not a search that matches everything.
     */
    fun findAll(items: List<MdItem>, query: String): List<Hit> {
        if (query.isEmpty() || query.isBlank()) return emptyList()
        val needle = query.lowercase()
        val hits = ArrayList<Hit>()
        for ((index, item) in items.withIndex()) {
            val text = textOf(item).lowercase()
            if (text.isEmpty()) continue
            var at = text.indexOf(needle)
            while (at >= 0) {
                hits.add(Hit(index, at, at + needle.length))
                at = text.indexOf(needle, at + 1)
            }
        }
        return hits
    }

    /**
     * The hit after [current], wrapping to the first at the end; the first when nothing is current.
     *
     * WRAPPING IS THE POINT: a reader who reaches the last match and presses next expects to be back at the top of the
     * document, not to be told there is nothing more - and a search that stops at the end is a search the reader has to
     * re-run to get back.
     */
    fun next(hits: List<Hit>, current: Hit?): Hit? {
        if (hits.isEmpty()) return null
        if (current == null) return hits.first()
        val at = hits.indexOf(current)
        if (at < 0) return hits.first()
        return hits[(at + 1) % hits.size]
    }

    /** The hit before [current], wrapping to the last at the top; the last when nothing is current. */
    fun previous(hits: List<Hit>, current: Hit?): Hit? {
        if (hits.isEmpty()) return null
        if (current == null) return hits.last()
        val at = hits.indexOf(current)
        if (at < 0) return hits.last()
        return hits[(at - 1 + hits.size) % hits.size]
    }

    /** What the reader is told: "3 of 12", or that nothing matched. */
    fun status(hits: List<Hit>, current: Hit?): String {
        if (hits.isEmpty()) return "no matches"
        val at = current?.let { hits.indexOf(it) } ?: -1
        return if (at < 0) "${hits.size} matches" else "${at + 1} of ${hits.size}"
    }
}
