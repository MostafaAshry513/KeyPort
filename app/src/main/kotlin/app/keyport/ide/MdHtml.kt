package app.keyport.ide

/**
 * THE MARKDOWN DOCUMENT AS HTML, from the same parse the preview draws.
 *
 * The preview renders to a canvas, so a document that reads correctly on the phone could not leave it: there was no way
 * to get the file into a blog, an email or a ticket except by copying the markdown and rendering it somewhere else. This
 * turns [Markdown.parse] into one standalone HTML file - inline styles, no scripts, no external requests - which is what
 * a reader actually wants to paste or attach.
 *
 * IT IS DELIBERATELY SMALL. No syntax highlighting (a highlighter is a second parser to keep honest), no ids on headings
 * (an anchor scheme nobody asked for), no raw HTML passthrough - a `<script>` written in a markdown file stays visible
 * text, because this output is going to be opened in a browser by someone who did not write the file.
 */
object MdHtml {

    private fun esc(s: String): String = buildString {
        for (c in s) when (c) {
            '&' -> append("&amp;")
            '<' -> append("&lt;")
            '>' -> append("&gt;")
            '"' -> append("&quot;")
            else -> append(c)
        }
    }

    fun spans(list: List<MdSpan>): String = spans(list, null)

    /**
     * [seen] is the set of footnote numbers whose REFERENCE has already been given an anchor, or null when the caller is
     * not building a document and no back-links are wanted. It exists because a note cited twice has two references and
     * only the first can carry the id a back-link points at: two elements with one id is invalid HTML, and a browser
     * resolves it by guessing.
     */
    fun spans(list: List<MdSpan>, seen: MutableSet<Int>? = null): String = buildString { for (s in list) append(span(s, seen)) }

    /**
     * A BLOCK'S TEXT WITHOUT ITS MARKUP, for the one place that needs a sentence rather than a document: a checkbox's
     * accessible name. Only the block kinds a task item can hold contribute, and anything else contributes nothing rather
     * than its tags.
     */
    private fun plainOf(blocks: List<MdBlock>): String = blocks.mapNotNull { b ->
        when (b) {
            is MdBlock.Paragraph -> Markdown.plainText(b.spans)
            is MdBlock.Heading -> Markdown.plainText(b.spans)
            else -> null
        }
    }.joinToString(" ").trim()

    /** The footnote a link points at, when it points at one: `#fn-3` -> 3. */
    private fun footnoteOf(url: String): Int? {
        if (!url.startsWith("#fn-")) return null
        return url.substring(4).toIntOrNull()
    }

    private fun span(s: MdSpan, seen: MutableSet<Int>? = null): String = when (s) {
        is MdSpan.Text -> esc(s.text)
        is MdSpan.Bold -> "<strong>" + spans(s.children, seen) + "</strong>"
        is MdSpan.Italic -> "<em>" + spans(s.children, seen) + "</em>"
        is MdSpan.Strike -> "<del>" + spans(s.children, seen) + "</del>"
        // CODE IS ALWAYS LEFT TO RIGHT, whatever the document is. In an RTL page an inline identifier gets its
        // punctuation mirrored and its tokens reordered, so a snippet renders as something that is not the code the user
        // wrote. The attribute is written unconditionally: on an LTR page it is what the page already is.
        is MdSpan.Code -> "<code dir=\"ltr\">" + esc(s.text) + "</code>"
        is MdSpan.Link -> {
            // A FOOTNOTE'S REFERENCE IS THE PLACE THE BACK-LINK RETURNS TO, so the first reference to each note carries
            // the anchor its note will point at. Only the first: a note cited twice has two references and an id used
            // twice is invalid HTML that a browser resolves by guessing.
            val fn = footnoteOf(s.url)
            val anchor = if (fn != null && seen != null && seen.add(fn)) " id=\"fnref-" + fn + "\"" else ""
            // AND IT SITS ABOVE THE LINE. Rendered in a browser, the reference was a plain "1" in the middle of a
            // sentence - a stray digit, not a note marker, and a reader has no way to know it is one. A superscript is
            // what every document a reader has seen uses for this.
            val inner = if (fn != null) "<sup>" + spans(s.children, seen) + "</sup>" else spans(s.children, seen)
            "<a$anchor href=\"" + esc(s.url) + "\"" + (s.title?.let { " title=\"" + esc(it) + "\"" } ?: "") + ">" + inner + "</a>"
        }
        is MdSpan.Image -> "<img src=\"" + esc(s.url) + "\" alt=\"" + esc(s.alt) + "\"" + (s.title?.let { " title=\"" + esc(it) + "\"" } ?: "") + ">"
        is MdSpan.LineBreak -> if (s.hard) "<br>\n" else "\n"
    }

    fun blocks(list: List<MdBlock>, indent: String = ""): String = blocks(list, indent, null)

    fun blocks(list: List<MdBlock>, indent: String = "", seen: MutableSet<Int>? = null): String = buildString {
        for (b in list) append(block(b, indent, seen))
    }

    private fun block(b: MdBlock, indent: String, seen: MutableSet<Int>? = null): String = when (b) {
        is MdBlock.Heading -> "$indent<h${b.level}>" + spans(b.spans, seen) + "</h${b.level}>\n"
        is MdBlock.Paragraph -> "$indent<p>" + spans(b.spans, seen) + "</p>\n"
        is MdBlock.CodeBlock -> {
            val cls = b.language?.takeIf { it.isNotBlank() }?.let { " class=\"language-" + esc(it) + "\"" } ?: ""
            "$indent<pre dir=\"ltr\"><code$cls dir=\"ltr\">" + esc(b.code) + "</code></pre>\n"
        }
        is MdBlock.BlockQuote -> "$indent<blockquote>\n" + blocks(b.blocks, "$indent  ", seen) + "$indent</blockquote>\n"
        is MdBlock.ListBlock -> {
            val tag = if (b.ordered) "ol" else "ul"
            val start = if (b.ordered && b.start != 1) " start=\"" + b.start + "\"" else ""
            val open = "$indent<$tag$start>\n"
            val items = buildString {
                for ((idx, it) in b.items.withIndex()) {
                    // A FOOTNOTE'S NUMBER IS A LINK TARGET, so the list that carries the notes has to define it. The
                    // reference in the text is written as <a href="#fn-1">, and without this id that link lands on
                    // nothing - in the file the reader was told is self-contained. The number is the item's position in
                    // the ordered list, which is the same number the reference was given.
                    val anchor = if (b.footnotes) " id=\"fn-" + (b.start + idx) + "\"" else ""
                    // A task item keeps its checkbox state as a disabled input: the tick is information the document
                    // carries, and dropping it would change what the reader sees.
                    // AND IT SAYS WHAT IT TICKS. A bare input has no accessible name, so a reader moving through the
                    // file's controls hears "checkbox, checked" and nothing else - the text is beside it in the list item
                    // and is read in document order, but a control list that names none of the controls is a list of
                    // anonymous checkboxes. The name comes from the item's own text, which is the only thing that says
                    // what the tick means.
                    val taskText = if (it.checked == null) "" else plainOf(it.blocks)
                    val name = if (taskText.isEmpty()) "" else " aria-label=\"" + esc(taskText) + "\""
                    val mark = when (it.checked) {
                        null -> ""
                        true -> "<input type=\"checkbox\" checked disabled$name> "
                        false -> "<input type=\"checkbox\" disabled$name> "
                    }
                    // A ONE-PARAGRAPH ITEM IS ITS TEXT, NOT A PARAGRAPH INSIDE AN ITEM. Emitting <p> here put the item's
                    // words on a line of their own below the bullet - and below the task checkbox, which then looked
                    // like a tick with nothing after it. Seen in a browser: the checkbox on one line, "ship the release"
                    // on the next. An item with more than one block keeps its paragraphs, because that is what they are.
                    val single = it.blocks.singleOrNull()
                    val body = if (single is MdBlock.Paragraph) spans(single.spans, seen) + "\n"
                               else blocks(it.blocks, "$indent  ", seen)
                    // AND THE WAY BACK. A reader who taps a reference jumps to the note and, in an exported file, has
                    // only the browser's Back button to return with - which is a different place if the file has been
                    // scrolled since. The link goes to the first reference of this note, which is the only one that
                    // carries the id.
                    val back = if (b.footnotes) " <a href=\"#fnref-" + (b.start + idx) + "\">\u21a9</a>" else ""
                    append("$indent  <li$anchor>").append(mark).append(body.trimStart().removeSuffix("\n")).append(back)
                    append("</li>\n")
                }
            }
            open + items + "$indent</$tag>\n"
        }
        is MdBlock.Table -> {
            val out = StringBuilder()
            out.append(indent).append("<table>\n").append(indent).append("  <thead>\n").append(indent).append("    <tr>")
            for ((i, cell) in b.header.withIndex()) {
                val a = b.align.getOrNull(i) ?: MdAlign.NONE
                val st = if (a == MdAlign.NONE) "" else " style=\"text-align:" + a.name.lowercase() + "\""
                out.append("<th$st>").append(spans(cell, seen)).append("</th>")
            }
            out.append("</tr>\n").append(indent).append("  </thead>\n")
            if (b.rows.isNotEmpty()) {
                out.append(indent).append("  <tbody>\n")
                for (row in b.rows) {
                    out.append(indent).append("    <tr>")
                    for ((i, cell) in row.withIndex()) {
                        val a = b.align.getOrNull(i) ?: MdAlign.NONE
                        val st = if (a == MdAlign.NONE) "" else " style=\"text-align:" + a.name.lowercase() + "\""
                        out.append("<td$st>").append(spans(cell, seen)).append("</td>")
                    }
                    out.append("</tr>\n")
                }
                out.append(indent).append("  </tbody>\n")
            }
            out.append(indent).append("</table>\n").toString()
        }
        is MdBlock.ThematicBreak -> "$indent<hr>\n"
    }

    /** What an export produced, and what it could not carry over. A note is a fact the reader has to know. */
    data class Out(val html: String, val notes: List<String>, val relativeTargets: Int = 0)

    /**
     * WHAT THIS EXPORT DOES NOT CARRY, stated rather than discovered: raw HTML in the source is escaped (this output is
     * opened by someone who did not write the file), and an image or link that points at a path relative to the markdown
     * file still points there, which only resolves if the HTML is saved beside it.
     */
    private fun notesFor(src: String, blocks: List<MdBlock>): Pair<List<String>, Int> {
        val notes = ArrayList<String>()
        if (Regex("<[A-Za-z!/][^>]*>").containsMatchIn(src)) notes.add("raw HTML in the source was escaped, not passed through")
        var relative = 0
        fun walkSpans(list: List<MdSpan>) {
            for (sp in list) when (sp) {
                is MdSpan.Image -> if (!sp.url.contains("://") && !sp.url.startsWith("data:")) relative++
                is MdSpan.Link -> if (!sp.url.contains("://") && !sp.url.startsWith("#") && !sp.url.startsWith("mailto:")) relative++
                is MdSpan.Bold -> walkSpans(sp.children)
                is MdSpan.Italic -> walkSpans(sp.children)
                is MdSpan.Strike -> walkSpans(sp.children)
                else -> {}
            }
        }
        fun walkBlocks(list: List<MdBlock>) {
            for (b in list) when (b) {
                is MdBlock.Heading -> walkSpans(b.spans)
                is MdBlock.Paragraph -> walkSpans(b.spans)
                is MdBlock.BlockQuote -> walkBlocks(b.blocks)
                is MdBlock.ListBlock -> for (it in b.items) walkBlocks(it.blocks)
                is MdBlock.Table -> {
                    for (c in b.header) walkSpans(c)
                    for (r in b.rows) for (c in r) walkSpans(c)
                }
                else -> {}
            }
        }
        walkBlocks(blocks)
        if (relative > 0) notes.add("$relative image/link target(s) are relative paths; they resolve only if the HTML is saved beside the markdown")
        return notes to relative
    }

    /** A whole standalone document: the blocks above, one small stylesheet, and nothing fetched from anywhere. */
    fun document(src: String, title: String? = null): Out {
        val parsed = Markdown.parse(src)
        // A BLANK TITLE IS NOT A TITLE. Both call sites pass the file's name without its extension, and for a file called
        // ".md" or ".markdown" that leaves an empty string - which is not null, so the fallback below never ran and the
        // exported page had <title></title>. A browser tab with no name is a file the reader cannot tell from the next
        // one, which is the same failure "Document" would be.
        // WHAT NAMES THE PAGE, in order: the caller's title, then the document's own front matter, then its first heading,
        // then the word Document. The front matter sits above the heading because it is the name the author wrote as a
        // name, where a heading is content that happens to come first.
        val fmTitle = MdFrontMatter.title(src.lines())
        val t = title?.takeIf { it.isNotBlank() } ?: fmTitle ?: parsed.filterIsInstance<MdBlock.Heading>().firstOrNull()
            ?.let { Markdown.plainText(it.spans) } ?: "Document"
        val html = buildString {
            // THE PAGE SAYS WHAT LANGUAGE IT IS IN, which is also what direction it reads: an Arabic document exported
            // with lang="en" and no dir arrives left-aligned with its punctuation at the wrong end of the line.
            val lang = MdDocumentLang.of(src)
            val dir = if (lang.rtl) " dir=\"rtl\"" else ""
            append("<!DOCTYPE html>\n<html lang=\"" + lang.code + "\"" + dir + ">\n<head>\n<meta charset=\"utf-8\">\n")
            append("<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n")
            append("<title>").append(esc(t)).append("</title>\n")
            append("<style>\n")
            append("body{max-width:46rem;margin:2rem auto;padding:0 1rem;font:16px/1.55 system-ui,-apple-system,Segoe UI,Roboto,sans-serif;color:#1b1b1b}\n")
            append("pre{background:#f5f5f5;padding:.75rem;overflow:auto;border-radius:4px}\n")
            append("code{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:.92em}\n")
            append("pre code{font-size:.9em}\n")
            append("blockquote{margin:0;padding-left:1rem;border-left:3px solid #ddd;color:#555}\n")
            append("table{border-collapse:collapse;margin:1rem 0}\n")
            append("th,td{border:1px solid #ddd;padding:.35rem .6rem}\n")
            append("img{max-width:100%}\n")
            append("hr{border:0;border-top:1px solid #ddd;margin:1.5rem 0}\n")
            append("</style>\n</head>\n<body>\n")
            append(blocks(parsed, "", HashSet<Int>()))
            append("</body>\n</html>\n")
        }
        val (notes, relative) = notesFor(src, parsed)
        return Out(html, notes, relative)
    }

/**
 * HTML COMMENTS ARE AUTHORING NOTES, NOT CONTENT. A README written from a template is full of them - Best-README-Template
 * opens with `<!-- Improved compatibility of back to top link -->` and carries a `<!-- PROJECT SHIELDS -->` block - and
 * GitHub hides every one. The pane drew them as paragraphs, so the first thing a reader saw was the template's own
 * instructions to itself.
 *
 * REMOVED BY BLANKING, NOT BY DELETING, and that is the whole design. Every character of a comment becomes a space and
 * its newlines stay newlines, so the text the parser sees has exactly the offsets and line numbers the document has. A
 * task item's checkbox ticks the buffer line the parser reported, so deleting a comment would shift every line below it
 * and a tick would edit the wrong line.
 *
 * NOT INSIDE CODE: a fenced block or an inline code span that shows `<!--` is showing it as content, and blanking it
 * would delete code from the preview. Fences are tracked by line, inline spans by counting backticks before the marker
 * on the same line. An unterminated `<!--` blanks to the end of the document, which is what a browser does with the rest
 * of the page.
 */


    fun blankComments(text: String): String {
        if (!text.contains("<!--")) return text
        val out = StringBuilder(text.length)
        var fence: String? = null
        var inComment = false
        var i = 0
        while (true) {
            val nl = text.indexOf('\n', i)
            val lineEnd = if (nl < 0) text.length else nl
            val line = text.substring(i, lineEnd)
            val trimmed = line.trimStart()
            val opens = if (trimmed.startsWith("```")) "```" else if (trimmed.startsWith("~~~")) "~~~" else null
            when {
                inComment -> { val (blanked, still) = blankLine(line, true); out.append(blanked); inComment = still }
                fence != null -> { out.append(line); if (opens == fence) fence = null }
                opens != null -> { out.append(line); fence = opens }
                else -> { val (blanked, opened) = blankLine(line, false); out.append(blanked); inComment = opened }
            }
            if (nl < 0) break
            out.append('\n')
            i = lineEnd + 1
        }
        return out.toString()
    }

    /** One line, given whether a comment was already open: (the line with comments blanked, whether one is still open). */
    private fun blankLine(line: String, inComment: Boolean): Pair<String, Boolean> {
        val sb = StringBuilder(line.length)
        var pos = 0
        var inC = inComment
        while (pos < line.length) {
            if (inC) {
                val close = line.indexOf("-->", pos)
                if (close < 0) {
                    for (k in pos until line.length) sb.append(' ')
                    pos = line.length
                } else {
                    for (k in pos until close + 3) sb.append(' ')
                    pos = close + 3
                    inC = false
                }
            } else {
                val at = line.indexOf("<!--", pos)
                if (at < 0) {
                    sb.append(line, pos, line.length)
                    pos = line.length
                } else if (line.substring(pos, at).count { it == '`' } % 2 == 1) {
                    // an odd number of backticks before the marker means it is inside a code span: content, not a comment
                    sb.append(line, pos, at + 4)
                    pos = at + 4
                } else {
                    // the opening marker is blanked too, not dropped: every character keeps its place, so an offset a
                    // find-in-preview match reported still points at the same character of the document
                    sb.append(line, pos, at)
                    for (k in at until at + 4) sb.append(' ')
                    inC = true
                    pos = at + 4
                }
            }
        }
        return sb.toString() to inC
    }
}
