package app.keyport.ide

/**
 * Tiny dependency-free JSON reader/writer used by the LSP client so the code runs on plain JVM
 * (no org.json, no kotlinx). Values: Map<String, Any?>, List<Any?>, String, Long, Double, Boolean, null.
 */
object LspJson {
    /** Maximum array/object nesting accepted (a hostile or broken server must not overflow the stack). */
    const val MAX_DEPTH = 256

    /** Throws only IllegalArgumentException for any malformed or too deeply nested input. */
    fun parse(s: String): Any? {
        val p = P(s)
        try {
            p.ws()
            val v = p.value()
            p.ws()
            if (p.i != s.length) throw IllegalArgumentException("Trailing JSON data at ${p.i}")
            return v
        } catch (e: NumberFormatException) {
            throw IllegalArgumentException("Malformed JSON number", e)
        } catch (e: IllegalArgumentException) {
            throw e
        } catch (e: RuntimeException) { // IndexOutOfBounds / NumberFormat on truncated input
            throw IllegalArgumentException("Malformed JSON: ${e.javaClass.simpleName}", e)
        }
    }

    fun write(v: Any?): String = StringBuilder().also { w(it, v) }.toString()

    private fun w(sb: StringBuilder, v: Any?) {
        when (v) {
            null -> sb.append("null")
            is String -> str(sb, v)
            is Boolean -> sb.append(v)
            is Int, is Long, is Short, is Byte -> sb.append(v.toString())
            is Float, is Double -> {
                val d = (v as Number).toDouble()
                if (d.isNaN() || d.isInfinite()) sb.append("null") else sb.append(v.toString())
            }
            is Map<*, *> -> {
                sb.append('{')
                var first = true
                for ((k, x) in v) {
                    if (!first) sb.append(',')
                    first = false
                    str(sb, k.toString()); sb.append(':'); w(sb, x)
                }
                sb.append('}')
            }
            is Iterable<*> -> {
                sb.append('[')
                var first = true
                for (x in v) { if (!first) sb.append(','); first = false; w(sb, x) }
                sb.append(']')
            }
            else -> str(sb, v.toString())
        }
    }

    private fun str(sb: StringBuilder, s: String) {
        sb.append('"')
        for (c in s) when {
            c == '"' -> sb.append("\\\"")
            c == '\\' -> sb.append("\\\\")
            c == '\n' -> sb.append("\\n")
            c == '\r' -> sb.append("\\r")
            c == '\t' -> sb.append("\\t")
            c < ' ' -> sb.append(String.format("\\u%04x", c.code))
            else -> sb.append(c)
        }
        sb.append('"')
    }

    private class P(val s: String) {
        var i = 0
        var depth = 0
        fun ws() { while (i < s.length && s[i].isWhitespace()) i++ }
        fun value(): Any? {
            ws()
            if (i >= s.length) throw IllegalArgumentException("Unexpected end of JSON")
            return when (val c = s[i]) {
                '{' -> obj()
                '[' -> arr()
                '"' -> string()
                't' -> lit("true", true)
                'f' -> lit("false", false)
                'n' -> lit("null", null)
                else -> if (c == '-' || c.isDigit()) num() else throw IllegalArgumentException("Bad JSON char '$c' at $i")
            }
        }
        fun lit(w: String, v: Any?): Any? {
            if (!s.startsWith(w, i)) throw IllegalArgumentException("Bad literal at $i")
            i += w.length; return v
        }
        fun num(): Any {
            val st = i
            if (s[i] == '-') i++
            while (i < s.length && (s[i].isDigit() || s[i] in ".eE+-")) i++
            val t = s.substring(st, i)
            return t.toLongOrNull() ?: t.toDouble()
        }
        fun string(): String {
            i++
            val sb = StringBuilder()
            while (true) {
                if (i >= s.length) throw IllegalArgumentException("Unterminated string")
                val c = s[i++]
                when (c) {
                    '"' -> return sb.toString()
                    '\\' -> {
                        when (val e = s[i++]) {
                            'n' -> sb.append('\n'); 'r' -> sb.append('\r'); 't' -> sb.append('\t')
                            'b' -> sb.append('\b'); 'f' -> sb.append('\u000c')
                            'u' -> { sb.append(s.substring(i, i + 4).toInt(16).toChar()); i += 4 }
                            else -> sb.append(e)
                        }
                    }
                    else -> sb.append(c)
                }
            }
        }
        fun arr(): List<Any?> {
            if (++depth > MAX_DEPTH) throw IllegalArgumentException("JSON nested deeper than $MAX_DEPTH")
            try { return arr0() } finally { depth-- }
        }
        fun arr0(): List<Any?> {
            i++
            val out = ArrayList<Any?>()
            ws()
            if (s[i] == ']') { i++; return out }
            while (true) {
                out.add(value()); ws()
                when (s[i++]) { ',' -> continue; ']' -> return out; else -> throw IllegalArgumentException("Bad array at $i") }
            }
        }
        fun obj(): Map<String, Any?> {
            if (++depth > MAX_DEPTH) throw IllegalArgumentException("JSON nested deeper than $MAX_DEPTH")
            try { return obj0() } finally { depth-- }
        }
        fun obj0(): Map<String, Any?> {
            i++
            val out = LinkedHashMap<String, Any?>()
            ws()
            if (s[i] == '}') { i++; return out }
            while (true) {
                ws()
                val k = string(); ws()
                if (s[i++] != ':') throw IllegalArgumentException("Expected ':' at $i")
                out[k] = value(); ws()
                when (s[i++]) { ',' -> continue; '}' -> return out; else -> throw IllegalArgumentException("Bad object at $i") }
            }
        }
    }
}
