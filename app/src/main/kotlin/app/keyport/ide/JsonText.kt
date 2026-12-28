package app.keyport.ide

/**
 * Escaping and unescaping the CONTENT of a JSON string (no surrounding quotes) for the selection/word commands.
 *
 * Escape reuses [MiniJson.quote]'s escaping (backslash, quote, newline, tab, carriage return and other control
 * characters as \u00XX), with the outer quotes removed; non-ASCII text stays as itself. Unescape wraps the text in
 * quotes and parses it through MiniJson, so \" \\ \/ \b \f \n \r \t and \uXXXX (surrogate pairs included) are decoded
 * and any invalid or truncated escape, raw quote or missing closing escape returns null rather than guessing.
 */
object JsonText {
    fun escape(text: String): String {
        val q = MiniJson.quote(text)
        return q.substring(1, q.length - 1)
    }

    fun unescape(text: String): String? = try {
        MiniJson.parse("\"" + text + "\"") as? String
    } catch (e: Exception) {
        null
    }
}
