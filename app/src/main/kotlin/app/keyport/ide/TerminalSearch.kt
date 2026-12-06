package app.keyport.ide

/**
 * Counting behind the scrollback-search hint: which occurrence of the needle a hit is, and how many
 * occurrences the scrollback holds. Pure Kotlin so the hint's numbers can be checked on the JVM; the
 * terminal itself is a canvas and cannot be asserted on a device.
 */
object TerminalSearch {
    /**
     * [rows] is the scrollback, index 0 the top of the transcript. [hitRow] and [hitCol] are where the
     * search landed. Returns (ordinal of the hit, total occurrences); (0, 0) for an empty needle.
     */
    fun ordinal(rows: List<String>, needle: String, hitRow: Int, hitCol: Int): Pair<Int, Int> {
        if (needle.isEmpty()) return 0 to 0
        var before = 0
        var all = 0
        for ((r, s) in rows.withIndex()) {
            var i = s.indexOf(needle, 0, ignoreCase = true)
            while (i >= 0) {
                all++
                if (r < hitRow || (r == hitRow && i < hitCol)) before++
                i = s.indexOf(needle, i + 1, ignoreCase = true)
            }
        }
        return (before + 1) to all
    }
}
