package app.keyport.ide

/**
 * WHAT THE SIGNATURE BAR SHOWS, decided away from the editor so it can be tested without one.
 *
 * The bar's job is to say which parameter the caret is in, and the only thing it has to go on is the signature text and
 * the commas already typed before the caret - the language server path learns the same fact from the server's own
 * activeParameter, the in-process jedi path has to count. Counting is where this can be wrong in a way nobody notices:
 * a signature whose parameter list contains a comma inside a generic or a default value would mark the wrong parameter,
 * and a signature with no parentheses would print the raw text as if it were a parameter.
 */
object SignatureText {
    /**
     * [label] with the parameter at [commas] marked: "join(a, b, c)" with two commas typed gives
     * "join(a, b, c)   > c". Returns the label unchanged when it has no parameter list, or when [commas] points past the
     * last parameter (the caller typed a comma inside a default value or a nested call).
     */
    fun withActive(label: String, commas: Int): String {
        val open = label.indexOf('(')
        val close = label.lastIndexOf(')')
        if (open < 0 || close <= open) return label
        val inside = label.substring(open + 1, close)
        if (inside.isBlank()) return label
        val params = splitTopLevel(inside)
        val p = params.getOrNull(commas.coerceAtLeast(0)) ?: return label
        return label + "   > " + p.trim()
    }

    /** The parameter list split on its own commas: a comma inside (), [] or {} belongs to the parameter, not the list. */
    fun splitTopLevel(inside: String): List<String> {
        val out = ArrayList<String>()
        var depth = 0
        val sb = StringBuilder()
        for (c in inside) {
            when (c) {
                '(', '[', '{', '<' -> { depth++; sb.append(c) }
                ')', ']', '}', '>' -> { depth--; sb.append(c) }
                ',' -> if (depth <= 0) { out.add(sb.toString()); sb.setLength(0) } else sb.append(c)
                else -> sb.append(c)
            }
        }
        out.add(sb.toString())
        return out
    }
}
