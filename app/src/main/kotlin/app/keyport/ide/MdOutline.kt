package app.keyport.ide

/**
 * THE HEADINGS OF THE PANE, NUMBERED THE WAY THE PANE NUMBERS THEM.
 *
 * `Go: Outline` jumped the EDITOR: the palette listed the document's headings and each row called
 * `editor.jumpToLine`. With the preview open the editor is behind the pane, so the outline moved something the reader
 * could not see - and the pane is exactly where a long document gets read, which is where an outline earns its place.
 *
 * THE UNIT HERE IS THE PANE'S ITEM INDEX, NOT THE SOURCE LINE. [MdPreviewView.Controller.jumpTo] takes an index into
 * the flattened [MdDisplay.items], and that index is not the line the heading was written on: a code block before a
 * heading is one item and several lines, a table is one item per row, a wrapped paragraph is one item and many lines.
 * Handing the editor's line number to `jumpTo` would land the pane on a heading that is not the one the row named, and
 * the further into the document the more wrong it would be - which is the defect, not the fix.
 *
 * WHAT IT DOES NOT DO: it does not read the source. Everything comes from the model the pane is already drawing, so the
 * rows name the headings the reader can see even while a document is still being parsed into the model.
 */
object MdOutline {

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
