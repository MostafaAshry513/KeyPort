package app.keyport.ide

/**
 * Strict JSON pretty-printing, preserving every scalar token as written (numbers like 1.50/1e10 and string escapes
 * are copied verbatim, never parsed into a Double and re-serialised). Whitespace is re-laid with two-space indents;
 * empty objects/arrays stay inline. Comments and trailing commas are refused because JSON does not have them, as are
 * trailing data, bad escapes, invalid numbers and nesting over 128 levels. The answer is null on any refusal so the
 * caller leaves the buffer alone rather than half-formatting it.
 */
object JsonFormat {
    private const val MAX_DEPTH = 128
    private class Fail : Exception()
    private val NUM = Regex("-?(?:0|[1-9]\\d*)(?:\\.\\d+)?(?:[eE][+-]?\\d+)?")

    fun format(input: String): String? = run(input, compact = false)

    /** The same strict validation and token-preserving parser, printed with no whitespace outside strings. */
    fun minify(input: String): String? = run(input, compact = true)

    private fun run(input: String, compact: Boolean): String? = try {
        val p = P(input, compact)
        p.ws()
        val out = p.value(0)
        p.ws()
        if (p.i == input.length) out else null
    } catch (e: Exception) {
        null
    }

    private class P(val s: String, val compact: Boolean) {
        var i = 0
        fun ws() { while (i < s.length && (s[i] == ' ' || s[i] == '\t' || s[i] == '\n' || s[i] == '\r')) i++ }
        fun str(): String {
            val start = i
            if (i >= s.length || s[i] != '"') throw Fail()
            i++
            while (i < s.length) {
                val c = s[i++]
                if (c == '\\') {
                    if (i >= s.length) throw Fail()
                    val e = s[i++]
                    if (e == 'u') {
                        repeat(4) { if (i >= s.length || s[i] !in "0123456789abcdefABCDEF") throw Fail(); i++ }
                    } else if (e !in "\"\\/bfnrt") throw Fail()
                } else if (c == '"') return s.substring(start, i) else if (c < ' ') throw Fail()
            }
            throw Fail()
        }
        fun num(): String {
            val m = NUM.find(s, i) ?: throw Fail()
            if (m.range.first != i) throw Fail()
            i = m.range.last + 1
            return m.value
        }
        fun lit(w: String) { if (!s.startsWith(w, i)) throw Fail(); i += w.length }
        fun value(depth: Int): String {
            if (depth > MAX_DEPTH) throw Fail()
            ws()
            if (i >= s.length) throw Fail()
            return when (s[i]) {
                '"' -> str()
                '{' -> obj(depth)
                '[' -> arr(depth)
                't' -> { lit("true"); "true" }
                'f' -> { lit("false"); "false" }
                'n' -> { lit("null"); "null" }
                else -> if (s[i] == '-' || s[i].isDigit()) num() else throw Fail()
            }
        }
        fun obj(depth: Int): String {
            i++
            val sb = StringBuilder("{")
            ws()
            if (i < s.length && s[i] == '}') { i++; return "{}" }
            val inner = "  ".repeat(depth + 1)
            while (true) {
                ws()
                if (i >= s.length || s[i] != '"') throw Fail()
                val k = str(); ws()
                if (i >= s.length || s[i] != ':') throw Fail()
                i++
                val v = value(depth + 1)
                if (compact) sb.append(k).append(':').append(v)
                else sb.append('\n').append(inner).append(k).append(": ").append(v)
                ws()
                if (i >= s.length) throw Fail()
                when (s[i]) {
                    ',' -> { sb.append(','); i++ }
                    '}' -> {
                        i++
                        if (!compact) sb.append('\n').append("  ".repeat(depth))
                        sb.append('}')
                        return sb.toString()
                    }
                    else -> throw Fail()
                }
            }
        }
        fun arr(depth: Int): String {
            i++
            val sb = StringBuilder("[")
            ws()
            if (i < s.length && s[i] == ']') { i++; return "[]" }
            val inner = "  ".repeat(depth + 1)
            while (true) {
                val v = value(depth + 1)
                if (compact) sb.append(v) else sb.append('\n').append(inner).append(v)
                ws()
                if (i >= s.length) throw Fail()
                when (s[i]) {
                    ',' -> { sb.append(','); i++ }
                    ']' -> {
                        i++
                        if (!compact) sb.append('\n').append("  ".repeat(depth))
                        sb.append(']')
                        return sb.toString()
                    }
                    else -> throw Fail()
                }
            }
        }
    }
}
