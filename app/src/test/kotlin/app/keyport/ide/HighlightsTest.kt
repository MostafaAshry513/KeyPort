package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * What the editor holds after a highlight request settles: the answer, nothing, or untouched.
 *
 * THE THIRD CASE IS THE ONE THIS EXISTS FOR. A request that failed used to leave its marks painted, on a word the buffer
 * had already moved past - so the screen said "this name is still here" about a name that was no longer there.
 */
class HighlightsTest {

    @Test fun `an answer that is still the newest request is painted`() {
        assertEquals(listOf(1, 2, 3), Highlights.after(listOf(1, 2, 3), stillCurrent = true, failed = false))
    }

    @Test fun `an answer with no ranges clears the marks`() {
        assertEquals(emptyList<Int>(), Highlights.after(emptyList<Int>(), stillCurrent = true, failed = false))
    }

    @Test fun `a failed request clears the marks instead of leaving them on an old word`() {
        assertEquals(emptyList<Int>(), Highlights.after<Int>(null, stillCurrent = true, failed = true))
    }

    @Test fun `an answer overtaken by a newer request leaves the editor alone`() {
        // null is not "no ranges": blanking here would blink the marks the newer request is about to paint.
        assertNull(Highlights.after(listOf(1, 2), stillCurrent = false, failed = false))
    }
}
