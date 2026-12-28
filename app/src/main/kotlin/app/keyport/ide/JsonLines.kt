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
    /**
     * The other direction: a JSON array of strings becomes one item per line, so an array copied out of an API response
     * or a config can be read and edited as a list.
     *
     * STRICT ON PURPOSE. The text must be an array, every element must be a STRING, and anything else - an object, a
     * number, a nested array, a trailing comma, a broken escape - answers null so the caller says so instead of writing
     * a half-converted list into the buffer. The parse is [MiniJson]'s, the same one Format JSON and the escape commands
     * use, so a valid array here is a valid array there.
     */
    fun unwrap(text: String): String? = unwrapOrWhy(text).lines

    /**
     * The same conversion, with the REASON it refused when it does: "not JSON", "not an array", "the array is empty",
     * "element 2 is a number, not a string". A refusal that only says "no" leaves the reader guessing which of the five
     * rules they broke, and on a phone they cannot diff the text against a spec.
     */
    data class Outcome(val lines: String?, val reason: String?)

    fun unwrapOrWhy(text: String): Outcome {
        val t = text.trim()
        if (t.isEmpty()) return Outcome(null, "nothing is selected")
        // THE BRACKET CHECK COMES FIRST ONLY TO NAME THE COMMON MISTAKES; a text that starts with `[` but does not
        // close goes to the parser, so a truncated array is reported as invalid JSON rather than as "not an array".
        if (t.startsWith("{")) return Outcome(null, "that is an object, not an array")
        if (!t.startsWith("[")) return Outcome(null, "that is not a JSON array")
        val parsed = runCatching { MiniJson.parse(t) }.getOrNull()
            ?: return Outcome(null, "that is not valid JSON")
        val list = parsed as? List<*> ?: return Outcome(null, "that is not a JSON array")
        if (list.isEmpty()) return Outcome(null, "the array is empty")
        for ((i, item) in list.withIndex()) {
            if (item !is String) return Outcome(null, "element " + (i + 1) + " is not a string")
        }
        return Outcome(list.joinToString("\n") { it as String }, null)
    }

    fun array(text: String): String? {
        val items = text.split('\n').map { it.trimEnd('\r').trim() }.filter { it.isNotEmpty() }
        if (items.isEmpty()) return null
        return items.joinToString(", ", "[", "]") { "\"" + JsonText.escape(it) + "\"" }
    }
}
