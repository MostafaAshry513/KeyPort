package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * When a language-server answer may still be written to the buffer, and what the user is told when it may not.
 *
 * THE CASE THIS EXISTS FOR is the second one: the buffer never moved, so the text comparison the commands already had says
 * "unchanged", while the server holds an older copy of the file and the answer describes text that is no longer on screen.
 * Applying that is not a wrong message, it is a wrong write.
 */
class LspApplyTest {

    private fun refusal(bufferUnchanged: Boolean = true, serverBehind: Boolean = false,
                        requested: Int? = 7, current: Int? = 7, what: String = "renamed",
                        edited: Int? = null) =
        LspApply.refusal(requested, current, serverBehind, bufferUnchanged, what, edited)

    @Test fun `a current answer on an unchanged buffer is applied`() {
        assertNull(refusal())
    }

    @Test fun `a buffer that moved is refused as stale`() {
        val r = refusal(bufferUnchanged = false)
        assertEquals("stale", r?.token)
        assertTrue(r!!.sentence.contains("the file changed"))
    }

    @Test fun `a server holding an older copy is refused, though the buffer never moved`() {
        // THE ONE A TEXT COMPARISON CANNOT SEE: bufferUnchanged stays true and the answer is still about older text.
        val r = refusal(serverBehind = true)
        assertEquals("behind", r?.token)
        assertTrue(r!!.sentence.contains("older copy"))
    }

    @Test fun `an edit the server computed against another version is refused, though the buffer never moved`() {
        // THE VERSION, NOT THE TEXT. The bytes are identical, so the text comparison says unchanged, and the edit is
        // applied to a document the server never saw - a save, a revert, or a sync that bumped the version without
        // changing one byte. Measured on 77bbbb96 before this case existed: the same operands returned null, which is
        // the apply. This is the case the version carry out of documentChanges exists for.
        val r = refusal(requested = 7, current = 7, edited = 5)
        assertEquals("moved", r?.token)
        assertTrue(r!!.sentence.contains("version 5"))
        assertTrue(r!!.sentence.contains("now at 7"))
    }

    @Test fun `an edit with no stated version is judged by the text, not refused for the want of one`() {
        // THE CONTROL. Servers that answer with `changes` state no version at all, and a missing operand must not
        // become a refusal: that would red every rename from a server that never claimed a version.
        assertNull(refusal(requested = 7, current = 7, edited = null))
    }

    @Test fun `a version that moved under the answer is refused`() {
        val r = refusal(requested = 7, current = 9)
        assertEquals("moved", r?.token)
        assertTrue(r!!.sentence.contains("re-read this file"))
    }

    @Test fun `behind outranks moved, because it is the one the buffer cannot show`() {
        val r = refusal(serverBehind = true, requested = 7, current = 9)
        assertEquals("behind", r?.token)
    }

    @Test fun `an unknown version refuses nothing`() {
        // A version the client never recorded is not evidence of staleness, and refusing on it would block correct work.
        assertNull(refusal(requested = null, current = 7))
        assertNull(refusal(requested = 7, current = null))
    }

    @Test fun `the sentence names the operation that was refused`() {
        assertTrue(refusal(serverBehind = true, what = "formatted")!!.sentence.contains("Not formatted"))
        assertTrue(refusal(serverBehind = true, what = "applied")!!.sentence.contains("Not applied"))
    }

    @Test fun `a current answer carries no warning at all`() {
        // THE OTHER HALF OF THE RULE, and the reason the banner had to go: a warning on an answer that is not stale teaches
        // people to ignore the warning on the one that is.
        assertEquals("", LspApply.note(false))
    }

    @Test fun `an answer from a server that is behind says so in its own words`() {
        val note = LspApply.note(true)
        assertTrue(note.contains("behind"))
        assertTrue(note.contains("older text"))
    }
}
