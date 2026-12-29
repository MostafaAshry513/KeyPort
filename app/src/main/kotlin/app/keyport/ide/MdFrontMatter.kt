package app.keyport.ide

/**
 * HOW MANY LINES A YAML FRONT-MATTER BLOCK TAKES OFF THE TOP OF A DOCUMENT.
 *
 * A note that opens with `---` and a few `key: value` lines used to parse as a document: the opening `---` became a
 * thematic break, and the closing `---` became a SETEXT UNDERLINE under the YAML, so `title: Note` and `tags: [a, b]`
 * arrived at the pane as a level-two heading. That is wrong on the first screen of every note that carries metadata,
 * and it does not stop at the screen: [MdToc] builds its contents list from the parser's headings, so Insert Contents
 * wrote `- [title: Note tags: [a, b]](#title-note-tags-a-b)` into the reader's file, [MdAnchors] registered that slug as
 * a real anchor, and [MdHeadingRename] maps a source line to a heading by index over the parsed list, so the phantom
 * heading shifted that mapping and renaming a heading in a note with front matter rewrote the wrong entry's links.
 *
 * SO THE BLOCK IS DROPPED, NOT DRAWN. The editor shows the YAML, where it can be edited; the preview is the reading
 * surface and the reader does not need their metadata twice. Dropping it at the parse is also the only place that fixes
 * all four readers at once instead of teaching each of them the same exception.
 *
 * WHAT COUNTS: the opening line is exactly `---` after trimming, and a line that trims to `---` closes it within
 * [LIMIT] lines. Anything else is not front matter.
 *
 * THE REFUSALS MATTER MORE THAN THE ACCEPTANCE:
 *  - A DOCUMENT THAT OPENS WITH `---` AND NEVER CLOSES IS A THEMATIC BREAK AND A PARAGRAPH, not a document whose first
 *    half vanished. Waiting for a closer that never comes, or throwing, both turn a legal document into a broken pane.
 *  - A `---` FURTHER DOWN IS A RULE. Front matter is a property of the top of a document; `---` between two paragraphs
 *    is the author drawing a line, and it is the common case.
 *  - A SETEXT HEADING IS UNTOUCHED. `Title` over `---` is a heading in the spec and stays one, because the opener here
 *    has to be the FIRST line and a heading needs a line above it.
 *  - [LIMIT] BOUNDS THE DAMAGE. Without it, a document that opens with `---` and has another `---` three hundred lines
 *    down - a slide deck, a transcript - would lose its opening to a block nobody wrote as metadata.
 *
 * WHAT IT DOES NOT DO, stated rather than implied: `+++` TOML front matter and the `...` YAML terminator are not
 * recognised, because this tree has never written either and a second delimiter is a second set of refusals to get
 * wrong.
 */
object MdFrontMatter {

    /**
     * How far past the opener the closer may sit. Real metadata is a handful of lines; a block that needs more than this
     * is a document that happens to contain two rules, and it is safer to read it as one.
     */
    const val LIMIT = 64

    /**
     * THE DOCUMENT'S OWN TITLE, from a `title:` line in the block.
     *
     * The block is metadata the author wrote on purpose, and a note that says `title: Weekly review` has already named
     * itself. Until now that name reached nothing: the export fell back to the first heading and then to "Document", so a
     * note with no heading exported as a page called Document while its own front matter said otherwise.
     *
     * ONLY A TOP-LEVEL `title:` COUNTS, and only the simple form: `title: something`, quoted or not. A nested key under
     * another mapping is that mapping's, and a list or a folded block is not a name a page can carry - all three are
     * refused rather than half-read.
     */
    fun title(all: List<String>): String? {
        val n = count(all)
        if (n == 0) return null
        for (i in 1 until n - 1) {
            val line = all[i]
            if (line.isEmpty() || line[0] == ' ' || line[0] == '\t') continue   // a nested key is its parent's
            if (!line.startsWith("title:")) continue
            val raw = line.removePrefix("title:").trim()
            if (raw.isEmpty()) return null
            val unquoted = when {
                raw.length >= 2 && raw.first() == '"' && raw.last() == '"' -> raw.substring(1, raw.length - 1)
                raw.length >= 2 && raw.first() == '\'' && raw.last() == '\'' -> raw.substring(1, raw.length - 1)
                raw.startsWith("[") || raw.startsWith("|") || raw.startsWith(">") -> return null
                else -> raw
            }
            return unquoted.trim().ifEmpty { null }
        }
        return null
    }

    /** The number of leading lines the block occupies, or 0 when the document has no front matter. */
    fun count(all: List<String>): Int {
        if (all.size < 2) return 0
        if (all[0].trim() != "---") return 0
        val last = minOf(all.size - 1, LIMIT)
        for (i in 1..last) if (all[i].trim() == "---") return i + 1
        return 0
    }
}
