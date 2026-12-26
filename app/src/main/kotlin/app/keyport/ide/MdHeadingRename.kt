package app.keyport.ide

/**
 * RENAME A HEADING AND KEEP EVERY LINK TO IT ALIVE.
 *
 * A contents list is only half the job: the moment a heading's text changes, every `](#old-anchor)` in the document points
 * at nothing, and the reader finds out by tapping a link that does not move. This renames the heading and rewrites the
 * fragments that named it, in one edit.
 *
 * THE ANCHORS ARE THE PREVIEW'S ([MdAnchors.anchors]), so "which fragment did this heading have" and "which fragment does
 * it have now" are answered by the same function that resolves them. A rename computed against a second slug rule would
 * leave links that look rewritten and resolve to nothing.
 *
 * IT REFUSES WHEN THE RENAME WOULD RENUMBER SOMEBODY ELSE. Anchors are numbered per duplicate: renaming a heading to a
 * text another heading already uses shifts that heading's anchor to `-1`, and every link to it breaks - links this
 * function would not have touched, because they never named the heading being renamed. That is a bigger change than the
 * reader asked for, so it is refused with the count and the reason rather than performed quietly.
 */
object MdHeadingRename {

    data class Result(val text: String, val changed: Boolean, val reason: String, val linksRewritten: Int)

    private val ATX = Regex("^(#{1,6})[ \\t]+(.*?)[ \\t]*$")

    fun rename(source: String, line: Int, newText: String): Result {
        val lines = source.split('\n').toMutableList()
        if (line < 0 || line >= lines.size) return Result(source, false, "the caret is not on a line of this document", 0)
        val m = ATX.find(lines[line]) ?: return Result(source, false, "line ${line + 1} is not an ATX heading (## Text)", 0)
        val hashes = m.groupValues[1]
        val oldText = m.groupValues[2].trim()
        val clean = newText.trim().replace('\n', ' ')
        if (clean.isEmpty()) return Result(source, false, "the new heading text is empty", 0)
        if (clean == oldText) return Result(source, false, "the heading already reads that", 0)

        // The heading's index among the document's headings, so the anchors can be taken from the same list the preview
        // builds. The parse is the source of the list; the line is how the caller named the heading.
        val headings = Markdown.parse(source).filterIsInstance<MdBlock.Heading>()
        val texts = headings.map { Markdown.plainText(it.spans).trim() }
        val oldAnchors = MdAnchors.anchors(texts)
        // The line scan is what maps a source line to a heading: setext headings are parsed but carry no line, and a
        // heading the scan cannot place is one this function refuses rather than guesses at.
        val atxLines = lines.indices.filter { ATX.matches(lines[it]) }
        val index = atxLines.indexOf(line)
        if (index < 0 || index >= texts.size || texts[index] != oldText) {
            return Result(source, false, "this heading is not one the parser placed, so its anchor cannot be named", 0)
        }
        val oldAnchor = oldAnchors[index]

        val renamed = ArrayList(texts)
        renamed[index] = clean
        val newAnchors = MdAnchors.anchors(renamed)
        val moved = renamed.indices.count { it != index && oldAnchors[it] != newAnchors[it] }
        if (moved > 0) {
            return Result(source, false, "renaming to '$clean' would renumber $moved other heading(s), and the links to those would break too", 0)
        }
        val newAnchor = newAnchors[index]

        lines[line] = hashes + " " + clean
        var out = lines.joinToString("\n")
        var rewritten = 0
        if (newAnchor != oldAnchor) {
            val needle = "](#" + oldAnchor + ")"
            val replacement = "](#" + newAnchor + ")"
            var at = out.indexOf(needle)
            while (at >= 0) {
                out = out.substring(0, at) + replacement + out.substring(at + needle.length)
                rewritten++
                at = out.indexOf(needle, at + replacement.length)
            }
        }
        return Result(
            out, out != source,
            if (rewritten == 0) "renamed" else "renamed and rewrote $rewritten link(s)",
            rewritten,
        )
    }
}
