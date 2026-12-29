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
        var loopAwaitingDo = false
        for ((i, raw) in text.split('\n').withIndex()) {
            if (heredoc != null) {
                if (raw.trim() == heredoc) heredoc = null
                continue
            }
            // THE LITERAL IS BLANKED BEFORE THE COMMENT IS STRIPPED, because a `#` inside a percent literal is text:
            // `%Q{#{x}}` lost everything from the `#` on, the literal never closed, and its `{` opened a block that
            // swallowed the method's `end`. Measured as sample 3, and it was my own ordering that caused it.
            val code = strip(blankPercentLiterals(raw))
            heredoc = heredocStart(code)
            val toks = tokens(code)
            var first = true
            var loopLine = false
            var prev = ""
            var sawDo = false
            for (t in toks) {
                if (first) loopLine = t in LOOP_HEADS
                // `while cond` followed by `do` ON THE NEXT LINE is one loop, not two blocks: the `do` on a line of its
                // own belongs to the loop head above it. Without this the loop opened twice and its single `end` left
                // the enclosing method open for ever, which offered every later line's words - measured, sample 4.
                if (t == "do" && first && loopAwaitingDo) { loopAwaitingDo = false; sawDo = true; first = false; prev = t; continue }
                if (t == "do") sawDo = true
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
            loopAwaitingDo = loopLine && !sawDo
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
     * [code] with ruby's percent literals blanked out: `%w[end foo]`, `%q{ end }`, `%Q{#{x}}`, `%r{...}`, `%i[...]` and
     * the bare `%{...}` / `%[...]` forms. Their contents are text, not code, and a brace or an `end` inside one used to
     * count as a block: measured, `words = %w[end foo]` closed the method it was written in, so the method's own header
     * and everything above the literal stopped being offered - the dangerous direction, and the same shape as the
     * heredoc. The delimiters are paired, so a literal ends at its matching close.
     */
    internal fun blankPercentLiterals(code: String): String {
        val out = StringBuilder(code)
        var i = 0
        while (i + 1 < code.length) {
            if (code[i] != '%') { i++; continue }
            var j = i + 1
            if (j < code.length && (code[j].isLetter())) j++
            if (j >= code.length) break
            val open = code[j]
            val close = when (open) {
                '(' -> ')'
                '[' -> ']'
                '{' -> '}'
                '<' -> '>'
                else -> open
            }
            if (!open.isLetterOrDigit() && open != '_' || open.isLetter()) {
                if (j > i + 2) { i++; continue }        // `%word` is a modulo, not a literal
                var k = j + 1
                var depth = 1
                while (k < code.length) {
                    if (open != close && code[k] == open) depth++
                    if (code[k] == close) { depth--; if (depth == 0) break }
                    k++
                }
                if (k >= code.length) { i = j + 1; continue }
                for (m in j until k + 1) out.setCharAt(m, ' ')
                i = k + 1
                continue
            }
            i++
        }
        return out.toString()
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
