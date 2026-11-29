package app.keyport.ide

/** Pure helpers for R13: breadcrumb path from an outline, and indent-based fold ranges. */
object Breadcrumb {
    /** Symbol path for [line] (0-based, same base as Symbol.line). Outermost first. */
    fun path(symbols: List<Symbol>, line: Int): List<Symbol> {
        var idx = -1
        for (i in symbols.indices) { if (symbols[i].line <= line) idx = i else break }
        if (idx < 0) return emptyList()
        val out = ArrayList<Symbol>()
        out.add(symbols[idx])
        var lvl = symbols[idx].level
        var i = idx - 1
        while (i >= 0 && lvl > 0) {
            if (symbols[i].level < lvl) { out.add(symbols[i]); lvl = symbols[i].level }
            i--
        }
        out.reverse()
        return out
    }

    fun label(symbols: List<Symbol>, line: Int, max: Int = 60): String {
        val s = path(symbols, line).joinToString(" > ") { it.name }
        return if (s.length <= max) s else "..." + s.takeLast(max - 3)
    }
}

data class FoldRange(val startLine: Int, val endLine: Int)

object FoldRanges {
    private fun indent(l: String): Int {
        var n = 0
        for (c in l) { if (c == ' ') n++ else if (c == '\t') n += 4 else break }
        return n
    }

    /** Blocks by indentation: a non-blank line followed by more-indented lines folds to the last of them. 0-based inclusive lines. */
    fun byIndent(lines: List<String>): List<FoldRange> {
        val out = ArrayList<FoldRange>()
        var i = 0
        while (i < lines.size) {
            if (lines[i].isBlank()) { i++; continue }
            val base = indent(lines[i])
            var j = i + 1
            var last = -1
            while (j < lines.size) {
                if (lines[j].isBlank()) { j++; continue }
                if (indent(lines[j]) > base) { last = j; j++ } else break
            }
            if (last > i) out.add(FoldRange(i, last))
            i++
        }
        return out
    }

    /** Brace blocks: a line ending in '{' folds to the line with its matching '}' (that line stays visible, so the fold ends one line earlier). */
    fun byBraces(lines: List<String>): List<FoldRange> {
        val out = ArrayList<FoldRange>()
        val stack = ArrayList<Int>()
        for ((n, l) in lines.withIndex()) {
            val t = l.trim()
            val opens = t.count { it == '{' }
            val closes = t.count { it == '}' }
            if (closes > opens && stack.isNotEmpty()) {
                repeat(closes - opens) {
                    if (stack.isNotEmpty()) { val s = stack.removeAt(stack.size - 1); if (n - 1 > s) out.add(FoldRange(s, n - 1)) }
                }
            }
            if (opens > closes && t.endsWith("{")) repeat(opens - closes) { stack.add(n) }
        }
        return out.sortedBy { it.startLine }
    }

    fun forFile(name: String, lines: List<String>): List<FoldRange> {
        val ext = name.substringAfterLast('.', "").lowercase()
        return if (ext in setOf("py", "yml", "yaml", "md", "txt", "sh", "toml", "rb")) byIndent(lines) else byBraces(lines)
    }
}
