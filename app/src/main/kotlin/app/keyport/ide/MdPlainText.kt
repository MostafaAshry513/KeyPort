package app.keyport.ide

/**
 * The text of a Markdown note without its markers - what a reader wants when the note goes into a chat message, an
 * email or a form that renders nothing.
 *
 * THIS IS A STRIPPER, NOT A RENDERER. It removes the syntax that only exists to be rendered, and it keeps every word,
 * every line and every blank line where it was, because the reader is about to paste the result somewhere they will
 * read it as text. What it removes:
 *
 *  - ATX heading markers at the start of a line (`## Title` -> `Title`), and setext underlines (`===`, `---`) as whole
 *    lines, since the heading text above them stays;
 *  - blockquote markers (`> ` and `> > `) at the start of a line;
 *  - list markers (`- `, `* `, `+ `, `1. `, `1) `) and task boxes (`[ ] `, `[x] `) at the start of a line;
 *  - fenced code block delimiters (the code itself stays, unindented by the fence);
 *  - emphasis and strikethrough markers (`**`, `__`, `*`, `_`, `~~`) when they really are delimiters - see below;
 *  - inline code backticks around a span;
 *  - link and image syntax, keeping the text: `[a](b)` -> `a`, `![a](b)` -> `a`.
 *
 * WHY THE SINGLE `*` AND `_` ARE FLANKING-CHECKED: `a_b_c` and `snake_case_name` are identifiers, not emphasis, and a
 * stripper that removed every underscore would quietly rename the reader's code. A single-character delimiter is only
 * removed when it opens at a boundary (start of text or after whitespace/punctuation) and closes before one, which is
 * the rule CommonMark uses to decide what is emphasis at all.
 */
object MdPlainText {
    private val ATX = Regex("^[ \\t]{0,3}#{1,6}[ \\t]+")
    private val SETEXT = Regex("^[ \\t]{0,3}(=+|-+)[ \\t]*$")
    private val QUOTE = Regex("^[ \\t]{0,3}>[ \\t]?")
    private val LIST = Regex("^[ \\t]*([-*+]|[0-9]{1,9}[.)])[ \\t]+")
    private val TASK = Regex("^\\[[ xX]\\][ \\t]+")
    private val FENCE = Regex("^[ \\t]{0,3}(```|~~~)[^`]*$")
    private val IMAGE = Regex("!\\[([^\\]]*)]\\([^)]*\\)")
    private val LINK = Regex("\\[([^\\]]*)]\\([^)]*\\)")
    private val CODE = Regex("`([^`\\n]+)`")
    private val STRONG = Regex("(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1")
    private val STRIKE = Regex("~~(?=\\S)(.+?)(?<=\\S)~~")
    private val EM_STAR = Regex("(?<![\\w*])\\*(?=\\S)([^*\\n]+?)(?<=\\S)\\*(?![\\w*])")
    private val EM_UNDER = Regex("(?<![\\w_])_(?=\\S)([^_\\n]+?)(?<=\\S)_(?![\\w_])")

    fun strip(markdown: String): String {
        val out = ArrayList<String>()
        var fenced = false
        for (raw in markdown.split('\n')) {
            val line = raw.trimEnd('\r')
            if (FENCE.containsMatchIn(line)) { fenced = !fenced; continue }
            if (fenced) { out.add(line); continue }
            if (SETEXT.containsMatchIn(line)) continue
            var s = line
            s = ATX.replace(s, "")
            while (QUOTE.containsMatchIn(s)) s = QUOTE.replaceFirst(s, "")
            s = LIST.replace(s, "")
            s = TASK.replace(s, "")
            s = inline(s)
            out.add(s)
        }
        return out.joinToString("\n")
    }

    private fun inline(s: String): String {
        var t = s
        t = IMAGE.replace(t) { it.groupValues[1] }
        t = LINK.replace(t) { it.groupValues[1] }
        t = CODE.replace(t) { it.groupValues[1] }
        t = STRONG.replace(t) { it.groupValues[2] }
        t = STRIKE.replace(t) { it.groupValues[1] }
        t = EM_STAR.replace(t) { it.groupValues[1] }
        t = EM_UNDER.replace(t) { it.groupValues[1] }
        return t
    }
}
