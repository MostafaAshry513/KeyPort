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

    /**
     * The line under a project search.
     *
     * The search walks `workspace.files` and reads each one; a file it could not read used to be skipped in silence, so a
     * search over a folder with unreadable files printed "No results in 40 files" over 12 files it never opened - the same
     * defect as the panel's empty change list and the server's "0 files". The count of files that were not read travels
     * with the result, and so does the cap: 60 hits is a truncated answer, not a complete one.
     */
    fun search(hits: Int, files: Int, unreadable: Int, capped: Boolean, flags: String): String {
        val head = if (hits == 0) "No results in $files files" else "$hits results" + (if (capped) " (only the first 60 are listed)" else "")
        val missed = if (unreadable == 0) "" else "  -  $unreadable file(s) could not be read"
        return head + missed + flags
    }
}
