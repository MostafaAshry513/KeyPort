package app.keyport.ide

/**
 * THE DOCSTRING STUB FOR THE FUNCTION THE CARET IS IN.
 *
 * On a phone the expensive part of documenting a function is not the thinking, it is typing six lines of skeleton in the
 * right indentation with every parameter spelled the way the signature spells it. This builds that skeleton from the
 * signature itself, in the Google style the app's own Python output already reads like, and refuses when it cannot read
 * the signature rather than writing a stub with the wrong parameters in it.
 *
 * WHAT IT WRITES, stated once, because a stub that surprises is worse than no stub:
 *
 *     def fetch(url, timeout=30):
 *         """TODO: describe fetch.
 *
 *         Args:
 *             url: TODO
 *             timeout: TODO
 *         Returns:
 *             TODO
 *         """
 *
 * `self` and `cls` are not parameters a reader documents, so they are left out; `/` and `*` markers are left out too. A
 * function with no parameters after that gets no Args section at all rather than an empty one. Defaults and type hints
 * are read and dropped - the signature already says them and a docstring that repeats a default goes stale the first time
 * somebody changes it.
 *
 * IT REFUSES IN THREE CASES, each with the reason named: the caret is not inside a function, the function already has a
 * docstring (the first statement in its body is a string), and the signature cannot be read (unbalanced parentheses). The
 * last one matters most: guessing the parameters of a signature this file does not understand would put wrong names in a
 * docstring, and a wrong name in a docstring is worse than a blank one.
 */
object PyDocstring {

    /** Where to put it: [line] and [column] are the insertion point, [text] is whole lines already indented. */
    data class Insert(val line: Int, val column: Int, val text: String)
    data class Result(val insert: Insert?, val reason: String)

    private fun indentOf(line: String): Int = line.takeWhile { it == ' ' || it == '\t' }.length

    private fun isDocstringStart(t: String): Boolean {
        val s = t.removePrefix("r").removePrefix("u").removePrefix("R").removePrefix("U")
        return s.startsWith("\"\"\"") || s.startsWith("'''")
    }

    fun stub(source: String, caretLine: Int): Result {
        val lines = source.split('\n')
        if (lines.isEmpty()) return Result(null, "the buffer is empty")
        var i = caretLine.coerceAtLeast(0).coerceAtMost(lines.size - 1)

        // THE INNERMOST `def` THAT ENCLOSES THE CARET. A line that continues a statement opened on an earlier line is not
        // an enclosing line: in
        //     def f(
        //         a,
        //     ):
        //         pass
        // the `):` and the parameters are all indented, so a walk that read their indentation as the block's would decide
        // that a def at column 0 does not enclose the caret - and the caret inside the body would be told it is not in a
        // function at all. The depth at the start of each line says which lines are continuations.
        val depthAt = IntArray(lines.size)
        var d = 0
        for (k in lines.indices) {
            depthAt[k] = d
            d += lines[k].count { it == '(' || it == '[' || it == '{' } - lines[k].count { it == ')' || it == ']' || it == '}' }
            if (d < 0) d = 0
        }
        var minIndent = Int.MAX_VALUE
        var defLine = -1
        while (i >= 0) {
            val raw = lines[i]
            val t = raw.trim()
            if (t.isNotEmpty() && !t.startsWith("#") && depthAt[i] == 0) {
                val ind = indentOf(raw)
                if ((t.startsWith("def ") || t.startsWith("async def ")) && ind < minIndent) { defLine = i; break }
                if (ind < minIndent) minIndent = ind
            }
            i--
        }
        if (defLine < 0) return Result(null, "the caret is not inside a function")
        val defIndent = indentOf(lines[defLine])
        val defText = lines[defLine].trim()
        val name = defText.substringAfter(if (defText.startsWith("async def ")) "async def " else "def ").trimStart()
            .takeWhile { it.isLetterOrDigit() || it == '_' }
        if (name.isEmpty()) return Result(null, "the def on line ${defLine + 1} has no name this function can read")

        // The signature, which may run over several lines: count parentheses from the def line to the one that closes it.
        val sig = StringBuilder(lines[defLine])
        var depth = lines[defLine].count { it == '(' } - lines[defLine].count { it == ')' }
        var headerEnd = defLine
        while (depth > 0) {
            headerEnd++
            if (headerEnd >= lines.size) return Result(null, "the signature of '$name' has an unbalanced parenthesis")
            sig.append('\n').append(lines[headerEnd])
            depth += lines[headerEnd].count { it == '(' } - lines[headerEnd].count { it == ')' }
        }
        if (depth < 0) return Result(null, "the signature of '$name' has an unbalanced parenthesis")

        // Already documented? The first statement in the body is a string literal.
        var b = headerEnd + 1
        while (b < lines.size && lines[b].isBlank()) b++
        if (b < lines.size && isDocstringStart(lines[b].trim())) {
            return Result(null, "'$name' already has a docstring")
        }

        val params = paramsOf(sig.toString())
            ?: return Result(null, "the parameters of '$name' cannot be read, so no stub was written")
        val ind = " ".repeat(defIndent + 4)
        val out = StringBuilder()
        out.append(ind).append("\"\"\"TODO: describe ").append(name).append(".\n")
        if (params.isNotEmpty()) {
            out.append('\n').append(ind).append("Args:\n")
            for (p in params) out.append(ind).append("    ").append(p).append(": TODO\n")
        }
        out.append('\n').append(ind).append("Returns:\n").append(ind).append("    TODO\n")
        out.append(ind).append("\"\"\"\n")
        return Result(Insert(headerEnd + 1, 0, out.toString()), "")
    }

    /**
     * The parameters of a signature, or null when it cannot be read. Split on the commas that are outside every bracket,
     * then drop the default and the type hint at the same depth rule, then drop the markers and the two names a reader
     * never documents.
     */
    private fun paramsOf(signature: String): List<String>? {
        val open = signature.indexOf('(')
        if (open < 0) return null
        var depth = 0
        var close = -1
        for (k in open until signature.length) {
            when (signature[k]) {
                '(', '[', '{' -> depth++
                ')', ']', '}' -> { depth--; if (depth == 0) { close = k; break } }
            }
        }
        if (close < 0) return null
        val inside = signature.substring(open + 1, close)
        if (inside.isBlank()) return emptyList()
        val parts = ArrayList<String>()
        val cur = StringBuilder()
        depth = 0
        for (c in inside) {
            when {
                c == '(' || c == '[' || c == '{' -> { depth++; cur.append(c) }
                c == ')' || c == ']' || c == '}' -> { depth--; cur.append(c) }
                c == ',' && depth == 0 -> { parts.add(cur.toString()); cur.setLength(0) }
                else -> cur.append(c)
            }
        }
        if (cur.isNotBlank()) parts.add(cur.toString())
        val out = ArrayList<String>()
        for (p in parts) {
            var s = p.trim().replace('\n', ' ')
            if (s.isEmpty() || s == "/" || s == "*") continue
            // the default first (it can contain a colon, as in a lambda), then the type hint
            s = s.substringBefore("=").trim()
            s = s.substringBefore(":").trim()
            s = s.trimStart('*').trim()
            if (s.isEmpty() || s == "self" || s == "cls") continue
            if (!s.all { it.isLetterOrDigit() || it == '_' }) return null
            out.add(s)
        }
        return out
    }
}
