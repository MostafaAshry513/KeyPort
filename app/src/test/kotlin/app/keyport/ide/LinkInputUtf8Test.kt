package app.keyport.ide

import android.app.Activity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * LINK-UTF8: the bytes of a link input chunk are decoded as one stream, not one chunk at a time.
 *
 * The paired phone sends its input in chunks, and an Arabic letter is two bytes, so a letter can arrive split
 * across two of them. Decoding each chunk on its own used to turn the two halves into U+FFFD, and that is what
 * the shell received instead of the letter. Every split point of the word is tried here, including the ones that
 * cut a letter in half.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class LinkInputUtf8Test {
    private fun pane(): Pair<TerminalPane, StringBuilder> {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val p = TerminalPane(act, SshVault(act))
        val seen = StringBuilder()
        p.linkTextForTest = { seen.append(it) }
        return p to seen
    }

    private fun assertEverySplit(text: String) {
        val bytes = text.toByteArray(Charsets.UTF_8)
        val (p, seen) = pane()
        for (cut in 1 until bytes.size) {
            seen.setLength(0)
            p.linkInput(bytes.copyOfRange(0, cut))
            p.linkInput(bytes.copyOfRange(cut, bytes.size))
            val got = seen.toString()
            assertFalse("split at byte $cut of $text: a replacement character reached the shell ($got)", got.contains('\uFFFD'))
            assertEquals("split at byte $cut of $text", text, got)
        }
    }

    /** Arabic letters are two bytes each, so every second split point cuts one in half. */
    @Test fun arabicWordSplitAtEveryByte() = assertEverySplit("\u0645\u0631\u062d\u0628\u0627")

    /** A three-byte letter, split at both of its inner boundaries. */
    @Test fun threeByteLetterSplitAtEveryByte() = assertEverySplit("\u20ac\u20ac")

    /** A four-byte character, split at all three of its inner boundaries. */
    @Test fun fourByteCharacterSplitAtEveryByte() = assertEverySplit("\ud83d\ude00\ud83d\ude00")

    /** Chunk boundaries that fall between characters stay exactly as they are. */
    @Test fun wholeCharactersAreUnaffected() = assertEverySplit("ab\u0645cd")

    /**
     * LINK-UTF8-RESET: a link that dropped in the middle of a letter must not hand that half letter to the next
     * session. The first byte of a two-byte Arabic letter is left behind, the session ends, the next session types
     * "a", and the shell must see "a" alone rather than a replacement character in front of it.
     */
    @Test fun aNewSessionDoesNotInheritAHalfCharacter() {
        val (p, seen) = pane()
        p.linkInput("\u0645".toByteArray(Charsets.UTF_8).copyOfRange(0, 1))
        seen.setLength(0)
        p.linkInputReset()
        p.linkInput("a".toByteArray(Charsets.UTF_8))
        assertFalse("a half character from the last session reached the shell ($seen)", seen.contains('\uFFFD'))
        assertEquals("a", seen.toString())
    }
}
