package app.keyport.ide

import io.github.rosemoe.sora.widget.CodeEditor

/**
 * Ctrl+] / Ctrl+[ : indent or outdent the lines and keep the caret (or selection) on the same text.
 * The caret column moves with its line by the width that was added or removed, so it never depends on how the editor
 * shifts a caret that sits exactly where text is inserted (a caret at column 0 would otherwise stay at column 0).
 */
/** The indent unit chosen in settings (tabSize and insertSpaces), shared by the Tab key, Ctrl+] / Ctrl+[ and formatting. */
object IndentStyle {
    @Volatile var tabSize = 4
    @Volatile var insertSpaces = true
    val unit: String get() = if (insertSpaces) " ".repeat(tabSize.coerceIn(Settings.TAB_MIN, Settings.TAB_MAX)) else "\t"
    /** Characters to strip from the start of [s] when outdenting: one tab, or up to a unit of spaces. */
    fun outdentChars(s: String): Int =
        if (s.startsWith("\t")) 1 else s.takeWhile { it == ' ' }.length.coerceAtMost(tabSize.coerceIn(Settings.TAB_MIN, Settings.TAB_MAX))
}

object IndentCaret {
    /** Columns added (indent) or removed (outdent, as a negative number) on a line with text [s]. */
    fun delta(s: String, out: Boolean): Int =
        if (!out) (if (s.isNotEmpty()) IndentStyle.unit.length else 0)
        else -IndentStyle.outdentChars(s)

    fun apply(ed: CodeEditor, out: Boolean) {
        val c = ed.cursor
        val l1 = c.leftLine; val c1 = c.leftColumn; val l2 = c.rightLine; val c2 = c.rightColumn
        val sel = c.isSelected
        val t = ed.text
        val a = minOf(l1, l2)
        var b = maxOf(l1, l2)
        if (b > a && sel && (if (l2 >= l1) c2 else c1) == 0) b--
        val d = (a..b).associateWith { delta(t.getLineString(it), out) }
        EditOps.indent(ed, out)
        fun col(line: Int, old: Int): Int = (old + (d[line] ?: 0)).coerceAtLeast(0).coerceAtMost(t.getColumnCount(line))
        val n1 = col(l1, c1); val n2 = col(l2, c2)
        if (sel) ed.setSelectionRegion(l1, n1, l2, n2, false) else ed.setSelection(l1, n1)
    }
}

/** Layout rules for short and landscape windows with the keyboard up. */
object DrawerTop {
    /** Top edge (px, inside the content box) of the phone-width floating sidebar: below the menu and tab strip, and below the terminal header and banner while the terminal shows. */
    fun px(squeezed: Boolean, menuBarBottom: Int, tabBarBottom: Int, termChromeBottom: Int, showTerm: Boolean, contentTop: Int): Int =
        if (squeezed) 0 else (maxOf(menuBarBottom, tabBarBottom, if (showTerm) termChromeBottom else 0) - contentTop).coerceAtLeast(0)
}

object Squeeze {
    /** Hide the terminal panel and the status line so the editor keeps the room. */
    fun squeezed(imeShown: Boolean, terminalFocus: Boolean, heightDp: Int, widthDp: Int): Boolean =
        imeShown && !terminalFocus && (heightDp < 480 || widthDp > heightDp)

    /** Use the one-row find bar. */
    fun compactFind(imeShown: Boolean, heightDp: Int, widthDp: Int): Boolean = heightDp < 480 || (imeShown && widthDp > heightDp)

    /**
     * Chrome rows for the menu bar and the file tabs: one row when the window is short and wide, else two.
     * A portrait split-screen window is short as well (height under 480dp and under its width), and there a
     * single row clipped the menu groups mid-word, so the one-row layout also needs 600dp of width.
     */
    fun chromeRows(shortH: Boolean, landscape: Boolean, widthDp: Int): Int =
        if (shortH && landscape && widthDp >= 600) 1 else 2
}
