package app.keyport.ide

/**
 * Sort lines by their length, shortest first or longest first, with the original order kept for equal lengths.
 *
 * THE PURE HALF OF A COMMAND THAT HAD NONE. `Edit: Sort Lines by Length` and its descending sibling sorted `String.length`
 * in place, inside the editor, so neither direction could be tested without building an editor - and neither was. This is
 * the ordering as a function: the caller passes the lines, gets them back sorted or gets null when the block is already in
 * order.
 *
 * EQUAL LENGTHS KEEP THEIR ORIGINAL ORDER, because `sortedBy` is stable and this uses it rather than a comparator that
 * breaks ties by text: two lines of the same length are the same length, and reordering them would be a change the reader
 * did not ask for. That is a decision, not an accident - a sort by length that also sorted alphabetically inside a length
 * would be two sorts.
 *
 * Fewer than two lines answers null, and so does a block already in order.
 */
object LengthSort {
    fun sort(lines: List<String>, desc: Boolean): List<String>? {
        if (lines.size < 2) return null
        val sorted = if (desc) lines.sortedByDescending { it.length } else lines.sortedBy { it.length }
        return if (sorted == lines) null else sorted
    }
}
