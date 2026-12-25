package app.keyport.ide

/**
 * WHERE THE CARET GOES AFTER ENTER IN A PYTHON BLOCK.
 *
 * On a phone the indent is the expensive part of writing a function: `def f():` costs a tap for the colon, one for
 * Enter, and then the body's four spaces, typed one at a time or with a Tab on a keyboard whose space bar is its only
 * wide key. Sora's newline copies the indentation of the line above and stops there, so a body began in its header's
 * column and the user supplied the unit by hand.
 *
 * THIS IS NOT "INDENT AFTER A COLON". A colon ends a line that opens a block only when the line is not inside brackets:
 * `d = {"a":` and `t = (1,` continue an expression, and one more level there is the wrong column, not a helpful one. The
 * bracket depth and the trailing comment are both counted outside strings, because those are the two places a colon is
 * text rather than syntax.
 *
 * The decision is a pure function so a JVM test can read it; KpEditor only finds the line and performs it.
 */
object PythonIndent {
    /**
     * What Enter should insert at the end of [line], or null when the line opens no block.
     *
     * The indent is the line's own, so a body nested three levels deep starts one unit past its header rather than at a
     * column counted from the file's start; [unit] is the indent the settings name, which is why a tab-indented file
     * gets a tab.
     */
    fun afterEnter(line: String, unit: String = "    "): String? {
        val code = codePart(line).trimEnd()
        if (!code.endsWith(':')) return null
        if (depth(code) != 0) return null
        val indent = line.takeWhile { it == ' ' || it == '\t' }
        return "\n" + indent + unit
    }

    /** [line] without its trailing comment: a '#' outside a string starts one, and nothing after it is code. */
    private fun codePart(line: String): String {
        var quote = NO_QUOTE
        var i = 0
        while (i < line.length) {
            val c = line[i]
            when {
                quote != NO_QUOTE -> if (c == '\\') i++ else if (c == quote) quote = NO_QUOTE
                c == '#' -> return line.substring(0, i)
                c == '\'' || c == '"' -> quote = c
            }
            i++
        }
        return line
    }

    /** Open brackets minus closed ones, counted outside strings. Non-zero means the line is inside an expression. */
    private fun depth(code: String): Int {
        var quote = NO_QUOTE
        var d = 0
        var i = 0
        while (i < code.length) {
            val c = code[i]
            when {
                quote != NO_QUOTE -> if (c == '\\') i++ else if (c == quote) quote = NO_QUOTE
                c == '\'' || c == '"' -> quote = c
                c == '(' || c == '[' || c == '{' -> d++
                c == ')' || c == ']' || c == '}' -> d--
            }
            i++
        }
        return d
    }

    private const val NO_QUOTE = '\u0000'
}
