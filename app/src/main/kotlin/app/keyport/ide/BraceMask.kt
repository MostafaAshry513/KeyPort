package app.keyport.ide

/**
 * The same text with strings and comments blanked out, so a brace inside one is not counted as a brace.
 *
 * WHY. The brace walk counts `{` and `}` characters, and a Java file with `"{"` in a string literal or `// }` in a
 * comment has braces that are not blocks. Measured on a small Java class with one string containing `{` and one comment
 * containing `}`: inside the second method the popup went from 14 words to 2 - the caret's own local and the class's
 * field were both missing - and inside the first method the other method's local was offered. That is both directions
 * at once, and the missing-words direction is the dangerous one.
 *
 * HOW. The result is the same LENGTH as the input, with the masked characters replaced by spaces rather than removed,
 * so every offset the brace walk computes still points at the same place in the original text.
 *
 * WHAT IT DOES NOT DO. It does not model nested comments (Kotlin's `/* /* */ */`) or raw strings with interpolated
 * braces; a masked run that ends early errs towards counting a brace, which is the pre-existing behaviour rather than
 * a new one.
 */
object BraceMask {

    /** [text] with `//`, `/* */`, `"..."`, `'...'` and `"""..."""` replaced by spaces, same length. */
    fun mask(text: String): String {
        val out = StringBuilder(text.length)
        var i = 0
        while (i < text.length) {
            val c = text[i]
            when {
                c == '/' && i + 1 < text.length && text[i + 1] == '/' -> {
                    while (i < text.length && text[i] != '\n') { out.append(' '); i++ }
                }
                c == '/' && i + 1 < text.length && text[i + 1] == '*' -> {
                    out.append("  "); i += 2
                    while (i < text.length) {
                        if (text[i] == '*' && i + 1 < text.length && text[i + 1] == '/') { out.append("  "); i += 2; break }
                        out.append(if (text[i] == '\n') '\n' else ' '); i++
                    }
                }
                c == '"' && i + 2 < text.length && text[i + 1] == '"' && text[i + 2] == '"' -> {
                    out.append("   "); i += 3
                    while (i < text.length) {
                        if (text[i] == '"' && i + 2 < text.length && text[i + 1] == '"' && text[i + 2] == '"') {
                            out.append("   "); i += 3; break
                        }
                        out.append(if (text[i] == '\n') '\n' else ' '); i++
                    }
                }
                c == '"' || c == '\'' -> {
                    val q = c
                    out.append(' '); i++
                    while (i < text.length) {
                        val d = text[i]
                        if (d == '\\' && i + 1 < text.length) { out.append("  "); i += 2; continue }
                        if (d == q) { out.append(' '); i++; break }
                        out.append(if (d == '\n') '\n' else ' '); i++
                    }
                }
                else -> { out.append(c); i++ }
            }
        }
        return out.toString()
    }
}
