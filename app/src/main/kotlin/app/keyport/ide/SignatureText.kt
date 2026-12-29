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

    /**
     * The parameter list split on its own commas: a comma inside (), [], {} or <> belongs to the parameter, not the list,
     * and so does a comma inside a STRING.
     *
     * A DEFAULT VALUE IS THE COMMON CASE, NOT A CORNER: `greet(name, punct=",", sep=" ")` is what jedi prints for a
     * function whose defaults are punctuation, and splitting on the comma inside ",", gave four parameters - `name`,
     * ` punct="`, `"`, ` sep=" "` - so after one comma typed the bar marked `punct="` instead of `punct=","`. The same
     * line reads a bracket inside a string as a bracket: `f(a="(", b=1)` left the depth at one, so the real comma
     * between the parameters was swallowed and `b=1` was never its own parameter.
     *
     * An unterminated quote swallows the rest, which is the safe direction: a label cut off mid-string marks the
     * parameter it is in rather than inventing parameters after it.
     */
    /**
     * THE BAR IS ONE LINE ON A PHONE, AND THE SIGNATURE HAS NO LIMIT.
     *
     * The popup's own description of a function is capped at SIG_MAX in completer.py, and the bar was not capped at all:
     * a call into a generated function with twelve parameters wrote the whole signature across the screen and pushed the
     * active-parameter marker - the only thing the bar exists to say - off the right edge.
     *
     * THE ORDER MATTERS AND IS THE WHOLE FIX. [withActive] parses the parameter list out of the FULL label, so the cap
     * has to be applied to what is DISPLAYED, after the parameter was picked - truncating the label first would cut the
     * list the marker is parsed from and leave a bar with no marker at all, which is worse than a long one.
     */
    fun bar(label: String, commas: Int, max: Int = BAR_MAX): String =
        cap(withActive(label, commas), max, label.length)

    /** The bar's width budget, in characters. A phone's status line holds about forty at the default font. */
    const val BAR_MAX = 120

    /**
     * [text] shortened to [max] characters, keeping the marker that starts at [markerAt] when there is one.
     *
     * Public so the language-server path, which builds its own string, is capped by the same rule rather than by a
     * second one: a limit honoured on one of two paths is the defect this file was just fixed for.
     */
    fun cap(text: String, max: Int = BAR_MAX, markerAt: Int = -1): String {
        if (max <= 0 || text.length <= max) return text
        val marker = if (markerAt in 0 until text.length) text.substring(markerAt) else ""
        // THE MARKER IS KEPT AND THE LABEL GIVES WAY: "   > punct=','" tells the reader where they are even when the
        // signature it belongs to is longer than the screen.
        if (marker.isNotEmpty() && marker.length + 2 < max) {
            val room = max - marker.length - 1
            return text.take(room).trimEnd() + "\u2026" + marker
        }
        return text.take(max - 1) + "\u2026"
    }

    /**
     * WHICH SIGNATURE THE SERVER'S INDEX POINTS AT, CHECKED AGAINST THE LIST THE SERVER SENT WITH IT.
     *
     * The bar rendered `signatures.getOrNull(activeSignature)` with no upper bound, so an index at or past the end of
     * the list - which is only ever the server's mistake, since it sends both numbers in the same message - returned
     * null and the bar went EMPTY while a signature existed. The reader sees the same thing as "not inside a call",
     * which is a different fact and one they cannot tell apart from a server that answered nothing.
     *
     * Measured on pylsp 1.15.0 / jedi 0.19.2: every callable answers exactly one signature and activeSignature is 0,
     * and asking for the second one through context.activeSignatureHelp still answers 0 - so on this server the index
     * is always 0 and this can only bite a server that does answer more than one. That is why the rule falls back to
     * the FIRST signature rather than clamping to the last: an index that does not exist says nothing about which
     * signature the reader meant, and the first one is what the bar showed before any index was trusted.
     */
    fun pick(count: Int, active: Int): Int = if (active in 0 until count) active else 0

    fun splitTopLevel(inside: String): List<String> {
        val out = ArrayList<String>()
        var depth = 0
        var quote = 0.toChar()
        val sb = StringBuilder()
        var i = 0
        while (i < inside.length) {
            val c = inside[i]
            if (quote != 0.toChar()) {
                sb.append(c)
                // A BACKSLASH ESCAPES THE NEXT CHARACTER, so "a\",b" is one parameter and not two
                if (c == '\\' && i + 1 < inside.length) { sb.append(inside[i + 1]); i += 2; continue }
                if (c == quote) quote = 0.toChar()
                i++
                continue
            }
            when (c) {
                '"', '\'' -> { quote = c; sb.append(c) }
                '(', '[', '{', '<' -> { depth++; sb.append(c) }
                ')', ']', '}', '>' -> { depth--; sb.append(c) }
                ',' -> if (depth <= 0) { out.add(sb.toString()); sb.setLength(0) } else sb.append(c)
                else -> sb.append(c)
            }
            i++
        }
        out.add(sb.toString())
        return out
    }
}
