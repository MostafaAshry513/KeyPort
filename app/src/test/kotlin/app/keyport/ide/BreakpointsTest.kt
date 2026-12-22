package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * BREAKPOINTS OUTLIVE THE TAB, AND DROP THEMSELVES WHEN THE FILE MOVES.
 *
 * They used to live only on the Doc, so a closed tab, a reopened folder or a restart lost every one of them silently.
 * The store is one preferences string, and the rule is the one the product decided: a breakpoint whose file no longer
 * holds the bytes it was set against is dropped, not moved, because a breakpoint on the wrong line stops somewhere
 * plausible and the user debugs a line that is not theirs.
 *
 * What this file pins: the encoding survives a round trip, the cap is real, and the drop happens on a hash change and
 * on nothing else. What it cannot pin is the Activity wiring - that a save refreshes the stored hash and that a Doc
 * asks for its lines once when it is first activated. Those are the row's business.
 */
class BreakpointsTest {

    @Test fun aRoundTripKeepsTheLinesAndTheHash() {
        val m = LinkedHashMap<String, Breakpoints.Entry>()
        Breakpoints.put(m, "u:content://x/a.py", "hash1", listOf(4, 0, 2, 2))
        val back = Breakpoints.decode(Breakpoints.encode(m))
        assertEquals(listOf(0, 2, 4), back["u:content://x/a.py"]?.lines)
        assertEquals("hash1", back["u:content://x/a.py"]?.hash)
    }

    @Test fun anUnknownHashRoundTripsAsUnknown() {
        val m = LinkedHashMap<String, Breakpoints.Entry>()
        Breakpoints.put(m, "r:/srv/a.py", null, listOf(7))
        assertNull(Breakpoints.decode(Breakpoints.encode(m))["r:/srv/a.py"]?.hash)
    }

    @Test fun theSameFileMovedDropsTheLines() {
        val e = Breakpoints.Entry("hash1", listOf(3))
        assertEquals(listOf(3), Breakpoints.restore(e, "hash1"))
        // the file's bytes changed: the line numbers no longer mean what they meant
        assertNull(Breakpoints.restore(e, "hash2"))
        // unknown on either side is not evidence that it moved, so the lines stay
        assertEquals(listOf(3), Breakpoints.restore(Breakpoints.Entry(null, listOf(3)), "hash2"))
        assertEquals(listOf(3), Breakpoints.restore(e, null))
    }

    @Test fun theCapHoldsAndEvictsTheOldest() {
        val m = LinkedHashMap<String, Breakpoints.Entry>()
        for (i in 0 until Breakpoints.MAX_FILES + 10) Breakpoints.put(m, "u:file$i", "h", listOf(i))
        assertEquals(Breakpoints.MAX_FILES, m.size)
        // the first ten are gone, the newest are there: the cap cannot grow without bound
        assertNull(m["u:file0"])
        assertEquals(listOf(Breakpoints.MAX_FILES + 9), m["u:file${Breakpoints.MAX_FILES + 9}"]?.lines)
        // and a document cannot store more lines than the per-file cap
        val one = LinkedHashMap<String, Breakpoints.Entry>()
        Breakpoints.put(one, "u:many", "h", (0 until Breakpoints.MAX_LINES + 50).toList())
        assertEquals(Breakpoints.MAX_LINES, one["u:many"]?.lines?.size)
    }

    @Test fun theKeyIsTheUriOrTheServerPathAndNothingElse() {
        assertEquals("u:content://x/a.py", Breakpoints.key("content://x/a.py", "/srv/a.py"))
        assertEquals("r:/srv/a.py", Breakpoints.key(null, "/srv/a.py"))
        assertNull(Breakpoints.key(null, null))
    }
}
