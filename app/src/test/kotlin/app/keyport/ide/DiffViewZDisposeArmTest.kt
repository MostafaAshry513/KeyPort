package app.keyport.ide

import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TestName
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Live threads named kp-diff. DiffView.kt:60 gives every DiffViewState its own single-thread executor with a thread
 * named exactly "kp-diff", and DiffView.kt:63 starts the work in the constructor (`init { reload() }`), so the thread
 * exists from the moment a state is built. Only dispose() shuts it down.
 */
internal fun kpDiffCount(): Int = Thread.getAllStackTraces().keys.count { it.name == "kp-diff" }

/** The live kp-diff threads by name and id, so a count that is not zero can say which threads are still there. */
internal fun kpDiffNames(): String =
    Thread.getAllStackTraces().keys.filter { it.name == "kp-diff" }.joinToString(",") { it.name + "#" + it.id }

/**
 * Wait for the kp-diff threads to die, up to [timeoutMs], and return what the count actually reached. A cell that
 * assumes dispose() has finished the instant it returns cannot say whether a later hang is the absence of the
 * threads or a race with their exit, so it polls, prints every count that differs from the one before it, and prints
 * what it reached at the end.
 *
 * The window is 5s because that is the harness's own: the end-fill fixtures spin-wait up to 5000ms for their worker
 * to produce st.diff, so a state disposed mid-diff may legitimately hold its thread longer than a shorter poll would
 * allow, and a short window would turn a slow exit into a false "dispose leaks".
 */
internal fun waitForKpDiffZero(timeoutMs: Long = 5000): Int {
    val deadline = System.currentTimeMillis() + timeoutMs
    var last = kpDiffCount()
    var attempts = 0
    var n = last
    while (n > 0 && System.currentTimeMillis() < deadline) {
        Thread.sleep(20)
        attempts++
        val now = kpDiffCount()
        if (now != last) {
            println("KPDIFF POLL attempt=$attempts count=$now names=" + kpDiffNames())
            last = now
        }
        n = now
    }
    println("KPDIFF POLL done attempts=$attempts reached=$n")
    return n
}

/**
 * DiffViewEndFillTest's six tests, verbatim, with every state the test builds kept in [created] so a subclass can
 * dispose them. The fixtures, the windows 17/13/11, the assertions and their messages are the source's; the only
 * addition is the thread-count print around each cell, which is what makes the result attributable.
 *
 * Two classes extend this and they differ in exactly one thing, which is the whole experiment:
 *   DiffViewZ1EndFillDisposeTest  disposes every state it built, then waits for the threads to reach zero
 *   DiffViewZ3EndFillLeaveTest    disposes nothing - the same producer, one difference
 */
abstract class EndFillBody {
    @get:Rule val testName = TestName()
    protected val created = mutableListOf<DiffViewState>()

    @Before fun printThreadsBefore() {
        println("KPDIFF BEFORE " + testName.methodName + " count=" + kpDiffCount())
    }

    @After fun printThreadsAfter() {
        println("KPDIFF AFTER " + testName.methodName + " count=" + kpDiffCount())
    }

    private fun state(lines: Int): DiffViewState {
        val body = (1..lines).joinToString("\n") { "page %03d".format(it) } + "\n"
        val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Text("") }, { body })
        created += st
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) {
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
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
        created += st
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) {
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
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
        created += st
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) {
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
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

/**
 * PRODUCER, disposing variant. DiffViewEndFillTest's six tests verbatim, plus an @After that disposes every state the
 * test built and waits for the kp-diff threads to reach zero.
 *
 * Why this is the variable: DiffView.kt:60 gives each state its own thread and only dispose() stops it; MainActivity
 * disposes on close (MainActivity.kt:1820 and :3757) and DiffViewEndFillTest never does. So DFE leaves its threads
 * live for the rest of the JVM, and DiffView.kt:82-93 has those threads writing Compose state (`diff` and `status`,
 * DiffView.kt:46 and :48) off the main thread, outside the test clock and outside any snapshot the harness controls.
 * The r-split in 47647525117 fits that: r1, r2 and r3 need no recomposition and idle, r4, r5 and r6 need one and
 * hang.
 *
 * The dispose assertion is a control that can go red: if dispose() does not stop the thread, this class says so
 * instead of quietly measuring a JVM it did not clean.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewZ1EndFillDisposeTest : EndFillBody() {
    @After fun disposeEverything() {
        created.forEach { it.dispose() }
        created.clear()
        val left = waitForKpDiffZero()
        println("KPDIFF DISPOSE left=$left")
        assertEquals("dispose has to leave no kp-diff thread behind", 0, left)
    }
}

/**
 * PRODUCER, leaving variant: the same six tests, no dispose. One difference from DiffViewZ1EndFillDisposeTest, and
 * it is the only one.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewZ3EndFillLeaveTest : EndFillBody()

/**
 * SUBJECT after the disposing producer: the intact PaletteView with the row-height guard, on a JVM where the
 * producer's threads are gone.
 *
 * It asserts the count is zero BEFORE it composes, because a hang here can only be attributed to the absence of the
 * threads if there were none to begin with; the number is in the message either way.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZ2PaletteAfterDisposeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun z2IntactPaletteAfterTheDisposingProducer() {
        val before = kpDiffCount()
        println("KPDIFF BEFORE z2 count=$before")
        assertTrue(
            "z2 has to start where no kp-diff thread is live, or a hang here cannot be attributed to their absence" +
                " (count=$before names=" + kpDiffNames() + ")",
            before == 0,
        )
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
        val after = waitForKpDiffZero()
        println("KPDIFF AFTER z2 count=$after")
        assertEquals("z2 composes no DiffViewState, so it may not leave a kp-diff thread behind", 0, after)
    }
}

/**
 * SUBJECT after the leaving producer: the same intact PaletteView and the same guard, on a JVM where the producer's
 * threads are still live.
 *
 * It asserts the count is above zero BEFORE it composes. If that goes red, the leaving variant did not leak and the
 * pair is void - which is itself the answer, and the number says so.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZ4PaletteAfterLeaveTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun z4IntactPaletteAfterTheLeavingProducer() {
        val before = kpDiffCount()
        println("KPDIFF BEFORE z4 count=$before")
        assertTrue(
            "z4 has to start with the producer's kp-diff threads still live, or it is not the leaving variant" +
                " (count=$before names=" + kpDiffNames() + ")",
            before > 0,
        )
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
        println("KPDIFF AFTER z4 count=" + kpDiffCount())
    }
}
