package app.keyport.ide

/**
 * A TABLE OF CONTENTS FOR A MARKDOWN DOCUMENT: the list, its anchors, and where it goes.
 *
 * Writing one by hand is the chore this exists for - every heading copied, every anchor spelled the way the renderer
 * spells it, and re-done whenever a heading changes. The anchors here come from [MdAnchors.slug] and from the same
 * duplicate rule [MdAnchors.find] matches against, so a link this builds is a link the preview resolves: a contents list
 * whose anchors are computed a second way is a list of dead links that looks correct in the source.
 *
 * THE BLOCK IS MARKED, AND MARKED BLOCKS ARE UPDATED RATHER THAN DUPLICATED. The first insert writes
 * `<!-- toc -->` ... `<!-- /toc -->`; a later run replaces what is between those markers and nothing else, so a second
 * press updates the list instead of stacking a second one under the first. A document with no markers gets the block
 * after its first level-one heading, or at the top when it has none - never inside a paragraph, and never after the whole
 * document.
 *
 * IT REFUSES RATHER THAN GUESSES, like the other writers in this tree: fewer than two headings is not a contents list, and
 * a document whose markers are unbalanced is left alone with the reason, because replacing between a start marker and a
 * missing end marker would eat the document.
 */
object MdToc {

    data class Result(val text: String, val changed: Boolean, val reason: String, val entries: Int)

    private const val OPEN = "<!-- toc -->"
    private const val CLOSE = "<!-- /toc -->"

    /** The list itself: one link per heading, indented two spaces per level below the shallowest heading. */
    fun list(headings: List<Pair<Int, String>>): String {
        if (headings.isEmpty()) return ""
        val min = headings.minOf { it.first }
        // THE PREVIEW'S OWN ANCHORS, from MdAnchors: the same function find() resolves fragments against, so a link
        // written here is a link the preview resolves rather than a second rule that agrees today.
        val anchors = MdAnchors.anchors(headings.map { it.second })
        return headings.mapIndexed { i, (level, text) ->
            "  ".repeat((level - min).coerceAtLeast(0)) + "- [" + escape(text) + "](#" + anchors[i] + ")"
        }.joinToString("\n") + "\n"
    }

    /** `[` and `]` end a link's text early, so they are escaped; a backslash is escaped first so it cannot escape them. */
    private fun escape(s: String): String = s.replace("\\", "\\\\").replace("[", "\\[").replace("]", "\\]")

    fun build(source: String): Result {
        val headings = Markdown.parse(source).filterIsInstance<MdBlock.Heading>()
            .map { it.level to Markdown.plainText(it.spans).trim() }
            .filter { it.second.isNotEmpty() }
        if (headings.size < 2) {
            return Result(source, false, "the document has ${headings.size} heading(s), and a contents list needs at least two", 0)
        }
        val block = OPEN + "\n" + list(headings) + CLOSE + "\n"

        val openAt = source.indexOf(OPEN)
        val closeAt = source.indexOf(CLOSE)
        if (openAt >= 0 || closeAt >= 0) {
            if (openAt < 0 || closeAt < openAt) {
                return Result(source, false, "the document has one table-of-contents marker and not the other, so replacing between them would eat the document", 0)
            }
            val after = closeAt + CLOSE.length
            val tail = source.substring(after).removePrefix("\n")
            val text = source.substring(0, openAt) + block + tail
            return Result(text, text != source, if (text == source) "already up to date" else "updated", headings.size)
        }

        // No markers: go after the first level-one heading, which is where a title's contents belong. The scan is the
        // line scan and not the parse because the parse does not carry line numbers; an ATX `# Title` and a setext title
        // are both found here, and when neither is (a document that opens with ##), the block goes at the top.
        val lines = source.split('\n')
        var insertAfter = -1
        for (i in lines.indices) {
            val t = lines[i].trimEnd()
            if (t.startsWith("# ")) { insertAfter = i; break }
            if (i + 1 < lines.size && t.isNotEmpty() && lines[i + 1].trimEnd().all { it == '=' } && lines[i + 1].trimEnd().length >= 2) { insertAfter = i + 1; break }
        }
        val text = if (insertAfter < 0) block + "\n" + source
        else {
            val head = lines.subList(0, insertAfter + 1).joinToString("\n")
            val rest = lines.subList(insertAfter + 1, lines.size).joinToString("\n").removePrefix("\n")
            head + "\n\n" + block + (if (rest.isEmpty()) "" else "\n" + rest)
        }
        return Result(text, text != source, "inserted", headings.size)
    }
}
