package app.keyport.ide

/**
 * The order jedi's fuzzy answer is shown in, decided here rather than by jedi's own alphabetical list.
 *
 * WHY. The completion popup asks jedi a second question only when the exact one came back empty: the user skipped a
 * letter, "os.pth" for os.path, and jedi answers 13 members for it. Those 13 arrive sorted by NAME, so the row that
 * answers "pth" starts with defpath, fpathconf, fspath and get_exec_path, and the member the user meant - path - is
 * seventh. Enter commits the first row, so the popup offers the wrong member first and the right one after six taps of
 * the arrow key. Measured against jedi 0.20.2 on this tree: "pth" answers path at index 6 of 13, and the tighter the
 * prefix the more of the list sits above it.
 *
 * WHAT IT DOES. Every candidate that contains the typed characters in order is kept, and the list is ordered by how
 * tightly the name matches:
 *   1. the width of the narrowest window of the name that holds the typed characters in order, smaller first - path
 *      holds p-t-h in 4 characters, defpath in 5, PRIO_DARWIN_THREAD in 12;
 *   2. where that window starts, earlier first - "ab" beats "aab" for the query "ab" once the widths tie;
 *   3. the shorter name first, and then alphabetical, so the order is total and two runs of the same list agree.
 *
 * WHAT IT DOES NOT DO. It does not score with [FuzzySearch]: that matcher is built for paths, and its first-character
 * and camel-hump bonuses rank PRIO_DARWIN_THREAD (125) above path (123) for the query "pth", which is the same defect
 * in the other direction. A completion candidate is a bare identifier, so the only thing that separates two of them is
 * how much of the name the match had to skip.
 *
 * It also does not touch jedi's exact answer: those names already start with the prefix, and their order is jedi's.
 */
object FuzzyCompletionRank {

    /**
     * Indices into [names], best match first. A name that does not contain [prefix] as a case-insensitive subsequence
     * is dropped, and a name that appears twice keeps its first place.
     *
     * The drop is not decoration: jedi's fuzzy rule is its own, and a caller that swaps in a different engine - or a
     * newer jedi - must not be able to put a name in the popup that the typed characters cannot produce. An empty or
     * blank prefix keeps the caller's order, because then there is nothing to match and the caller is the only one who
     * knows what the list should be.
     */
    fun order(prefix: String, names: List<String>): List<Int> {
        val p = prefix.filter { !it.isWhitespace() }.lowercase()
        if (p.isEmpty()) return names.indices.toList()
        // the window is computed once per name, not once per comparison: a sort comparator that recomputes it is the
        // same answer at a cost that grows with the log of the list
        val kept = ArrayList<IntArray>(names.size)
        val seen = HashSet<String>(names.size)
        for (i in names.indices) {
            val name = names[i]
            if (!seen.add(name)) continue
            val w = window(p, name) ?: continue
            kept.add(intArrayOf(i, w[1] - w[0] + 1, w[0]))
        }
        // ALPHABETICAL MEANS THE WAY A READER SORTS, not the way bytes do: raw order puts PathLike above pathconf
        // for the same match, and a popup that flips on a capital is a popup whose order nobody can predict.
        kept.sortWith(compareBy<IntArray> { it[1] }.thenBy { it[2] }.thenBy { names[it[0]].length }
            .thenBy { names[it[0]].lowercase() }.thenBy { names[it[0]] })
        return kept.map { it[0] }
    }

    /** The [start, end] of the narrowest window of [s] holding every character of the lower-case [p] in order, or null. */
    internal fun window(p: String, s: String): IntArray? {
        val m = p.length
        val n = s.length
        if (m == 0) return intArrayOf(0, -1)
        if (m > n) return null
        var bestStart = -1
        var bestEnd = -1
        var i = 0
        while (i < n) {
            if (lower(s[i]) != p[0]) { i++; continue }
            // the earliest end reachable from this start
            var pi = 0
            var j = i
            while (j < n) {
                if (lower(s[j]) == p[pi]) { pi++; if (pi == m) break }
                j++
            }
            if (pi < m) break // no full match from here, and none from any later start either
            // the latest start that still reaches that end: the window is now as narrow as this end allows
            var pj = m - 1
            var k = j
            while (k >= 0) {
                if (lower(s[k]) == p[pj]) { pj--; if (pj < 0) break }
                k--
            }
            val start = k
            if (bestStart < 0 || (j - start) < (bestEnd - bestStart)) { bestStart = start; bestEnd = j }
            i = start + 1
        }
        return if (bestStart < 0) null else intArrayOf(bestStart, bestEnd)
    }

    private fun lower(c: Char): Char = if (c in 'A'..'Z') c + 32 else c
}
