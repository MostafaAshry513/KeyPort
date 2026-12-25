package app.keyport.ide

/**
 * Which comment a language takes, kept out of [EditOps] so it can be read and tested without an editor.
 *
 * Ctrl+/ was line-comment only, so it did nothing at all in HTML, XML, CSS and Markdown: those languages have a
 * comment, it just is not a line prefix, and a user pressing the one comment chord in a .html or .css file got silence.
 * A language with no line prefix now falls back to its block delimiters, and a second press takes them out again.
 */
object CommentSyntax {
    /** The prefix that comments one line, or null when the language has none. */
    fun linePrefix(scope: String?): String? = when (scope) {
        "source.python", "source.shell", "source.yaml", "source.toml", "source.dockerfile", "source.ruby" -> "# "
        "source.kotlin", "source.java", "source.js", "source.c", "source.cpp", "source.go", "source.rust", "source.ts" -> "// "
        "source.sql", "source.lua" -> "-- "
        else -> null
    }

    /** The delimiters that comment a block, for the languages whose only comment is a block. */
    fun block(scope: String?): Pair<String, String>? = when (scope) {
        "text.html.basic", "text.xml", "text.html.markdown" -> "<!--" to "-->"
        "source.css" -> "/*" to "*/"
        else -> null
    }

    /** True when the chord can do something in this language, by either route. */
    fun canComment(scope: String?): Boolean = linePrefix(scope) != null || block(scope) != null
}
