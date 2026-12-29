package app.keyport.ide

/**
 * Where a completion commit starts and ends, as arithmetic rather than as two lines inside an Android callback.
 *
 * THE TWO PROPERTIES THAT MAKE COMPLETION SAFE TO APPLY WITHOUT A VERSION GUARD, and neither is visible to a test while
 * it lives inside performCompletion(CodeEditor, Content, ...):
 *
 * 1. THE INSERT IS RELATIVE TO THE CARET. The start is column - prefixLength, computed from the caret the commit is
 *    applied at and the length the answer said it replaces - never an absolute range carried by the answer. A stale
 *    answer can therefore insert the wrong TEXT, but it cannot insert it somewhere else in the buffer.
 * 2. THE OVERTYPE TAIL IS RE-CHECKED AGAINST THE LIVE LINE. Before the end moves past the caret to swallow the rest of
 *    an identifier, the characters that would be swallowed are compared with the commit text at the caret. A buffer
 *    that moved under the answer fails that comparison and the tail is left alone.
 *
 * Both were one-line changes away from being removed and no test could see either. This file is what lets a test see
 * them: no Android imports, so it runs on a bare JVM.
 */
internal object TailInsert {

    /** Where the commit starts: the caret, less the prefix the answer said it replaces. */
    fun start(column: Int, prefixLength: Int): Int = column - prefixLength

    /**
     * Where the commit ends: the caret, plus the identifier tail that is actually there in the live line.
     *
     * [tailEnd] is the answer's own idea of where the replaced range ends. It is a ceiling on how far the overtype may
     * reach, never a position: what decides is whether the live line still carries the commit's tail at the caret.
     */
    fun end(lineText: String, column: Int, commit: String, prefixLength: Int, tailEnd: Int): Int {
        if (tailEnd <= column) return column
        val tail = commit.substring(prefixLength.coerceAtMost(commit.length))
        val want = tail.length.coerceAtMost(lineText.length - column).coerceAtMost(tailEnd - column)
        if (want > 0 && lineText.regionMatches(column, tail, 0, want)) return column + want
        return column
    }
}
