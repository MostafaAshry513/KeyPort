package app.keyport.ide

/**
 * WHICH ITEM THE CARET IS LOOKING AT, and which line an item starts on.
 *
 * The editor knows a line; the pane knows an item index. Those are two different coordinate systems over the same
 * document, and this is the only place that translates between them - so a caret on line 40 lands on the item that
 * contains line 40, and the item the reader scrolled to says which line to put the caret near.
 *
 * WHAT IT IS NOT. It does not scroll anything and it does not read a caret: the editor and the pane each own that. It
 * answers one question each way, which is what makes it measurable without a device - the wrong answer here is the
 * reader being taken to a paragraph they were not reading.
 */
object MdScrollSync {

    /**
     * The index of the item that contains [line]: the last item that starts at or before it.
     *
     * AN ITEM'S LINE IS WHERE IT STARTS, so the item that contains line 40 is the last one that starts at 40 or
     * earlier. An item with no place in the document (a footnote body, -1) never matches - it is not on the way from
     * anywhere to anywhere. Before the first item the answer is the first item, because a caret on line 0 in a document
     * whose first block is at line 2 is at the top of the document, not nowhere.
     *
     * -1 means there is nothing to show: an empty document, or an item list that carries no lines at all.
     */
    fun itemForLine(items: List<MdItem>, line: Int): Int {
        if (items.isEmpty()) return -1
        if (line < 0) return -1
        var found = -1
        for (i in items.indices) {
            val at = items[i].line
            if (at < 0) continue
            if (at <= line) found = i else break
        }
        if (found >= 0) return found
        // The caret is above the first item that has a line: the top of the document is the right place to be, and the
        // first item with a position is what the reader sees there.
        return items.indexOfFirst { it.line >= 0 }
    }

    /**
     * The line an item starts on, or -1 when it has none.
     *
     * A pane scrolled to an item with no line (a rule, a footnote body) asks the next item that has one, so scrolling
     * to the end of a document does not put the caret on the line it was on before. -1 is returned only when nothing
     * from [index] onward has a line, and then the editor keeps its caret where it is.
     */
    fun lineForItem(items: List<MdItem>, index: Int): Int {
        if (index !in items.indices) return -1
        for (i in index until items.size) {
            if (items[i].line >= 0) return items[i].line
        }
        for (i in index - 1 downTo 0) {
            if (items[i].line >= 0) return items[i].line
        }
        return -1
    }
}
