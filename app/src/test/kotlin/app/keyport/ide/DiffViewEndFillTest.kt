package app.keyport.ide

import android.view.KeyEvent
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * DEND: at the bottom of a diff the pane stopped two rows short of the footer. End jumped to (rowCount - page),
 * where page is the paging step (window - 2), so the last screen drew window - 2 rows and left two rows' worth of
 * blank above the footer: 107 px of waste in the pg-end frame against 38 px of pitch, 11 rows drawn where 13 fit.
 *
 * The last real row was on screen and whole on the broken build, so a check that only asks for that passes
 * without the fix. What the last screen has to prove is that it is full: as many rows drawn as the window holds,
 * and the last real row among them.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewEndFillTest {
    private fun state(lines: Int): DiffViewState {
        val body = (1..lines).joinToString("\n") { "page %03d".format(it) } + "\n"
        val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Text("") }, { body })
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        return st
    }

    private fun end() = KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MOVE_END)

    /** The rows the pane draws from [DiffViewState.top]: the same first..last the pane lays out. */
    private fun drawn(st: DiffViewState): Int {
        val n = st.diff!!.rows.size
        val first = st.top.coerceIn(0, maxOf(0, n - 1))
        val last = (first + st.rows).coerceAtMost(n)
        return last - first
    }

    @Test fun endLeavesTheLastScreenFull() {
        val st = state(60)
        val n = st.diff!!.rows.size
        assertEquals("fixture: a new 60 line file is 60 added rows", 60, n)
        st.rows = 13                       // the window the pane measured at font scale 1.3 in the DEND frame
        st.handleKey(end())
        assertEquals("the last screen has to be full: End may not leave blank rows above the footer", st.rows, drawn(st))
        assertEquals("End lands on the last full window, not the last page step", n - st.rows, st.top)
        assertEquals("the last real row is on that screen", n - 1, st.top + drawn(st) - 1)
    }

    @Test fun endOnADiffShorterThanTheWindowStaysAtTheTop() {
        val st = state(5)
        st.rows = 13
        st.handleKey(end())
        assertEquals("a diff shorter than the window does not scroll", 0, st.top)
    }

    private fun key(code: Int) = KeyEvent(KeyEvent.ACTION_DOWN, code)

    /**
     * Stopping the scroll at the last full window must not trap the change counter: n/N has to be able to put the
     * row of a change at the top of the view even when that change sits inside the final window (D10, D11, D13).
     */
    @Test fun aChangeJumpReachesAChangeInsideTheFinalWindow() {
        val base = (1..60).joinToString("\n") { "page %03d".format(it) } + "\n"
        val buf = base.replace("page 005\n", "page 005 changed\n").replace("page 055\n", "page 055 changed\n")
        val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Text(base) }, { buf })
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        val n = st.diff!!.rows.size
        st.rows = 13
        st.handleKey(key(KeyEvent.KEYCODE_N))
        st.handleKey(key(KeyEvent.KEYCODE_N))
        assertEquals("the jump lands on the second change block", true, st.diff!!.blockAt(st.top) != null)
        assertEquals("and that block is inside the final window, past the last full scroll", true, st.top > n - st.rows)
    }

    /**
     * A change jump may leave the view above the last full window (that is what keeps n/N landing on the change).
     * The next j must still step down one row: clamping a downward scroll to n - rows would walk the view back up
     * five rows here, and at scale 1.0 the window is 17 rows of a 20 line file, so n - rows is 3 and every jump
     * lands above it.
     */
    @Test fun jStepsDownAfterAChangeJumpLandedAboveTheLastWindow() {
        val base = (1..20).joinToString("\n") { "page %03d".format(it) } + "\n"
        val buf = base.replace("page 005\n", "page 005 changed\n").replace("page 015\n", "page 015 changed\n")
        val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Text(base) }, { buf })
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        val n = st.diff!!.rows.size
        st.rows = 17
        st.handleKey(key(KeyEvent.KEYCODE_N))
        st.handleKey(key(KeyEvent.KEYCODE_N))
        val afterJump = st.top
        assertEquals("the jump has to leave the view above the last full window for this case to mean anything",
            true, afterJump > n - st.rows)
        st.handleKey(key(KeyEvent.KEYCODE_J))
        assertEquals("j steps down exactly one row after a change jump", afterJump + 1, st.top)
    }
}
