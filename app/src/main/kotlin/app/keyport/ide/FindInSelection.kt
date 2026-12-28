package app.keyport.ide

/**
 * Find a match INSIDE a selected range of the buffer, the one-shot sibling of the find bar's whole-document search.
 *
 * The range is absolute offsets [start, end) captured when the query was first run; [from] is where the scan starts
 * (normally the end of the match just selected) and wraps to the start of the range when nothing is at/after it. The
 * found offsets are absolute in the same text again, with the match index/count and truncation flag from [FindIndex].
 * A range that is empty/invalid in [text] answers null; callers say no match rather than jumping outside the range.
 */
object FindInSelection {
    data class Hit(val start: Int, val end: Int, val index: Int, val count: Int, val truncated: Boolean)

    fun next(text: String, start: Int, end: Int, query: String, regex: Boolean, ignoreCase: Boolean, from: Int): Hit? {
        if (query.isEmpty() || start < 0 || end > text.length || start >= end) return null
        val scope = text.substring(start, end)
        val rel = (from - start).coerceIn(0, scope.length)
        val r = FindIndex.firstAtOrAfter(scope, query, regex, ignoreCase, rel)
            ?: FindIndex.firstAtOrAfter(scope, query, regex, ignoreCase, 0)
            ?: return null
        return Hit(start + r.start, start + r.end, r.index, r.count, r.truncated)
    }

    /**
     * The previous match in the same range: the last non-empty match whose start is strictly before [from] (the
     * start of the match just selected), wrapping to the LAST match in the range when nothing is before [from].
     * Same pattern/case rules as [next], same Hit shape; invalid range/query or no match answer null.
     */
    fun prev(text: String, start: Int, end: Int, query: String, regex: Boolean, ignoreCase: Boolean, from: Int): Hit? {
        if (query.isEmpty() || start < 0 || end > text.length || start >= end) return null
        val scope = text.substring(start, end)
        val rel = (from - start).coerceIn(0, scope.length)
        val opts = if (ignoreCase) setOf(RegexOption.IGNORE_CASE) else emptySet()
        val re = try { Regex(if (regex) query else Regex.escape(query), opts) } catch (e: Exception) { return null }
        var chosenStart = -1
        var chosenEnd = -1
        var chosenIndex = -1
        var lastStart = -1
        var lastEnd = -1
        var lastIndex = -1
        var count = 0
        for (m in re.findAll(scope)) {
            if (m.range.last < m.range.first) continue
            if (m.range.first < rel) {
                chosenStart = m.range.first
                chosenEnd = m.range.last + 1
                chosenIndex = count
            }
            lastStart = m.range.first
            lastEnd = m.range.last + 1
            lastIndex = count
            count++
        }
        if (count == 0) return null
        if (chosenStart < 0) { chosenStart = lastStart; chosenEnd = lastEnd; chosenIndex = lastIndex }
        return Hit(start + chosenStart, start + chosenEnd, chosenIndex, count, false)
    }
}
