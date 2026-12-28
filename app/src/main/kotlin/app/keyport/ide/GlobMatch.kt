package app.keyport.ide

/**
 * A file-name glob for narrowing a search: `*.py`, `test_?.sh`, `*.md`.
 *
 * A reader looking for a token in a Python project does not want the hits in the build output, the lock file and the
 * `.git` objects, and on a phone scrolling past them is the whole cost of the search. Two wildcards only - `*` for any
 * run of characters and `?` for exactly one - because that is what every file dialog and every shell teaches, and a
 * fuller grammar (character classes, braces) would be a second language to get wrong.
 *
 * The match is against the FILE NAME, not the whole path, and it is case-sensitive: a phone's file system is, and a
 * pattern that silently matched `README` and `readme` would be the surprising half of the pair. A pattern with no
 * wildcard matches that exact name.
 */
object GlobMatch {
    fun matches(name: String, glob: String): Boolean {
        if (glob.isEmpty()) return true
        return Regex("^" + build(glob) + "$").matches(name)
    }

    /** The glob as a regex body: everything literal except `*` and `?`. */
    private fun build(glob: String): String {
        val sb = StringBuilder()
        for (c in glob) {
            when (c) {
                '*' -> sb.append(".*")
                '?' -> sb.append(".")
                else -> sb.append(Regex.escape(c.toString()))
            }
        }
        return sb.toString()
    }
}
