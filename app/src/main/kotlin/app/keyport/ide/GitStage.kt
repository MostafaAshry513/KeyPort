package app.keyport.ide

/**
 * Line-level staging: what the index should hold when only SOME of a change block's lines are staged.
 *
 * The pane stages a block at a time today, and a block is one contiguous change run, so a debug print written inside
 * the same run as a real fix forces the reader to stage both or edit the file by hand. This builds the content the
 * index should hold after the marked lines alone are staged, and [GitRemote.stageLines] writes it with
 * `git hash-object` + `git update-index` - no patch geometry, so the only thing that can be wrong is this function,
 * which is pure and tested on real texts.
 *
 * THE RULE, stated once: every byte of the result comes from [base] (what the index holds now) except the marked
 * added lines, which come from [work], and the marked removed lines, which are dropped. A line nobody marked cannot
 * move, and a mark for a line the diff does not have changes nothing - so a stale mark is harmless rather than a
 * wrong stage.
 */
object GitStage {
    /**
     * [base] is the index text ("" for a path git has never seen), [work] is the working-tree text. Line numbers are
     * 1-based and are the ones the pane draws: an added row carries its new-file number, a removed row its old-file
     * number.
     *
     * Line endings come from [base], because that is the convention the index already holds; a path git has never seen
     * has no convention of its own and takes [work]'s. A final newline is kept or dropped according to the side the
     * last surviving line came from, so staging nothing returns [base] byte for byte and staging every line returns
     * [work] byte for byte on a file whose two sides share a line ending.
     */
    fun stagedContent(base: String, work: String, addedLines: Set<Int>, removedLines: Set<Int>): String {
        val (oldLines, oldEol) = WorkingDiffBuilder.split(base)
        val (newLines, newEol) = WorkingDiffBuilder.split(work)
        val hunks = LineDiff.hunks(oldLines, newLines)
        // No changed line means nothing to mark: an unchanged file, or one whose only difference is its final newline,
        // which no row can carry a mark for.
        if (hunks.isEmpty()) return base
        val eol = if (base.contains("\r\n")) "\r\n" else if (base.isEmpty() && work.contains("\r\n")) "\r\n" else "\n"
        val out = ArrayList<String>()
        var lastFromWork = false
        var cursor = 0
        var delta = 0   // oldCount - newCount over the blocks already walked: old index = new index + delta
        for (h in hunks) {
            val newStart0 = h.newStart - 1
            while (cursor < newStart0) {
                out.add(oldLines.getOrElse(cursor + delta) { newLines.getOrElse(cursor) { "" } })
                lastFromWork = false
                cursor++
            }
            val oldStart0 = newStart0 + delta
            for (t in 0 until h.oldCount) {
                val oi = oldStart0 + t
                if ((oi + 1) !in removedLines) {
                    out.add(oldLines.getOrElse(oi) { "" })
                    lastFromWork = false
                }
            }
            for (t in 0 until h.newCount) {
                val ni = newStart0 + t
                if ((ni + 1) in addedLines) {
                    out.add(newLines.getOrElse(ni) { "" })
                    lastFromWork = true
                }
            }
            delta += h.oldCount - h.newCount
            cursor = newStart0 + h.newCount
        }
        while (cursor < newLines.size) {
            out.add(oldLines.getOrElse(cursor + delta) { newLines.getOrElse(cursor) { "" } })
            lastFromWork = false
            cursor++
        }
        if (out.isEmpty()) return ""
        val trailing = if (lastFromWork) newEol else oldEol
        return out.joinToString(eol) + if (trailing) eol else ""
    }
}
