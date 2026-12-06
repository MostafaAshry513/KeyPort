package app.keyport.ide

import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.Charset
import java.nio.charset.CodingErrorAction

enum class LineEnding(val seq: String) { LF("\n"), CRLF("\r\n"), CR("\r") }

data class EncodingInfo(
    val charset: String,          // e.g. "UTF-8", "UTF-16LE", "windows-1252"
    val bom: Boolean,
    val lineEnding: LineEnding,   // dominant ending
    val mixedLineEndings: Boolean,
    val binary: Boolean,
    val finalNewline: Boolean,
)

data class Decoded(val text: String, val info: EncodingInfo)

/** Detect and round-trip file encoding, BOM and line endings. Decoded text is always LF-normalised. */
object EncodingTools {
    private val BOMS = listOf(
        Triple(byteArrayOf(0xFF.toByte(), 0xFE.toByte(), 0, 0), "UTF-32LE", 4),
        Triple(byteArrayOf(0, 0, 0xFE.toByte(), 0xFF.toByte()), "UTF-32BE", 4),
        Triple(byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()), "UTF-8", 3),
        Triple(byteArrayOf(0xFF.toByte(), 0xFE.toByte()), "UTF-16LE", 2),
        Triple(byteArrayOf(0xFE.toByte(), 0xFF.toByte()), "UTF-16BE", 2),
    )

    private fun validUtf32le(b: ByteArray): Boolean {
        if (b.size % 4 != 0) return false
        // FF FE 00 00 is also UTF-16LE BOM plus a leading NUL. Treat it as UTF-32LE
        // only when the following scalar bytes have a UTF-32 shape, not UTF-16 pairs.
        if (b.size >= 8 && !(b[5] == 0.toByte() && b[6] == 0.toByte() && b[7] == 0.toByte())) return false
        var i = 4
        while (i < b.size) {
            val cp = (b[i].toInt() and 0xFF) or ((b[i + 1].toInt() and 0xFF) shl 8) or ((b[i + 2].toInt() and 0xFF) shl 16) or ((b[i + 3].toInt() and 0xFF) shl 24)
            if (cp < 0 || cp > 0x10FFFF || cp in 0xD800..0xDFFF) return false
            i += 4
        }
        return true
    }

    private fun startsWith(b: ByteArray, p: ByteArray) = b.size >= p.size && p.indices.all { b[it] == p[it] }

    fun detectLineEnding(text: String): Triple<LineEnding, Boolean, Int> {
        var lf = 0; var crlf = 0; var cr = 0
        var i = 0
        while (i < text.length) {
            val c = text[i]
            if (c == '\r') { if (i + 1 < text.length && text[i + 1] == '\n') { crlf++; i++ } else cr++ }
            else if (c == '\n') lf++
            i++
        }
        val total = lf + crlf + cr
        val dom = when { total == 0 -> LineEnding.LF; crlf >= lf && crlf >= cr -> LineEnding.CRLF; cr > lf -> LineEnding.CR; else -> LineEnding.LF }
        val kinds = listOf(lf, crlf, cr).count { it > 0 }
        return Triple(dom, kinds > 1, total)
    }

    fun isValidUtf8(b: ByteArray): Boolean = strictUtf8(b, 0) != null

    /** [n] or a smaller length that does not end in the middle of a UTF-8 character. */
    fun utf8SafeEnd(b: ByteArray, n: Int): Int {
        if (n <= 0) return n
        var k = n - 1
        var back = 0
        while (k > 0 && back < 3 && (b[k].toInt() and 0xC0) == 0x80) { k--; back++ }
        val lead = b[k].toInt() and 0xFF
        val need = when { lead >= 0xF0 -> 4; lead >= 0xE0 -> 3; lead >= 0xC0 -> 2; else -> 1 }
        return if (need > n - k) k else n
    }

    private fun strictUtf8(b: ByteArray, off: Int): String? = try {
        Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(b, off, b.size - off)).toString()
    } catch (e: CharacterCodingException) { null }

    /** UTF-16 without BOM: lots of NULs in alternating positions of the first 4KB. */
    private fun guessUtf16(b: ByteArray): String? {
        val n = minOf(b.size, 4096) / 2 * 2
        if (n < 4) return null
        var even = 0; var odd = 0
        for (i in 0 until n step 2) { if (b[i].toInt() == 0) even++; if (b[i + 1].toInt() == 0) odd++ }
        val pairs = n / 2
        return when {
            odd > pairs * 0.3 && even == 0 -> "UTF-16LE"
            even > pairs * 0.3 && odd == 0 -> "UTF-16BE"
            else -> null
        }
    }

    /** Bytes windows-1252 leaves undefined: decoded as U+FFFD, so saving would destroy them. ISO-8859-1 maps every byte and round-trips. */
    private val UNDEFINED_1252 = setOf(0x81, 0x8D, 0x8F, 0x90, 0x9D)

    fun decode(bytes: ByteArray, forceCharset: String? = null): Decoded {
        var off = 0
        var cs: String? = forceCharset
        var bom = false
        for ((p, name, len) in BOMS) if (startsWith(bytes, p)) {
            // FF FE 00 00 is also a UTF-16LE BOM followed by U+0000-ish data: accept UTF-32LE only if the length fits and every code point is valid.
            if (name == "UTF-32LE" && !validUtf32le(bytes)) continue
            if (cs == null || cs == name) { cs = name; off = len; bom = true }; break }
        var text: String? = null
        if (cs == null) {
            cs = guessUtf16(bytes)
            if (cs == null) {
                val head = bytes.copyOf(minOf(bytes.size, 8000))
                if (head.any { it.toInt() == 0 }) {
                    return Decoded(String(bytes, Charsets.ISO_8859_1), EncodingInfo("ISO-8859-1", false, LineEnding.LF, false, true, false))
                }
                text = strictUtf8(bytes, 0)
                cs = if (text != null) "UTF-8" else if (bytes.any { (it.toInt() and 0xFF) in UNDEFINED_1252 }) "ISO-8859-1" else "windows-1252"
            }
        }
        if (text == null) {
            val charset = Charset.forName(cs)
            text = String(bytes, off, bytes.size - off, charset)
        }
        val (le, mixed, _) = detectLineEnding(text)
        val norm = text.replace("\r\n", "\n").replace('\r', '\n')
        val controls = norm.count { it < ' ' && it != '\n' && it != '\t' && it != '\u000c' }
        val binary = norm.isNotEmpty() && controls.toDouble() / norm.length > 0.02
        return Decoded(norm, EncodingInfo(cs!!, bom, le, mixed, binary, norm.endsWith("\n")))
    }

    /**
     * Re-encode LF text using the original charset, BOM and dominant line ending.
     *
     * The text may already carry the ending: the "Change line ending" command (MainActivity.setEol) rewrites the
     * buffer to the chosen ending and records the same ending in the document's info, and the next save re-applies it -
     * which wrote CR CR LF into the file. Normalising here means the bytes depend only on [EncodingInfo.lineEnding],
     * never on which shape the caller hands over, and an LF buffer saved into a CRLF file still gets CRLF.
     */
    fun encode(text: String, info: EncodingInfo): ByteArray {
        val lf = if (text.indexOf('\r') < 0) text else text.replace("\r\n", "\n").replace('\r', '\n')
        val body = if (info.lineEnding == LineEnding.LF) lf else lf.replace("\n", info.lineEnding.seq)
        val cs = Charset.forName(info.charset)
        val out = java.io.ByteArrayOutputStream()
        if (info.bom) BOMS.firstOrNull { it.second == info.charset }?.let { out.write(it.first) }
        val encoded = cs.newEncoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).encode(java.nio.CharBuffer.wrap(body))
        val chunk = ByteArray(encoded.remaining())
        encoded.get(chunk)
        out.write(chunk)
        return out.toByteArray()
    }

    /**
     * Encode with the file's charset; when the text holds characters that charset cannot represent (e.g. Arabic typed into a
     * windows-1252 file), fall back to UTF-8 and say so through the returned info. Never throws for unmappable text.
     */
    fun encodeOrUtf8(text: String, info: EncodingInfo): Pair<ByteArray, EncodingInfo> =
        try { encode(text, info) to info }
        catch (_: java.nio.charset.CharacterCodingException) {
            val u = info.copy(charset = "UTF-8", bom = false)
            encode(text, u) to u
        }

    fun convertLineEnding(text: String, to: LineEnding): String =
        text.replace("\r\n", "\n").replace('\r', '\n').let { if (to == LineEnding.LF) it else it.replace("\n", to.seq) }

    fun label(info: EncodingInfo): String =
        info.charset.uppercase().replace("WINDOWS-1252", "CP1252") + (if (info.bom) " BOM" else "") + "  " + info.lineEnding.name +
            (if (info.mixedLineEndings) " (mixed)" else "")
}
