package app.keyport.ide

/**
 * Edit: Expand Selection - grow the selection to the next thing that contains it.
 *
 * Selecting a word, then the call it sits in, then the line, then the whole document is the one selection gesture that works
 * the same on a phone as on a keyboard, and the app had only its bracket step (Ctrl+Alt+]). Pressing one command repeatedly is
 * easier to reach than dragging handles, and it composes: the four steps below are ordered by what contains what, so a reader
 * who overshoots presses the opposite command (shrink) rather than starting over.
 *
 * EACH STEP MUST BE STRICTLY BIGGER THAN WHAT IT IS REPLACING. A bracket pair the selection already covers, or a word the
 * caret is already selecting, is not a step - without that rule the command would either do nothing or oscillate, and a key that
 * looks dead is worse than one that stops.
 *
 * THE STEPS ARE THE LANGUAGE'S OWN: the word comes from [MultiOps.wordAt] (so an Arabic word with harakat is one word), the
 * bracket pair from [BracketTools.selectEnclosing] with the same comment mask the bracket command uses, and the line/document
 * steps are just offsets. Nothing here decides what a bracket is; it asks the code that already answers that.
 */
object ExpandSelection {
    /** The next selection around [sel] in [text], or null when it already covers the whole document. */
    fun next(text: String, sel: Sel, mask: BooleanArray? = null): Sel? {
        val a = sel.start.coerceIn(0, text.length)
        val b = sel.end.coerceIn(0, text.length)
        val current = Sel(a, b)

        // 1. The word the caret or the selection starts in.
        val word = MultiOps.wordAt(text, if (current.empty) a else a)?.let { Sel(it.first, it.second) }
        if (word != null && grows(current, word)) return word

        // 2. The innermost bracket pair around it, as the bracket command would take it.
        val m = mask ?: BracketTools.codeMask(text)
        BracketTools.selectEnclosing(text, a, b, m)?.let { (o, c) -> if (grows(current, Sel(o, c))) return Sel(o, c) }

        // 3. The whole line(s) it touches, without the trailing newline.
        val lineFrom = MultiOps.lineStart(text, a)
        val lineTo = MultiOps.lineEnd(text, b)
        if (grows(current, Sel(lineFrom, lineTo))) return Sel(lineFrom, lineTo)

        // 4. Everything.
        val all = Sel(0, text.length)
        return if (grows(current, all)) all else null
    }

    /**
     * Edit: Shrink Selection - the step back down the same ladder, for a reader who grew one step too far.
     *
     * IT IS THE LARGEST THING THE LADDER HAS THAT IS STILL SMALLER than the current selection and is either inside it or under
     * the caret, so pressing it after an overshoot lands on the step that was there before rather than somewhere new - and a
     * range grown by hand, which the ladder never had, still shrinks to something the caret is in. When nothing is smaller, the
     * selection collapses to the caret - the bottom of the ladder - and the press after that answers null, which is the signal
     * that there is nothing left to give back.
     */
    fun previous(text: String, sel: Sel, mask: BooleanArray? = null): Sel? {
        if (sel.empty) return null
        val head = sel.head.coerceIn(0, text.length)
        val m = mask ?: BracketTools.codeMask(text)
        val candidates = ArrayList<Sel>(4)
        // THE WORD IS LOOKED FOR AT THE CARET AND JUST INSIDE IT. After growing into a bracket pair the caret sits on the closing
        // bracket, where there is no word at all - so the word the reader came through would be unreachable from the step above
        // it. Looking one character back finds the word the pair holds, which is the step the ladder climbed through.
        (MultiOps.wordAt(text, head) ?: if (head > 0) MultiOps.wordAt(text, head - 1) else null)
            ?.let { candidates.add(Sel(it.first, it.second)) }
        // THE PAIR AROUND THE CARET, not around the whole selection: this is the shrink direction, and the pair being looked for
        // is the one the selection is in.
        BracketTools.selectEnclosing(text, head, head, m)?.let { (o, c) -> candidates.add(Sel(o, c)) }
        candidates.add(Sel(MultiOps.lineStart(text, head), MultiOps.lineEnd(text, head)))
        candidates.add(Sel(0, text.length))
        // SMALLER, AND EITHER INSIDE THE OLD SELECTION OR UNDER THE CARET. Inside alone misses the step a reader grew by hand
        // (a range the ladder never had); under the caret alone misses the step back from a bracket pair, whose closing bracket
        // is where the caret sits after growing into it, so the word inside it is not "under the caret" at all. Together they
        // walk down the same ladder the grow step climbs, whichever end the caret is on.
        return candidates
            .filter { c ->
                val inside = c.start >= sel.start && c.end <= sel.end
                val underCaret = c.start <= head && head <= c.end
                (inside || underCaret) && (c.end - c.start) < (sel.end - sel.start)
            }
            .maxByOrNull { it.end - it.start }
            ?: Sel(head, head)
    }

    /** True when [candidate] contains [sel] and is not the same range: the only thing a step may do. */
    private fun grows(sel: Sel, candidate: Sel): Boolean =
        candidate.start <= sel.start && candidate.end >= sel.end && (candidate.start < sel.start || candidate.end > sel.end)
}
