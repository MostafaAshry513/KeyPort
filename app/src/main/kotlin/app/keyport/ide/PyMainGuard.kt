package app.keyport.ide

/**
 * The `if __name__ == "__main__":` block for a Python script, appended at the end with a blank line above it.
 *
 * A file that already has a guard (single or double quotes, any spacing, anywhere as its own line) is refused with
 * null - inserting a second one would run main() twice or silently shadow the reader's guard. Existing content is
 * kept byte-for-byte; the spacing rule only adds the newlines needed to leave one blank line between the old end and
 * the guard (an empty file gets the guard alone, no leading blank lines).
 */
object PyMainGuard {
    private val GUARD = Regex("^[ \\t]*if[ \\t]+__name__[ \\t]*==[ \\t]*['\"]__main__['\"][ \\t]*:", RegexOption.MULTILINE)
    const val BLOCK = "if __name__ == \"__main__\":\n    main()\n"

    fun insert(text: String): String? {
        if (GUARD.containsMatchIn(text)) return null
        if (text.isEmpty()) return BLOCK
        val base = when {
            text.endsWith("\n\n") -> text
            text.endsWith("\n") -> text + "\n"
            else -> text + "\n\n"
        }
        return base + BLOCK
    }
}
