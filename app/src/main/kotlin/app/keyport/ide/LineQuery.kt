package app.keyport.ide

/**
 * The query a "find this line in the project" search uses, taken from the line the caret is on.
 *
 * THE QUESTION A LINE ANSWERS. A reader looking at a line that looks familiar is asking where else it appears - a
 * duplicated helper, a copied config row, the same sentence in two notes. `Find in Files for the Selection` needs a
 * selection first, and on a phone selecting a whole line exactly is a drag of two handles; the caret is already there.
 *
 * WHAT IS TRIMMED AND WHAT IS NOT. The ends are trimmed, because the indentation of a line is not what identifies it -
 * the same statement at two depths is the same statement. The INSIDE is left exactly as it is: collapsing runs of spaces
 * would turn a literal search into a different search, and the reader asked for this line, not for a normalised version
 * of it. A tab inside the line stays a tab for the same reason.
 *
 * A BLANK LINE ANSWERS NULL. Searching for nothing is not a search, and a blank line is the one line that appears
 * everywhere.
 */
object LineQuery {
    fun of(line: String): String? {
        val q = line.trim()
        return if (q.isEmpty()) null else q
    }
}
