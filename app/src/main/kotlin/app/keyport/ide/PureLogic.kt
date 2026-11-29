package app.keyport.ide

/** Find query with VS Code "selected field" behaviour: after reopening with a query, typing replaces it. */
class FindField {
    var text = ""
    var fresh = false

    /** Bar opened (Ctrl+F): an existing query counts as selected. */
    fun open(selection: String? = null) {
        if (!selection.isNullOrEmpty() && !selection.contains('\n')) text = selection
        fresh = text.isNotEmpty()
    }

    fun type(c: Char) { text = (if (fresh) "" else text) + c; fresh = false }
    fun backspace() { text = if (fresh) "" else text.dropLast(1); fresh = false }
}

/** pdb command line for the server terminal. Breakpoints are 0-based lines. */
object Pdb {
    fun command(dest: String, breakpoints: Collection<Int>): String {
        val sb = StringBuilder("python3 -m pdb")
        for (l in breakpoints) sb.append(" -c ").append(Tasks.shellQuote("b $dest:${l + 1}"))
        if (breakpoints.isNotEmpty()) sb.append(" -c continue")
        sb.append(' ').append(Tasks.shellQuote(dest))
        return sb.toString()
    }
}

object ScrollMath {
    /** New scroll offset that keeps the item at [index] (fixed [rowPx] tall) inside the viewport, or [value] when already visible. */
    fun keepInView(index: Int, rowPx: Int, value: Int, viewH: Int): Int {
        if (viewH <= 0) return value
        val top = index * rowPx
        val bottom = top + rowPx
        return when {
            top < value -> top
            bottom > value + viewH -> (bottom - viewH).coerceAtLeast(0)
            else -> value
        }
    }
}

/** Status line text. Pure so the layout of the line can be unit tested. */
object StatusLine {
    const val HINT = "Ctrl+P files  Ctrl+Shift+P commands  Ctrl+F find  Ctrl+G line  Ctrl+B tree  Ctrl+` terminal"

    fun text(
        language: String, cursor: String, crumbs: String, problems: Int, remote: Boolean,
        readOnly: Boolean, light: Boolean, encoding: String?, theme: String, hint: Boolean = true,
    ): String = buildString {
        append(language).append("   ").append(cursor).append("   ")
        if (crumbs.isNotEmpty()) append(crumbs).append("   ")
        if (problems > 0) append(problems).append(" problems   ")
        if (remote) append("remote   ")
        if (readOnly) append("read-only   ") else if (light) append("light mode   ")
        if (encoding != null) append(encoding).append("   ")
        append(theme).append("   ")
        if (hint) append(HINT)
    }
}
