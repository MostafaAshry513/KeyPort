package app.keyport.ide

/**
 * Recently closed tabs, so an accidental close can be taken back.
 *
 * WHY THIS EXISTS
 *   Closing a modified tab takes two presses: the first arms it, the second discards. The second press removed the
 *   Doc from `docs` (MainActivity.closeActive), and that Doc was the only copy of the buffer - the file on disk holds
 *   the version from before the edits, and no command in the palette could put the buffer back. Closing a clean tab
 *   was lossy in a smaller way: its caret, scroll and undo history went with it. Ctrl+Shift+T was unbound.
 *
 * WHAT AN ENTRY HOLDS
 *   The uri, name, buffer text, dirty flag, caret and the tab index the close came from, so a restore can put the tab
 *   back where it was rather than at the end of the strip.
 *
 * WHAT IT REFUSES, AND WHY
 *   The stack is capped at [cap] entries and refuses any buffer longer than [maxChars], because ten retained 12 MB
 *   buffers is a memory leak with a friendly name. A buffer over the cap is not remembered at all and [remember] says
 *   so, so the caller can tell the user instead of silently dropping the one close they wanted back.
 *
 * A RESTORE NEVER WRITES
 *   The entry carries text, not a file handle. Restoring builds a new Doc from that text and marks it dirty when it
 *   was dirty; nothing here saves. MainActivity refuses to restore a tab whose uri is already open, so a restore can
 *   overwrite neither the file on disk nor a live buffer.
 */
data class ClosedTab(
    val uri: String?,
    val name: String,
    val text: String,
    val dirty: Boolean,
    val caretLine: Int,
    val caretCol: Int,
    val index: Int,
    val remote: String? = null,
)

/** Newest last; [takeLast] walks back through the closes in the order they happened. */
class ClosedTabs(val cap: Int = 10, val maxChars: Int = 1_000_000) {
    private val items = ArrayDeque<ClosedTab>()

    /** Remember one close. False when the buffer was too large to keep, which is the caller's to report. */
    fun remember(t: ClosedTab): Boolean {
        if (t.text.length > maxChars) return false
        items.addLast(t)
        while (items.size > cap) items.removeFirst()
        return true
    }

    /** The most recent close, removed from the stack; null when there is nothing left to restore. */
    fun takeLast(): ClosedTab? = items.removeLastOrNull()

    fun size(): Int = items.size
}
