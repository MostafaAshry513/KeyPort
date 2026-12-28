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
     * Duplicate the whole line each caret is on, at every caret: one inserted copy per DISTINCT line.
     *
     * THE COPY GOES AFTER ITS OWN LINE, not at the end of the block: with carets on two lines the answer is the two lines each
     * followed by its copy, which is what "duplicate this line" means at each of them. Two carets on one line duplicate it once -
     * the same rule [deleteLineReps] follows, for the same reason.
     *
     * The insertion for a line that ends with a newline lands just after that newline, so the copy is a whole line of its own; the
     * last line of a file has no newline after it, so its copy is inserted with one before it. The reps are pure insertions, which
     * is why an undo takes every copy back in one step.
     */
    fun duplicateLineReps(text: String, carets: List<Int>): List<Rep> {
        if (carets.isEmpty()) return emptyList()
        val starts = carets.map { lineStart(text, it.coerceIn(0, text.length)) }.distinct().sorted()
        val reps = ArrayList<Rep>(starts.size)
        for (a in starts) {
            val e = text.indexOf('\n', a).let { if (it < 0) text.length else it }
            val line = text.substring(a, e)
            if (e < text.length) reps.add(Rep(e + 1, e + 1, line + "\n"))
            else reps.add(Rep(e, e, "\n" + line))
        }
        return reps
    }

    /**
     * Delete the whole line each caret is on, at every caret.
     *
     * ONE REP PER LINE, not per caret: two carets on the same line mean one line to delete, and deleting it twice would take the
     * line below it as well - the mistake a per-caret loop makes and nobody notices until it eats a second line. Lines are
     * deleted with their newline, except the last line of the file, which takes the newline before it so no empty line is left
     * behind; a file of one line is emptied.
     *
     * The reps come back sorted by start, which is what [apply] and the editor's batch write expect.
     */
    fun deleteLineReps(text: String, carets: List<Int>): List<Rep> {
        if (carets.isEmpty()) return emptyList()
        val starts = carets.map { lineStart(text, it.coerceIn(0, text.length)) }.distinct().sorted()
        val reps = ArrayList<Rep>(starts.size)
        for (a in starts) {
            val e = text.indexOf('\n', a).let { if (it < 0) text.length else it }
            when {
                e < text.length -> reps.add(Rep(a, e + 1, ""))
                a > 0 -> reps.add(Rep(a - 1, e, ""))
                else -> reps.add(Rep(0, e, ""))
            }
        }
        return reps
    }

    /**
     * Ctrl+Backspace / Ctrl+Delete: delete by a WORD at every caret, in one pass.
     *
     * THE BOUNDARIES ARE THE ONES CTRL+LEFT/RIGHT MOVE BY, because they are the same two functions ([wordLeft] and
     * [wordRight]): a reader who moves by word and then deletes by word must not watch the caret jump somewhere the move
     * would never have put it. A caret holding a selection deletes the selection, exactly as a plain backspace does.
     *
     * A WORD STEP THAT DOES NOT MOVE produces an empty range rather than a deletion, so a caret at the very start (or end) of
     * the document is a no-op for that caret instead of eating its neighbour.
     */
    fun deleteWordBack(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (it.empty) { val a = wordLeft(text, it.start); if (a < it.start) Sel(a, it.start) else it } else it
    }).map { Rep(it.start, it.end, "") }

    fun deleteWordForward(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (it.empty) { val b = wordRight(text, it.end); if (b > it.end) Sel(it.start, b) else it } else it
    }).map { Rep(it.start, it.end, "") }

    /**
     * Delete from each caret to the end of its line, WITHOUT the line break - the rest of the line is what this removes,
     * not the line itself. A selection deletes itself instead of reaching past what was chosen. At the end of a line the
     * range is empty, so pressing again does nothing rather than eating the next line's first character; a CRLF's \r is
     * part of the line break and stays with it.
     */
    fun deleteToLineEnd(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (!it.empty) it
        else {
            var e = text.indexOf('\n', it.end).let { if (it < 0) text.length else it }
            if (e > it.end && text[e - 1] == '\r') e--
            Sel(it.start, e.coerceAtLeast(it.start))
        }
    }).map { Rep(it.start, it.end, "") }

    /**
     * Delete from each caret to the end of the document - the document-sized sibling of [deleteToLineEnd]. A selection
     * deletes itself; carets merge through [normalize] so several on the same tail produce one rep.
     */
    fun deleteToFileEnd(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (!it.empty) it else Sel(it.start, text.length)
    }).map { Rep(it.start, it.end, "") }

    /**
     * Delete from the start of the document up to each caret - the document-sized sibling of [deleteToLineStart]. A
     * selection deletes itself; carets merge through [normalize].
     */
    fun deleteToFileStart(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (!it.empty) it else Sel(0, it.start)
    }).map { Rep(it.start, it.end, "") }

    /**
     * Delete from the start of each caret's line up to the caret, leaving the line break and everything above alone. A
     * selection deletes itself; at column 0 the range is empty, so the previous line is never touched.
     */
    fun deleteToLineStart(text: String, sels: List<Sel>): List<Rep> = normalize(sels.map {
        if (!it.empty) it
        else {
            val a = if (it.start <= 0) 0 else text.lastIndexOf('\n', it.start - 1) + 1
            Sel(a.coerceAtMost(it.start), it.start)
        }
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
     *
     * [edge] answers the other half of the same question: where a bare Left or Right lands when it COLLAPSES a
     * selection, which is not where it steps from. See [collapseTarget].
     */
    fun move(
        text: String,
        sels: List<Sel>,
        key: Char,
        extend: Boolean,
        edge: ((Int, Int, Char) -> Int)? = null,
        step: ((Int) -> Int)? = null,
    ): List<Sel> = moveBy(text, sels, key, extend, step) { s, k -> collapseTarget(s, k, edge) }

    /**
     * [move] with the collapse rule handed in as a per-selection hook instead of the two offsets [edge] reads.
     *
     * [collapseEdge] answers which offset a non-empty selection collapses to on LEFT/RIGHT, and unlike [edge] it is
     * given the selection itself, so a caller that already has one answers without unpacking it. The editor's rule is
     * the same either way; a pure caller passes neither, and the historical logical edges (LEFT -> start, RIGHT -> end)
     * stand. The movement is [moveBy] in both cases - one loop, so the two entry points cannot step differently.
     */
    fun moveWithCollapse(
        text: String,
        sels: List<Sel>,
        key: Char,
        extend: Boolean,
        step: ((Int) -> Int)?,
        collapseEdge: ((Sel, Char) -> Int)?,
    ): List<Sel> = moveBy(text, sels, key, extend, step) { s, k -> collapseEdge?.invoke(s, k) ?: if (k == 'L') s.start else s.end }

    /** The one movement loop [move] and [moveWithCollapse] both use; [collapse] answers where a bare arrow collapses to. */
    private fun moveBy(
        text: String,
        sels: List<Sel>,
        key: Char,
        extend: Boolean,
        step: ((Int) -> Int)?,
        collapse: (Sel, Char) -> Int,
    ): List<Sel> = normalize(sels.map { s ->
        val nh = when (key) {
            'L' -> if (!extend && !s.empty) collapse(s, 'L') else (step?.invoke(s.head) ?: prevCp(text, s.head))
            'R' -> if (!extend && !s.empty) collapse(s, 'R') else (step?.invoke(s.head) ?: nextCp(text, s.head))
            'H' -> lineStart(text, s.head)
            else -> lineEnd(text, s.head)
        }
        if (extend) Sel(s.anchor, nh) else Sel(nh, nh)
    })

    /**
     * Where a bare Left or Right puts the caret when it collapses a selection, and the one place the direction the
     * reader pressed is decided.
     *
     * LOGICAL BY DEFAULT, AND THAT IS THE FALLBACK RATHER THAN THE ANSWER. On a line carrying right-to-left text the two
     * ends of a selection are not the left and the right of it on screen: selecting all of an Arabic line and pressing
     * Left put the caret at offset 0, which is the RIGHTMOST character of that line, so the caret moved right while the
     * key pressed was left. What "left" means there is a question only a layout can answer, so the caller that has one
     * passes [edge]: it is handed the selection's two ends and the key, and returns the offset to keep.
     */
    fun collapseTarget(s: Sel, key: Char, edge: ((Int, Int, Char) -> Int)?): Int =
        answerAt(edge?.invoke(s.start, s.end, key), if (key == 'L') s.start else s.end, s.start, s.end)

    /**
     * The rule both layout-answered caret positions obey, in one place because it is one rule: when the caller cannot
     * answer, the pure function's own answer stands ([fallback]); when it can, its answer is clamped into the range this
     * function owns, so no caller can put a caret outside the line it was moving along ([addLine]) or outside the
     * selection it was collapsing ([collapseTarget]).
     *
     * THE TWO QUESTIONS THEMSELVES ARE NOT ONE. addLine asks the layout for a position on a line the caret is not on -
     * a hit test, (reference offset, target line start) to offset - and its answer may be any offset on that line.
     * collapseTarget asks which of two offsets the reader pressed toward, and its answer must be one of the two. A
     * single signature covering both would have to be "some function of some integers", which names nothing; what they
     * genuinely share is this policy, and that is what is shared.
     */
    private fun answerAt(off: Int?, fallback: Int, lo: Int, hi: Int): Int = (off ?: fallback).coerceIn(lo, hi)

    /**
     * Caret one line down/up from the extreme existing caret, same column (clamped). Null if none.
     *
     * [target] is the caller's way of answering better than "same column" can: it is handed the reference caret's
     * offset and the target line's start offset, and returns the offset the new caret should take on that line. The
     * editor passes one that keeps the caret at the same X, because on a line carrying right-to-left text the LOGICAL
     * column and the column a reader sees are not the same number: column 3 of an Arabic line can be the fifth
     * character from the left, so a caret added "at column 3" below it lands somewhere else on screen. Without it this
     * stays pure logical movement, which is what the JVM tests and every other caller get.
     *
     * Whatever [target] answers is clamped into the target line by [answerAt], the same rule [collapseTarget] obeys, so a
     * caller cannot hand back an offset in another line or past the end of this one.
     */
    fun addLine(text: String, sels: List<Sel>, down: Boolean, target: ((Int, Int) -> Int)? = null): Sel? {
        val ref = if (down) sels.maxByOrNull { it.head } else sels.minByOrNull { it.head }
        ref ?: return null
        val ls = lineStart(text, ref.head)
        val col = ref.head - ls
        val ns: Int
        if (down) {
            val le = lineEnd(text, ref.head)
            if (le >= text.length) return null
            ns = le + 1
        } else {
            if (ls == 0) return null
            ns = lineStart(text, ls - 1)
        }
        val ne = lineEnd(text, ns)
        val at = answerAt(target?.invoke(ref.head, ns), ns + minOf(col, ne - ns), ns, ne)
        if (sels.any { it.start <= at && at <= it.end }) return null
        return Sel(at, at)
    }

    /**
     * Word movement: Ctrl+Left lands at the start of the word before [off], Ctrl+Right at the end of the word after it.
     *
     * A WORD IS A LETTER, A DIGIT, AN UNDERSCORE, OR A MARK THAT SITS ON ONE. The mark half is not decoration: an Arabic
     * letter carries its harakat as separate code points, so a word test that only asks isLetterOrDigit splits مَرْحَبً
     * into six words and Ctrl+Left walks into the middle of it. The step is the cluster step, so a caret never lands
     * between a letter and the mark written over it.
     */
    fun wordLeft(text: String, off: Int): Int {
        var i = off.coerceIn(0, text.length)
        while (i > 0 && !wordEndsAt(text, i)) i = prevCluster(text, i)
        while (i > 0 && wordEndsAt(text, i)) i = prevCluster(text, i)
        return i
    }

    /** The end of the word after [off]: the offset just past its last word character. */
    fun wordRight(text: String, off: Int): Int {
        var i = off.coerceIn(0, text.length)
        while (i < text.length && !wordStartsAt(text, i)) i = nextCluster(text, i)
        while (i < text.length && wordStartsAt(text, i)) i = nextCluster(text, i)
        return i
    }

    /**
     * The word at [off]: the run of word characters the caret is in or touches on its left, or null over whitespace.
     *
     * THE LEFT SIDE WINS when the caret sits between a word and a space, which is where a caret lands after typing a word - the
     * reader means the word they just wrote, not the space they are about to write over. A caret in the middle of a word answers
     * the whole word, so the answer does not depend on which half of it the caret happens to be in.
     */
    fun wordAt(text: String, off: Int): Pair<Int, Int>? {
        val o = off.coerceIn(0, text.length)
        // AFTER/BETWEEN WORD CHARACTERS THE LEFT SIDE WINS: walk back over the word ending before o and forward over any
        // word characters still to the right of o (a caret in the middle of a word answers the whole word).
        if (o > 0 && wordEndsAt(text, o)) {
            var a = o
            while (a > 0 && wordEndsAt(text, a)) a = prevCluster(text, a)
            var b = o
            while (b < text.length && wordStartsAt(text, b)) b = nextCluster(text, b)
            return if (b > a) a to b else null
        }
        // START OF A WORD after whitespace/punctuation: the word is to the right. wordLeft from here would walk into
        // the PREVIOUS word, which made a caret at the start of "two" answer "one" and made two such carets merge.
        if (o < text.length && wordStartsAt(text, o)) {
            var b = o
            while (b < text.length && wordStartsAt(text, b)) b = nextCluster(text, b)
            return if (b > o) o to b else null
        }
        return null
    }

    /**
     * Every non-overlapping occurrence of [needle] in [text], at most [limit] of them.
     *
     * NON-OVERLAPPING AND IN DOCUMENT ORDER, which is what the carets need: two carets on overlapping ranges are merged by
     * [normalize] and the edit would then not mean what the count said. The cap is there because a one-character needle in a
     * large file is hundreds of thousands of carets, and no editor survives that - the caller says how many it stopped at.
     */
    fun allOccurrences(text: String, needle: String, limit: Int = 500): List<Sel> {
        if (needle.isEmpty() || limit <= 0) return emptyList()
        val out = ArrayList<Sel>()
        var i = text.indexOf(needle)
        while (i >= 0 && out.size < limit) {
            out.add(Sel(i, i + needle.length))
            i = text.indexOf(needle, i + needle.length)
        }
        return out
    }

    /**
     * One caret per line the selection spans, at the first non-blank character of each line (a blank line keeps its
     * start). This is the phone's route to editing a block of lines at once: Alt+Click and Ctrl+Alt+Down build carets
     * one at a time, and a reader who has just selected four lines already said which lines they mean.
     *
     * THE LINE THE SELECTION ENDS ON IS NOT COUNTED when the selection stops exactly at its start: dragging down over
     * three lines leaves the caret at the beginning of the fourth, and a caret on that empty line would type into a
     * line the reader never selected. An empty selection answers no carets at all - there is no block to split - and
     * the caller refuses it out loud rather than moving the caret somewhere the reader did not ask for.
     */
    fun caretsPerLine(text: String, start: Int, end: Int): List<Int> {
        val s = start.coerceIn(0, text.length)
        val e = end.coerceIn(0, text.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        if (a == b) return emptyList()
        val out = ArrayList<Int>()
        var ls = lineStart(text, a)
        while (ls <= b && ls <= text.length) {
            if (!(ls == b && ls != a)) {
                var k = ls
                while (k < text.length && (text[k] == ' ' || text[k] == '\t')) k++
                out.add(k)
            }
            val next = lineEnd(text, ls)
            if (next >= text.length) break
            ls = next + 1
        }
        return out
    }

    private fun wordEndsAt(text: String, off: Int): Boolean = off > 0 && isWordCp(text.codePointBefore(off))

    private fun wordStartsAt(text: String, off: Int): Boolean = off < text.length && isWordCp(text.codePointAt(off))

    private fun isWordCp(cp: Int): Boolean =
        Character.isLetterOrDigit(cp) || cp == '_'.code || isMark(cp)

    /** Next occurrence of [needle] after the last selection, wrapping, skipping ones already selected. */
    /**
     * The occurrence of [needle] BEFORE the first selection, wrapping to the LAST one when there is none - the backward
     * half of [nextOccurrence], with the same "skip the one already selected" rule.
     *
     * `lastIndexOf` is asked from the selection's start, so a needle that begins exactly where the selection does is
     * skipped rather than answered twice; the wrap is the last occurrence in the document, which is what a reader
     * walking backwards expects when they reach the top.
     */
    fun prevOccurrence(text: String, sels: List<Sel>, needle: String): Sel? {
        if (needle.isEmpty()) return null
        val from = sels.minOf { it.start }
        var i = text.lastIndexOf(needle, from - 1)
        if (i < 0) i = text.lastIndexOf(needle)
        var guard = 0
        while (i >= 0 && guard++ < sels.size + 2) {
            val c = i
            if (sels.none { it.start == c && it.end == c + needle.length }) return Sel(c, c + needle.length)
            i = text.lastIndexOf(needle, c - 1)
        }
        return null
    }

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
