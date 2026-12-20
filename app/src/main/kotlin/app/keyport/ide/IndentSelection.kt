package app.keyport.ide

/**
 * Tab and Shift+Tab on a selection: indent or outdent every line the selection touches.
 *
 * WHY THIS EXISTS. The editor returned early on Tab whenever text was selected, so the one gesture every
 * code editor has - select a block, Tab, the block moves in - did nothing. It also meant $TM_SELECTED_TEXT
 * could be filled in a snippet context and never used, because no expansion ever ran with a selection.
 *
 * The behaviour follows VS Code rather than being invented here: one unit in on Tab, one unit out on
 * Shift+Tab, and when the selection spans lines every selected line moves rather than the first. A line that
 * is empty gains nothing on indent - adding the unit to it would leave trailing whitespace in the file that
 * nobody typed - but it still counts as touched, so the block keeps its shape. A selection that ends exactly
 * at the start of a line does not take that line with it; that is the difference between selecting to the end
 * of line 2 and selecting line 3 as well, and it is the case that makes a two-line row worth writing.
 *
 * The result is an edit over one region rather than a whole new document: [replaceStart] and [replaceEnd] are
 * offsets in the original text, [replacement] is what goes between them, and the selection is given in the
 * new text so the caller can set it without recomputing anything.
 */
data class IndentEdit(val replaceStart: Int, val replaceEnd: Int, val replacement: String, val selStart: Int, val selEnd: Int)

object IndentSelection {

    /** The first and last lines the selection touches, as (lineStartOffset, lineEndOffsetExclusive). */
    private fun touchedLines(text: String, start: Int, end: Int): List<Pair<Int, Int>> {
        val a = start.coerceIn(0, text.length)
        val b = end.coerceIn(0, text.length)
        if (b <= a) return emptyList()
        val first = lineStart(text, a)
        // a selection that ends on a line boundary does not touch the line after it
        val lastChar = if (text[b - 1] == '\n') b - 2 else b - 1
        val last = lineStart(text, lastChar.coerceAtLeast(0))
        val out = ArrayList<Pair<Int, Int>>()
        var p = first
        while (p <= last) {
            val e = text.indexOf('\n', p).let { if (it < 0) text.length else it }
            out.add(p to e)
            if (e >= text.length) break
            p = e + 1
        }
        return out
    }

    private fun lineStart(text: String, at: Int): Int {
        var i = at.coerceIn(0, text.length)
        if (i > 0 && i == text.length && text[i - 1] == '\n') i--
        while (i > 0 && text[i - 1] != '\n') i--
        return i
    }

    /**
     * Where an original offset lands in the new text. A position inside the replaced region moves by the
     * change made to the lines before it; a position at or after the region's end moves by the whole change.
     * Getting this wrong is what makes a selection shrink by the newline it used to include.
     */
    private fun mapPos(pos: Int, regionStart: Int, regionEnd: Int, newLen: Int, deltas: List<Pair<Int, Int>>): Int {
        if (pos >= regionEnd) return pos + (newLen - (regionEnd - regionStart))
        var d = 0
        for ((ls, delta) in deltas) if (ls < pos) d += delta
        return (pos + d).coerceIn(regionStart, regionStart + newLen)
    }

    fun indent(text: String, start: Int, end: Int, unit: String = "    "): IndentEdit {
        val a = start.coerceIn(0, text.length)
        val b = end.coerceIn(0, text.length)
        if (b <= a || unit.isEmpty()) return IndentEdit(a, b, "", a, b)
        val lines = touchedLines(text, a, b)
        val regionStart = lines.first().first
        val regionEnd = lines.last().second
        val body = StringBuilder()
        val deltas = ArrayList<Pair<Int, Int>>()
        var p = regionStart
        for ((ls, le) in lines) {
            body.append(text, p, ls)
            if (le != ls) {                 // an empty line gains nothing: that would be trailing whitespace
                body.append(unit)
                deltas.add(ls to unit.length)
            } else deltas.add(ls to 0)
            body.append(text, ls, le)
            p = le
        }
        body.append(text, p, regionEnd)
        val rep = body.toString()
        return IndentEdit(
            regionStart, regionEnd, rep,
            mapPos(a, regionStart, regionEnd, rep.length, deltas),
            mapPos(b, regionStart, regionEnd, rep.length, deltas)
        )
    }

    fun outdent(text: String, start: Int, end: Int, unit: String = "    ", tabSize: Int = unit.length): IndentEdit {
        val a = start.coerceIn(0, text.length)
        val b = end.coerceIn(0, text.length)
        if (b <= a) return IndentEdit(a, b, "", a, b)
        val lines = touchedLines(text, a, b)
        val regionStart = lines.first().first
        val regionEnd = lines.last().second
        val body = StringBuilder()
        val deltas = ArrayList<Pair<Int, Int>>()
        var p = regionStart
        for ((ls, le) in lines) {
            body.append(text, p, ls)
            var cut = 0
            if (ls < le && text[ls] == '\t') cut = 1
            else while (cut < tabSize && ls + cut < le && text[ls + cut] == ' ') cut++
            body.append(text, ls + cut, le)
            deltas.add(ls to -cut)
            p = le
        }
        body.append(text, p, regionEnd)
        val rep = body.toString()
        return IndentEdit(
            regionStart, regionEnd, rep,
            mapPos(a, regionStart, regionEnd, rep.length, deltas),
            mapPos(b, regionStart, regionEnd, rep.length, deltas)
        )
    }
}
