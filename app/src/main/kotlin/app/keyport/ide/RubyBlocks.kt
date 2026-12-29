package app.keyport.ide

/**
 * Where Ruby's blocks begin and end, as a pure function over the text.
 *
 * WHY THIS EXISTS. Ruby's blocks are keyword-delimited and they nest, and the two ways a walk can be wrong are not
 * equal: a method cut short at an inner `if`'s `end` offers fewer words than are in scope, which is the direction the
 * scoped word list exists to avoid. Measured before this file existed, a .rb file offered the whole buffer - the local
 * of one method inside another - because Ruby had no scope rule at all.
 *
 * THE SHAPES THAT MAKE IT HARDER THAN LUA, each handled below rather than discovered later:
 *  - `if`, `unless`, `while` and `until` are also MODIFIERS (`x = 1 if y`), and a modifier does not open a block. The
 *    test is where the keyword sits on its line: first token, or after `=`, `(`, `;`, `&&`, `||`, `then` or `do`.
 *  - `do` after `while`, `until` or `for` on the same line belongs to the loop, so it does not open a second block.
 *  - `rescue`, `ensure`, `elsif`, `when`, `then` and `else` continue a block; they neither open nor close one.
 *  - `{ ... }` is a block too, and it nests with `end` blocks, so both are counted in one stack.
 *
 * WHAT IT IS NOT. It is not a parser. It strips `#` comments and quoted strings, and it does not model heredocs
 * (`<<~EOS`), so an `end` inside a heredoc would close a block early. That is the dangerous direction and it is named
 * here rather than hidden; the samples in RubyBlocksTest cover every shape above, and a heredoc is the next one.
 */
object RubyBlocks {

    /** A block: what opened it, the line it opened on, and the line it closed on (-1 while it never closes). */
    data class Block(val kind: String, val open: Int, val close: Int)

    private val ALWAYS_OPEN = setOf("def", "class", "module", "case", "begin", "for")
    private val CONDITIONAL_OPEN = setOf("if", "unless", "while", "until")
    private val AFTER = setOf("=", "(", ";", "&&", "||", "then", "do", ",")
    private val LOOP_HEADS = setOf("while", "until", "for")

    fun blocks(text: String): List<Block> {
        val out = ArrayList<Block>()
        val stack = ArrayList<Int>()
        // A HEREDOC'S BODY IS NOT CODE, and an `end` inside one used to close the method it sits in. Measured: a heredoc
        // in an earlier method leaked that method's local into the next one, and a heredoc in the caret's own method cut
        // the method short, so a local declared above it was DROPPED - the dangerous direction. The body is skipped
        // here, from the line after the opener to the line holding the terminator.
        var heredoc: String? = null
        for ((i, raw) in text.split('\n').withIndex()) {
            if (heredoc != null) {
                if (raw.trim() == heredoc) heredoc = null
                continue
            }
            val code = strip(raw)
            heredoc = heredocStart(code)
            val toks = tokens(code)
            var first = true
            var loopLine = false
            var prev = ""
            for (t in toks) {
                if (first) loopLine = t in LOOP_HEADS
                when {
                    t == "{" -> { out.add(Block("brace", i, -1)); stack.add(out.size - 1) }
                    t == "}" -> stack.removeLastOrNull()?.let { out[it] = out[it].copy(close = i) }
                    t == "end" -> stack.removeLastOrNull()?.let { out[it] = out[it].copy(close = i) }
                    t == "do" -> if (!loopLine) { out.add(Block("do", i, -1)); stack.add(out.size - 1) }
                    t in ALWAYS_OPEN -> { out.add(Block(t, i, -1)); stack.add(out.size - 1) }
                    t in CONDITIONAL_OPEN -> if (first || prev in AFTER) { out.add(Block(t, i, -1)); stack.add(out.size - 1) }
                }
                first = false
                prev = t
            }
        }
        return out
    }

    /** The `def` whose body contains [line], or null when the caret is outside every method. */
    fun enclosingDef(text: String, line: Int): Block? =
        blocks(text).lastOrNull { it.kind == "def" && line > it.open && (it.close < 0 || line <= it.close) }

    /** The lines no `def` encloses: a class body's constants and its `attr_*`, and the file's top level. */
    fun outsideEveryDef(text: String): Set<Int> {
        val count = text.split('\n').size
        val inside = HashSet<Int>()
        for (b in blocks(text)) {
            if (b.kind != "def") continue
            val last = if (b.close < 0) count - 1 else b.close
            for (i in b.open..last) inside.add(i)
        }
        return (0 until count).filter { it !in inside }.toSet()
    }

    /**
     * The terminator of a heredoc opened on this line, or null.
     *
     * `<<~EOS`, `<<-EOS`, `<<EOS` and their quoted forms open one; `a << b` is a left shift and does not, which is why
     * the identifier has to follow the `<<` with no space between them.
     */
    internal fun heredocStart(code: String): String? {
        var i = 0
        while (i + 1 < code.length) {
            if (code[i] == '<' && code[i + 1] == '<') {
                var j = i + 2
                if (j < code.length && (code[j] == '~' || code[j] == '-')) j++
                val quote = if (j < code.length && (code[j] == '"' || code[j] == '\'')) code[j++] else ' '
                val start = j
                while (j < code.length && (code[j].isLetterOrDigit() || code[j] == '_')) j++
                if (j > start) {
                    val id = code.substring(start, j)
                    if (quote != ' ') { if (j < code.length && code[j] == quote) return id else return null }
                    return id
                }
                return null
            }
            i++
        }
        return null
    }

    /** [line] with a `#` comment removed. A quote state keeps a `#` inside a string from truncating the line. */
    private fun strip(line: String): String {
        var quote = ' '
        var i = 0
        while (i < line.length) {
            val c = line[i]
            if (quote != ' ') {
                if (c == '\\') i++ else if (c == quote) quote = ' '
            } else if (c == '"' || c == '\'') {
                quote = c
            } else if (c == '#') {
                return line.substring(0, i)
            }
            i++
        }
        return line
    }

    /** Words, plus `{` and `}` as their own tokens, with strings blanked so a brace inside one is not a block. */
    private fun tokens(code: String): List<String> {
        val out = ArrayList<String>()
        val sb = StringBuilder()
        fun flush() { if (sb.isNotEmpty()) { out.add(sb.toString()); sb.setLength(0) } }
        var i = 0
        var quote = ' '
        while (i < code.length) {
            val c = code[i]
            if (quote != ' ') {
                if (c == '\\') { i += 2; continue }
                if (c == quote) quote = ' '
                i++
                continue
            }
            when {
                c == '"' || c == '\'' -> { flush(); quote = c; i++ }
                c == '{' || c == '}' -> { flush(); out.add(c.toString()); i++ }
                c.isLetterOrDigit() || c == '_' -> { sb.append(c); i++ }
                c == '?' || c == '!' -> { if (sb.isNotEmpty()) { sb.append(c) }; i++ }
                // WHITESPACE IS NOT A TOKEN. It was one for a few minutes, and it made every line's first token a
                // space, so `if` never looked like the first token on its line and an `if` block never opened - the
                // caret's own local was then dropped, which is the dangerous direction, and sample 2 of the walk found
                // it rather than a reader.
                c.isWhitespace() -> { flush(); i++ }
                else -> { flush(); if (c == '&' || c == '|') { if (i + 1 < code.length && code[i + 1] == c) { out.add("$c$c"); i += 2; continue } }; out.add(c.toString()); i++ }
            }
        }
        flush()
        return out
    }
}
