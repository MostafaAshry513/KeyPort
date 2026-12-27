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
        "source.python", "source.shell", "source.yaml", "source.toml", "source.dockerfile", "source.ruby",
        "source.ignore", "source.makefile" -> "# "
        "source.kotlin", "source.java", "source.js", "source.c", "source.cpp", "source.go", "source.rust", "source.ts",
        "source.tsx", "source.js.jsx", "source.groovy", "source.php" -> "// "
        // SCSS AND LESS TAKE `//` AS WELL AS `/* */`, and plain CSS does not: a preprocessor's line comment is part of
        // the language, so the chord inserts the one the file already uses elsewhere.
        "source.css.scss", "source.css.less" -> "// "
        "source.sql", "source.lua" -> "-- "
        "source.json.comments" -> "// "
        else -> null
    }

    /**
     * The delimiters that comment a block. This is the whole table for the dedicated block-comment command, and the
     * fallback for Ctrl+/ in the languages that have no line prefix. The C family, SQL and CSS share `/* */`; HTML,
     * XML and Markdown share `<!-- -->`.
     */
    fun block(scope: String?): Pair<String, String>? = when (scope) {
        "text.html.basic", "text.xml", "text.html.markdown" -> "<!--" to "-->"
        "source.css", "source.css.scss", "source.css.less", "source.json.comments", "source.sql",
        "source.kotlin", "source.java", "source.js", "source.js.jsx", "source.ts", "source.tsx",
        "source.c", "source.cpp", "source.go", "source.rust", "source.groovy", "source.php" -> "/*" to "*/"
        else -> null
    }

    // THERE IS NO canComment() HERE ANY MORE. It answered "can the chord do something in this language" by asking
    // linePrefix and then block - which is the decision EditOps.toggleComment already makes, in that order, on the way
    // to doing it. Nothing in the product called it: four assertions in CommentSyntaxTest were its only callers, so the
    // function that read like the gate on the chord was not the gate. Making the caller ask it instead would have put
    // the same decision in two places to keep in step, which is the shape this file exists to avoid.

    /**
     * WHAT TO SAY WHEN THE CHORD CANNOT DO ANYTHING, because silence is the one answer a user cannot act on.
     *
     * Ctrl+/ in a .json file, or in a file with no language at all, returned false and nothing was said: the key did
     * nothing, and the user could not tell a language without comments from a chord that never reached the editor.
     * That is the same complaint this object was written for - HTML and CSS answered false before the block fallback
     * existed - and JSON is the language left in it: it has no comment, and saying so is the honest answer.
     */
    fun noComment(scope: String?): String = when {
        scope == null -> "This file has no language, so there is no comment to add"
        scope == "source.json" -> "JSON has no comments"
        else -> "No comment syntax is known for this language"
    }

    /**
     * What the block-comment command says when the language has no block delimiters. A language that still has line
     * comments points at Ctrl+/ instead of only refusing: the user asked for a comment, and there is a working way to
     * get one.
     */
    fun noBlockComment(scope: String?): String = when {
        scope == null -> "This file has no language, so there is no block comment to add"
        scope == "source.json" -> "JSON has no comments"
        linePrefix(scope) != null -> "This language has no block comment; Ctrl+/ comments lines"
        else -> "No block comment syntax is known for this language"
    }
}
