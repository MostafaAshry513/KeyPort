package app.keyport.ide

/**
 * The selected lines as a JSON array of strings: `a`, `b` becomes `["a", "b"]`.
 *
 * Turning a list into an array literal is a small thing a developer does constantly - a fixture, a test table, a
 * config value - and on a phone it is a quote, a comma and a newline per line. The escaping is [JsonText]'s, so a line
 * with a quote, a backslash or a tab in it comes out as valid JSON rather than as a broken literal.
 *
 * BLANK LINES ARE DROPPED: they are spacing in the list, not empty strings, and a reader who wants an empty string can
 * type one. A selection with nothing but blanks answers null, so the caller says so instead of writing `[]` over it.
 * The array is written on ONE line because that is what a value in a config or a test usually wants; the caller can
 * Format JSON it afterwards if it wants it spread out.
 */
object JsonLines {
    fun array(text: String): String? {
        val items = text.split('\n').map { it.trimEnd('\r').trim() }.filter { it.isNotEmpty() }
        if (items.isEmpty()) return null
        return items.joinToString(", ", "[", "]") { "\"" + JsonText.escape(it) + "\"" }
    }
}
