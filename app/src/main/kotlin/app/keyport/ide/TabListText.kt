package app.keyport.ide

/**
 * The open tabs as text, one per line, for a message or a commit note.
 *
 * "What am I working on?" is a question a reader answers by scrolling the tab strip, and on a phone the strip is a
 * horizontal scroll that shows three tabs at a time. This writes the list: the tab's name, a marker when it has unsaved
 * changes, and its path when the app can name one - so the answer can be pasted into a message instead of described.
 *
 * The DIRTY MARKER IS `*` AND IT IS PREFIXED, because a trailing marker is the first thing a reader's eye skips and the
 * first thing a copy-paste loses. A tab with no path (an untitled buffer) is written with its name alone rather than with
 * a dangling separator.
 */
object TabListText {
    /** [name], [path] (null when the tab has none) and [dirty] are the caller's; the order is the tab strip's own. */
    data class Tab(val name: String, val path: String?, val dirty: Boolean)

    fun format(tabs: List<Tab>): String? {
        if (tabs.isEmpty()) return null
        return tabs.joinToString("\n") { t ->
            val mark = if (t.dirty) "* " else "  "
            val p = t.path?.takeIf { it.isNotEmpty() && it != t.name }
            if (p == null) mark + t.name else mark + t.name + "  " + p
        }
    }
}
