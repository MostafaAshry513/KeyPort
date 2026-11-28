package app.keyport.ide

import io.github.rosemoe.sora.widget.CodeEditor

/** VS Code style line commands, all keyboard driven. Each edit is one undo step. */
object EditOps {
    fun commentPrefix(scope: String?): String? = when (scope) {
        "source.python", "source.shell", "source.yaml", "source.toml", "source.dockerfile" -> "# "
        "source.kotlin", "source.java", "source.js", "source.c", "source.cpp", "source.go", "source.rust", "source.ts" -> "// "
        "source.sql" -> "-- "
        else -> null
    }

    private fun CodeEditor.range(): Pair<Int, Int> {
        val c = cursor
        val a = minOf(c.leftLine, c.rightLine)
        var b = maxOf(c.leftLine, c.rightLine)
        // A selection that ends at column 0 of a later line does not include that line.
        if (b > a && c.isSelected && (if (c.rightLine >= c.leftLine) c.rightColumn else c.leftColumn) == 0) b--
        return a to b
    }

    private fun CodeEditor.len(l: Int) = text.getColumnCount(l)

    fun toggleComment(ed: CodeEditor, scope: String?): Boolean {
        val p = commentPrefix(scope) ?: return false
        val (a, b) = ed.range()
        val t = ed.text
        val lines = (a..b).filter { t.getLineString(it).isNotBlank() }
        if (lines.isEmpty()) return true
        val bare = p.trim()
        val all = lines.all { t.getLineString(it).trimStart().startsWith(bare) }
        t.beginBatchEdit()
        if (all) {
            for (l in lines) {
                val s = t.getLineString(l)
                val i = s.indexOf(bare)
                val end = if (s.startsWith(" ", i + bare.length)) i + bare.length + 1 else i + bare.length
                t.delete(l, i, l, end)
            }
        } else {
            val col = lines.minOf { l -> t.getLineString(l).let { it.length - it.trimStart().length } }
            for (l in lines) t.insert(l, col, p)
        }
        t.endBatchEdit()
        return true
    }

    fun moveLines(ed: CodeEditor, dir: Int) {
        val (a, b) = ed.range()
        val t = ed.text
        if (dir < 0) {
            if (a == 0) return
            val above = t.getLineString(a - 1)
            t.beginBatchEdit()
            t.delete(a - 1, 0, a, 0)
            t.insert(b - 1, ed.len(b - 1), "\n" + above)
            t.endBatchEdit()
            ed.setSelectionRegion(a - 1, 0, b - 1, ed.len(b - 1))
        } else {
            if (b >= t.lineCount - 1) return
            val below = t.getLineString(b + 1)
            t.beginBatchEdit()
            t.delete(b, ed.len(b), b + 1, ed.len(b + 1))
            t.insert(a, 0, below + "\n")
            t.endBatchEdit()
            ed.setSelectionRegion(a + 1, 0, b + 1, ed.len(b + 1))
        }
    }

    fun duplicate(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        val block = (a..b).joinToString("\n") { t.getLineString(it) }
        t.insert(b, ed.len(b), "\n" + block)
        val n = b - a + 1
        ed.setSelectionRegion(a + n, 0, b + n, ed.len(b + n))
    }

    fun deleteLines(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        when {
            b < t.lineCount - 1 -> t.delete(a, 0, b + 1, 0)
            a > 0 -> t.delete(a - 1, ed.len(a - 1), b, ed.len(b))
            else -> t.delete(0, 0, b, ed.len(b))
        }
    }

    fun indent(ed: CodeEditor, out: Boolean) {
        val (a, b) = ed.range()
        val t = ed.text
        t.beginBatchEdit()
        for (l in a..b) {
            if (!out) { if (t.getLineString(l).isNotEmpty()) t.insert(l, 0, "    ") }
            else {
                val s = t.getLineString(l)
                val n = s.takeWhile { it == ' ' }.length.coerceAtMost(4)
                if (n > 0) t.delete(l, 0, l, n) else if (s.startsWith("\t")) t.delete(l, 0, l, 1)
            }
        }
        t.endBatchEdit()
    }

    fun selectLine(ed: CodeEditor) {
        val (a, b) = ed.range()
        val t = ed.text
        if (b < t.lineCount - 1) ed.setSelectionRegion(a, 0, b + 1, 0) else ed.setSelectionRegion(a, 0, b, ed.len(b))
    }

    /** Ctrl+D: select the word, then each next occurrence (wraps). Single selection, not multi-cursor. */
    fun selectNext(ed: CodeEditor) {
        val c = ed.cursor
        if (!c.isSelected) {
            ed.selectWord(c.leftLine, c.leftColumn)
            return
        }
        val t = ed.text
        val needle = t.substring(c.left, c.right)
        if (needle.isEmpty()) return
        val all = t.toString()
        var i = all.indexOf(needle, c.right)
        if (i < 0) i = all.indexOf(needle)
        if (i < 0) return
        val s = t.indexer.getCharPosition(i)
        val e = t.indexer.getCharPosition(i + needle.length)
        ed.setSelectionRegion(s.line, s.column, e.line, e.column)
        ed.ensureSelectionVisible()
    }
}
