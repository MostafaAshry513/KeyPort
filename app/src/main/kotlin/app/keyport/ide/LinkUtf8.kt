package app.keyport.ide

/**
 * UTF-8 decoder for the link input stream, which arrives in chunks that can split a character.
 *
 * A link chunk is whatever the paired phone sent in one go, and an Arabic letter is two bytes, so a letter can
 * straddle two chunks. Decoding each chunk on its own turns the split letter into U+FFFD, and that replacement
 * character is what reaches the shell. This keeps the unfinished tail of a chunk and puts it in front of the
 * next one, so a letter is only ever decoded whole.
 */
class LinkUtf8 {
    private var tail = ByteArray(0)

    /** Decode [chunk] on top of whatever the last chunk left unfinished. */
    @Synchronized
    fun decode(chunk: ByteArray): String {
        if (chunk.isEmpty()) return ""
        val all = if (tail.isEmpty()) chunk else tail + chunk
        val cut = completePrefix(all)
        tail = if (cut >= all.size) ByteArray(0) else all.copyOfRange(cut, all.size)
        return String(all, 0, cut, Charsets.UTF_8)
    }

    /** Forget a half character held from a stream that ended: the next stream starts on a character boundary. */
    @Synchronized
    fun reset() {
        tail = ByteArray(0)
    }

    /** Length of the longest prefix of [b] that ends on a character boundary. */
    private fun completePrefix(b: ByteArray): Int {
        var i = b.size - 1
        var back = 0
        while (i >= 0 && back < 3 && (b[i].toInt() and 0xC0) == 0x80) { i--; back++ }
        if (i < 0) return b.size           // continuation bytes with no lead: nothing to complete
        val lead = b[i].toInt() and 0xFF
        val need = when {
            lead < 0x80 -> 1
            lead and 0xE0 == 0xC0 -> 2
            lead and 0xF0 == 0xE0 -> 3
            lead and 0xF8 == 0xF0 -> 4
            else -> 1                      // not a lead byte: let the decoder replace it
        }
        return if (b.size - i < need) i else b.size
    }
}
