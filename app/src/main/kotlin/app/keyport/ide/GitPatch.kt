package app.keyport.ide

/**
 * A unified diff cut down to the hunks a caller asks for, so `git apply --cached` can stage one hunk of a file and
 * leave the rest in the working tree. Pure: no Android, no process, no file system, so it is tested on real patch
 * text and on real repositories.
 *
 * A hunk starts at a line beginning `@@ -`. Nothing else inside a diff starts that way: a context line begins with a
 * space, an added line with `+`, a removed line with `-`, and git writes `\ No newline at end of file` with a
 * backslash. Everything before the first hunk is the file preamble and has to travel with any hunk, or `git apply`
 * cannot tell which file the patch is for.
 */
object GitPatch {
    /** One hunk: its `@@` line and the body lines under it, in order, without line endings. */
    data class Hunk(val header: String, val body: List<String>)

    /** The lines before the first hunk: `diff --git`, `index`, `---`, `+++`, and any mode or binary lines. */
    fun preamble(diff: String): List<String> {
        val out = ArrayList<String>()
        for (l in diff.lines()) {
            if (l.startsWith("@@ -")) break
            out.add(l)
        }
        return out
    }

    /** Every hunk in [diff], in the order git wrote them, numbered from zero. */
    fun hunks(diff: String): List<Hunk> {
        val out = ArrayList<Hunk>()
        var header: String? = null
        var body = ArrayList<String>()
        for (l in diff.lines()) {
            if (l.startsWith("@@ -")) {
                header?.let { out.add(Hunk(it, body)) }
                header = l
                body = ArrayList()
            } else if (header != null) {
                body.add(l)
            }
        }
        header?.let { out.add(Hunk(it, body)) }
        return out
    }

    /**
     * True when a path needs `git add -N` before its change blocks can be listed: it is in neither the index nor HEAD,
     * which is the one case `git diff` answers with nothing at all. Pure, because "is this file new" is the whole fix and
     * a wrong answer here either stages a file the reader was not looking at or leaves a real new file unstageable.
     */
    fun needsIntentAdd(hasIndexEntry: Boolean, hasHeadEntry: Boolean): Boolean = !hasIndexEntry && !hasHeadEntry

    /**
     * Which hunk of a `git diff -U0` a new-file line belongs to, for the pane that stages the block under the view.
     *
     * A hunk covers the new lines [GitHunk.newStart] to `newStart + newCount - 1`; a deletion-only hunk has no new
     * lines and [GitParse.parseHunks] reports the line the deleted text sat after, so it matches that one line.
     * Null when no hunk covers [newLine]: the caller then says so and stages nothing, because the wrong answer here
     * stages a change the reader was not looking at.
     */
    fun hunkIndexForNewLine(hunks: List<GitHunk>, newLine: Int): Int? =
        hunks.indexOfFirst { h ->
            if (h.newCount <= 0) newLine == h.newStart else newLine >= h.newStart && newLine <= h.newStart + h.newCount - 1
        }.takeIf { it >= 0 }

    /**
     * [diff] cut to the hunks whose zero-based index is in [indices], preamble kept and hunk headers unchanged: git
     * finds each hunk by its own context, so the line numbers of the omitted hunks do not have to be recomputed.
     * Returns "" when the diff has no such hunk, which a caller must treat as "nothing to apply", never as "apply
     * everything" - that distinction is the whole difference between staging one hunk and staging the file.
     */
    fun select(diff: String, indices: Set<Int>): String {
        val hs = hunks(diff)
        if (hs.isEmpty()) return ""
        val chosen = hs.withIndex().filter { it.index in indices }.map { it.value }
        if (chosen.isEmpty()) return ""
        val sb = StringBuilder()
        for (l in preamble(diff)) {
            if (l.isEmpty() && sb.isEmpty()) continue
            sb.append(l).append('\n')
        }
        for (h in chosen) {
            sb.append(h.header).append('\n')
            for (b in h.body) sb.append(b).append('\n')
        }
        return sb.toString()
    }
}
