package app.keyport.ide

/**
 * The selected text flattened to one line: every run of whitespace becomes a single space, and the ends are trimmed.
 *
 * A paragraph copied out of a PDF, an email or a wrapped note arrives with newlines in the middle of sentences, and a
 * form field, a chat box or a commit subject takes one line. `Join Lines` joins the LINES and keeps the runs inside them;
 * this is the other rule — the whole block becomes one line, which is what "paste this into a single-line field" means.
 *
 * Tabs and newlines are whitespace here, on purpose: a tab in the middle of prose is a run of whitespace like any other.
 * Text that is already one line with single spaces answers null, so the caller says there was nothing to flatten instead
 * of rewriting the selection with itself.
 */
object Flatten {
    private val RUN = Regex("\\s+")

    fun oneLine(text: String): String? {
        if (text.isEmpty()) return null
        val out = text.replace(RUN, " ").trim()
        if (out.isEmpty()) return null
        return if (out == text) null else out
    }
}
