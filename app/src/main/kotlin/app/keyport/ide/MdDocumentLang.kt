package app.keyport.ide

/**
 * WHAT LANGUAGE A DOCUMENT IS WRITTEN IN, for the two attributes an exported page needs.
 *
 * [MdHtml] writes `<html lang="en">` with no `dir`, which is right for the code this app is written in and wrong for most
 * of what this user writes: an Arabic document exported from here arrives left-aligned, with its full stops and commas at
 * the wrong end of the line and its mixed English words in the wrong order. `<html lang="ar" dir="rtl">` is the whole
 * fix, and it costs one pass over the text.
 *
 * THE RULE IS A MAJORITY, NOT A PRESENCE. One Arabic word in an English README must not flip the page, and one English
 * sentence in an Arabic document must not flip it back - so the counts are compared and the larger wins. A tie goes to
 * English, which is the language the app's own documents and the documents that get exported most often are in, and a
 * wrong `lang` on a tie is a smaller harm than a wrong `dir`.
 *
 * CODE IS NOT PROSE and is not counted. A fenced block or an inline span is Latin identifiers by nature, so an Arabic
 * document with a page of code in it would be pushed back to English by its own examples. Fences and backtick spans are
 * stripped before the count.
 */
object MdDocumentLang {

    /** @param code the BCP-47 tag for the page, @param rtl whether the page reads right to left */
    data class Lang(val code: String, val rtl: Boolean)

    private val ENGLISH = Lang("en", false)
    private val ARABIC = Lang("ar", true)

    fun of(text: String): Lang {
        val prose = proseOnly(text)
        var arabic = 0
        var latin = 0
        for (c in prose) {
            when {
                isArabic(c) -> arabic++
                c in 'a'..'z' || c in 'A'..'Z' -> latin++
            }
        }
        return if (arabic > latin) ARABIC else ENGLISH
    }

    /** Arabic letters across the blocks Unicode spreads them over: the main block, the supplement, and the two forms. */
    internal fun isArabic(c: Char): Boolean {
        val v = c.code
        return v in 0x0600..0x06FF || v in 0x0750..0x077F || v in 0x08A0..0x08FF ||
            v in 0xFB50..0xFDFF || v in 0xFE70..0xFEFF
    }

    /**
     * The text with its code removed: fenced blocks whole, then inline backtick spans. Deliberately crude about the fence
     * marker - three or more backticks or tildes open a fence and the same kind closes it - because the alternative is a
     * second markdown parser here, and a miscount only matters when the document is nearly balanced.
     */
    internal fun proseOnly(text: String): String {
        val out = StringBuilder(text.length)
        var fence: String? = null
        for (line in text.lineSequence()) {
            val trimmed = line.trimStart()
            val marker = when {
                trimmed.startsWith("```") -> "```"
                trimmed.startsWith("~~~") -> "~~~"
                else -> null
            }
            if (fence == null) {
                if (marker != null) { fence = marker; continue }
                out.append(stripInlineCode(line)).append('\n')
            } else if (marker == fence) {
                fence = null
            }
        }
        return out.toString()
    }

    private fun stripInlineCode(line: String): String {
        val b = StringBuilder(line.length)
        var i = 0
        while (i < line.length) {
            if (line[i] == '`') {
                val close = line.indexOf('`', i + 1)
                if (close < 0) { b.append(line, i, line.length); break }
                i = close + 1
                continue
            }
            b.append(line[i]); i++
        }
        return b.toString()
    }
}
