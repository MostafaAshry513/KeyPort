package app.keyport.ide

/**
 * What the quick-open palette says under the query, as a function of plain values.
 *
 * The palette lists `workspace.files`, which a background scan publishes. Two answers used to be the same word: "No match"
 * was printed both for a folder that does not hold the file and for a scan that has not finished reading the folder, so a
 * file that exists read as a file that does not. The scan state and its note are the difference, and they are cheap to
 * pass in - which is why this is a function and not three inline branches in a composable: the rule that "Scanning..."
 * wins over "No match" is the whole point, and a rule that lives inside a `when` inside a composable is a rule nobody can
 * test.
 */
object PaletteHint {
    /**
     * The line under the query: [scanning] means the list is still being read, [matches] is what the current query found,
     * and [note] is why the list may be incomplete (the file cap, folders the provider refused).
     */
    fun files(scanning: Boolean, matches: Int, note: String): String = when {
        matches > 0 -> ""
        // A SCAN IN FLIGHT IS NOT AN EMPTY FOLDER. It says so even when the query has matches from the previous scan, no:
        // matches are shown, and only the empty case needs the sentence.
        scanning -> "Scanning..."
        note.isNotEmpty() -> "No match ($note)"
        else -> "No match"
    }
}
