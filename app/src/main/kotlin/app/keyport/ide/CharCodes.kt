package app.keyport.ide

/**
 * The code points in a piece of text, for the "why does this not match?" moment.
 *
 * A zero-width space pasted from a web page, a non-breaking space where a normal one looks identical, a carriage return
 * left by a Windows file: on a phone they are invisible and the difference is the whole bug. This names them - `U+00A0`
 * for a no-break space, `U+200B` for a zero-width space - and writes ordinary characters as themselves so the line stays
 * readable, with a count when the selection is longer than the cap.
 *
 * The cap exists because a selection can be a whole file: the first [LIMIT] code points are named and the rest are
 * counted, which is what a reader checking one suspect character needs.
 */
object CharCodes {
    const val LIMIT = 24

    /** A short name for the invisible characters a reader is usually hunting, or null for anything else. */
    private fun name(cp: Int): String? = when (cp) {
        0x09 -> "TAB"
        0x0A -> "LF"
        0x0D -> "CR"
        0x20 -> "SP"
        0xA0 -> "NBSP"
        0x200B -> "ZWSP"
        0x200C -> "ZWNJ"
        0x200D -> "ZWJ"
        0x200E -> "LRM"
        0x200F -> "RLM"
        0x2028 -> "LSEP"
        0x2029 -> "PSEP"
        0xFEFF -> "BOM"
        else -> null
    }

    fun describe(text: String): String? {
        if (text.isEmpty()) return null
        val cps = text.codePoints().toArray()
        val shown = cps.take(LIMIT).joinToString(" ") { cp ->
            val tag = name(cp)
            if (tag != null) "U+" + hex(cp) + "(" + tag + ")" else "U+" + hex(cp)
        }
        val more = if (cps.size > LIMIT) " +" + (cps.size - LIMIT) + " more" else ""
        return shown + more
    }

    private fun hex(cp: Int): String {
        val s = Integer.toHexString(cp).uppercase()
        return if (s.length >= 4) s else "0".repeat(4 - s.length) + s
    }
}
