package app.keyport.ide

/**
 * Strip HTML tags from a selection, so the words a reader copied out of a page can go into a note.
 *
 * THE PASTE THAT ARRIVES WITH ITS MARKUP. A paragraph copied out of a browser, a mail client or a README's rendered
 * view arrives as `<p class="x">Some <b>words</b></p>`, and a note wants `Some words`. `Copy Plain Text` strips
 * MARKDOWN; nothing stripped HTML, so the tags had to be deleted one at a time - on a phone, with the caret placed
 * between every pair.
 *
 * WHAT IS REMOVED, AND WHAT IS NOT.
 *  - A tag is `<` … `>` with the closing `>` found by a scan that SKIPS QUOTED ATTRIBUTES, because `title="a>b"` is a
 *    real attribute value and a naive "up to the next `>`" would leave `b">` in the text.
 *  - `<script>` and `<style>` go with their CONTENT: what is inside them is not words a reader wants, and leaving it
 *    behind is the classic way a "strip the tags" command produces something worse than the input.
 *  - A block boundary becomes a newline (`<br>`, `<p>`, `</p>`, `<div>`, `</div>`, `<li>`, `</li>`, `<tr>`, `</tr>`,
 *    `<h1>`…`<h6>`, `<hr>`), because those tags are where the line breaks were; every other tag disappears without a
 *    trace, so `<b>words</b>` becomes `words` and not ` words `.
 *  - The five named entities a page actually uses are decoded (`&amp;`, `&lt;`, `&gt;`, `&quot;`, `&apos;`,
 *    `&nbsp;`), plus numeric `&#NN;` and `&#xNN;`, so `&amp;` does not survive as `&amp;`.
 *
 * Nothing to strip - no tag and no entity in the text - answers null, and the caller refuses out loud rather than
 * rewriting a selection that was already plain.
 */
object HtmlText {
    private val BLOCK = setOf(
        "br", "p", "div", "li", "tr", "ul", "ol", "table", "thead", "tbody",
        "h1", "h2", "h3", "h4", "h5", "h6", "hr", "blockquote", "pre", "section", "article",
    )

    fun strip(text: String): String? {
        if (text.isEmpty()) return null
        val out = StringBuilder()
        var i = 0
        var changed = false
        while (i < text.length) {
            val c = text[i]
            if (c != '<') { out.append(c); i++; continue }
            val end = tagEnd(text, i)
            if (end < 0) { out.append(c); i++; continue }
            val raw = text.substring(i + 1, end)
            val name = tagName(raw)
            changed = true
            if (name == "script" || name == "style") {
                val close = text.indexOf("</" + name, end + 1, ignoreCase = true)
                if (close < 0) { i = text.length } else {
                    val gt = text.indexOf('>', close)
                    i = if (gt < 0) text.length else gt + 1
                }
                continue
            }
            if (name in BLOCK) out.append('\n')
            i = end + 1
        }
        val decoded = decodeEntities(out.toString())
        if (decoded != out.toString()) changed = true
        if (!changed) return null
        return decoded
    }

    /** The index of the `>` that closes the tag opened at [start], skipping quoted attribute values; -1 when unclosed. */
    private fun tagEnd(text: String, start: Int): Int {
        var i = start + 1
        var quote = ' '
        while (i < text.length) {
            val c = text[i]
            when {
                quote != ' ' -> if (c == quote) quote = ' '
                c == '"' || c == '\'' -> quote = c
                c == '>' -> return i
                c == '<' -> return -1
            }
            i++
        }
        return -1
    }

    /** `div`, `/div`, `br /` and `a href="x"` all answer the bare lower-cased name. */
    private fun tagName(raw: String): String {
        val s = raw.trim().trimStart('/').trimStart('!').trim()
        val name = StringBuilder()
        for (ch in s) {
            if (ch.isLetterOrDigit()) name.append(ch.lowercaseChar()) else break
        }
        return name.toString()
    }

    private fun decodeEntities(text: String): String {
        if (!text.contains('&')) return text
        val out = StringBuilder()
        var i = 0
        while (i < text.length) {
            if (text[i] != '&') { out.append(text[i]); i++; continue }
            val semi = text.indexOf(';', i + 1)
            if (semi < 0 || semi - i > 10) { out.append(text[i]); i++; continue }
            val body = text.substring(i + 1, semi)
            val decoded = when {
                body == "amp" -> "&"
                body == "lt" -> "<"
                body == "gt" -> ">"
                body == "quot" -> "\""
                body == "apos" -> "'"
                body == "nbsp" -> " "
                body.startsWith("#x") || body.startsWith("#X") -> body.substring(2).toIntOrNull(16)?.let { cp(it) }
                body.startsWith("#") -> body.substring(1).toIntOrNull()?.let { cp(it) }
                else -> null
            }
            if (decoded == null) { out.append(text[i]); i++ } else { out.append(decoded); i = semi + 1 }
        }
        return out.toString()
    }

    private fun cp(v: Int): String? = if (v in 1..0x10FFFF) String(Character.toChars(v)) else null
}
