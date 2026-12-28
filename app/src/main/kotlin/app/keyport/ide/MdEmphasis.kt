package app.keyport.ide

/**
 * Toggle Markdown emphasis around a selection: wrap it, unwrap it when it already carries the markers (inside the
 * selection or just outside it), or with no selection insert an empty pair and put the caret between the markers.
 *
 * The edit is described against the ORIGINAL text ([replaceStart], [replaceEnd], [replacement]) and [selStart] /
 * [selEnd] are offsets in the text AFTER that replacement, so the caller applies one replace and selects the content
 * without recomputing anything. Markers are the caller's: `**` for bold and `_` for italic so the two never mistake
 * one another's delimiter. Exact marker text only - a half-wrapped selection is wrapped, not guessed at.
 */
object MdEmphasis {
    data class Edit(val replaceStart: Int, val replaceEnd: Int, val replacement: String, val selStart: Int, val selEnd: Int)

    fun toggle(content: String, start: Int, end: Int, marker: String): Edit? {
        if (marker.isEmpty()) return null
        val s = start.coerceIn(0, content.length)
        val e = end.coerceIn(0, content.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        val inner = content.substring(a, b)
        if (inner.length >= marker.length * 2 && inner.startsWith(marker) && inner.endsWith(marker)) {
            val bare = inner.substring(marker.length, inner.length - marker.length)
            return Edit(a, b, bare, a, a + bare.length)
        }
        if (a >= marker.length && b + marker.length <= content.length &&
            content.substring(a - marker.length, a) == marker &&
            content.substring(b, b + marker.length) == marker) {
            return Edit(a - marker.length, b + marker.length, inner, a - marker.length, b - marker.length)
        }
        if (a == b) return Edit(a, a, marker + marker, a + marker.length, a + marker.length)
        return Edit(a, b, marker + inner + marker, a + marker.length, b + marker.length)
    }
}
