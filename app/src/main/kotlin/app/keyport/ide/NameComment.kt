package app.keyport.ide

/**
 * A comment carrying a file's name, in the language's own comment syntax.
 *
 * A header line (`# notes.py`, `// Main.kt`) is the cheapest way to know which file a pasted snippet came from, and typing
 * the marker by hand is the part a phone gets wrong - the marker depends on the language, and the reader is looking at the
 * code, not at the syntax table.
 *
 * THE MARKER COMES FROM [CommentSyntax], the same table the comment commands use, so a language that gains a prefix gains
 * it here too. A language with NO line prefix (HTML, XML, Markdown, CSS) uses its block delimiters on one line
 * (`<!-- a.md -->`), and a language with neither answers null so the caller refuses instead of inserting a bare name.
 */
object NameComment {
    fun line(scope: String?, name: String): String? {
        val n = name.trim()
        if (n.isEmpty()) return null
        CommentSyntax.linePrefix(scope)?.let { p -> return p + n }
        CommentSyntax.block(scope)?.let { (open, close) -> return open + " " + n + " " + close }
        return null
    }
}
