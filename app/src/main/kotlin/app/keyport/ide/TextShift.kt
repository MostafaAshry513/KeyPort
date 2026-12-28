package app.keyport.ide

/**
 * Where a caret ends up once a batch of replacements is applied to the text it was measured in.
 *
 * Every batch command in this file's neighbourhood (indent, comment, and anything else that edits several lines at
 * once) builds its edits against the ORIGINAL text and then has to say where the carets go. That rule is one rule, so
 * it is written once here instead of once per command: a replacement that starts before the caret shifts it by the
 * length difference, a replacement that starts exactly where the caret sits applies to it (an insertion at the caret
 * is text the caret now sits after), and a caret inside a removed range lands where that range began.
 */
internal object TextShift {
    fun apply(off: Int, reps: List<Rep>): Int {
        var delta = 0
        for (r in reps) {
            if (r.start > off) break
            if (off < r.end) return r.start + delta + minOf(off - r.start, r.text.length)
            delta += r.text.length - (r.end - r.start)
        }
        return off + delta
    }
}
