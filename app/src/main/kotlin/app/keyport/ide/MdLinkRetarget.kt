package app.keyport.ide

/**
 * CHANGING WHERE A LINK POINTS, WITHOUT RETYPING THE LINK.
 *
 * The paste layer makes a link out of a selection. This is the same chore in reverse: the caret is already inside a
 * link the reader wrote, the address has changed, and the label, the brackets and the parens are all still right. What
 * has to change is the target and nothing else - so the edit is one span, not a rewrite of the line.
 *
 * IT REPLACES THE TARGET AND NOT THE LINK, which is why the offsets it returns are the inside of the parens. A
 * replacement of the whole link would have to re-escape the label and would quietly lose anything the reader put
 * between the brackets.
 *
 * THE SAME FOUR REFUSALS AS THE PASTE LAYER, plus two of its own:
 *   - markdown only: a URL is not a markdown link in a Python file;
 *   - a clipboard that is not a URL: a sentence, a path or code is not an address;
 *   - a caret that is not inside a link: there is nothing to retarget, and guessing the nearest one would edit text the
 *     reader was not looking at;
 *   - a target that already equals the clipboard: nothing to do, and doing it anyway would leave an undo step that
 *     changed no character;
 *   - A LINK WITH A TITLE: `[a](url "title")` carries a title between the parens, and replacing the target span would
 *     delete it. The reader would have to notice and retype it, so this refuses instead;
 *   - A TARGET WITH PARENS OR WHITESPACE IN IT: the link was written with escapes this layer does not model, and
 *     editing half of an escaped construct is how a document gets broken in a way nobody can see.
 *
 * Not decided here: how the caret is read out of the editor and how the replacement is applied. The caller owns those;
 * this owns which span changes, what it becomes, and where the caret lands afterwards.
 */
object MdLinkRetarget {

    sealed interface Plan {
        data object Plain : Plan
        /**
         * Replace [start, end) - the target inside the parens, `end` being the index of the `)` - with [replacement],
         * and put the caret at [caret] in the resulting text, which is just after the closing paren.
         */
        data class Retarget(val start: Int, val end: Int, val replacement: String, val caret: Int) : Plan
    }

    fun plan(scope: String, text: String, caret: Int, clipboard: String): Plan {
        if (scope != MdPasteLink.MARKDOWN) return Plan.Plain
        val url = clipboard.trim()
        if (!MdPasteLink.looksLikeUrl(url)) return Plan.Plain
        if (caret < 0 || caret > text.length) return Plan.Plain
        val link = linkAround(text, caret) ?: return Plan.Plain
        val target = text.substring(link.targetStart, link.targetEnd)
        if (target == url) return Plan.Plain
        if (target.isEmpty() || target.any { it == ' ' || it == '\t' || it == '\n' || it == '(' || it == ')' }) return Plan.Plain
        val delta = url.length - target.length
        return Plan.Retarget(link.targetStart, link.targetEnd, url, link.targetEnd + delta + 1)
    }

    /** Where a link's target sits: `[start, end)` inside the parens, `end` being the index of the `)`. */
    private class Link(val targetStart: Int, val targetEnd: Int)

    /**
     * The INNERMOST link whose brackets and parens contain [caret], or null. Innermost by label start: a link inside a
     * link's label is the one the reader's caret is actually in.
     */
    private fun linkAround(text: String, caret: Int): Link? {
        var best: Link? = null
        var bestLabelStart = -1
        var i = 0
        while (i < text.length - 1) {
            if (text[i] == ']' && text[i + 1] == '(') {
                val labelStart = matchingOpenBracket(text, i)
                val close = text.indexOf(')', i + 2)
                if (labelStart >= 0 && close > i + 1 && caret in labelStart..close && labelStart > bestLabelStart) {
                    best = Link(i + 2, close)
                    bestLabelStart = labelStart
                }
                if (close > i) { i = close; continue }
            }
            i++
        }
        return best
    }

    /** The `[` that opens the label closed by the `]` at [closeBracket], counting nested brackets, or -1. */
    private fun matchingOpenBracket(text: String, closeBracket: Int): Int {
        var depth = 0
        var i = closeBracket
        while (i >= 0) {
            when (text[i]) {
                ']' -> depth++
                '[' -> { depth--; if (depth == 0) return i }
            }
            i--
        }
        return -1
    }
}
