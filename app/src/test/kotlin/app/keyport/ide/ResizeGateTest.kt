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
    @Test fun cleanResizeIsHandedOutOnceWithTheLatestSize() {
        val g = ResizeGate()
        g.request(80, 24); g.request(43, 12)
        val a = g.poll(1000)!!
        assertEquals(43, a[0]); assertEquals(12, a[1])
        assertEquals(null, g.poll(1100))
    }
    @Test fun dirtyResizeWaitsThenAppliesOnceWithTheLatestSize() {
        val g = ResizeGate()
        g.onWrite("echo fir", 1000)
        g.request(80, 24)
        assertEquals(null, g.poll(1100))
        g.request(43, 12)
        assertEquals(null, g.poll(1500))
        g.onWrite("st\r", 1600)
        val a = g.poll(1700)!!
        assertEquals(43, a[0]); assertEquals(12, a[1])
        assertEquals(null, g.poll(1800))
    }
    @Test fun dirtyResizeIsAppliedAfterTheCapWithTheLatestSize() {
        val g = ResizeGate(capMs = 3000)
        g.onWrite("abc", 1000); g.request(50, 20)
        assertEquals(null, g.poll(3999))
        val a = g.poll(4000)!!
        assertEquals(50, a[0]); assertEquals(20, a[1])
    }
}
