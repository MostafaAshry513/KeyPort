package app.keyport.ide

/** Result of preparing raw bytes for a tab: text plus how the tab must behave. */
class Prepared(val text: String, val enc: EncodingInfo, val policy: OpenPolicy, val truncated: Boolean, val statusNote: String? = null)

object LargeOpen {
    /**
     * The window a truncated tab shows, and the only part of an over-cap file that is read at all. It is
     * NORMAL_MAX_BYTES on purpose: a tab holds one text node, and a 2 MB single node is not something the dump
     * tool can walk (it dies in AccessibilityNodeInfoDumper.childNafCheck), while four live copies of a 12 MB
     * file before anything is drawn is wrong whoever survives it.
     */
    const val VIEW_BYTES = LargeFileStrategy.NORMAL_MAX_BYTES

    /** [bytes] is at most LIGHT_MAX_BYTES+1; [fullSize] is the real size. Null when the file is binary. */
    fun prepare(bytes: ByteArray, fullSize: Long): Prepared? {
        var data = bytes
        var cut = false
        if (fullSize > LargeFileStrategy.LIGHT_MAX_BYTES || bytes.size > LargeFileStrategy.LIGHT_MAX_BYTES) {
            val n = minOf(bytes.size.toLong(), VIEW_BYTES).toInt()
            var end = n
            while (end > 0 && bytes[end - 1].toInt() != 10 && n - end < 200_000) end--
            if (end > 0 && bytes[end - 1].toInt() == 10) data = bytes.copyOf(end)
            else {
                // No line break to cut at: do not cut a multibyte UTF-8 character in half (Arabic would turn into mojibake).
                val safe = EncodingTools.utf8SafeEnd(bytes, n)
                val trimmed = bytes.copyOf(safe)
                data = if (safe < n && !EncodingTools.isValidUtf8(bytes.copyOf(n)) && EncodingTools.isValidUtf8(trimmed)) trimmed else bytes.copyOf(n)
            }
            cut = true
        }
        val dec = EncodingTools.decode(data)
        if (dec.info.binary) return null
        var max = 0; var cur = 0
        for (c in dec.text) { if (c == '\n') { if (cur > max) max = cur; cur = 0 } else cur++ }
        if (cur > max) max = cur
        val p = LargeFileStrategy.decide(fullSize, max, false)
        val pol = if (cut) p.copy(editable = false, highlight = false, lsp = false, outline = false, wordWrap = false,
            reason = "file is ${fullSize shr 20} MB, showing the first ${VIEW_BYTES shr 20} MB read-only") else p
        // The truncation has to stay on screen for as long as it is in force: a tab showing 2 of 13 MB that says only
        // "read-only" tells the user the file is protected when the truth is that most of it is missing.
        val status = if (cut) "read-only, first ${VIEW_BYTES shr 20} of ${fullSize shr 20} MB" else null
        return Prepared(dec.text, dec.info, pol, cut, status)
    }

    fun apply(doc: Doc, pr: Prepared) {
        doc.enc = pr.enc
        doc.light = pr.policy.mode != FileMode.NORMAL
        doc.readOnly = !pr.policy.editable
        doc.note = if (doc.light) pr.policy.reason else null
        doc.statusNote = pr.statusNote
    }

    /** True when the first [n] bytes look like binary data: a NUL byte, or many control bytes that are not tab/CR/LF/FF/ESC. */
    fun looksBinary(bytes: ByteArray, n: Int = 8192): Boolean {
        val m = minOf(n, bytes.size)
        if (m == 0) return false
        var ctl = 0
        for (i in 0 until m) {
            val b = bytes[i].toInt() and 0xFF
            if (b == 0) return true
            if (b < 32 && b != 9 && b != 10 && b != 13 && b != 12 && b != 27) ctl++
        }
        return ctl * 100 > m * 10
    }

    /** Read at most LIGHT_MAX_BYTES+1 bytes from a stream. */
    fun readCapped(input: java.io.InputStream): ByteArray = readWindow(input, LargeFileStrategy.LIGHT_MAX_BYTES + 1)

    /** Read at most [cap] bytes from a stream: the whole file when it fits, else just the window the tab will show. */
    fun readWindow(input: java.io.InputStream, cap: Long): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(64 * 1024)
        while (out.size() < cap) {
            val n = input.read(buf, 0, minOf(buf.size.toLong(), cap - out.size()).toInt())
            if (n < 0) break
            out.write(buf, 0, n)
        }
        return out.toByteArray()
    }
}
