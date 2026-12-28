package app.keyport.ide

/**
 * fzf / VS Code quick-open style fuzzy matcher. Pure Kotlin, no Android deps.
 * Query chars must appear in order (case-insensitive, whitespace in query ignored).
 * Score rewards consecutive runs, word starts, camelCase humps and path-segment starts,
 * and penalises gaps and late first match. Optimal alignment via DP with backtracking.
 */
object FuzzySearch {
    data class Match(val index: Int, val text: String, val score: Int, val positions: List<Int>)

    private const val MATCH = 16
    private const val CONSECUTIVE = 18
    private const val WORD_START = 14
    private const val CAMEL = 12
    private const val SEGMENT_START = 18
    private const val FIRST_CHAR = 6
    private const val EXACT_CASE = 2
    private const val GAP_OPEN = 3
    private const val GAP_EXT = 1
    private const val LEAD_PEN = 1
    private const val LEAD_MAX = 8
    private const val FILENAME_BONUS = 40
    private const val NEG = Int.MIN_VALUE / 2

    private fun isSep(c: Char) = c == '/' || c == '\\' || c == '_' || c == '-' || c == '.' || c == ' ' || c == ':'

    private fun bonus(cand: String, j: Int): Int {
        if (j == 0) return WORD_START + FIRST_CHAR
        val p = cand[j - 1]
        val c = cand[j]
        return when {
            p == '/' || p == '\\' -> SEGMENT_START
            isSep(p) -> WORD_START
            p.isLowerCase() && c.isUpperCase() -> CAMEL
            p.isLetter() && c.isDigit() -> CAMEL / 2
            else -> 0
        }
    }

    fun score(query: String, candidate: String): Int? = match(query, candidate)?.first

    /**
     * WHICH MATCHER A PALETTE LIST GETS, decided by how much of it a reader can see at once.
     *
     * A short list - a device picker, a folder's children, a handful of quick fixes - is entirely on screen: `contains`
     * is faster and exact, and a fuzzy match there invents near-misses because every row is close to every query. A long
     * list - a file's symbols, a project's references - is one the reader has to search, and `contains` makes them type
     * the name exactly, which is the thing the scorer exists to stop.
     *
     * The floor is a property of the list, not of the query, so it is one function a test can pin instead of a branch
     * buried in the palette.
     */
    const val LIST_FUZZY_FLOOR = 20

    fun usesFuzzyForList(size: Int): Boolean = size > LIST_FUZZY_FLOOR

    /**
     * The order quick-open starts in when nothing has been typed yet: the files this session has been in, most recent
     * first, then the rest of the folder in the order the scan published them.
     *
     * WHY. Ctrl+P with an empty query used to list the first few paths the folder scan produced, so the top row was
     * whichever file the scanner reached first and Enter opened it. The list looked like a suggestion and was really an
     * arbitrary slice. A user opens the chord to get back to the file they were just in, and that file is knowable: the
     * app already records it.
     *
     * [recent] is in path form, most recent first. Paths that are no longer in [paths] are skipped - a file deleted or
     * outside this folder must not hold a row - and a path named twice keeps its most recent place. Returns indices into
     * [paths], at most [limit] of them.
     */
    fun recentFirst(paths: List<String>, recent: List<String>, limit: Int = 8): List<Int> {
        if (limit <= 0) return emptyList()
        val byPath = HashMap<String, Int>(paths.size)
        for (i in paths.indices) byPath.putIfAbsent(paths[i], i)
        val out = ArrayList<Int>(minOf(limit, paths.size))
        val seen = HashSet<Int>()
        for (r in recent) {
            val i = byPath[r] ?: continue
            if (!seen.add(i)) continue
            out.add(i)
            if (out.size == limit) return out
        }
        for (i in paths.indices) {
            if (i in seen) continue
            out.add(i)
            if (out.size == limit) break
        }
        return out
    }

    /** Returns (score, positions) or null when query is not a subsequence. */
    fun match(query: String, candidate: String): Pair<Int, List<Int>>? =
        matchPrepared(prepare(query), candidate)

    /**
     * THE QUERY IS PREPARED ONCE FOR A WHOLE LIST, NOT ONCE PER CANDIDATE. filter() scores every candidate on the
     * thread that asked for the list, and the old path rebuilt the query's whitespace-stripped and lower-cased forms
     * inside matchCore - twice per candidate, because match() calls matchCore once for the whole path and once for the
     * file name. With 5000 paths that is 10000 filter() allocations and 20000 lowercase() calls for one keystroke, all
     * of them over the same string. Nothing about the scoring changes: this is the same function, given a value that
     * was already computed.
     */
    private class Prepared(val q: String, val lq: String, val blank: Boolean)

    /**
     * HOW MANY TIMES A QUERY WAS PREPARED, which is the only thing about this change a test can see: the ranking is
     * identical either way, so FuzzySearchTest cannot tell the two implementations apart and neither can a device. The
     * claim is arithmetic - one whitespace strip and one lowercase per list, not two of each per candidate - so
     * FuzzySearchPrepareTest counts it for one filter() over lists of 1, 5, 50 and 500 candidates and requires 1 each,
     * because "once" and "once per candidate" agree only at one candidate.
     */
    /**
     * WHERE THE ONE LINE PER LIST BUILD GOES. FuzzySearch stays Android-free - the JVM test reads the count through this
     * same line - and the line is the only thing a device row can assert: the claim this change makes is that the query
     * is prepared ONCE for a list, and ACCEPT-FUZZY cannot see it, because the matching behaviour it asserts was the
     * same before and after. One line per filter() call, never one per candidate: "prepare" is the number the row
     * checks (it must be 1), "items" is the list size it was built for, and the prefix says which keystroke asked.
     */
    @Volatile var log: (String) -> Unit = {}

    internal var prepareCount: Int = 0
        private set

    internal fun resetPrepareCount() { prepareCount = 0 }

    private fun prepare(query: String): Prepared {
        prepareCount++
        val q = query.filter { !it.isWhitespace() }
        return Prepared(q, q.lowercase(), query.isBlank())
    }

    private fun matchPrepared(p: Prepared, candidate: String): Pair<Int, List<Int>>? {
        val full = matchCore(p, candidate) ?: return null
        if (p.blank) return full
        // whole query inside the file name: strong boost (VS Code quick-open behaviour). A candidate with no
        // separator is all file name, so it is scored the same way - applying the bonus only when a path is attached
        // ranked a bare "map.kt" 40 points below "src/map.kt" for the same prefix.
        val slash = maxOf(candidate.lastIndexOf('/'), candidate.lastIndexOf('\\'))
        val base = matchCore(p, candidate.substring(slash + 1)) ?: return full
        val s = base.first + FILENAME_BONUS
        return if (s > full.first) s to base.second.map { it + slash + 1 } else full
    }

    private fun matchCore(p: Prepared, candidate: String): Pair<Int, List<Int>>? {
        val q = p.q
        if (q.isEmpty()) return 0 to emptyList()
        val n = candidate.length
        val m = q.length
        if (m > n) return null
        val lc = candidate.lowercase().let { if (it.length == n) it else candidate }
        val lq = p.lq.let { if (it.length == m) it else q }
        // quick subsequence check
        run {
            var qi = 0
            for (ch in lc) if (qi < m && ch == lq[qi]) qi++
            if (qi < m) return null
        }
        val h = Array(m) { IntArray(n) { NEG } }
        val par = Array(m) { IntArray(n) { -1 } } // previous matched index
        for (i in 0 until m) {
            // F[p]: best of H[i-1][k]-gap for k<=p-2
            var f = NEG
            var fIdx = -1
            for (p in 0 until n) {
                if (i > 0) {
                    f = if (f > NEG) f - GAP_EXT else NEG
                    if (p >= 2 && h[i - 1][p - 2] > NEG && h[i - 1][p - 2] - GAP_OPEN > f) {
                        f = h[i - 1][p - 2] - GAP_OPEN; fIdx = p - 2
                    }
                }
                if (lc[p] != lq[i]) continue
                val b = MATCH + bonus(candidate, p) + if (q[i].isUpperCase() && candidate[p] == q[i]) EXACT_CASE else 0
                if (i == 0) {
                    h[0][p] = b - minOf(p, LEAD_MAX) * LEAD_PEN
                } else {
                    var best = NEG
                    var from = -1
                    if (p >= 1 && h[i - 1][p - 1] > NEG) {
                        best = h[i - 1][p - 1] + CONSECUTIVE; from = p - 1
                    }
                    if (f > best) { best = f; from = fIdx }
                    if (best > NEG) { h[i][p] = best + b; par[i][p] = from }
                }
            }
        }
        var bestEnd = -1
        var bestScore = NEG
        for (p in 0 until n) if (h[m - 1][p] > bestScore) { bestScore = h[m - 1][p]; bestEnd = p }
        if (bestEnd < 0) return null
        val pos = IntArray(m)
        var p = bestEnd
        for (i in m - 1 downTo 0) { pos[i] = p; p = par[i][p] }
        // prefer shorter candidates slightly; filename-match bonus
        return (bestScore - n / 8) to pos.toList()
    }

    fun filter(query: String, candidates: List<String>, limit: Int, recent: List<String> = emptyList()): List<Match> {
        if (limit <= 0) return emptyList()
        val preparedBefore = prepareCount
        val p = prepare(query)
        // A BLANK QUERY IS NOT A SEARCH, AND IT IS NOT A LENGTH CONTEST EITHER. Every candidate scored 0, so the sort
        // below decided the list by text length and the shortest path came first: on the remote file palette, which
        // passes its query straight here, Ctrl+P listed the ten shortest paths in the folder and Enter opened one of
        // them - the same "arbitrary slice that reads as a suggestion" the local palette was fixed for, left standing
        // in the one place nobody looked. An empty query now answers the candidates in the order the caller published
        // them, which is the scan order for a remote folder and the recent-first order wherever a caller has one.
        if (p.blank) {
            // THE LIST BUILD IS LOGGED ON BOTH PATHS: 0084's line says how many times the query was prepared for one
            // build, and a blank query builds a list too. Returning before the log would leave the one query a user
            // types most often - none - as the only one with no line.
            val asGiven = candidates.withIndex().take(limit).map { Match(it.index, it.value, 0, emptyList()) }
            log("fuzzy: prepare=${prepareCount - preparedBefore} items=${candidates.size} prefix='${query.take(24)}'")
            return asGiven
        }
        val out = ArrayList<Match>()
        for ((i, c) in candidates.withIndex()) {
            val r = matchPrepared(p, c) ?: continue
            out.add(Match(i, c, r.first, r.second))
        }
        // A TIE IS BROKEN BY RECENCY BEFORE LENGTH, because two files of the same name in different folders score the same and the
        // shorter path is not the one the reader was in a minute ago. Only a genuine tie is affected: score still decides first, and a
        // candidate that is not in the recent list ranks after every one that is.
        val rank = HashMap<String, Int>(recent.size)
        for ((i, p) in recent.withIndex()) rank.putIfAbsent(p, i)
        out.sortWith(
            compareByDescending<Match> { it.score }
                .thenBy { rank[it.text] ?: Int.MAX_VALUE }
                .thenBy { it.text.length }
                .thenBy { it.index },
        )
        log("fuzzy: prepare=${prepareCount - preparedBefore} items=${candidates.size} prefix='${query.take(24)}'")
        return if (out.size > limit) out.subList(0, limit).toList() else out
    }
}
