package app.keyport.ide

/**
 * Line diff between a base text (git HEAD) and the buffer, as [GitHunk]s with the same meaning `git diff -U0` gives:
 * newStart is 1-based; a pure deletion has newCount 0 and newStart = the line that now follows the deleted block.
 * Prefix and suffix are trimmed first, then an LCS on the middle. Past [MAX_CELLS] the middle is one changed hunk.
 */
object LineDiff {
    private const val MAX_CELLS = 4_000_000L

    fun hunks(old: List<String>, new: List<String>): List<GitHunk> {
        var p = 0
        while (p < old.size && p < new.size && old[p] == new[p]) p++
        var s = 0
        while (s < old.size - p && s < new.size - p && old[old.size - 1 - s] == new[new.size - 1 - s]) s++
        val a = old.subList(p, old.size - s)
        val b = new.subList(p, new.size - s)
        if (a.isEmpty() && b.isEmpty()) return emptyList()
        if (a.isEmpty() || b.isEmpty() || a.size.toLong() * b.size > MAX_CELLS) return listOf(hunk(p, a.size, b.size))
        val n = a.size; val m = b.size
        val lcs = Array(n + 1) { IntArray(m + 1) }
        for (i in n - 1 downTo 0) for (j in m - 1 downTo 0)
            lcs[i][j] = if (a[i] == b[j]) lcs[i + 1][j + 1] + 1 else maxOf(lcs[i + 1][j], lcs[i][j + 1])
        val out = ArrayList<GitHunk>()
        var i = 0; var j = 0
        while (i < n || j < m) {
            if (i < n && j < m && a[i] == b[j]) { i++; j++; continue }
            val si = i; val sj = j
            while ((i < n || j < m) && !(i < n && j < m && a[i] == b[j])) {
                if (j < m && (i >= n || lcs[i][j + 1] >= lcs[i + 1][j])) j++ else i++
            }
            out.add(hunk(p + sj, i - si, j - sj))
        }
        return out
    }

    private fun hunk(newIndex: Int, oldCount: Int, newCount: Int) = GitHunk(newStart = newIndex + 1, newCount = newCount, oldCount = oldCount)
}

/** Splits text into lines the way the editor holds them: CRLF and lone CR become LF first, so a CRLF file in git does not show every line changed. */
object GitBaseText {
    fun lines(text: String): List<String> = text.replace("\r\n", "\n").replace('\r', '\n').split("\n")
}
