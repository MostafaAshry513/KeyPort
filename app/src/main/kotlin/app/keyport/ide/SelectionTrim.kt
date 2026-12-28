package app.keyport.ide

/**
 * Trim the whitespace at both ends of a selection, keeping everything inside it.
 *
 * THE ONE TRIM THE PALETTE DID NOT HAVE. `Trim Trailing Whitespace` cleans the ends of LINES and `EdgeTrim` (behind
 * `Trim Blank Lines at the Edges`) removes whole blank lines from a block; neither takes the spaces off the two ends of
 * a SELECTION. That is the shape a reader is in constantly: a word or a value selected with a sloppy drag on a phone
 * arrives with a space in front of it or a newline behind it, and pasting it into a JSON string, a shell command or a
 * search box carries the space along. The fix is one character at each end, which is exactly what a phone makes
 * expensive.
 *
 * ONLY THE EDGES GO. Interior whitespace - the indentation of the second line, the two spaces after a period, the blank
 * line in the middle of a paragraph - is part of the text and is left exactly as it is. A selection that is ALL
 * whitespace answers null: there is nothing left to keep, so the caller refuses instead of emptying the buffer.
 *
 * THIS IS NOT `EdgeTrim`, AND THE TWO MUST NOT BE MERGED. `EdgeTrim` drops whole BLANK LINES and keeps the text of the
 * remaining lines byte for byte, which is what a paste out of a terminal needs; this one trims the CHARACTERS at the two
 * ends of one selection, which is what a sloppy drag needs. A block whose first line is `  code` keeps its two spaces
 * under `EdgeTrim` and loses them here - two different answers, so two different commands.
 *
 * A selection with nothing to trim also answers null, so the caller can say so rather than writing an identical buffer.
 */
object SelectionTrim {
    /** The selection without its leading and trailing whitespace, or null when that changes nothing. */
    fun trim(text: String): String? {
        if (text.isEmpty()) return null
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return null
        return if (trimmed == text) null else trimmed
    }
}
