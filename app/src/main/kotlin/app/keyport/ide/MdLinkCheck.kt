package app.keyport.ide

/**
 * WHICH LINKS IN A MARKDOWN DOCUMENT GO NOWHERE.
 *
 * The contents writer and the heading renamer both produce `](#anchor)` fragments, and nothing checked that those
 * fragments name a heading that exists - so a list could be built, a heading renamed, and the first sign of trouble was a
 * tap that did not move the pane.
 *
 * THE RESOLUTION IS [MdLinks], NOT A SECOND COPY OF IT. A check that resolved targets its own way would eventually
 * disagree with the tap: it would call a link dead that opens, or call one fine that does nothing. [MdLinks.resolve] is
 * the function the pane uses to decide what a tap means, so this asks it and judges only the answer - which is also how a
 * relative target gets resolved against the document's own location rather than whatever directory the process happens to
 * be in.
 *
 * THE FILE TEST IS INJECTED. Whether the document behind a resolved path or content uri exists is a question about the
 * device, and asking it here would make this file untestable; the caller passes a predicate. What is decided here - which
 * targets are worth asking about, and what counts as broken - is the part that can be wrong in a way nobody notices.
 *
 * WHAT IT DOES NOT CHECK, stated rather than implied: a url with a scheme the pane hands to the browser is counted and not
 * fetched (this runs on a phone with no business making network requests to check a link), and a fragment that names an
 * anchor in ANOTHER document is not resolved, because that would mean reading a file this document does not contain.
 */
object MdLinkCheck {

    /** [reason] is a sentence a reader can act on, not a code. */
    data class Broken(val line: Int, val target: String, val reason: String)

    /**
     * [checked] is how many targets were judged, [skipped] how many were deliberately left alone (a url), and [broken]
     * names each dead one by its line so the reader can go there.
     */
    data class Report(val checked: Int, val broken: List<Broken>, val skipped: Int) {
        val ok: Boolean get() = broken.isEmpty()
    }

    /** `[text](target "title")` and `![alt](target)`, which is every inline link and image. */
    private val INLINE = Regex("!?\\[[^\\]]*\\]\\(([^)\\s]+)(?:\\s+\"[^\"]*\")?\\)")

    /** `[label]: target`, the definition half of a reference link, which is where badges and long READMEs put their urls. */
    private val DEFINITION = Regex("^ {0,3}\\[([^\\]]+)\\]:\\s*(\\S+)")

    /** `[text][label]`, the use half. A shortcut `[label]` alone is not read here: in prose it is a bracket. */
    private val REFERENCE = Regex("!?\\[[^\\]]*\\]\\[([^\\]]*)\\]")

    fun check(source: String, docPath: String?, exists: (String) -> Boolean): Report {
        val lines = source.split('\n')
        val headings = Markdown.parse(source).filterIsInstance<MdBlock.Heading>()
            .map { Markdown.plainText(it.spans).trim() }
        val anchors = MdAnchors.anchors(headings).toSet()
        val defined = HashSet<String>()
        for (line in lines) DEFINITION.find(line)?.let { defined.add(it.groupValues[1].trim().lowercase()) }

        var checked = 0
        var skipped = 0
        val broken = ArrayList<Broken>()

        fun judge(line: Int, target: String) {
            if (target.isEmpty()) return
            when (val r = MdLinks.resolve(docPath, target)) {
                is MdLinkTarget.Anchor -> {
                    checked++
                    val want = MdAnchors.slug(r.fragment)
                    if (want.isEmpty() || want !in anchors) {
                        broken.add(Broken(line, target, "no heading in this document has the anchor '#" + r.fragment + "'"))
                    }
                }
                is MdLinkTarget.Browser -> skipped++
                is MdLinkTarget.File -> {
                    checked++
                    if (!exists(r.path)) broken.add(Broken(line, target, "nothing at " + r.path))
                }
                is MdLinkTarget.Document -> {
                    checked++
                    if (!exists(r.uri)) broken.add(Broken(line, target, "no document at " + r.uri))
                }
                // the pane cannot open it, so a tap does nothing; the resolver's own words are the reason
                is MdLinkTarget.Unsupported -> {
                    checked++
                    broken.add(Broken(line, target, r.why))
                }
            }
        }

        for ((i, line) in lines.withIndex()) {
            for (m in INLINE.findAll(line)) judge(i + 1, m.groupValues[1].trim())
            DEFINITION.find(line)?.let { judge(i + 1, it.groupValues[2].trim()) }
            for (m in REFERENCE.findAll(line)) {
                val label = m.groupValues[1].trim()
                if (label.isEmpty()) continue
                checked++
                if (label.lowercase() !in defined) {
                    broken.add(Broken(i + 1, m.value, "no link definition for '[$label]' in this document"))
                }
            }
        }
        return Report(checked, broken, skipped)
    }

    /** `line 7 notes.md - nothing at /notes/notes.md`: where to go, and what is wrong when they get there. */
    private fun one(b: Broken): String = "line ${b.line} ${b.target} - ${b.reason}"

    /**
     * One line for the status bar: what was looked at, and every dead link by its line and its target - not a count,
     * because a count of dead links is not something a reader can go and fix. The first one carries its reason in full,
     * the next two are named by line and target, and past that the line says how many more there are; all of them are
     * on the log line, which is where a reader looks for the rest.
     */
    fun summary(r: Report): String {
        val tail = if (r.skipped == 0) "" else " (${r.skipped} url(s) not fetched)"
        return when {
            r.checked == 0 -> if (r.skipped == 0) "No links to check" else "No local links to check$tail"
            r.broken.isEmpty() -> "All ${r.checked} link(s) resolve$tail"
            r.broken.size == 1 -> "1 broken link: " + one(r.broken[0]) + tail
            else -> {
                val rest = r.broken.drop(1).take(2).joinToString("; ") { "line ${it.line} ${it.target}" }
                val more = if (r.broken.size > 3) " and ${r.broken.size - 3} more" else ""
                "${r.broken.size} broken links: " + one(r.broken[0]) + "; " + rest + more + tail
            }
        }
    }
}
