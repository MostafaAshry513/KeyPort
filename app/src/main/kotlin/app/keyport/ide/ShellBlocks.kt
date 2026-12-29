package app.keyport.ide

/**
 * Where a shell script's functions begin and end, as a pure function over the text.
 *
 * WHY THIS EXISTS. The shell rule in [ScopedWords] looked backwards for a line ending in `{` and forwards for a lone
 * `}`, which is right for the flat scripts it was written on and wrong for every script with a nested brace group: a
 * subshell, a brace group or a `case` arm's block closes with its own `}` at the same indentation, so the function was
 * treated as ending there and everything after it was counted as the script's top level. Measured on a five-function
 * script with one brace group, the words `target` and `after_group` - locals of `deploy()` that appear after its group -
 * were offered inside `other()`. That is the unsafe direction: words that are not in scope at the caret.
 *
 * WHAT IT DOES. A function opens on a line matching `name() {` and closes on the `}` that takes the brace depth back to
 * the depth the function opened at, so a nested group inside it cannot close it. The walk counts braces per line after
 * removing `#` comments and `'...'`/`"..."` strings, which is what keeps a `}` in a message from closing a function.
 *
 * WHAT IT IS NOT. It does not parse here-documents, so a `}` on a line inside one would be counted as a brace. That errs
 * towards closing a function late, which offers MORE words rather than fewer - and this file's job is to stop offering
 * words that are not in scope, so the error is named rather than hidden.
 */
object ShellBlocks {

    /** A function: the line it opened on and the line it closed on (-1 while it never closes). */
    data class Block(val open: Int, val close: Int)

    private val OPENS = Regex("^\\s*(?:function\\s+)?[A-Za-z_][A-Za-z0-9_]*\\s*\\(\\)\\s*\\{?\\s*$")

    /** Every function in [text], in the order they opened. */
    fun functions(text: String): List<Block> {
        val out = ArrayList<Block>()
        var depth = 0
        val pending = ArrayList<Int>()          // indices into out of the functions still open
        val openDepth = ArrayList<Int>()
        for ((i, raw) in text.split('\n').withIndex()) {
            val line = stripCommentAndStrings(raw)
            val opensHere = OPENS.matches(raw.trimEnd('\r')) && !raw.trimStart().startsWith("#")
            if (opensHere) {
                out.add(Block(i, -1))
                pending.add(out.size - 1)
                openDepth.add(depth)
            }
            for (c in line) {
                if (c == '{') depth++
                else if (c == '}') {
                    depth--
                    if (pending.isNotEmpty() && depth <= openDepth[openDepth.size - 1]) {
                        val idx = pending.removeAt(pending.size - 1)
                        openDepth.removeAt(openDepth.size - 1)
                        out[idx] = out[idx].copy(close = i)
                    }
                }
            }
        }
        return out
    }

    /** The function whose body contains [line], or null when the caret is outside every function. */
    fun enclosingFunction(text: String, line: Int): Block? =
        functions(text).lastOrNull { line >= it.open && (it.close < 0 || line <= it.close) }

    /** The lines no function encloses: the script's own top level. */
    fun topLevelLines(text: String): Set<Int> {
        val count = text.split('\n').size
        val covered = HashSet<Int>()
        for (b in functions(text)) {
            val last = if (b.close < 0) count - 1 else b.close
            for (i in b.open..last) covered.add(i)
        }
        return (0 until count).filter { it !in covered }.toSet()
    }

    /** [line] with a `#` comment and any quoted run removed, so a brace in a string is not a brace. */
    private fun stripCommentAndStrings(line: String): String {
        val sb = StringBuilder()
        var quote = ' '
        var i = 0
        while (i < line.length) {
            val c = line[i]
            if (quote != ' ') {
                if (c == '\\') i++ else if (c == quote) quote = ' '
            } else if (c == '"' || c == '\'') {
                quote = c
            } else if (c == '#') {
                break
            } else {
                sb.append(c)
            }
            i++
        }
        return sb.toString()
    }
}
