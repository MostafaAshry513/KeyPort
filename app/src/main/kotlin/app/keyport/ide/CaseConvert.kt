package app.keyport.ide

/**
 * An identifier re-cased: `my widget name`, `myWidgetName`, `my-widget-name`, `MyWidgetName` and `MY_WIDGET_NAME` all
 * carry the same words, and turning one into another is typing, not thinking.
 *
 * WHY THE WORDS ARE FOUND FIRST. Upper/Lower/Toggle Case keep the separators they were given (`Hello World` -> `HELLO
 * WORLD`), which is right for prose and wrong for an identifier: `my widget name` is not a `snake_case` name until the
 * spaces BECOME underscores, and `MyWidgetName` only becomes `my_widget_name` if the humps are read as word ends. So
 * every style here is built from the same [words] split and then joined by that style's own rule, which is why
 * `userID` -> `user_id` and `v1.9` -> `v1_9`.
 *
 * WHICH CHARACTERS SEPARATE. Anything that is not a letter or a digit is a separator — space, tab, `_`, `-`, `.`, `/`,
 * `(`, `"`, `:`. That is what makes a pasted path or a quoted key convert in one step. A separator is not carried into
 * the result: the style's own separator replaces all of them.
 *
 * WHICH HUMP BOUNDARIES COUNT. A capital after a lower-case letter or a digit starts a word (`myWidget`, `user2Name`),
 * and the LAST capital of a run of capitals starts one when a lower-case letter follows it, so an acronym stays whole
 * (`HTTPServer` -> `HTTP`, `Server`; `userID` -> `user`, `ID`). Digits stay in the word they follow (`v1`), so
 * `snake_case` of `v1.9` is `v1_9` and not `v_1_9`.
 *
 * WHAT IT KEEPS. One input line is one output line: a selection of three identifiers converts to three lines, and a
 * blank line or a line with no letters or digits in it is left exactly as it was. A trailing `\r` (a CRLF file) stays at
 * the end of its line, so converting a selection never rewrites the file's line endings.
 *
 * WHAT IT REFUSES. Input whose conversion would be identical answers null, so the caller says "already camelCase"
 * instead of writing the same bytes back; text with no letters or digits at all also answers null, and the caller has
 * [hasWords] to tell those two refusals apart.
 */
object CaseConvert {

    /** The five shapes the palette offers. [label] is what the reader sees in the row and in the status line. */
    enum class Style(val label: String) {
        CAMEL("camelCase"),
        PASCAL("PascalCase"),
        SNAKE("snake_case"),
        KEBAB("kebab-case"),
        CONSTANT("CONSTANT_CASE"),
    }

    /** True when [text] has at least one letter or digit, i.e. something a style could re-case. */
    fun hasWords(text: String): Boolean = text.any { it.isLetterOrDigit() }

    /**
     * The words of one line, in the order they appear. Every non-alphanumeric character ends the current word, and so
     * does a hump boundary inside a run of letters (see the class comment). Empty when the line has no letters/digits.
     */
    fun words(line: String): List<String> {
        val out = ArrayList<String>()
        val current = StringBuilder()
        fun flush() {
            if (current.isNotEmpty()) {
                out.add(current.toString())
                current.setLength(0)
            }
        }
        for (i in line.indices) {
            val c = line[i]
            if (!c.isLetterOrDigit()) {
                flush()
                continue
            }
            if (current.isNotEmpty() && c.isUpperCase()) {
                val prev = line[i - 1]
                val next = if (i + 1 < line.length) line[i + 1] else ' '
                val afterLowerOrDigit = prev.isLowerCase() || prev.isDigit()
                val afterAcronym = prev.isUpperCase() && next.isLowerCase()
                if (afterLowerOrDigit || afterAcronym) flush()
            }
            current.append(c)
        }
        flush()
        return out
    }

    /** One word in the shape a style's later words take: everything but the first character lowered, the first raised. */
    private fun title(word: String): String {
        val lower = word.lowercase()
        return lower.replaceFirstChar { it.uppercaseChar() }
    }

    /** [words] joined by [style]'s own rule. An empty list answers the empty string; callers never pass one. */
    fun shape(words: List<String>, style: Style): String = when (style) {
        Style.CAMEL -> words.first().lowercase() + words.drop(1).joinToString("") { title(it) }
        Style.PASCAL -> words.joinToString("") { title(it) }
        Style.SNAKE -> words.joinToString("_") { it.lowercase() }
        Style.KEBAB -> words.joinToString("-") { it.lowercase() }
        Style.CONSTANT -> words.joinToString("_") { it.uppercase() }
    }

    /**
     * [text] in [style], line by line, or null when that would be the same text (or when there is nothing to convert).
     */
    fun convert(text: String, style: Style): String? {
        if (text.isEmpty()) return null
        val out = text.split('\n').joinToString("\n") { line -> convertLine(line, style) }
        return if (out == text) null else out
    }

    private fun convertLine(line: String, style: Style): String {
        val carriage = line.endsWith("\r")
        val body = if (carriage) line.dropLast(1) else line
        val words = words(body)
        val shaped = if (words.isEmpty()) body else shape(words, style)
        return if (carriage) shaped + "\r" else shaped
    }
}
