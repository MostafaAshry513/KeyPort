package app.keyport.ide

/** Result of preparing raw bytes for a tab: text plus how the tab must behave. */
class Prepared(val text: String, val enc: EncodingInfo, val policy: OpenPolicy, val truncated: Boolean)

object LargeOpen {
    const val VIEW_BYTES = 2 shl 20

    /** [bytes] is at most LIGHT_MAX_BYTES+1; [fullSize] is the real size. Null when the file is binary. */
    fun prepare(bytes: ByteArray, fullSize: Long): Prepared? {
        var data = bytes
        var cut = false
        if (fullSize > LargeFileStrategy.LIGHT_MAX_BYTES || bytes.size > LargeFileStrategy.LIGHT_MAX_BYTES) {
            val n = minOf(bytes.size, VIEW_BYTES)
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
        return Prepared(dec.text, dec.info, pol, cut)
    }

    fun apply(doc: Doc, pr: Prepared) {
        doc.enc = pr.enc
        doc.light = pr.policy.mode != FileMode.NORMAL
        doc.readOnly = !pr.policy.editable
        doc.note = if (doc.light) pr.policy.reason else null
    }

    /** Read at most LIGHT_MAX_BYTES+1 bytes from a stream. */
    fun readCapped(input: java.io.InputStream): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(64 * 1024)
        val cap = LargeFileStrategy.LIGHT_MAX_BYTES + 1
        while (out.size() < cap) {
            val n = input.read(buf, 0, minOf(buf.size.toLong(), cap - out.size()).toInt())
            if (n < 0) break
            out.write(buf, 0, n)
        }
        return out.toByteArray()
    }
}
