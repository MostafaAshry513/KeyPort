package app.keyport.ide

/**
 * PASTING A URL OVER SELECTED WORDS MAKES THEM A LINK.
 *
 * Every link in every README is the same chore: select the words, paste the address, then type the brackets and the
 * parens around the two pieces. On a phone keyboard that last step is the miserable one - `[`, `]`, `(`, `)` are behind
 * a symbol page - and it is the most frequent markdown edit there is.
 *
 * SO THIS IS A DECISION, NOT A KEY. Nothing new to learn and no chord to find: it changes what a paste does when there
 * is a selection to do it to. A bare paste, a paste over nothing, and a paste that is not a URL all behave exactly as
 * they did before.
 *
 * IT IS MARKDOWN ONLY, AND THAT IS THE POINT OF ASKING THE SCOPE. A URL pasted over a selection in a Python file must
 * stay a URL - turning `result` into `[result](https://...)` in code is a wrong edit the reader has to notice and undo,
 * which is worse than the typing it saved. The scope is the same one the export checks, so "is this a markdown
 * document" is answered in one place in this app rather than two.
 *
 * WHAT IT REFUSES, and why each refusal is a decision rather than an omission:
 *   - a selection that already contains `[` or `]`: wrapping it would produce brackets the reader did not ask for and
 *     would have to unpick, and the escaped form is not what they typed either;
 *   - a selection spanning lines: a link label is a phrase, and a multi-line one is a different edit nobody asked for;
 *   - text that is not a URL: pasting code, a path or a sentence over a selection must replace it, as always;
 *   - a clipboard with whitespace in it: a URL has none, and a sentence that happens to start with https:// is not one.
 *
 * Not decided here: how the selection is read out of the editor, and whether the paste came from a chord, a menu or a
 * share. The caller owns that; this owns what the text should become and where the caret lands.
 */
object MdPasteLink {

    /** The one scope this app treats as a markdown document - the same test the HTML export makes. */
    const val MARKDOWN = "text.html.markdown"

    sealed interface Plan {
        /** The paste is an ordinary paste. */
        data object Plain : Plan
        /** Replace the selection with [text]; the caret goes [caretAfter] characters from the start of the insertion. */
        data class Linked(val text: String, val caretAfter: Int) : Plan
    }

    /**
     * @param scope the document's scope, so a link is never written into code
     * @param selection what the reader has selected, or "" when nothing is
     * @param clipboard what is on the clipboard
     */
    fun plan(scope: String, selection: String, clipboard: String): Plan {
        if (scope != MARKDOWN) return Plan.Plain
        val url = clipboard.trim()
        if (!isUrl(url)) return Plan.Plain
        if (selection.any { it == '\n' || it == '\r' }) return Plan.Plain
        if (selection.any { it == '[' || it == ']' }) return Plan.Plain
        // A SELECTION THAT STARTS WITH `!` ASKED FOR A PICTURE: the bang is the markdown for one, so it is lifted out of
        // the label and put in front of it, which is where the reader would have typed it.
        val image = selection.startsWith("!")
        // THE EMPTY LABEL IS WHAT CARRIES "NOTHING SELECTED IS AN ORDINARY PASTE". There used to be an
        // `if (selection.isEmpty())` above this as well, and a mutation that deleted it red nothing: an empty selection
        // reaches this line and is refused here, which is the same answer. Two checks where one suffices is a line the
        // next reader treats as load-bearing and is afraid to touch, so it is gone and this one is named.
        val label = (if (image) selection.drop(1) else selection).trim()
        if (label.isEmpty()) return Plan.Plain
        val text = (if (image) "!" else "") + "[" + label + "](" + url + ")"
        return Plan.Linked(text, text.length)
    }

    /** A URL for this purpose: a scheme, then something, and no whitespace anywhere in it. */
    internal fun looksLikeUrl(s: String): Boolean = isUrl(s)

    private fun isUrl(s: String): Boolean {
        if (s.isEmpty() || s.any { it == ' ' || it == '\t' || it == '\n' || it == '\r' }) return false
        val scheme = s.substringBefore("://", "")
        if (scheme.isNotEmpty() && s.contains("://")) {
            return scheme.length in 2..12 && scheme.all { it.isLetterOrDigit() || it == '+' || it == '.' || it == '-' } &&
                s.substringAfter("://").isNotEmpty()
        }
        return s.startsWith("mailto:") && s.length > "mailto:".length
    }
}
