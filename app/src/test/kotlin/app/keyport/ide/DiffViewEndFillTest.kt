package app.keyport.ide

import android.view.KeyEvent
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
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
    /**
     * ARM g: measurement, not an experiment. Prints used heap, max heap and the GC count before and after the class
     * so the memory story can be checked against arithmetic instead of argued about. Gradle keeps test stdout in
     * the XML artifact, so this shows up beside the failure without any extra reporting.
     */
    private fun heap(tag: String) {
        val rt = Runtime.getRuntime()
        val gc = java.lang.management.ManagementFactory.getGarbageCollectorMXBeans()
            .sumOf { it.collectionCount }
        println("ARM-HEAP $tag used=${(rt.totalMemory() - rt.freeMemory()) / 1024}K max=${rt.maxMemory() / 1024}K gc=$gc")
    }

    @Before fun heapBefore() = heap("before")

    @After fun heapAfter() = heap("after")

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
     * An 80 line file with four changed lines spread down it. The pane draws changed blocks with their context, not
     * the whole file, so a two-change fixture is only about 15 rows and is shorter than the window; four blocks make
     * the diff longer than the window at 17, 13 and 11 rows and put the last block below the last full window, which
     * is the case the clamp has to get right.
     */
    private fun changedState(): DiffViewState {
        var base = (1..80).joinToString("\n") { "page %03d".format(it) } + "\n"
        var buf = base
        for (n in intArrayOf(5, 25, 45, 65)) buf = buf.replace("page %03d\n".format(n), "page %03d changed\n".format(n))
        val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Text(base) }, { buf })
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        return st
    }

    /**
     * A change jump may leave the view above the last full window; that is what keeps n/N landing on the change. The
     * next j must still step down one row instead of clamping back to n - rows. Checked at the three windows the pane
     * measures at font scale 1.0, 1.3 and 1.5, so the fix cannot be right at one scale and wrong at another.
     */
    @Test fun jStepsDownOneRowAfterAChangeJumpAtEveryWindow() {
        for (r in intArrayOf(17, 13, 11)) {
            val st = changedState()
            val n = st.diff!!.rows.size
            st.rows = r
            assertTrue("fixture: the diff has to be longer than the window ($n rows, $r window)", n > r)
            repeat(4) { st.handleKey(key(KeyEvent.KEYCODE_N)) }
            val afterJump = st.top
            assertTrue("rows $r: the jump has to leave the view above the last full window ($afterJump vs ${n - r})",
                afterJump > n - r)
            st.handleKey(key(KeyEvent.KEYCODE_J))
            assertEquals("rows $r: j steps down exactly one row after a change jump", afterJump + 1, st.top)
        }
    }

    /** The scroll keys around a change jump must not undo it: PgDn keeps going down or stays put, never up. */
    @Test fun pageKeysAfterAChangeJumpNeverMoveTheViewBackUp() {
        for (r in intArrayOf(17, 13, 11)) {
            val st = changedState()
            val n = st.diff!!.rows.size
            st.rows = r
            assertTrue("fixture: the diff has to be longer than the window ($n rows, $r window)", n > r)
            repeat(4) { st.handleKey(key(KeyEvent.KEYCODE_N)) }
            val afterJump = st.top
            repeat(3) { st.handleKey(key(KeyEvent.KEYCODE_PAGE_DOWN)) }
            assertTrue("rows $r: PgDn must never move the view up (was $afterJump, now ${st.top})", st.top >= afterJump)
            assertEquals("rows $r: PgDn is already at the end of the file, so it stays put", afterJump, st.top)
            st.handleKey(key(KeyEvent.KEYCODE_MOVE_HOME))
            assertEquals("rows $r: Home from a jump reaches the first row", 0, st.top)
            st.handleKey(key(KeyEvent.KEYCODE_N))
            assertTrue("rows $r: n still reaches a change after Home", st.top > 0)
        }
    }

    /** Repeated PgDn stops at the last full window and PgUp from there returns to the first row. */
    @Test fun repeatedPageDownStopsAtTheLastFullWindowAndPageUpReturnsToZero() {
        for (r in intArrayOf(17, 13, 11)) {
            val st = changedState()
            val n = st.diff!!.rows.size
            st.rows = r
            // Press until the view stops moving rather than a fixed count: the step is rows - 2 and the distance to
            // the last full window is n - rows, so a fixed count goes stale the moment the fixture or the window
            // changes.
            var guard = 0
            while (guard++ < 40) {
                val before = st.top
                st.handleKey(key(KeyEvent.KEYCODE_PAGE_DOWN))
                if (st.top == before) break
            }
            assertEquals("rows $r: repeated PgDn stops at the last full window", maxOf(0, n - r), st.top)
            assertEquals("rows $r: that last screen is full", minOf(r, n), drawn(st))
            guard = 0
            while (guard++ < 40) {
                val before = st.top
                st.handleKey(key(KeyEvent.KEYCODE_PAGE_UP))
                if (st.top == before) break
            }
            assertEquals("rows $r: PgUp from the bottom returns to the first row", 0, st.top)
        }
    }
}
