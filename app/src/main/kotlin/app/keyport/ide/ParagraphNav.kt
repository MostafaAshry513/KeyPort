package app.keyport.ide

/**
 * The start of the next or previous paragraph, for moving the caret a paragraph at a time.
 *
 * Ctrl+Down and Ctrl+Up move by paragraph in every desktop editor; on a phone there is no such key, and scrolling a
 * long note to the next block of text is a fling. A paragraph here is the same unit [Paragraph] selects: a run of
 * non-blank lines separated by blank ones.
 *
 * The step lands on the FIRST line of the paragraph, which is where a reader means to start reading or editing, and it
 * does not wrap: past the last paragraph there is nothing, so the caller says so instead of jumping to the top of the
 * note. A caret already at the start of a paragraph steps to the next one, so pressing the command twice moves twice.
 */
object ParagraphNav {
    fun step(content: String, line: Int, forward: Boolean): Int? {
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (line < 0 || line > last) return null
        fun blank(l: Int) = MdLineScan.body(content, starts, l).isBlank()
        if (forward) {
            var l = line
            while (l <= last && !blank(l)) l++
            while (l <= last && blank(l)) l++
            return if (l <= last) l else null
        }
        var l = line - 1
        while (l >= 0 && blank(l)) l--
        if (l < 0) return null
        while (l > 0 && !blank(l - 1)) l--
        return l
    }
}
