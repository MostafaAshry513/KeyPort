package app.keyport.ide

/**
 * Which comment a language takes, kept out of [EditOps] so it can be read and tested without an editor.
 *
 * Ctrl+/ was line-comment only, so it did nothing at all in HTML, XML, CSS and Markdown: those languages have a
 * comment, it just is not a line prefix, and a user pressing the one comment chord in a .html or .css file got silence.
 * A language with no line prefix now falls back to its block delimiters, and a second press takes them out again.
 */
object CommentSyntax {
    /**
     * One language's comment: the prefix that comments one line, the delimiters that comment a block, or null in the
     * field the language does not have. A language with neither is a language that has no comment, and it says so by
     * being absent from the table rather than by being listed with two nulls.
     */
    private class Kind(val line: String?, val block: Pair<String, String>?)

    /**
     * THE TABLE IS ONE TABLE, AND THAT IS THE POINT.
     *
     * It was two `when`s - one for line prefixes, one for block delimiters - and two `when`s cannot be walked: a
     * language could sit in one and not the other, and nothing could ask the table which languages it knew. The
     * scopes the editor can open live in three other places (Syntax.extToScope, Syntax.CONFIG_BY_EXT and
     * ConfigNames.BY_NAME), so the two tables and the scopes drifted apart in silence: a grammar added without a
     * comment entry made Ctrl+/ answer "No comment syntax is known" in a language the app colours, and no test failed.
     * With one enumerable table, CommentSyntaxCoverageTest walks both directions and a new grammar cannot land without
     * either an entry or a line in its no-comment list with a reason.
     */
    private val TABLE: Map<String, Kind> = mapOf(
        "source.python" to Kind("# ", null),
        "source.shell" to Kind("# ", null),
        "source.yaml" to Kind("# ", null),
        "source.toml" to Kind("# ", null),
        "source.dockerfile" to Kind("# ", null),
        "source.ruby" to Kind("# ", null),
        "source.ignore" to Kind("# ", null),
        "source.makefile" to Kind("# ", null),
        // THE SIX GRAMMARS THAT BECAME REACHABLE: five answer the chord and diff does not, which its coverage test
        // records with the reason. A LaTeX comment is `%`, PowerShell's is `#` with a `<# #>` block, and the three
        // C-family ones take `//` and `/* */` exactly as their grammars spell them.
        "source.dart" to Kind("// ", "/*" to "*/"),
        "source.cs" to Kind("// ", "/*" to "*/"),
        "source.swift" to Kind("// ", "/*" to "*/"),
        "source.powershell" to Kind("# ", "<#" to "#>"),
        "text.tex.latex" to Kind("% ", null),
        "source.kotlin" to Kind("// ", "/*" to "*/"),
        "source.java" to Kind("// ", "/*" to "*/"),
        "source.js" to Kind("// ", "/*" to "*/"),
        "source.js.jsx" to Kind("// ", "/*" to "*/"),
        "source.ts" to Kind("// ", "/*" to "*/"),
        "source.tsx" to Kind("// ", "/*" to "*/"),
        "source.c" to Kind("// ", "/*" to "*/"),
        "source.cpp" to Kind("// ", "/*" to "*/"),
        "source.go" to Kind("// ", "/*" to "*/"),
        "source.rust" to Kind("// ", "/*" to "*/"),
        "source.groovy" to Kind("// ", "/*" to "*/"),
        "source.php" to Kind("// ", "/*" to "*/"),
        // SCSS AND LESS TAKE `//` AS WELL AS `/* */`, and plain CSS does not: a preprocessor's line comment is part of
        // the language, so the chord inserts the one the file already uses elsewhere.
        "source.css.scss" to Kind("// ", "/*" to "*/"),
        "source.css.less" to Kind("// ", "/*" to "*/"),
        // CSS HAS NO LINE COMMENT. It is in the table for its block delimiters, which is what makes Ctrl+/ work in a
        // .css file at all - the complaint this object was written for.
        "source.css" to Kind(null, "/*" to "*/"),
        "source.json.comments" to Kind("// ", "/*" to "*/"),
        "source.sql" to Kind("-- ", "/*" to "*/"),
        // LUA IS REACHABLE NOW, and its block comment came with the grammar. The line prefix was here for a year while
        // .lua mapped to nothing; `--[[ ]]` was missing, so the block-comment command did nothing in the one language
        // that uses it, and a Lua reader who selected three lines and pressed the chord got silence.
        "source.lua" to Kind("-- ", "--[[" to "]]"),
        "text.html.basic" to Kind(null, "<!--" to "-->"),
        "text.xml" to Kind(null, "<!--" to "-->"),
        "text.html.markdown" to Kind(null, "<!--" to "-->"),
    )

    /** The prefix that comments one line, or null when the language has none. */
    fun linePrefix(scope: String?): String? = if (scope == null) null else TABLE[scope]?.line

    /**
     * The delimiters that comment a block. This is the whole table for the dedicated block-comment command, and the
     * fallback for Ctrl+/ in the languages that have no line prefix. The C family, SQL and CSS share `/* */`; HTML,
     * XML and Markdown share `<!-- -->`.
     */
    fun block(scope: String?): Pair<String, String>? = if (scope == null) null else TABLE[scope]?.block

    /**
     * Every scope this table answers for, so a test can walk the table against the scopes the editor can open. The
     * answer is the table's own keys, never a second list: a second list is what the two `when`s effectively were.
     */
    fun knownScopes(): Set<String> = TABLE.keys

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
        // A DIFF HAS NO COMMENT and says so rather than falling to the default sentence: every line in a patch is a
        // change, and a `# ` inserted into it corrupts the diff instead of commenting it. This is the product's half of
        // the entry - the coverage test holds the same words, and the two are asserted equal, which is how the split
        // between "the expectation moved" and "the code moved" gets caught.
        scope == "source.diff" -> "a diff has no comment syntax; every line in it is a change"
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
