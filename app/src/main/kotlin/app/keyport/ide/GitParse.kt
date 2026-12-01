package app.keyport.ide

/** Pure parsers for git output (no Android, no SSH) so they can be JVM tested. */
data class GitBranch(val name: String, val current: Boolean, val remote: Boolean)
data class GitHunk(val newStart: Int, val newCount: Int, val oldCount: Int) {
    /** a = added lines, d = deleted at a point, c = changed lines. */
    val kind: Char get() = if (oldCount == 0) 'a' else if (newCount == 0) 'd' else 'c'
}
data class GitBlame(val hash: String, val author: String, val date: String, val summary: String)

object GitParse {
    /** Output of `git branch -a --format=%(HEAD)%x1f%(refname:short)`. */
    fun parseBranches(raw: String): List<GitBranch> =
        raw.lines().mapNotNull { l ->
            val f = l.split('\u001f')
            if (f.size < 2 || f[1].isBlank()) return@mapNotNull null
            val n = f[1].trim()
            if (n.endsWith("/HEAD") || n.startsWith("(")) return@mapNotNull null
            GitBranch(n, f[0].trim() == "*", n.contains('/') && n.substringBefore('/') in setOf("origin", "upstream"))
        }

    private val hunkRe = Regex("""^@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@""")

    /** Output of `git diff -U0`: one entry per hunk, line numbers in the new file. */
    fun parseHunks(raw: String): List<GitHunk> =
        raw.lines().mapNotNull { l ->
            val m = hunkRe.find(l) ?: return@mapNotNull null
            val oc = m.groupValues[1].ifEmpty { "1" }.toIntOrNull() ?: 1
            val ns = m.groupValues[2].toIntOrNull() ?: return@mapNotNull null
            val nc = m.groupValues[3].ifEmpty { "1" }.toIntOrNull() ?: 1
            GitHunk(if (nc == 0) ns + 1 else ns, nc, oc)
        }

    /** Output of `git blame --porcelain -L n,n -- file` (single line). */
    fun parseBlame(raw: String): GitBlame? {
        val lines = raw.lines()
        val head = lines.firstOrNull() ?: return null
        val hash = head.substringBefore(' ')
        if (hash.length < 7 || !hash.all { it.isLetterOrDigit() }) return null
        var author = ""; var time = 0L; var summary = ""
        for (l in lines) {
            when {
                l.startsWith("author ") -> author = l.substring(7)
                l.startsWith("author-time ") -> time = l.substring(12).trim().toLongOrNull() ?: 0L
                l.startsWith("summary ") -> summary = l.substring(8)
            }
        }
        if (hash.all { it == '0' }) return GitBlame(hash.take(8), "You", "", "Not committed yet")
        return GitBlame(hash.take(8), author, if (time > 0) java.time.LocalDate.ofEpochDay(time / 86400).toString() else "", summary)
    }
}
