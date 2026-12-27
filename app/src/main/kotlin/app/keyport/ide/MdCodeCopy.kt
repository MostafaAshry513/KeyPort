package app.keyport.ide

/**
 * WHAT A COPY ON A FENCED BLOCK ACTUALLY COPIES.
 *
 * A long code block is not one item in the pane: it is sliced into several `MdItem.Code`s so a single Compose node never
 * holds thousands of lines. That is invisible until someone copies - and then a copy that took the item under the
 * finger would hand back a fragment of a block, mid-line, with no way for the reader to know it was a fragment. So the
 * block is reassembled from its slices here, before anything reaches the clipboard.
 *
 * The fences are not part of the code. ` ```kotlin ` is how the author wrote the block down; a reader who copies a
 * snippet wants what compiles, not the markdown around it.
 *
 * WHY THIS IS NOT IN THE VIEW. The clipboard is Android work; deciding WHICH characters belong to the block is not, and
 * a slice boundary is exactly the kind of thing that is wrong only on the long blocks nobody opens by hand.
 */
object MdCodeCopy {

    /**
     * The slices of the block that contains the slice at [at], in document order.
     *
     * A slice with [MdItem.Code.opensBlock] starts a block and one with [MdItem.Code.closesBlock] ends it. A block that
     * never closes - the parser's last block when a document ends inside a fence - is taken to the end of the list
     * rather than dropped, because the code that is there is the code the reader saw.
     */
    fun slicesOf(items: List<MdItem.Code>, at: Int): List<MdItem.Code> {
        if (at !in items.indices) return emptyList()
        var start = at
        while (start > 0 && !items[start].opensBlock) start--
        var end = at
        while (end < items.size - 1 && !items[end].closesBlock) end++
        return items.subList(start, end + 1).toList()
    }

    /**
     * The block's own text: its slices joined in order, with no fence and no language tag.
     *
     * A slice already ends where the next one starts, so the join is by nothing - not by a newline, which would insert a
     * blank line the author did not write at every slice boundary of a long block.
     */
    fun textOf(items: List<MdItem.Code>, at: Int): String =
        slicesOf(items, at).joinToString("") { it.code }

    /**
     * The block that contains THIS slice, found by identity rather than by equality.
     *
     * Two blocks in one document can hold the same code - the same `dependencies { }` in two READMEs, the same snippet
     * shown twice - and `==` on a data class says they are the same item. The pane hands the slice it is drawing, so
     * identity is the one thing that cannot be confused: it names the block the reader pressed on.
     */
    fun slicesContaining(items: List<MdItem>, target: MdItem.Code): List<MdItem.Code> {
        val codes = items.filterIsInstance<MdItem.Code>()
        val at = codes.indexOfFirst { it === target }
        return if (at < 0) emptyList() else slicesOf(codes, at)
    }

    fun textContaining(items: List<MdItem>, target: MdItem.Code): String =
        slicesContaining(items, target).joinToString("") { it.code }

    /**
     * WHERE THIS SLICE STARTS INSIDE ITS BLOCK, or -1 when it is not one of the block's slices.
     *
     * The block is tokenized whole and each slice is drawn with the runs that fall inside it, so the pane needs the
     * slice's offset in the block's own text. It is the sum of the slices before it, because the slices were cut out of
     * the block in order and nothing was added between them.
     */
    fun offsetInBlock(items: List<MdItem>, target: MdItem.Code): Int {
        val block = slicesContaining(items, target)
        var at = 0
        for (s in block) {
            if (s === target) return at
            at += s.code.length
        }
        return -1
    }

    fun labelContaining(items: List<MdItem>, target: MdItem.Code): String {
        val lang = slicesContaining(items, target).firstOrNull()?.language?.trim().orEmpty()
        return if (lang.isEmpty()) "copy" else "copy $lang"
    }

    /**
     * The words on the copy affordance: the language the author named, when they named one, so a reader copying out of a
     * README knows what they are getting. A block with no language says nothing rather than "text".
     */
    fun labelOf(items: List<MdItem.Code>, at: Int): String {
        val lang = slicesOf(items, at).firstOrNull()?.language?.trim().orEmpty()
        return if (lang.isEmpty()) "copy" else "copy $lang"
    }
}
