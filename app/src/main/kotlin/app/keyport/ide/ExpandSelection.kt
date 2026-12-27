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

    /** True when [candidate] contains [sel] and is not the same range: the only thing a step may do. */
    private fun grows(sel: Sel, candidate: Sel): Boolean =
        candidate.start <= sel.start && candidate.end >= sel.end && (candidate.start < sel.start || candidate.end > sel.end)
}
