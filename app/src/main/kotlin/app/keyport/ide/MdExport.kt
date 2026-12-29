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
     * THE QUESTION THAT ONLY EXISTS WHEN THE ANSWER CHANGES THE FILE: an export big enough that a mail client may refuse
     * it, where the reader can choose a file that arrives over a file that is complete and bounced.
     *
     * The same rule as [besideQuestion] - asked only when it changes the outcome, never as a standing preference, because
     * a setting nobody changes is a setting that lies about what the app does. Below the threshold there is no question:
     * an export of twenty screenshots is 1.3 MB and no client refuses it.
     *
     * @param bytes the size the embedded file would have
     * @return the question, or null when the file is small enough to send as it is
     */
    fun sizeQuestion(bytes: Int, images: Int, docName: String): String? {
        if (bytes < MdExportImages.BIG_FILE) return null
        val what = if (images == 1) "1 image" else "$images images"
        val size = if (bytes >= 1024 * 1024) String.format(java.util.Locale.ROOT, "%.1f MB", bytes / 1048576.0)
        else "${(bytes + 1023) / 1024} KB"
        return "Embedding $what makes $docName $size, which some mail clients refuse. Embed them anyway?"
    }

    /**
     * What the reader is told when the HTML went somewhere else. Empty when there was no question to answer, so a
     * document with nothing relative gets no warning it does not need.
     */
    fun elsewhereNote(relativeTargets: Int): String {
        if (relativeTargets <= 0) return ""
        val what = if (relativeTargets == 1) "1 relative image or link" else "$relativeTargets relative images or links"
        // NO "Saved elsewhere:" PREFIX. The line this sentence travels in has already said where the file went, so the
        // prefix repeated the fact and then the sentence repeated it again with "from there" - three references to one
        // location in one line, at 148 characters. Measured, not guessed: the same line is 125 without it.
        return "the $what will not resolve from here"
    }
}
