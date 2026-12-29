package app.keyport.ide

/**
 * Where Lua's blocks begin and end, as a pure function over the text.
 *
 * WHY THIS EXISTS. Lua's blocks are keyword-delimited and they nest: a function opens with `function` and closes with
 * `end`, and an `if`, `for`, `while` or `do` inside it opens a block that closes with its own `end` first. A line-based
 * rule cannot tell those apart, and the two ways to be wrong are not equal - a function cut short at an inner `if`'s
 * `end` offers FEWER words than are in scope, which is the direction the scoped word list exists to avoid. So the
 * scoping waited for this rather than guessing.
 *
 * WHAT IT IS NOT. It is not a parser. It counts keywords per line, after removing `--` comments, and it does not model
 * long strings (`[[ ... ]]`), so a `function` inside one would open a block that is not there. That errs towards a
 * longer list rather than a shorter one, which is the safe direction, and it is named here rather than hidden.
 */
object LuaBlocks {

    /** A block: what opened it, the line it opened on, and the line it closed on (-1 while it never closes). */
    data class Block(val kind: String, val open: Int, val close: Int)

    private val OPENERS = setOf("function", "if", "for", "while", "do", "repeat")
    private val CLOSERS = setOf("end", "until")

    /** Every block in [text], in the order they opened, each with the line it closed on. */
    fun blocks(text: String): List<Block> {
        val out = ArrayList<Block>()
        val stack = ArrayList<Int>()
        for ((i, raw) in text.split('\n').withIndex()) {
            var sawLoop = false
            for (tok in keywords(stripComment(raw))) {
                if (tok in OPENERS) {
                    // `for x do` AND `while x do` ARE ONE BLOCK, not two: the `do` on the same line as a loop belongs
                    // to the loop, and counting it again would leave every loop's body one `end` short of closing.
                    if (tok == "do" && sawLoop) continue
                    out.add(Block(tok, i, -1))
                    stack.add(out.size - 1)
                    if (tok == "for" || tok == "while") sawLoop = true
                } else if (tok in CLOSERS) {
                    val idx = stack.removeLastOrNull() ?: continue
                    out[idx] = out[idx].copy(close = i)
                }
            }
        }
        return out
    }

    /** The function whose body contains [line], or null when the caret is outside every function. */
    fun enclosingFunction(text: String, line: Int): Block? =
        blocks(text).lastOrNull { it.kind == "function" && line > it.open && (it.close < 0 || line <= it.close) }

    /** The lines no block encloses: a Lua module's own top level, where its constants and its `require`s sit. */
    fun topLevelLines(text: String): Set<Int> {
        val count = text.split('\n').size
        val covered = HashSet<Int>()
        for (b in blocks(text)) {
            val last = if (b.close < 0) count - 1 else b.close
            for (i in b.open..last) covered.add(i)
        }
        return (0 until count).filter { it !in covered }.toSet()
    }

    /** The words of [line], with a `--` comment removed. A quote state keeps `--` inside a string from truncating it. */
    private fun stripComment(line: String): String {
        var quote = ' '
        var i = 0
        while (i < line.length) {
            val c = line[i]
            if (quote != ' ') {
                if (c == '\\') i++ else if (c == quote) quote = ' '
            } else if (c == '"' || c == '\'') {
                quote = c
            } else if (c == '-' && i + 1 < line.length && line[i + 1] == '-') {
                return line.substring(0, i)
            }
            i++
        }
        return line
    }

    private fun keywords(code: String): List<String> {
        val out = ArrayList<String>()
        var i = 0
        while (i < code.length) {
            val c = code[i]
            if (c.isLetter() || c == '_') {
                var j = i + 1
                while (j < code.length && (code[j].isLetterOrDigit() || code[j] == '_')) j++
                out.add(code.substring(i, j))
                i = j
            } else {
                i++
            }
        }
        return out
    }
}
