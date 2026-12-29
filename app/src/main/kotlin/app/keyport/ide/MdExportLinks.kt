package app.keyport.ide

/**
 * THE LINKS AN EXPORTED FILE CANNOT KEEP, said out loud.
 *
 * [MdExportImages] solves its half by putting the bytes inside the file: an image either arrives with the document or
 * stands there as a visible dashed line naming what is missing. A link cannot be solved that way - the target is a
 * document somewhere else, not a few kilobytes - so the only honest thing an export can do is say which links will not
 * resolve where the file is going.
 *
 * IT IS WORSE THAN A BROKEN IMAGE, WHICH IS WHY IT IS ITS OWN PASS. A picture that did not arrive is visibly absent. A
 * link that points at nothing still looks like a link: it is the same colour, it is underlined, and the reader finds out
 * when they click it, on a machine that may not even have the file it was meant to open. A note beside the export is the
 * only place the reader can learn that before they send it to someone.
 *
 * IT CHECKS AND DOES NOT REWRITE. Rewriting a link would change what the author wrote, and an export that silently
 * points somewhere else is a worse lie than a broken link. So the HTML comes back untouched and [Result.broken] carries
 * the references, in document order, exactly as the document wrote them.
 *
 * NOT ITS OWN MECHANISM: the reference is handed to the same kind of reader the images use - a function from a reference
 * to an answer - so a path in the vault and a document behind a SAF tree are asked the same question in the same place.
 * Here the answer is "is there something at this reference", not "give me its bytes".
 */
object MdExportLinks {

    /** How many broken references the note names before it counts the rest. A note nobody can read is not a note. */
    private const val NAMED = 5

    /**
     * @param html the document, after the images have been embedded
     * @param broken references that will not resolve where the file is going, in document order
     * @param dangling `#fragment` references with no `id` anywhere in the same file
     * @param checked how many references were actually asked about
     */
    data class Result(
        val html: String,
        val broken: List<String>,
        val checked: Int,
        val dangling: List<String> = emptyList(),
    ) {

        /** What the export tells the reader. Empty when every link still resolves. */
        val notes: List<String>
            get() {
                if (broken.isEmpty()) return emptyList()
                val named = broken.take(NAMED).joinToString(", ")
                val rest = if (broken.size > NAMED) " and ${broken.size - NAMED} more" else ""
                val what = if (broken.size == 1) "1 link points at something that is not beside this file and will not resolve: "
                else "${broken.size} links point at something that is not beside this file and will not resolve: "
                return listOf(what + named + rest)
            }

        /**
         * The other half, and the one a footnote found the hard way: a `#fragment` needs no file beside it, so it is
         * never asked about - but it still has to land somewhere INSIDE the file, and an anchor the export never wrote
         * is a link that looks perfect and goes nowhere. Said separately from [notes] because it is a different fault
         * with a different fix: the missing file is the reader's to move, the missing anchor is ours to write.
         */
        val danglingNotes: List<String>
            get() {
                if (dangling.isEmpty()) return emptyList()
                val named = dangling.take(NAMED).joinToString(", ")
                val rest = if (dangling.size > NAMED) " and ${dangling.size - NAMED} more" else ""
                val what = if (dangling.size == 1) "1 link points at a place this file does not define: "
                else "${dangling.size} links point at places this file does not define: "
                return listOf(what + named + rest)
            }
    }

    /**
     * Ask `exists` about every link that has to be resolved relative to the exported file, and report the ones that are
     * not there.
     *
     * A reference that stands on its own is never asked about: an absolute URL, a `#fragment`, `mailto:`, `tel:`, and a
     * `data:` URI all resolve without the file being anywhere in particular.
     */
    fun check(html: String, exists: (String) -> Boolean): Result {
        val broken = ArrayList<String>()
        val dangling = ArrayList<String>()
        val ids = Regex("id=\"([^\"]+)\"").findAll(html).map { it.groupValues[1] }.toSet()
        var checked = 0
        var i = 0
        while (i < html.length) {
            val start = html.indexOf("<a ", i)
            if (start < 0) break
            val end = html.indexOf('>', start)
            if (end < 0) break
            val tag = html.substring(start, end + 1)
            val raw = href(tag)?.let { unescape(it) }
            if (raw != null && raw.startsWith("#")) {
                // A FRAGMENT IS RESOLVED BY THE FILE ITSELF, so it is checked against the file's own ids rather than
                // asked of the disk: this is the one kind of reference an export can get wrong on its own.
                if (raw.length > 1 && raw.substring(1) !in ids) dangling.add(raw)
            } else if (raw != null && !standsAlone(raw)) {
                checked++
                if (!exists(raw)) broken.add(raw)
            }
            i = end + 1
        }
        return Result(html, broken, checked, dangling)
    }

    private fun standsAlone(ref: String): Boolean =
        ref.startsWith("#") || ref.startsWith("data:") ||
            ref.startsWith("mailto:") || ref.startsWith("tel:") ||
            ref.contains("://") || ref.startsWith("//")

    private fun href(tag: String): String? {
        val key = "href=\""
        val at = tag.indexOf(key)
        if (at < 0) return null
        val from = at + key.length
        val to = tag.indexOf('"', from)
        if (to < 0) return null
        return tag.substring(from, to)
    }

    /** The inverse of the escaping [MdHtml] applied, so `exists` sees the reference the document used. */
    private fun unescape(s: String): String = buildString {
        var i = 0
        while (i < s.length) {
            if (s[i] == '&') {
                val rest = s.substring(i)
                val (txt, len) = when {
                    rest.startsWith("&amp;") -> "&" to 5
                    rest.startsWith("&quot;") -> "\"" to 6
                    rest.startsWith("&lt;") -> "<" to 4
                    rest.startsWith("&gt;") -> ">" to 4
                    else -> "" to 0
                }
                if (len > 0) {
                    append(txt)
                    i += len
                    continue
                }
            }
            append(s[i])
            i++
        }
    }
}
