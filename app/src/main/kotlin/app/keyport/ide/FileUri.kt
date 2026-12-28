package app.keyport.ide

/**
 * A device path as a `file://` URI, for pasting into a browser, a `curl` command or a share sheet.
 *
 * A plain path is not a URI: a space in it ends the URL, a `#` starts a fragment and a `?` starts a query, so a path like
 * `/storage/emulated/0/My Notes/a#1.txt` copied as text opens the wrong file or nothing at all. Every byte outside the
 * unreserved set is percent-encoded, and the slashes that separate the segments are kept - `file:///storage/emulated/0/My%20Notes/a%231.txt`.
 *
 * A path that is already a URI (it starts with a scheme) is returned unchanged, so a remote path or a `content://` uri is
 * never mangled into `file://content://…`.
 */
object FileUri {
    private const val UNRESERVED = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/"

    fun of(path: String): String? {
        val p = path.trim()
        if (p.isEmpty()) return null
        if (Regex("^[a-zA-Z][a-zA-Z0-9+.-]*://").containsMatchIn(p)) return p
        val sb = StringBuilder("file://")
        if (!p.startsWith("/")) sb.append('/')
        for (b in p.toByteArray(Charsets.UTF_8)) {
            val c = b.toInt() and 0xFF
            val ch = c.toChar()
            if (ch in UNRESERVED) sb.append(ch) else sb.append('%').append(HEX[c shr 4]).append(HEX[c and 0x0F])
        }
        return sb.toString()
    }

    private const val HEX = "0123456789ABCDEF"
}
