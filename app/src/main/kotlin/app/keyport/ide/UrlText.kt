package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction

/**
 * RFC 3986 percent-encoding for the selection/word commands: unreserved characters (`A-Z a-z 0-9 - . _ ~`) stay,
 * every other UTF-8 byte becomes `%XX` with upper-case hex (space is `%20`, never `+`).
 *
 * Decoding turns `%XX` sequences back into bytes, copies other characters as their UTF-8 bytes (code points, so a
 * surrogate pair is one character) and then decodes the result as STRICT UTF-8. `+` is left as a literal plus (this is
 * percent-encoding, not form encoding), an incomplete or non-hex `%` sequence is refused, and bytes that are not valid
 * UTF-8 are refused - all with null so the caller leaves the buffer alone.
 */
object UrlText {
    private const val HEX = "0123456789ABCDEF"

    fun encode(text: String): String {
        val sb = StringBuilder()
        for (b in text.toByteArray(Charsets.UTF_8)) {
            val c = b.toInt() and 0xFF
            val unreserved = (c in 'A'.code..'Z'.code) || (c in 'a'.code..'z'.code) || (c in '0'.code..'9'.code) ||
                c == '-'.code || c == '.'.code || c == '_'.code || c == '~'.code
            if (unreserved) sb.append(c.toChar())
            else sb.append('%').append(HEX[c ushr 4]).append(HEX[c and 15])
        }
        return sb.toString()
    }

    fun decode(text: String): String? {
        val out = ByteArrayOutputStream()
        var i = 0
        while (i < text.length) {
            val c = text[i]
            if (c == '%') {
                if (i + 2 >= text.length) return null
                val hi = Character.digit(text[i + 1], 16)
                val lo = Character.digit(text[i + 2], 16)
                if (hi < 0 || lo < 0) return null
                out.write((hi shl 4) or lo)
                i += 3
            } else {
                val cp = text.codePointAt(i)
                out.write(String(Character.toChars(cp)).toByteArray(Charsets.UTF_8))
                i += Character.charCount(cp)
            }
        }
        val decoder = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
        return try { decoder.decode(ByteBuffer.wrap(out.toByteArray())).toString() } catch (e: CharacterCodingException) { null }
    }
}
