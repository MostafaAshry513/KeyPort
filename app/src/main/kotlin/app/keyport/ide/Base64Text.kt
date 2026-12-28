package app.keyport.ide

import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.util.Base64

/**
 * Base64 for the selection/word commands, text in and text out.
 *
 * Encode is UTF-8 bytes -> standard padded Base64. Decode ignores whitespace (line-wrapped Base64 is common in
 * tokens/pastes), refuses anything that is not valid Base64, and decodes the bytes as STRICT UTF-8: a token for
 * binary data comes back as null rather than inserting replacement characters into the editor.
 */
object Base64Text {
    fun encode(text: String): String = Base64.getEncoder().encodeToString(text.toByteArray(Charsets.UTF_8))

    fun decode(text: String): String? {
        val clean = text.filterNot { it.isWhitespace() }
        if (clean.isEmpty()) return null
        val bytes = try { Base64.getDecoder().decode(clean) } catch (e: IllegalArgumentException) { return null }
        val decoder = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
        return try { decoder.decode(ByteBuffer.wrap(bytes)).toString() } catch (e: CharacterCodingException) { null }
    }
}
