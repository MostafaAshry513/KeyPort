package app.keyport.ide

/**
 * WHAT HAPPENS AFTER THE HTML IS WRITTEN.
 *
 * [MdExport] decides the file's name and whether the document's location is a question. This is the other end: the
 * reader has a file on disk now, and a file they cannot find again or send is not an export - it is a dialog that
 * closed. So the save says where the file went, and offers the two things a reader does next with one: open it, or
 * send it somewhere.
 *
 * THE OFFER IS ONLY MADE WHEN THERE IS SOMETHING TO OFFER. A blank name means nothing was written, and a line that
 * offers to open a file that does not exist is worse than a line that says nothing. The flags are what the caller
 * reads to decide whether to attach the actions, so the decision is here and testable rather than in the click handler.
 *
 * THE NOTE TRAVELS ONLY WHEN THE FILE WENT ELSEWHERE. Saved beside the markdown, the relative images and links resolve
 * where they sit and there is nothing to warn about; saved anywhere else they do not, and [MdExport.elsewhereNote] is
 * the sentence the question promised. Saying it in both cases would train the reader to ignore it.
 *
 * Not decided here: which intents carry the two actions, and whether the provider behind the file grants a read. That
 * is the platform's, it cannot be asserted on a bare JVM, and a green here must not be read as proof it works on a
 * device.
 */
object MdExportDone {

    /** Where the file landed: beside the markdown, or wherever the reader chose. */
    enum class Where { BESIDE, PICKER }

    /**
     * [line] is the sentence the reader gets; [open] and [share] say whether there is a file behind it to offer.
     */
    data class Done(val line: String, val open: Boolean, val share: Boolean)

    fun done(where: Where, name: String, relativeTargets: Int, openKey: String = "", sendKey: String = ""): Done {
        val line = buildString {
            append(if (where == Where.BESIDE) "HTML saved beside the markdown: " else "HTML saved: ")
            append(name)
            if (where == Where.PICKER) {
                val note = MdExport.elsewhereNote(relativeTargets)
                if (note.isNotEmpty()) append(" - ").append(note)
            }
            // THE KEYS ARE IN THE LINE, not only in the palette: an offer nobody can see is not an offer, and in this
            // editor the actions have to be reachable without a touch. Passed in rather than spelled here so the keymap
            // stays the one place a chord is written down.
            if (name.isNotBlank() && openKey.isNotEmpty() && sendKey.isNotEmpty()) {
                append(" - ").append(openKey).append(" opens it, ").append(sendKey).append(" sends it")
            }
        }
        val written = name.isNotBlank()
        return Done(line, open = written, share = written)
    }
}
