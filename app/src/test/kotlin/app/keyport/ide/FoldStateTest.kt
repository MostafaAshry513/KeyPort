package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class FoldStateTest {
    private fun st(vararg r: Pair<Int, Int>, lines: Int = 30) = FoldState().also { s -> r.forEach { assertTrue(s.fold(it.first, it.second, lines)) } }

    @Test fun foldHidesBodyAndMapsRows() {
        val s = st(3 to 6)
        assertEquals(3, s.hiddenTotal)
        assertFalse(s.isHidden(3)); assertTrue(s.isHidden(4)); assertTrue(s.isHidden(6)); assertFalse(s.isHidden(7))
        assertEquals(3, s.rowOfLine(3)); assertEquals(3, s.rowOfLine(5)); assertEquals(4, s.rowOfLine(7))
        assertEquals(3, s.lineOfRow(3, 30)); assertEquals(7, s.lineOfRow(4, 30)); assertEquals(29, s.lineOfRow(100, 30))
    }

    @Test fun rowLineRoundTripWithTwoFolds() {
        val s = st(2 to 4, 10 to 12)
        for (line in 0 until 30) if (!s.isHidden(line)) assertEquals(line, s.lineOfRow(s.rowOfLine(line), 30))
    }

    @Test fun outerFoldReplacesInnerAndInnerIgnoredInsideOuter() {
        val s = st(5 to 6)
        assertTrue(s.fold(3, 9, 30)); assertEquals(listOf(FoldRange(3, 9)), s.ranges)
        assertFalse(s.fold(5, 6, 30))
        assertFalse(s.fold(4, 4, 30))
    }

    @Test fun unfoldAtStartOrHiddenLine() {
        val s = st(3 to 6)
        assertTrue(s.unfoldAt(5)); assertTrue(s.isEmpty)
        assertFalse(s.unfoldAt(5))
    }

    @Test fun revealOpensNestedChain() {
        val s = st(2 to 20)
        assertTrue(s.reveal(10)); assertFalse(s.isHidden(10)); assertFalse(s.reveal(10))
    }

    @Test fun newlineAboveShiftsFold() {
        val s = st(5 to 8)
        assertTrue(s.onInsert(1, 3))
        assertEquals(listOf(FoldRange(7, 10)), s.ranges)
        assertTrue(s.onDelete(1, 3))
        assertEquals(listOf(FoldRange(5, 8)), s.ranges)
    }

    @Test fun newlineInsideOrAtStartLineOpensFold() {
        val a = st(5 to 8); assertTrue(a.onInsert(5, 6)); assertTrue(a.isEmpty)
        val b = st(5 to 8); assertTrue(b.onInsert(7, 8)); assertTrue(b.isEmpty)
    }

    @Test fun sameLineEditOnHiddenLineOpensFold() {
        val s = st(5 to 8)
        assertTrue(s.onInsert(6, 6)); assertTrue(s.isEmpty)
        val d = st(5 to 8); assertTrue(d.onDelete(8, 8)); assertTrue(d.isEmpty)
    }

    @Test fun typingOnFoldStartLineKeepsFold() {
        val s = st(5 to 8)
        assertFalse(s.onInsert(5, 5)); assertFalse(s.onDelete(5, 5))
        assertEquals(listOf(FoldRange(5, 8)), s.ranges)
    }

    @Test fun editBelowFoldDoesNothing() {
        val s = st(5 to 8)
        assertTrue(s.onInsert(20, 22)) // returns true (list scanned) but fold is unchanged
        assertEquals(listOf(FoldRange(5, 8)), s.ranges)
    }

    @Test fun deleteSpanningFoldRemovesIt() {
        val s = st(5 to 8)
        assertTrue(s.onDelete(4, 6)); assertTrue(s.isEmpty)
    }

    @Test fun snapshotRestoreRoundTripAndDropsStale() {
        val s = st(2 to 4, 10 to 12)
        val snap = s.snapshot()
        val t = FoldState(); t.restore(snap, 30)
        assertEquals(s.ranges, t.ranges)
        val u = FoldState(); u.restore(snap, 11)   // second range is past the end
        assertEquals(listOf(FoldRange(2, 4)), u.ranges)
    }

    @Test fun foldRejectsSingleLineAndClamps() {
        val s = FoldState()
        assertFalse(s.fold(4, 4, 30))
        assertTrue(s.fold(25, 99, 30)); assertEquals(listOf(FoldRange(25, 29)), s.ranges)
    }
}
