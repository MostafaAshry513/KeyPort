package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** A PTY resize sends SIGWINCH, which makes ash end a half-typed line. The gate defers the resize while a partial line is in the shell. */
class ResizeGateTest {
    @Test fun cleanLineAppliesAtOnce() {
        val g = ResizeGate()
        assertEquals(false, g.shouldDefer(1000))
    }
    @Test fun partialLineDefersTheResize() {
        val g = ResizeGate()
        g.onWrite("echo fir", 1000)
        assertEquals(true, g.shouldDefer(1200))
    }
    @Test fun enterClearsIt() {
        val g = ResizeGate()
        g.onWrite("echo first > f", 1000); g.onWrite("\r", 1100)
        assertEquals(false, g.shouldDefer(1200))
    }
    @Test fun textAfterEnterIsDirtyAgain() {
        val g = ResizeGate()
        g.onWrite("ls\rec", 1000)
        assertEquals(true, g.shouldDefer(1100))
    }
    @Test fun ctrlCAndCtrlDClearIt() {
        val g = ResizeGate()
        g.onWrite("abc\u0003", 1000); assertEquals(false, g.shouldDefer(1100))
        g.onWrite("abc\u0004", 2000); assertEquals(false, g.shouldDefer(2100))
    }
    @Test fun capReleasesAStuckLine() {
        val g = ResizeGate(capMs = 3000)
        g.onWrite("abc", 1000)
        assertEquals(true, g.shouldDefer(3999))
        assertEquals(false, g.shouldDefer(4000))
    }
    @Test fun resetForgetsTheOldShell() {
        val g = ResizeGate()
        g.onWrite("abc", 1000); g.reset()
        assertEquals(false, g.shouldDefer(1100))
    }
}
