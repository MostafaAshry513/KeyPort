package app.keyport.ide

/** A selection range in char offsets. [anchor] is where it started, [head] is the caret. */
data class Sel(val anchor: Int, val head: Int) {
    val start get() = minOf(anchor, head)
    val end get() = maxOf(anchor, head)
    val empty get() = anchor == head
}

/** One text replacement: [start, end) becomes [text]. */
data class Rep(val start: Int, val end: Int, val text: String)

/**
 * The result of Alt+Click toggling a caret. [Changed] carries the complete caret set so the caller does not have to
 * guess which entry was the primary; [Refused] names why the click changed nothing, so the host can say it instead of
 * silently keeping only the first caret.
 */
sealed class CaretToggle {
    data class Changed(val primary: Sel, val extras: List<Sel>) : CaretToggle()
    data class Refused(val reason: String) : CaretToggle()
}

/** Pure multi-cursor logic on plain strings. No Android types, so it can be unit tested on the JVM. */
object MultiOps {
    /** Sort by start and merge overlapping or touching-empty ranges. Returns merged list. */
    fun normalize(sels: List<Sel>): List<Sel> {
        val s = sels.sortedWith(compareBy({ it.start }, { it.end }))
        val out = ArrayList<Sel>()
        for (x in s) {
            val last = out.lastOrNull()
            if (last != null && (x.start < last.end || (x.start == last.start && x.end == last.end) ||
                    (x.empty && x.start == last.end) || (last.empty && last.start == x.start))) {
                if (x.end > last.end) out[out.size - 1] = Sel(last.start, x.end)
            } else out.add(x)
        }
        return out
    }

    /**
     * Alt+Click at [offset]: remove the caret there when one already exists, otherwise add an extra caret there and
     * leave [primary] exactly where it is. The primary is the caret every single-caret reader in the editor uses, so
     * adding an extra caret never moves it; the only time it changes is when the click removes the primary itself, and
     * then a surviving caret is promoted.
     *
     * Two empty carets on one line at different offsets are two entries, not one: [normalize] keeps them apart and
     * only merges overlapping ranges or the same empty position. A click on the edge of, or inside, a non-empty
     * selection is refused with a reason instead of producing a caret that normalize would immediately swallow.
     */
    fun toggleCaret(text: String, primary: Sel, extras: List<Sel>, offset: Int): CaretToggle {
        if (offset !in 0..text.length) return CaretToggle.Refused("the click is outside the document")
        val all = normalize(extras + primary)
        val primaryAtClick = primary.empty && primary.head == offset
        val extraAtClick = extras.any { it.empty && it.head == offset }

        if (primaryAtClick || extraAtClick) {
            if (extraAtClick && !primaryAtClick) {
                // Removing an extra never moves the primary, even when the two are on the same line.
                return CaretToggle.Changed(primary, extras.filterNot { it.empty && it.head == offset })
            }
            val rest = all.filterNot { it.empty && it.head == offset }
            if (rest.isEmpty()) return CaretToggle.Refused("the last caret stays")
            // Prefer the caret that followed the removed primary, wrapping to the previous one at the end. The order is
            // the normalized offset order, so the choice is deterministic and the promoted caret is one of the
            // surviving entries rather than a copy at the clicked offset.
            val removedIndex = all.indexOfFirst { it.empty && it.head == offset }
            val nextIndex = if (removedIndex < 0) 0 else minOf(removedIndex, rest.lastIndex)
            val promoted = rest[nextIndex]
            return CaretToggle.Changed(promoted, rest.filter { it != promoted })
        }

        val covered = all.any { !it.empty && it.start <= offset && offset <= it.end }
        if (covered) return CaretToggle.Refused("the click is inside a selection")
        return CaretToggle.Changed(primary, extras + Sel(offset, offset))
    }

    /**
     * Turn [reps] (sorted ascending, non overlapping) into the resulting text and the caret
     * offset after each replacement (in the new text).
     */
    fun apply(text: String, reps: List<Rep>): Pair<String, List<Int>> {
        val sb = StringBuilder()
        val carets = ArrayList<Int>()
        var pos = 0
        for (r in reps) {
            sb.append(text, pos, r.start)
            sb.append(r.text)
            carets.add(sb.length)
            pos = r.end
        }
        sb.append(text, pos, text.length)
        return sb.toString() to carets
    }

    fun typed(sels: List<Sel>, s: String): List<Rep> = sels.map { Rep(it.start, it.end, s) }

    /** Offset of the code point before [off] (a surrogate pair counts as one step). */
    fun prevCp(text: String, off: Int): Int =
        if (off >= 2 && Character.isLowSurrogate(text[off - 1]) && Character.isHighSurrogate(text[off - 2])) off - 2 else (off - 1).coerceAtLeast(0)

    /** Offset after the code point starting at [off]. */
    fun nextCp(text: String, off: Int): Int =
        if (off + 1 < text.length && Character.isHighSurrogate(text[off]) && Character.isLowSurrogate(text[off + 1])) off + 2 else (off + 1).coerceAtMost(text.length)

    /**
     * Backspace removes one GRAPHEME CLUSTER before each caret: a base character together with the marks written over
     * it. It used to remove one code point, and in Arabic that is a different edit - the haraka above a letter is its
     * own code point, so the extra-caret path deleted the mark and left the letter bare while the single-caret path,
     * which goes through sora's cursor, took both. Measured on "مَرْحَبً": one press left "مَرْحَب", and the same key
     * with one caret left "مَرْحَ".
     */
    fun backspace(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (it.empty) { if (it.start > 0) Sel(prevCluster(text, it.start), it.start) else it } else it
    }).map { Rep(it.start, it.end, "") }

    fun deleteForward(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (it.empty) { if (it.end < text.length) Sel(it.start, nextCluster(text, it.start)) else it } else it
    }).map { Rep(it.start, it.end, "") }

    /**
     * Delete [n] code points before each caret, for the callers that already counted the characters they want gone -
     * the composing-text mirror and the IME's deleteSurroundingText, both of which diff strings rather than press a
     * key. They must NOT go through [backspace]: a cluster step there would delete more than the tail they measured.
     */
    fun backspaceCodePoints(text: String, sels: List<Sel>, n: Int): List<Rep> = normalize(sels.map {
        if (it.empty) {
            var s = it.start
            repeat(n.coerceAtLeast(0)) { s = prevCp(text, s) }
            Sel(s, it.start)
        } else it
    }).map { Rep(it.start, it.end, "") }

    fun deleteForwardCodePoints(text: String, sels: List<Sel>, n: Int): List<Rep> = normalize(sels.map {
        if (it.empty) {
            var e = it.end
            repeat(n.coerceAtLeast(0)) { e = nextCp(text, e) }
            Sel(it.start, e)
        } else it
    }).map { Rep(it.start, it.end, "") }

    /**
     * Offset of the start of the cluster that ends at [off]: step back over the marks, then once more for the base
     * they sit on. A mark with no base of its own (text that begins with one) is its own step, which is why the walk
     * stops at 0 rather than running off the string.
     */
    fun prevCluster(text: String, off: Int): Int {
        var i = off
        while (i > 0 && isMark(text.codePointBefore(i))) i = prevCp(text, i)
        return prevCp(text, i)
    }

    /** Offset after the cluster that starts at [off]: one base code point and the marks that follow it. */
    fun nextCluster(text: String, off: Int): Int {
        var i = nextCp(text, off)
        while (i < text.length && isMark(text.codePointAt(i))) i = nextCp(text, i)
        return i
    }

    /** A combining mark: the harakat of Arabic, the matras of Devanagari, a Latin combining accent. */
    private fun isMark(cp: Int): Boolean {
        val t = Character.getType(cp)
        return t == Character.NON_SPACING_MARK.toInt() ||
            t == Character.COMBINING_SPACING_MARK.toInt() ||
            t == Character.ENCLOSING_MARK.toInt()
    }

    fun lineStart(text: String, off: Int): Int {
        var i = off.coerceIn(0, text.length)
        while (i > 0 && text[i - 1] != '\n') i--
        return i
    }

    fun lineEnd(text: String, off: Int): Int {
        var i = off.coerceIn(0, text.length)
        while (i < text.length && text[i] != '\n') i++
        return i
    }

    /** Newline plus the leading whitespace of the caret's line. */
    fun newline(text: String, sels: List<Sel>): List<Rep> = sels.map {
        val ls = lineStart(text, it.start)
        var k = ls
        while (k < text.length && (text[k] == ' ' || text[k] == '\t') && k < it.start) k++
        Rep(it.start, it.end, "\n" + text.substring(ls, k))
    }

    /** Paste: when the clipboard has exactly one line per cursor, give each cursor one line. */
    fun paste(sels: List<Sel>, clip: String): List<Rep> {
        val lines = clip.removeSuffix("\n").split("\n")
        return if (lines.size == sels.size && sels.size > 1) sels.mapIndexed { i, s -> Rep(s.start, s.end, lines[i]) }
        else sels.map { Rep(it.start, it.end, clip) }
    }

    /**
     * Move every caret. [step] replaces the logical code-point step for LEFT/RIGHT when the caller can answer better than
     * the plain string can - the editor passes one that steps VISUALLY on a line carrying right-to-left text, because a
     * person pressing an arrow expects the caret to move one position in the direction they pressed. Without it this
     * stays pure logical movement, which is what the JVM tests and every other caller get.
     */
    fun move(text: String, sels: List<Sel>, key: Char, extend: Boolean, step: ((Int) -> Int)? = null): List<Sel> =
        moveWithCollapse(text, sels, key, extend, step, null)

    /**
     * [move] with a collapse-edge hook. [collapseEdge] answers which offset a non-empty selection collapses to on
     * LEFT/RIGHT. The editor passes one that compares the two ends' X on the same line, because on a right-to-left line
     * the logical start is not the visual left edge. Without it the historical logical edges are used (LEFT -> start,
     * RIGHT -> end), which keeps every existing pure caller and test unchanged.
     */
    fun moveWithCollapse(
        text: String,
        sels: List<Sel>,
        key: Char,
        extend: Boolean,
        step: ((Int) -> Int)?,
        collapseEdge: ((Sel, Char) -> Int)?,
    ): List<Sel> = normalize(sels.map { s ->
        val nh = when (key) {
            'L' -> if (!extend && !s.empty) collapseEdge?.invoke(s, 'L') ?: s.start else (step?.invoke(s.head) ?: prevCp(text, s.head))
            'R' -> if (!extend && !s.empty) collapseEdge?.invoke(s, 'R') ?: s.end else (step?.invoke(s.head) ?: nextCp(text, s.head))
            'H' -> lineStart(text, s.head)
            else -> lineEnd(text, s.head)
        }
        if (extend) Sel(s.anchor, nh) else Sel(nh, nh)
    })

    /** Caret one line down/up from the extreme existing caret, same column (clamped). Null if none. */
    fun addLine(text: String, sels: List<Sel>, down: Boolean): Sel? {
        val ref = if (down) sels.maxByOrNull { it.head } else sels.minByOrNull { it.head }
        ref ?: return null
        val ls = lineStart(text, ref.head)
        val col = ref.head - ls
        val target: Int
        if (down) {
            val le = lineEnd(text, ref.head)
            if (le >= text.length) return null
            val ns = le + 1
            target = ns + minOf(col, lineEnd(text, ns) - ns)
        } else {
            if (ls == 0) return null
            val ps = lineStart(text, ls - 1)
            target = ps + minOf(col, (ls - 1) - ps)
        }
        if (sels.any { it.start <= target && target <= it.end }) return null
        return Sel(target, target)
    }

    /** Next occurrence of [needle] after the last selection, wrapping, skipping ones already selected. */
    fun nextOccurrence(text: String, sels: List<Sel>, needle: String): Sel? {
        if (needle.isEmpty()) return null
        val from = sels.maxOf { it.end }
        var i = text.indexOf(needle, from)
        if (i < 0) i = text.indexOf(needle)
        var guard = 0
        while (i >= 0 && guard++ < sels.size + 2) {
            val c = i
            if (sels.none { it.start == c && it.end == c + needle.length }) return Sel(c, c + needle.length)
            i = text.indexOf(needle, c + 1)
        }
        return null
    }
}
