package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/** The step Alt+F8 takes through a file's problems, before any device is involved. */
class ProblemsTest {
    private fun d(line: Int, col: Int, msg: String = "m") = Diag(line, col, 1, msg)

    @Test fun forwardFromBeforeTheFirstTakesTheFirst() {
        val s = Problems.next(listOf(d(4, 6), d(1, 4)), 0, 0, true)
        assertEquals(1, s!!.diag.line)
        assertEquals(1, s.ordinal)
        assertEquals(2, s.total)
    }

    @Test fun forwardFromBetweenTakesTheNextOne() {
        val s = Problems.next(listOf(d(1, 4), d(4, 6), d(9, 0)), 1, 4, true)
        assertEquals(4, s!!.diag.line)
        assertEquals(2, s.ordinal)
    }

    @Test fun forwardOnTheLastWrapsToTheFirst() {
        val s = Problems.next(listOf(d(1, 4), d(4, 6)), 4, 6, true)
        assertEquals(1, s!!.diag.line)
        assertEquals(1, s.ordinal)
    }

    @Test fun backwardFromAfterTheLastTakesTheLast() {
        val s = Problems.next(listOf(d(1, 4), d(4, 6)), 20, 0, false)
        assertEquals(4, s!!.diag.line)
        assertEquals(2, s.ordinal)
    }

    @Test fun backwardFromTheFirstWrapsToTheLast() {
        val s = Problems.next(listOf(d(1, 4), d(4, 6)), 1, 4, false)
        assertEquals(4, s!!.diag.line)
        assertEquals(2, s.ordinal)
    }

    @Test fun twoOnOneLineStepByColumn() {
        val a = Problems.next(listOf(d(3, 9), d(3, 2)), 3, 2, true)
        assertEquals(9, a!!.diag.col)
        val b = Problems.next(listOf(d(3, 9), d(3, 2)), 3, 9, false)
        assertEquals(2, b!!.diag.col)
    }

    @Test fun noProblemsIsNoStep() {
        assertNull(Problems.next(emptyList(), 0, 0, true))
        assertNull(Problems.next(emptyList(), 7, 3, false))
    }

    @Test fun severityDoesNotFilter() {
        val warn = Diag(2, 0, 2, "unused import")
        val s = Problems.next(listOf(d(5, 0), warn), 0, 0, true)
        assertEquals(2, s!!.diag.line)
        assertEquals(2, s.diag.severity)
    }
}
