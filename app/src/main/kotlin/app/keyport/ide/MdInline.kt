package app.keyport.ide

/**
 * Markdown inline link text for the palette command - pure so the grammar can be pinned without an editor.
 *
 * The label is the selected text when there is one (the command supplies it), with newlines folded to spaces so a
 * multi-line selection still makes a valid inline link and `[`/`]` backslash-escaped so they cannot end the label
 * early. An empty label becomes `link text`. A destination containing whitespace is wrapped in `<...>` when that is
 * safe (no angle brackets in it); otherwise it is left as typed rather than mangled. An empty URL is refused (null),
 * because there is no useful link without one.
 */
object MdInline {
    fun link(label: String, url: String): String? = build(label, url, "link text")

    /** An inline image, the same grammar as [link] with the `!` marker and "image" as the empty-alt fallback. */
    fun image(alt: String, url: String): String? = build(alt, url, "image")?.let { "!$it" }

    private fun build(label: String, url: String, fallback: String): String? {
        val u = url.trim()
        if (u.isEmpty()) return null
        val l = label.replace('\r', ' ').replace('\n', ' ').trim().ifEmpty { fallback }
            .replace("[", "\\[").replace("]", "\\]")
        val dest = if (u.any { it.isWhitespace() } && u.none { it == '<' || it == '>' }) "<$u>" else u
        return "[$l]($dest)"
    }
}
