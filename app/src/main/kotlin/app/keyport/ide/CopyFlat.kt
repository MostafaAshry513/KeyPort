package app.keyport.ide

/**
 * The selection as ONE line, for the clipboard, without touching the buffer.
 *
 * THE PASTE THAT WANTS A SINGLE LINE AND MUST NOT COST THE TEXT. `Flatten the Selection to One Line` EDITS: it collapses
 * every run of whitespace to one space and trims the ends, in place. That is right when the reader wants the buffer
 * changed and wrong when they want to paste a paragraph into a chat box, a form field or a commit subject and keep the
 * source as it was - the edit would have to be undone, and an undo in the middle of other work is a way to lose the
 * other work.
 *
 * THE SAME FOLD, A DIFFERENT CONTRACT. [of] answers the folded text or null, and it does NOT answer null for text that
 * was already flat: a copy of `hello` is `hello`, and refusing it would be refusing the one case that needs no work.
 * Empty and all-whitespace selections answer null, because there is nothing to put on the clipboard.
 */
object CopyFlat {
    private val RUN = Regex("\\s+")

    fun of(text: String): String? {
        if (text.isEmpty()) return null
        val out = text.replace(RUN, " ").trim()
        return if (out.isEmpty()) null else out
    }
}
