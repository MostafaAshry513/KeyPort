package app.keyport.ide

/**
 * A SHORT HISTORY OF WHAT THE CLIPBOARD HELD, for the phone where the clipboard holds exactly one thing.
 *
 * Copying a line, then a word, then a path leaves only the path to paste; the two things copied before it are gone, and on a
 * phone there is no second window to paste from. This keeps the last few texts the app copied - and whatever the system
 * clipboard held when the history was opened - so they can be pasted again by name.
 *
 * MEMORY ONLY, AND THAT IS A DECISION: it is never written to disk, never logged, and it dies with the process. A clipboard is
 * where passwords and tokens pass through, and a history that survives a restart is one more place they can leak from. The
 * cap is small for the same reason - it is a convenience, not a record.
 *
 * DUPLICATES MOVE TO THE FRONT rather than being added twice: copying the same line twice should not fill the list with it, and
 * a paste should behave the same as a copy. Blank text is ignored - a copy of nothing is not something to paste.
 */
class ClipRing(private val max: Int = 8) {
    private val items = ArrayList<String>()

    init { require(max > 0) { "a ring of zero items is not a history" } }

    /** Remember [text] as the most recent item. Returns true when the list changed. */
    fun add(text: String): Boolean {
        if (text.isBlank()) return false
        val had = items.remove(text)
        items.add(0, text)
        while (items.size > max) items.removeAt(items.size - 1)
        return !had || items[0] != text || items.size > 1
    }

    /** The remembered texts, most recent first. */
    fun items(): List<String> = items.toList()

    fun isEmpty(): Boolean = items.isEmpty()

    companion object {
        /** How wide a row's preview may be before it is elided: a row is one line on a phone. */
        const val LABEL_MAX = 48

        /**
         * One line for a row: the first line of [text], trimmed, elided to [LABEL_MAX], with how many more lines it has.
         *
         * A newline inside a row's text would draw over the row below it, and a tab would stretch the label out of the list -
         * both are shown as a plain space and a note instead, so the row says what the item is without breaking the list.
         */
        fun label(text: String): String {
            val first = text.lineSequence().firstOrNull().orEmpty().replace('\t', ' ').trim()
            val more = text.count { it == '\n' }
            val cut = if (first.length > LABEL_MAX) first.take(LABEL_MAX - 1) + "\u2026" else first
            return if (more > 0) "$cut  (+$more line" + (if (more == 1) "" else "s") + ")" else cut
        }
    }
}
