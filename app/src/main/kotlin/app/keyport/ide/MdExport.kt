package app.keyport.ide

/**
 * WHERE THE EXPORTED HTML GOES, AND WHAT THE READER IS TOLD ABOUT IT.
 *
 * The export itself is [MdHtml]'s. This is the part that has to be decided before anything is written: what the file is
 * called, whether the relative targets in the document make its location a question worth asking, and what the reader
 * must still be told when they answer no.
 *
 * THE QUESTION IS ONLY ASKED WHEN IT CHANGES THE OUTCOME. A document whose images and links are all absolute renders the
 * same wherever its HTML lands, so asking there would be a dialog that trains the reader to dismiss the one that matters.
 * A document with relative targets renders differently in a different folder, so the question names the count and the
 * document it would sit beside.
 *
 * AND A NO IS NOT A SILENCE. Declining does not make the relative targets resolve; it makes them break, and the reader has
 * to be told that where they will see it - after the save, in the same words the question used. [elsewhereNote] is that
 * sentence, and it is non-empty exactly when the question was asked, so the two cannot drift apart.
 */
object MdExport {

    /** `notes.md` -> `notes.html`; a name with no extension keeps its name and gains one. */
    fun htmlName(docName: String): String {
        val base = docName.trim().ifEmpty { "document" }
        val dot = base.lastIndexOf('.')
        // A NAME THAT IS ONLY AN EXTENSION HAS NO STEM TO KEEP. ".md" has its dot at index 0, so the export is
        // document.html rather than ".md.html" - a hidden file nobody would find again. A dotted stem such as ".hidden"
        // in ".hidden.md" is kept: that dot is part of the name, not the start of an extension.
        val stem = when {
            dot > 0 -> base.substring(0, dot)
            dot == 0 -> "document"
            else -> base
        }
        return (if (stem.isEmpty()) "document" else stem) + ".html"
    }

    /**
     * The question to ask before saving, or null when there is nothing to ask: no relative targets means the location
     * cannot change how the document renders.
     */
    fun besideQuestion(relativeTargets: Int, docName: String): String? {
        if (relativeTargets <= 0) return null
        val what = if (relativeTargets == 1) "1 relative image or link" else "$relativeTargets relative images or links"
        return "This document has $what. Save the HTML beside $docName so they still resolve?"
    }

    /**
     * What the reader is told when the HTML went somewhere else. Empty when there was no question to answer, so a
     * document with nothing relative gets no warning it does not need.
     */
    fun elsewhereNote(relativeTargets: Int): String {
        if (relativeTargets <= 0) return ""
        val what = if (relativeTargets == 1) "1 relative image or link" else "$relativeTargets relative images or links"
        return "Saved elsewhere: the $what will not resolve from there"
    }
}
