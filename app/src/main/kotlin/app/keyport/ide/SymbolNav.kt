package app.keyport.ide

/**
 * The next or previous symbol in a file, for jumping between functions and classes the way the outline lists them.
 *
 * The outline is a list a reader scrolls; stepping through it from the caret is what a desktop editor does with a chord,
 * and on a phone the list is the only route - open it, read, tap, repeat. The symbols come from [SymbolOutline], the
 * same extractor the list uses, so the step and the list cannot disagree about what a symbol is.
 *
 * The step does not wrap: past the last symbol there is nothing, so the caller says so instead of jumping to the top of
 * the file. A symbol on the caret's own line is not "next" - the step moves to a DIFFERENT line, so pressing it twice
 * moves twice.
 */
object SymbolNav {
    fun step(symbols: List<Symbol>, line: Int, forward: Boolean): Symbol? {
        if (symbols.isEmpty()) return null
        val sorted = symbols.sortedWith(compareBy({ it.line }, { it.level }))
        return if (forward) sorted.firstOrNull { it.line > line }
        else sorted.lastOrNull { it.line < line }
    }
}
