package app.keyport.ide

/*
 * Markdown parser -> intermediate model. Pure Kotlin/JVM: no Compose, no Android.
 * The UI owner walks MdBlock / MdSpan and draws them.
 *
 *   val blocks = Markdown.parse(text)
 *   val spans  = Markdown.parseInline("**hi** `x`")
 *   val plain  = Markdown.plainText(spans)
 */

/** Sentinel for a bracket match not computed yet (any real value is >= -1). */
private const val UNKNOWN = -2

sealed class MdSpan {
    data class Text(val text: String) : MdSpan()
    data class Bold(val children: List<MdSpan>) : MdSpan()
    data class Italic(val children: List<MdSpan>) : MdSpan()
    data class Strike(val children: List<MdSpan>) : MdSpan()
    data class Code(val text: String) : MdSpan()
    data class Link(val children: List<MdSpan>, val url: String, val title: String? = null) : MdSpan()
    data class Image(val alt: String, val url: String, val title: String? = null) : MdSpan()
    /** hard = explicit break (two spaces / backslash); soft = plain newline inside a paragraph. */
    data class LineBreak(val hard: Boolean) : MdSpan()
}

enum class MdAlign { NONE, LEFT, CENTER, RIGHT }

/* [line] is the document line the item's first line sits on, so a task item can be edited where it is drawn.
 * -1 means the parser could not place it (the item came from a slice whose offset was lost), and nothing may
 * write to it: a toggle that guesses a line corrupts a file the reader is not looking at. */
data class MdListItem(val blocks: List<MdBlock>, val checked: Boolean? = null, val line: Int = -1)

sealed class MdBlock {
    /**
     * [line] is the document line the heading is written on, so the pane can send the reader back to it. -1 means the
     * parser could not place it (a slice whose offset was lost), and nothing may jump to that.
     */
    data class Heading(val level: Int, val spans: List<MdSpan>, val line: Int = -1) : MdBlock()
    data class Paragraph(val spans: List<MdSpan>) : MdBlock()
    data class CodeBlock(val language: String?, val code: String, val fenced: Boolean) : MdBlock()
    data class BlockQuote(val blocks: List<MdBlock>) : MdBlock()
    data class ListBlock(
        val ordered: Boolean,
        val start: Int,
        val tight: Boolean,
        val items: List<MdListItem>
    ) : MdBlock()
    data class Table(
        val header: List<List<MdSpan>>,
        val align: List<MdAlign>,
        val rows: List<List<List<MdSpan>>>
    ) : MdBlock()
    object ThematicBreak : MdBlock() {
        override fun toString() = "ThematicBreak"
    }
}

object Markdown {
    fun parse(src: String): List<MdBlock> = MarkdownParser().parse(src)
    fun parseInline(src: String): List<MdSpan> = MarkdownParser().parseInline(src)

    fun plainText(spans: List<MdSpan>): String {
        val sb = StringBuilder()
        fun walk(l: List<MdSpan>) {
            for (s in l) when (s) {
                is MdSpan.Text -> sb.append(s.text)
                is MdSpan.Bold -> walk(s.children)
                is MdSpan.Italic -> walk(s.children)
                is MdSpan.Strike -> walk(s.children)
                is MdSpan.Code -> sb.append(s.text)
                is MdSpan.Link -> walk(s.children)
                is MdSpan.Image -> sb.append(s.alt)
                is MdSpan.LineBreak -> sb.append(if (s.hard) "\n" else " ")
            }
        }
        walk(spans)
        return sb.toString()
    }
}

class MarkdownParser {
    private val refs = HashMap<String, Pair<String, String?>>()

    fun parse(src: String): List<MdBlock> {
        val lines = withoutFrontMatter(src.replace("\r\n", "\n").replace('\r', '\n').split('\n').map { expandTabs(it) })
        refs.clear()
        var inFence = false
        for (l in lines) {
            if (reFence.matches(l)) { inFence = !inFence; continue }
            if (inFence) continue
            val d = reRefDef.find(l) ?: continue
            val title = listOf(3, 4, 5).map { d.groupValues[it] }.firstOrNull { it.isNotEmpty() }
            val key = d.groupValues[1].lowercase()
            if (!refs.containsKey(key)) refs[key] = d.groupValues[2] to title
        }
        return parseBlocks(lines)
    }

    /**
     * YAML front matter is metadata, not content, and rendering it as prose is worse than not rendering it: the block
     * opens with `---` and closes with `---`, and that closing rule is a setext underline, so a README that starts
     * `title: ...` drew its own metadata as a level-2 heading in bold at the top of the pane.
     *
     * The lines are BLANKED rather than removed. Every later block's line number is what a heading tap jumps to, so
     * dropping three lines would send the reader three lines above the heading they tapped. A blank line draws nothing
     * and takes part in no block, so the numbering survives untouched.
     *
     * The guard matters as much as the rule: a document that merely opens with a horizontal rule must keep it, so the
     * block only counts as front matter when at least one `key: value` line sits between the two rules, and only when
     * the opening rule is the first line of the file, which is the only place front matter can be.
     */
    private fun withoutFrontMatter(lines: List<String>): List<String> {
        if (lines.isEmpty() || lines[0].trim() != "---") return lines
        var close = -1
        var keys = 0
        var i = 1
        while (i < lines.size && i <= 80) {
            val t = lines[i].trim()
            if (t == "---") { close = i; break }
            if (reFrontKey.containsMatchIn(t)) keys++
            i++
        }
        if (close < 0 || keys == 0) return lines
        val out = lines.toMutableList()
        for (k in 0..close) out[k] = ""
        return out
    }

    // ---------------------------------------------------------------- blocks

    /** `key: value` as YAML front matter writes it, used only to tell front matter from a document that opens with a rule. */
    private val reFrontKey = Regex("^[A-Za-z0-9_.-]+[ \\t]*:")

    /** The inside of `<...>` when it is an HTML tag rather than an autolink: a name, optional attributes, optional /. */
    private val reHtmlTagShape = Regex("^/?[a-zA-Z][a-zA-Z0-9]*((?:[ \\t][^<>]*)?)/?$")

    private val reAtx = Regex("^ {0,3}(#{1,6})(?:[ \\t]+(.*?))?(?:[ \\t]+#+)?[ \\t]*$")
    /** Thematic break test without a backreference regex (that overflowed the stack on long runs). */
    private object reHr {
        fun matches(l: String): Boolean {
            var i = 0
            while (i < l.length && i < 4 && l[i] == ' ') i++
            if (i > 3 || i >= l.length) return false
            val c = l[i]
            if (c != '-' && c != '*' && c != '_') return false
            var n = 0
            while (i < l.length) {
                val ch = l[i]
                if (ch == c) n++ else if (ch != ' ' && ch != '\t') return false
                i++
            }
            return n >= 3
        }
    }
    private var blockDepth = 0
    private val reFence = Regex("^( {0,3})(`{3,}|~{3,})[ \\t]*([^`]*)$")
    private val reListMarker = Regex("^( {0,3})([-+*]|\\d{1,9}[.)])( +|$)")
    private val reSetext = Regex("^ {0,3}(=+|-+)[ \\t]*$")
    private val reTableDelim = Regex("^ {0,3}\\|?[ \\t]*:?-+:?[ \\t]*(\\|[ \\t]*:?-+:?[ \\t]*)*\\|?[ \\t]*$")
    private val reRefDef = Regex("^ {0,3}\\[([^\\]]+)\\]:[ \\t]*<?([^\\s>]+)>?(?:[ \\t]+(?:\"([^\"]*)\"|'([^']*)'|\\(([^)]*)\\)))?[ \\t]*$")

    private fun expandTabs(l: String): String {
        if (!l.contains('\t')) return l
        val sb = StringBuilder()
        for (c in l) {
            if (c == '\t') {
                val n = 4 - sb.length % 4
                repeat(n) { sb.append(' ') }
            } else sb.append(c)
        }
        return sb.toString()
    }

    private fun isBlank(l: String) = l.isBlank()
    private fun indentOf(l: String): Int {
        var n = 0
        while (n < l.length && l[n] == ' ') n++
        return n
    }

    private fun startsBlock(l: String, next: String?): Boolean {
        if (reAtx.matches(l) || reHr.matches(l) || reFence.matches(l)) return true
        if (l.trimStart().startsWith(">") && indentOf(l) < 4) return true
        val m = reListMarker.find(l)
        if (m != null) {
            val marker = m.groupValues[2]
            val hasContent = l.length > m.value.length
            // an ordered list can only interrupt a paragraph when it starts at 1
            val okOrdered = marker.first().isDigit().not() || marker.dropLast(1) == "1"
            if (hasContent && okOrdered) return true
        }
        return false
    }

    private fun splitRow(l: String): List<String> {
        var s = l.trim()
        if (s.startsWith("|")) s = s.substring(1)
        if (s.endsWith("|") && !s.endsWith("\\|")) s = s.dropLast(1)
        val cells = ArrayList<String>()
        val cur = StringBuilder()
        var i = 0
        var inCode = false
        while (i < s.length) {
            val c = s[i]
            if (c == '\\' && i + 1 < s.length && s[i + 1] == '|') {
                cur.append('|'); i += 2; continue
            }
            if (c == '`') inCode = !inCode
            if (c == '|' && !inCode) {
                cells.add(cur.toString().trim()); cur.setLength(0)
            } else cur.append(c)
            i++
        }
        cells.add(cur.toString().trim())
        return cells
    }

    private fun parseBlocks(lines: List<String>, base: Int = 0): List<MdBlock> {
        if (blockDepth >= 32) return listOf(MdBlock.CodeBlock(null, lines.joinToString("\n"), false))
        blockDepth++
        try { return parseBlocksInner(lines, base) } finally { blockDepth-- }
    }

    private fun parseBlocksInner(lines: List<String>, base: Int): List<MdBlock> {
        val out = ArrayList<MdBlock>()
        var i = 0
        while (i < lines.size) {
            val line = lines[i]
            if (isBlank(line)) { i++; continue }

            // fenced code
            val f = reFence.find(line)
            if (f != null) {
                val indent = f.groupValues[1].length
                val fence = f.groupValues[2]
                val info = f.groupValues[3].trim()
                val lang = info.split(Regex("\\s+")).firstOrNull()?.takeIf { it.isNotEmpty() }
                val code = ArrayList<String>()
                i++
                while (i < lines.size) {
                    val l = lines[i]
                    val t = l.trim()
                    if (t.length >= fence.length && t.all { it == fence[0] } && indentOf(l) < 4) { i++; break }
                    code.add(if (indentOf(l) >= indent) l.substring(indent) else l.trimStart())
                    i++
                }
                out.add(MdBlock.CodeBlock(lang, code.joinToString("\n"), true))
                continue
            }

            // indented code
            if (indentOf(line) >= 4) {
                val code = ArrayList<String>()
                while (i < lines.size && (indentOf(lines[i]) >= 4 || isBlank(lines[i]))) {
                    code.add(if (isBlank(lines[i])) "" else lines[i].substring(4))
                    i++
                }
                while (code.isNotEmpty() && code.last().isEmpty()) code.removeAt(code.size - 1)
                out.add(MdBlock.CodeBlock(null, code.joinToString("\n"), false))
                continue
            }

            // ATX heading
            val h = reAtx.find(line)
            if (h != null) {
                val text = h.groupValues[2]
                out.add(MdBlock.Heading(h.groupValues[1].length, parseInline(text.trim()), if (base < 0) -1 else base + i))
                i++
                continue
            }

            // hr
            if (reHr.matches(line)) { out.add(MdBlock.ThematicBreak); i++; continue }

            // block quote
            if (line.trimStart().startsWith(">") && indentOf(line) < 4) {
                val inner = ArrayList<String>()
                val q0 = i
                while (i < lines.size) {
                    val l = lines[i]
                    if (isBlank(l)) break
                    val t = l.trimStart()
                    if (t.startsWith(">") && indentOf(l) < 4) {
                        var r = t.substring(1)
                        if (r.startsWith(" ")) r = r.substring(1)
                        inner.add(r)
                    } else if (inner.isNotEmpty() && !isBlank(inner.last()) && !startsBlock(l, null)) {
                        inner.add(l) // lazy continuation
                    } else break
                    i++
                }
                out.add(MdBlock.BlockQuote(parseBlocks(inner, if (base < 0) -1 else base + q0)))
                continue
            }

            // list
            val lm = reListMarker.find(line)
            if (lm != null && !reHr.matches(line)) {
                i = parseList(lines, i, out, base)
                continue
            }

            // table
            if (line.contains('|') && i + 1 < lines.size && reTableDelim.matches(lines[i + 1]) && lines[i + 1].contains('-')) {
                val head = splitRow(line)
                val delim = splitRow(lines[i + 1])
                if (head.size == delim.size) {
                    val aligns = delim.map {
                        val l = it.startsWith(":"); val r = it.endsWith(":")
                        when {
                            l && r -> MdAlign.CENTER
                            l -> MdAlign.LEFT
                            r -> MdAlign.RIGHT
                            else -> MdAlign.NONE
                        }
                    }
                    val rows = ArrayList<List<List<MdSpan>>>()
                    var j = i + 2
                    while (j < lines.size && !isBlank(lines[j]) && !startsBlock(lines[j], null)) {
                        val cells = splitRow(lines[j]).toMutableList()
                        while (cells.size < head.size) cells.add("")
                        rows.add(cells.take(head.size).map { parseInline(it) })
                        j++
                    }
                    out.add(MdBlock.Table(head.map { parseInline(it) }, aligns, rows))
                    i = j
                    continue
                }
            }

            // paragraph (+ setext, + reference definitions)
            val para = ArrayList<String>()
            val paraStart = i
            var paraRefs = 0
            var setext = 0
            while (i < lines.size) {
                val l = lines[i]
                if (isBlank(l)) break
                if (para.isNotEmpty()) {
                    val s = reSetext.find(l)
                    if (s != null) { setext = if (s.groupValues[1][0] == '=') 1 else 2; i++; break }
                    if (startsBlock(l, null)) break
                }
                // keep trailing spaces: two of them are a hard line break, and the inline
                // parser is the only thing that can see them
                para.add(l.trimStart())
                i++
            }
            // strip reference definitions at the start
            while (para.isNotEmpty()) {
                val d = reRefDef.find(para[0]) ?: break
                val label = d.groupValues[1].lowercase()
                val title = listOf(3, 4, 5).map { d.groupValues[it] }.firstOrNull { it.isNotEmpty() }
                if (!refs.containsKey(label)) refs[label] = d.groupValues[2] to title
                para.removeAt(0); paraRefs++
            }
            if (para.isEmpty()) continue
            // trim only the end of the paragraph, so inner lines keep the spaces that mean a break
            val text = para.joinToString("\n").trimEnd()
            if (setext > 0) out.add(MdBlock.Heading(setext, parseInline(text), if (base < 0) -1 else base + paraStart + paraRefs))
            else out.add(MdBlock.Paragraph(parseInline(text)))
        }
        return out
    }

    private fun parseList(lines: List<String>, start: Int, out: MutableList<MdBlock>, base: Int): Int {
        var i = start
        val first = reListMarker.find(lines[i])!!
        val ordered = first.groupValues[2].first().isDigit()
        val bulletChar = if (ordered) first.groupValues[2].last() else first.groupValues[2][0]
        val startNum = if (ordered) first.groupValues[2].dropLast(1).toInt() else 1
        val items = ArrayList<MdListItem>()
        var loose = false
        var sawBlankBetween = false

        while (i < lines.size) {
            val itemStart = i
            val m = reListMarker.find(lines[i]) ?: break
            if (reHr.matches(lines[i])) break
            val mk = m.groupValues[2]
            val isOrd = mk.first().isDigit()
            val ch = if (isOrd) mk.last() else mk[0]
            if (isOrd != ordered || ch != bulletChar) break

            val markerIndent = m.groupValues[1].length
            val spaces = m.groupValues[3].length
            val blankStart = lines[i].length == m.value.length
            val contentIndent = markerIndent + mk.length + (if (blankStart) 1 else if (spaces > 4) 1 else spaces)
            val itemLines = ArrayList<String>()
            itemLines.add(if (blankStart) "" else lines[i].substring(markerIndent + mk.length + (if (spaces > 4) 1 else spaces)))
            i++
            var pendingBlank = 0
            var itemHasBlankInside = false
            while (i < lines.size) {
                val l = lines[i]
                if (isBlank(l)) { pendingBlank++; i++; continue }
                val ind = indentOf(l)
                if (ind >= contentIndent) {
                    if (pendingBlank > 0) itemHasBlankInside = true
                    repeat(pendingBlank) { itemLines.add("") }
                    pendingBlank = 0
                    itemLines.add(l.substring(contentIndent))
                } else if (pendingBlank == 0 && !startsBlock(l, null) && !reListMarker.containsMatchIn(l) && itemLines.last().isNotBlank()) {
                    itemLines.add(l.trimStart()) // lazy continuation, trailing spaces kept for hard breaks
                } else break
                i++
            }
            if (itemHasBlankInside) loose = true

            var checked: Boolean? = null
            if (itemLines.isNotEmpty()) {
                val t = itemLines[0]
                if (t.startsWith("[ ] ") || t == "[ ]") { checked = false; itemLines[0] = t.drop(4) }
                else if (t.startsWith("[x] ") || t.startsWith("[X] ") || t == "[x]" || t == "[X]") { checked = true; itemLines[0] = t.drop(4) }
            }
            val itemLine = if (base < 0) -1 else base + itemStart
            // the item's own lines are the document lines from itemStart on, so a nested list keeps its place
            items.add(MdListItem(parseBlocks(itemLines, itemLine), checked, itemLine))

            if (pendingBlank > 0) {
                // blank line between items: loose if another item of this list follows
                val nm = if (i < lines.size) reListMarker.find(lines[i]) else null
                if (nm != null && !reHr.matches(lines[i])) {
                    val nmk = nm.groupValues[2]
                    val nOrd = nmk.first().isDigit()
                    val nch = if (nOrd) nmk.last() else nmk[0]
                    if (nOrd == ordered && nch == bulletChar) sawBlankBetween = true
                }
            }
        }
        out.add(MdBlock.ListBlock(ordered, startNum, !(loose || sawBlankBetween), items))
        return i
    }

    // ---------------------------------------------------------------- inline

    fun parseInline(src: String): List<MdSpan> = inline(src, 0)

    private fun isPunctOrSpace(c: Char?) = c == null || c.isWhitespace()
    private fun isAlnum(c: Char?) = c != null && c.isLetterOrDigit()

    /**
     * Per-string memo so many unclosed delimiters in one paragraph do not rescan to the end each time
     * (that was quadratic). A failed forward search from position p also fails from any later position, so
     * the smallest failing start is enough; that shortcut is only taken when the stretch in between holds no
     * backslash or backtick, the two characters that make a scan skip ahead and break the implication.
     * [br] maps each '[' to its matching ']' (or -1), filled by the same walk an anchored scan would take.
     */
    private class Memo(val s: String) {
        val bt = HashMap<Int, Int>()
        val em = HashMap<Int, Int>()
        var tilde = Int.MAX_VALUE
        var gt = Int.MAX_VALUE
        var br: IntArray? = null
        private var skipPre: IntArray? = null

        /** Number of '\\' or '`' characters in s[0, to). */
        fun skipCount(to: Int): Int {
            var p = skipPre
            if (p == null) {
                val a = IntArray(s.length + 1)
                var c = 0
                for (k in s.indices) {
                    if (s[k] == '\\' || s[k] == '`') c++
                    a[k + 1] = c
                }
                skipPre = a
                p = a
            }
            return p[to]
        }
    }

    /** True when s[from, to) holds no backslash and no backtick, so a scan from [from] walks every index. */
    private fun skipFree(mm: Memo?, from: Int, to: Int): Boolean =
        mm == null || mm.skipCount(to) == mm.skipCount(from)
    private var memoCur: Memo? = null
    private fun memoFor(s: String): Memo? = memoCur?.takeIf { it.s === s }

    private fun inline(s: String, depth: Int): List<MdSpan> {
        val prev = memoCur
        memoCur = Memo(s)
        try { return htmlSpans(inlineImpl(s, depth)) } finally { memoCur = prev }
    }

    /**
     * INLINE HTML, for the tags the pane can actually draw: br becomes a line break, b/strong and i/em become the
     * spans they already are, and code becomes monospace. Every other tag is left exactly as the author wrote it,
     * because a document that shows HTML on purpose - a tutorial, a changelog quoting a snippet - must keep showing it
     * rather than have it silently vanish.
     *
     * <a href> is deliberately NOT in this list yet: the inline parser already turns it into a link whose URL comes out
     * as the attribute text rather than the href, and layering a second rule on top would hide that defect instead of
     * fixing it. It is the next thing to look at, and until then the tag stays visible.
     *
     * Only text is inspected, never a Code span or a fenced block, so `` `<b>` `` stays a code sample.
     *
     * A tag that is never closed stays literal: guessing where it ended would swallow the rest of the reader's
     * paragraph, and a mismatched close ("<b>a</i>") is literal for the same reason. Nesting is handled by matching a
     * close against its own name, so "<b>a <i>b</i> c</b>" nests and "<b>a<b>c</b>d</b>" closes the inner one first.
     */
    private val reHtmlTag = Regex("<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:[ \\t][^<>]*)?)/?>")

    private fun htmlTag(name: String): Boolean = name == "b" || name == "strong" || name == "i" || name == "em" ||
        name == "code" || name == "a"
    private val reHref = Regex("href[ \\t]*=[ \\t]*[\"']([^\"'<> \\t]+)[\"']", RegexOption.IGNORE_CASE)

    private fun htmlSpans(spans: List<MdSpan>): List<MdSpan> {
        var any = false
        for (s in spans) if (s is MdSpan.Text && s.text.indexOf('<') >= 0) { any = true; break }
        if (!any) return spans
        // ONE PASS OVER THE WHOLE LIST, not per span: the parser hands a tag and the words after it as separate Text
        // spans, so a per-span pass can never pair them.
        val root = ArrayList<MdSpan>()
        val tags = ArrayList<String>()
        val raws = ArrayList<String>()
        val bufs = ArrayList<ArrayList<MdSpan>>()
        fun cur(): ArrayList<MdSpan> = if (bufs.isEmpty()) root else bufs[bufs.size - 1]
        fun addText(t: String) {
            if (t.isEmpty()) return
            val b = cur()
            val last = b.lastOrNull()
            if (last is MdSpan.Text) b[b.size - 1] = MdSpan.Text(last.text + t) else b.add(MdSpan.Text(t))
        }
        fun close(tag: String, raw: String, children: List<MdSpan>) {
            when (tag) {
                "b", "strong" -> cur().add(MdSpan.Bold(children))
                "i", "em" -> cur().add(MdSpan.Italic(children))
                "code" -> cur().add(MdSpan.Code(Markdown.plainText(children)))
                else -> {
                    // the address from the attribute, the words from between the tags; an anchor with no href is not
                    // a link, so the author's markup stays visible
                    val href = reHref.find(raw)?.groupValues?.get(1)
                    if (href == null) { addText(raw); cur().addAll(children); addText("</a>") }
                    else cur().add(MdSpan.Link(children, href, null))
                }
            }
        }
        for (s in spans) {
            if (s !is MdSpan.Text) { cur().add(htmlSpans(listOf(s)).single()); continue }
            val text = s.text
            var i = 0
            while (i < text.length) {
                val lt = text.indexOf('<', i)
                if (lt < 0) { addText(text.substring(i)); break }
                addText(text.substring(i, lt))
                val m = reHtmlTag.find(text, lt)
                if (m == null || m.range.first != lt) { addText("<"); i = lt + 1; continue }
                val name = m.groupValues[2].lowercase()
                val closing = m.groupValues[1] == "/"
                if (!closing && name == "br") { cur().add(MdSpan.LineBreak(true)); i = m.range.last + 1; continue }
                if (!htmlTag(name) || (!closing && m.value.endsWith("/>"))) { addText(m.value); i = m.range.last + 1; continue }
                if (!closing) {
                    tags.add(name); raws.add(m.value); bufs.add(ArrayList()); i = m.range.last + 1; continue
                }
                val idx = tags.lastIndexOf(name)
                if (idx < 0) { addText(m.value); i = m.range.last + 1; continue }
                // anything opened after it never closed: its opening tag stays visible and its content stays with it
                while (tags.size - 1 > idx) {
                    val t = tags.removeAt(tags.size - 1); val raw = raws.removeAt(raws.size - 1)
                    val b = bufs.removeAt(bufs.size - 1)
                    addText(raw); cur().addAll(b)
                }
                val t = tags.removeAt(tags.size - 1); val raw = raws.removeAt(raws.size - 1)
                val children = bufs.removeAt(bufs.size - 1)
                close(t, raw, children)
                i = m.range.last + 1
            }
        }
        // a tag that is never closed stays visible, with its content after it
        while (tags.isNotEmpty()) {
            val raw = raws.removeAt(raws.size - 1); tags.removeAt(tags.size - 1)
            val b = bufs.removeAt(bufs.size - 1)
            addText(raw); cur().addAll(b)
        }
        return root
    }

    private fun inlineImpl(s: String, depth: Int): List<MdSpan> {
        val out = ArrayList<MdSpan>()
        val buf = StringBuilder()
        fun flush() {
            if (buf.isNotEmpty()) { out.add(MdSpan.Text(decodeEntities(buf.toString()))); buf.setLength(0) }
        }
        var i = 0
        val n = s.length
        while (i < n) {
            val c = s[i]
            when {
                c == '\\' && i + 1 < n && s[i + 1] == '\n' -> {
                    flush(); out.add(MdSpan.LineBreak(true)); i += 2
                    while (i < n && s[i] == ' ') i++
                }
                c == '\\' && i + 1 < n && s[i + 1] in "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~" -> {
                    buf.append(s[i + 1]); i += 2
                }
                c == '\n' -> {
                    // two+ trailing spaces => hard break
                    var trailing = 0
                    while (buf.isNotEmpty() && buf.last() == ' ') { buf.setLength(buf.length - 1); trailing++ }
                    flush()
                    out.add(MdSpan.LineBreak(trailing >= 2))
                    i++
                    while (i < n && s[i] == ' ') i++
                }
                c == '`' -> {
                    var run = 0
                    while (i + run < n && s[i + run] == '`') run++
                    val close = findBacktickClose(s, i + run, run)
                    if (close < 0) { buf.append("`".repeat(run)); i += run }
                    else {
                        flush()
                        var code = s.substring(i + run, close).replace('\n', ' ')
                        if (code.length > 2 && code.startsWith(" ") && code.endsWith(" ") && code.isNotBlank()) code = code.substring(1, code.length - 1)
                        out.add(MdSpan.Code(code))
                        i = close + run
                    }
                }
                c == '!' && i + 1 < n && s[i + 1] == '[' -> {
                    val r = parseLinkAt(s, i + 1)
                    if (r != null) {
                        flush()
                        out.add(MdSpan.Image(Markdown.plainText(inline(r.text, depth + 1)), r.url, r.title))
                        i = r.end
                    } else { buf.append(c); i++ }
                }
                c == '[' -> {
                    val r = if (depth < 8) parseLinkAt(s, i) else null
                    if (r != null) {
                        flush()
                        out.add(MdSpan.Link(inline(r.text, depth + 1), r.url, r.title))
                        i = r.end
                    } else { buf.append(c); i++ }
                }
                c == '<' -> {
                    val mm = memoFor(s)
                    val close = if (mm != null && i + 1 >= mm.gt) -1 else s.indexOf('>', i + 1)
                    if (close < 0 && mm != null && i + 1 < mm.gt) mm.gt = i + 1
                    val inner = if (close > 0) s.substring(i + 1, close) else ""
                    if (close > 0 && (Regex("^[a-zA-Z][a-zA-Z0-9+.-]{1,31}:[^\\s<>]*$").matches(inner))) {
                        flush(); out.add(MdSpan.Link(listOf(MdSpan.Text(inner)), inner)); i = close + 1
                    } else if (close > 0 && Regex("^[^\\s@<>]+@[^\\s@<>]+\\.[^\\s@<>]+$").matches(inner)) {
                        flush(); out.add(MdSpan.Link(listOf(MdSpan.Text(inner)), "mailto:$inner")); i = close + 1
                    } else if (close > 0 && reHtmlTagShape.matches(inner)) {
                        // AN HTML TAG IS ONE TOKEN: left to the character walk, the href inside it was picked up as a
                        // bare URL and the tag reached the HTML pass split across spans, where it could not be paired.
                        flush(); buf.append(s, i, close + 1); i = close + 1
                    } else { buf.append(c); i++ }
                }
                (c == 'h') && (s.startsWith("http://", i) || s.startsWith("https://", i)) && (i == 0 || !isAlnum(s[i - 1])) -> {
                    var j = i
                    while (j < n && !s[j].isWhitespace() && s[j] != '<') j++
                    while (j > i && s[j - 1] in ".,;:!?'\")]*_~") j--
                    val url = s.substring(i, j)
                    if (url.length > 8) {
                        flush(); out.add(MdSpan.Link(listOf(MdSpan.Text(url)), url)); i = j
                    } else { buf.append(c); i++ }
                }
                c == '~' && s.startsWith("~~", i) -> {
                    val mm = memoFor(s)
                    val close = if (mm != null && i + 2 >= mm.tilde) -1 else s.indexOf("~~", i + 2)
                    if (close < 0 && mm != null && i + 2 < mm.tilde) mm.tilde = i + 2
                    if (close > i + 2 && !s[i + 2].isWhitespace() && !s[close - 1].isWhitespace()) {
                        flush(); out.add(MdSpan.Strike(inline(s.substring(i + 2, close), depth + 1))); i = close + 2
                    } else { buf.append("~~"); i += 2 }
                }
                c == '*' || c == '_' -> {
                    var run = 0
                    while (i + run < n && s[i + run] == c) run++
                    val prev = if (i > 0) s[i - 1] else null
                    val next = if (i + run < n) s[i + run] else null
                    val canOpen = !isPunctOrSpace(next) && (c == '*' || !isAlnum(prev))
                    var handled = false
                    if (canOpen && depth < 12) {
                        val take = minOf(run, 3)
                        val mm = memoFor(s)
                        val key = c.code * 8 + take
                        val bad = mm?.em?.get(key)
                        val skipOk = bad != null && skipFree(mm, bad, i + run)
                        val close = if (bad != null && i + run >= bad && skipOk) -1 else findEmphClose(s, i + run, c, take)
                        if (close < 0 && mm != null && (bad == null || i + run < bad || !skipOk)) mm.em[key] = minOf(bad ?: Int.MAX_VALUE, i + run)
                        if (close >= 0) {
                            val inner = inline(s.substring(i + run, close), depth + 1)
                            var closeRun = 0
                            while (close + closeRun < n && s[close + closeRun] == c) closeRun++
                            val used = minOf(take, closeRun)
                            flush()
                            // extra opening chars beyond `used` are literal
                            if (run > used) buf.append(c.toString().repeat(run - used))
                            flush()
                            out.add(wrapEmph(used, inner))
                            i = close + used
                            handled = true
                        }
                    }
                    if (!handled) { buf.append(c.toString().repeat(run)); i += run }
                }
                else -> { buf.append(c); i++ }
            }
        }
        flush()
        return out
    }

    private fun wrapEmph(n: Int, inner: List<MdSpan>): MdSpan = when (n) {
        1 -> MdSpan.Italic(inner)
        2 -> MdSpan.Bold(inner)
        else -> MdSpan.Bold(listOf(MdSpan.Italic(inner)))
    }

    private fun findBacktickClose(s: String, from: Int, len: Int): Int {
        val mm = memoFor(s)
        val bad = mm?.bt?.get(len)
        // every caller passes a position just past a whole run of backticks, which is what makes the
        // "failed from here, so failed from any later start" shortcut hold; keep the check for safety
        if (bad != null && from >= bad && (from >= s.length || s[from] != '`')) return -1
        val r = scanBacktickClose(s, from, len)
        if (r < 0 && mm != null && (bad == null || from < bad)) mm.bt[len] = from
        return r
    }

    private fun scanBacktickClose(s: String, from: Int, len: Int): Int {
        var i = from
        while (i < s.length) {
            if (s[i] == '`') {
                var r = 0
                while (i + r < s.length && s[i + r] == '`') r++
                if (r == len) return i
                i += r
            } else i++
        }
        return -1
    }

    private fun findEmphClose(s: String, from: Int, c: Char, take: Int): Int {
        var i = from
        val n = s.length
        while (i < n) {
            val ch = s[i]
            if (ch == '\\') { i += 2; continue }
            if (ch == '`') {
                var r = 0
                while (i + r < n && s[i + r] == '`') r++
                val cl = findBacktickClose(s, i + r, r)
                i = if (cl < 0) i + r else cl + r
                continue
            }
            if (ch == c) {
                var r = 0
                while (i + r < n && s[i + r] == c) r++
                val prev = s[i - 1]
                val next = if (i + r < n) s[i + r] else null
                val canClose = !prev.isWhitespace() && (c == '*' || !isAlnum(next))
                if (canClose && r >= take && !(take == 1 && r == 2)) return i
                i += r
                continue
            }
            i++
        }
        return -1
    }

    /**
     * Index of the ']' matching the '[' at [at] (same rules as a left-to-right scan: escapes and code spans
     * skipped), or -1. One walk from [at] also settles the match of every '[' it passes, so a paragraph full
     * of brackets costs one pass instead of one scan per bracket.
     */
    private fun matchBracket(s: String, at: Int): Int {
        val mm = memoFor(s)
        val n = s.length
        if (mm == null) return walkBrackets(s, at, null, at)
        var tab = mm.br
        if (tab == null) { tab = IntArray(n) { UNKNOWN }; mm.br = tab }
        if (tab[at] != UNKNOWN) return tab[at]
        return walkBrackets(s, at, tab, at)
    }

    /** Walks from the '[' at [at] the way an anchored scan would, recording every match it meets in [tab]. */
    private fun walkBrackets(s: String, at: Int, tab: IntArray?, target: Int): Int {
        val n = s.length
        val stack = ArrayList<Int>()
        var i = at
        var result = -1
        while (i < n) {
            val c = s[i]
            if (c == '\\') { i += 2; continue }
            if (c == '`') {
                var r = 0
                while (i + r < n && s[i + r] == '`') r++
                val cl = findBacktickClose(s, i + r, r)
                i = if (cl < 0) i + r else cl + r
                continue
            }
            if (c == '[') stack.add(i)
            else if (c == ']' && stack.isNotEmpty()) {
                val open = stack.removeAt(stack.size - 1)
                if (tab != null) tab[open] = i
                if (open == target) result = i
                if (stack.isEmpty()) return result
            }
            i++
        }
        for (p in stack) if (tab != null) tab[p] = -1
        return if (tab != null) tab[target] else -1
    }

    private class LinkRes(val text: String, val url: String, val title: String?, val end: Int)

    /** s[at] == '['. Returns the link/image pieces or null. */
    private fun parseLinkAt(s: String, at: Int): LinkRes? {
        val n = s.length
        val close = matchBracket(s, at)
        if (close < 0) return null
        val text = s.substring(at + 1, close)
        val after = close + 1
        // inline link
        if (after < n && s[after] == '(') {
            var j = after + 1
            while (j < n && (s[j] == ' ' || s[j] == '\n')) j++
            var url: String
            if (j < n && s[j] == '<') {
                val e = s.indexOf('>', j)
                if (e < 0) return null
                url = s.substring(j + 1, e); j = e + 1
            } else {
                val st = j
                var par = 0
                while (j < n) {
                    val c = s[j]
                    if (c == '\\') { j += 2; continue }
                    if (c.isWhitespace()) break
                    if (c == '(') par++
                    if (c == ')') { if (par == 0) break; par-- }
                    j++
                }
                if (j > n) return null
                url = s.substring(st, minOf(j, n))
            }
            while (j < n && (s[j] == ' ' || s[j] == '\n')) j++
            var title: String? = null
            if (j < n && (s[j] == '"' || s[j] == '\'' || s[j] == '(')) {
                val q = if (s[j] == '(') ')' else s[j]
                val e = s.indexOf(q, j + 1)
                if (e < 0) return null
                title = s.substring(j + 1, e); j = e + 1
                while (j < n && s[j] == ' ') j++
            }
            if (j < n && s[j] == ')') return LinkRes(text, unescape(url), title, j + 1)
            return null
        }
        // reference link  [text][label]  [label][]  [label]
        var label = text
        var end = after
        if (after < n && s[after] == '[') {
            val e = s.indexOf(']', after)
            if (e > 0) {
                val l = s.substring(after + 1, e)
                if (l.isNotEmpty()) label = l
                end = e + 1
            }
        }
        val ref = refs[label.lowercase()] ?: return null
        return LinkRes(text, ref.first, ref.second, end)
    }

    private fun unescape(u: String) = u.replace(Regex("\\\\([!-/:-@\\[-`{-~])"), "$1")

    private fun decodeEntities(t: String): String {
        if (!t.contains('&')) return t
        return Regex("&(#\\d+|#[xX][0-9a-fA-F]+|amp|lt|gt|quot|apos|nbsp);").replace(t) { m ->
            when (val e = m.groupValues[1]) {
                "amp" -> "&"; "lt" -> "<"; "gt" -> ">"; "quot" -> "\""; "apos" -> "'"; "nbsp" -> "\u00a0"
                else -> {
                    val cp = if (e[1] == 'x' || e[1] == 'X') e.substring(2).toIntOrNull(16) else e.substring(1).toIntOrNull()
                    if (cp != null && cp in 1..0x10FFFF) String(Character.toChars(cp)) else m.value
                }
            }
        }
    }
}
