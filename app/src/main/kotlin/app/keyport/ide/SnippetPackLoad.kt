package app.keyport.ide

/**
 * THE PROJECT'S SNIPPET PACK, AS THE EDITOR NEEDS IT: the snippets to offer, and the sentence to show when the file is
 * not what its author thinks it is.
 *
 * [SnippetPackFile] reads one file. This decides what an editor does with the answer, and it is a separate step because
 * the answer has three shapes a caller must not confuse:
 *
 *   - NO FILE. The project has no pack. That is normal and silent: most projects will never have one.
 *   - A PACK. Its snippets go to [SnippetEngine.expandAll]'s `extra` parameter, which has been waiting for them since it
 *     was written.
 *   - A PACK WITH A PROBLEM. Either the file does not parse, or some entries were skipped. Both reach the reader as
 *     [Loaded.notes], because a snippet file whose entries are silently ignored is a file whose author will conclude the
 *     feature is broken - and they will be right, from where they are standing.
 *
 * The path is the project's, not the user's: `.keyport/snippets.json` at the root of the open folder, so it travels with
 * the project and a fixture can be pushed into a folder the way every other fixture is. `.vscode/` is the precedent for
 * a dot-directory in a project, and this is the same shape.
 */
object SnippetPackLoad {

    /** Where a project's pack lives, relative to the folder the project is open on. */
    const val RELATIVE = ".keyport/snippets.json"

    /**
     * @param snippets ready for [SnippetEngine.expandAll]'s `extra`
     * @param notes what the reader must be told, empty when the pack is clean or absent
     * @param present false when there is no file at all, which is the common case and not a problem
     */
    data class Loaded(
        val snippets: List<Snippet>,
        val notes: List<String> = emptyList(),
        val present: Boolean = false,
    )

    /**
     * @param text the file's contents, or null when the project has no pack
     */
    fun fromText(text: String?): Loaded {
        if (text == null) return Loaded(emptyList())
        val r = SnippetPackFile.parse(text)
        val notes = ArrayList<String>()
        if (r.error != null) {
            // ONE SENTENCE, AND IT SAYS WHERE: the file is there and unreadable, which is a different thing from a pack
            // with a bad entry, and the reader's next step differs between them.
            notes.add("$RELATIVE could not be read: " + r.error)
        }
        if (r.skipped.isNotEmpty()) {
            val what = if (r.skipped.size == 1) "1 entry was skipped" else "${r.skipped.size} entries were skipped"
            notes.add("$RELATIVE: $what - " + r.skipped.joinToString("; "))
        }
        return Loaded(r.snippets, notes, present = true)
    }
}
