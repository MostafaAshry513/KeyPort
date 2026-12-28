package app.keyport.ide

/**
 * Put quotes around the selection, or take them off again.
 *
 * THE PHONE PROBLEM. A quote mark is two taps on most keyboards (the symbol layer, then the key), and it is the one
 * character that has to be typed at BOTH ends of the text - so wrapping a word costs four taps and two caret moves,
 * and unwrapping costs the same again. The palette already has a toggle for Markdown's emphasis markers; this is the
 * same move for the four quote characters a reader actually uses, and it is not Markdown-only: a shell command, a
 * JSON string and a Python literal all want the same two characters.
 *
 * THE TOGGLE IS THE POINT. A selection that already starts with the style's opening mark and ends with its closing
 * mark is UNWRAPPED rather than wrapped again, so a second run takes the quotes off - the state a reader is in when
 * they copied a quoted string and want the value inside it. The two marks are per style, because `«»` and `“”` are
 * not the same character at each end; a style whose marks differ still toggles off correctly.
 *
 * NOTHING IS WRAPPED WHEN THERE IS NOTHING TO WRAP: an empty or blank selection answers null, so the caller refuses
 * out loud instead of inserting a pair of quotes around nothing.
 */
object QuoteWrap {
    /** The four quote styles, each with the two marks it puts at the ends. */
    enum class Style(val open: String, val close: String, val label: String) {
        DOUBLE("\"", "\"", "double quotes"),
        SINGLE("'", "'", "single quotes"),
        BACKTICK("`", "`", "backticks"),
        GUILLEMET("\u00AB", "\u00BB", "guillemets"),
        ;

        /** The marks this style would remove, in the order they sit in the text. */
        val marks: String get() = open + close
    }

    /** True when [text] already carries [style]'s marks, so a run would take them off rather than add them. */
    fun isWrapped(text: String, style: Style): Boolean {
        if (text.length < style.open.length + style.close.length) return false
        return text.startsWith(style.open) && text.endsWith(style.close)
    }

    /**
     * The text to put in place of [text]: wrapped when it is not, unwrapped when it already is, null when there is
     * nothing to quote (empty or whitespace only).
     */
    fun toggle(text: String, style: Style): String? {
        if (text.isBlank()) return null
        if (isWrapped(text, style)) return text.substring(style.open.length, text.length - style.close.length)
        return style.open + text + style.close
    }
}
