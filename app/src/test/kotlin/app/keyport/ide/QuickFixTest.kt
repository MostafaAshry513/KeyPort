package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Which problems a code action is asked about, and when the answer cannot be applied. */
class QuickFixTest {

    @Test fun `a diagnostic whose range covers the line is sent`() {
        assertEquals(listOf(0), QuickFix.atLine(listOf(4 to 4), 4))
    }

    @Test fun `a diagnostic spanning three lines is sent for every line it covers`() {
        val spans = listOf(2 to 4)
        assertEquals(listOf(0), QuickFix.atLine(spans, 2))
        assertEquals(listOf(0), QuickFix.atLine(spans, 4))
    }

    @Test fun `a diagnostic on another line is not sent`() {
        assertEquals(emptyList<Int>(), QuickFix.atLine(listOf(4 to 4), 5))
    }

    @Test fun `only the problems on this line, in the order the app holds them`() {
        assertEquals(listOf(1, 2), QuickFix.atLine(listOf(1 to 1, 7 to 7, 7 to 7), 7))
    }

    @Test fun `an empty list of problems asks about none`() {
        assertEquals(emptyList<Int>(), QuickFix.atLine(emptyList(), 3))
    }

    @Test fun `a fix that stays in this file is not refused`() {
        assertNull(QuickFix.refusal(emptyList()))
    }

    @Test fun `a fix that names another file is refused, and the sentence names it`() {
        val why = QuickFix.refusal(listOf("lib.py"))
        assertTrue(why != null && why.contains("lib.py"))
    }
}
