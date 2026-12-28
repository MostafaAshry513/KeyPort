package app.keyport.ide

/**
 * Remove the invisible characters that make pasted text behave strangely.
 *
 * THE BUG THAT HAS NO VISIBLE CAUSE. Text copied out of a web page, a chat client, a PDF or a spreadsheet can carry
 * characters that render as nothing and are not nothing: a zero-width space in the middle of an identifier stops it
 * being that identifier, a word joiner stops a line from breaking where the reader expects, a soft hyphen appears only
 * when the line wraps, and a byte-order mark at the start of a value turns `"id"` into a different key. Every one of
 * them looks like an empty space that is not there, so the reader sees correct text and a compiler, a search or a diff
 * disagrees.
 *
 * THE SIX THAT ARE REMOVED, AND WHY EACH ONE IS ON THE LIST:
 *  - U+200B ZERO WIDTH SPACE - the one a web page inserts between words it wants to allow a break at.
 *  - U+200C ZERO WIDTH NON-JOINER and U+200D ZERO WIDTH JOINER - invisible by design; a joiner is meaningful in an
 *    emoji sequence but meaningless in an identifier, and this command is for the identifier case.
 *  - U+2060 WORD JOINER - "do not break here", invisible.
 *  - U+FEFF ZERO WIDTH NO-BREAK SPACE - the byte-order mark, which is also inserted mid-text by some editors.
 *  - U+00AD SOFT HYPHEN - a hyphen that shows only when the line wraps.
 *
 * ORDINARY SPACES ARE NOT TOUCHED. A space is visible, it is often meaningful, and a command that removed it would be
 * `Collapse Runs of Spaces` or `Trim Trailing Whitespace`, both of which already exist and say what they do.
 *
 * Nothing removed answers null, and the caller refuses out loud. The count of what was removed is reported, because the
 * reader cannot see what changed and needs to know that something did.
 */
object InvisibleChars {
    private val REMOVED = setOf('\u200B', '\u200C', '\u200D', '\u2060', '\uFEFF', '\u00AD')

    /** The text with the invisible characters removed, or null when there were none. */
    fun strip(text: String): String? {
        if (text.isEmpty()) return null
        var removed = 0
        val out = StringBuilder(text.length)
        for (ch in text) {
            if (ch in REMOVED) removed++ else out.append(ch)
        }
        return if (removed == 0) null else out.toString()
    }

    /** How many invisible characters [text] carries, for the report the caller makes. */
    fun count(text: String): Int = text.count { it in REMOVED }
}
