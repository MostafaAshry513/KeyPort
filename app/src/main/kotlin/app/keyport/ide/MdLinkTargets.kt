package app.keyport.ide

/**
 * Every link target in a note, in the order they appear, one per line - what a reader wants when a note's references
 * have to go somewhere else: into a link checker, a reading list, a commit message or a message to a colleague.
 *
 * THE GRAMMAR IS THE ONE Check Links ALREADY USES: inline `[text](target)` and `![alt](target)`, plus the definition
 * half of a reference link (`[label]: target`), so the two commands cannot disagree about what a link is. A target
 * inside a fenced code block is NOT a link - it is code - and the fence scan is the shared [MdLineScan].
 *
 * Duplicates are dropped (a note that links the same page from three places has one target), the order is the order of
 * first appearance, and an empty list answers null so the caller can say there is nothing to copy.
 */
object MdLinkTargets {
    private val INLINE = Regex("!?\\[[^\\]]*\\]\\(([^)\\s]+)(?:\\s+\"[^\"]*\")?\\)")
    private val DEFINITION = Regex("^ {0,3}\\[([^\\]]+)\\]:\\s*(\\S+)")

    fun targets(source: String): List<String>? {
        val starts = MdLineScan.starts(source)
        val fenced = MdLineScan.fenced(source, starts)
        val out = LinkedHashSet<String>()
        for (l in starts.indices) {
            if (fenced[l]) continue
            val line = MdLineScan.body(source, starts, l)
            for (m in INLINE.findAll(line)) {
                val t = m.groupValues[1].trim()
                if (t.isNotEmpty()) out.add(t)
            }
            DEFINITION.find(line)?.let { m ->
                val t = m.groupValues[2].trim()
                if (t.isNotEmpty()) out.add(t)
            }
        }
        return if (out.isEmpty()) null else out.toList()
    }
}
