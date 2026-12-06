package app.keyport.ide

import android.os.Looper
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
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Z5 and Z6/Z7: which of the two things the end-fill producer does is the carrier?
 *
 * Run 47652001429 killed the teardown hypothesis: the palette hangs with 0 live kp-diff threads (Z2, 10.21M
 * attempts) and with 12 (Z4, 10.66M), so dispose removes the thread and cannot retract what the thread wrote. What
 * is left is what the producer did while those threads were alive:
 *
 *   1. it wrote Compose state (`diff`, `status` - DiffView.kt:46, :48) from a worker thread, which can leave
 *      recomposition or snapshot work pending on the main looper that no later waitForIdle can settle;
 *   2. it ran six real diffs, which is work of its own.
 *
 * Z5 tests (1) directly: the same palette cell as Z2 with shadowOf(Looper.getMainLooper()).idle() immediately before
 * setContent. Z6/Z7 test (2) by holding the work constant and removing the write: a test-local copy of the state
 * holder whose diff and status are plain fields, followed by the same palette cell as Z2.
 *
 * READINGS FIXED BEFORE THE RUN:
 *   Z5 IDLES            -> the carrier is pending main-looper or snapshot work left by an off-thread write, and the
 *                          product fix is to marshal those writes to the main thread.
 *   Z5 HANGS, Z7 IDLES  -> the carrier is the mutableStateOf write specifically: an app defect in DiffViewState, not
 *                          anything the harness does.
 *   Z5 AND Z7 HANG      -> the write is not the carrier either, and the s-arm's question (bare content after the
 *                          pair) becomes the live one again.
 *   Z1 or Z6 failing any of its own six tests -> that producer is not DFE and the cell after it is unread.
 */

/**
 * Z6's holder: DiffViewState with the Compose state removed. Same fields, same worker (one single-thread executor
 * whose thread is named kp-diff), same reload(), same clampTop/scrollTo/jump/maxCol/handleKey, same dispose().
 * diff and status are plain fields instead of mutableStateOf. Test-local on purpose: no product code changes, so the
 * write is the only variable between this and DiffViewState.
 */
class PlainDiffState(
    val title: String,
    val path: String?,
    private val head: () -> DiffBase,
    private val buffer: () -> String,
    private val context: Int = WorkingDiffBuilder.DEFAULT_CONTEXT,
) {
    // @Volatile because the fixtures spin on diff from the test thread while the worker writes it. Without it the
    // spin can never see the write and the cell fails for a reason that is not the poison.
    @Volatile var diff: WorkingDiff? = null
    @Volatile var status: String = "Reading HEAD..."
    var top: Int = 0
    var col: Int = 0
    var rows: Int = 30
    var closeRequested: Boolean = false
    private var gen = 0
    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "kp-diff") }
    private var job: java.util.concurrent.Future<*>? = null

    init { reload() }

    fun dispose() {
        job?.cancel(true)
        job = null
        worker.shutdownNow()
    }

    fun reload() {
        val g = ++gen
        status = "Reading HEAD..."
        job?.cancel(true)
        job = worker.submit(Runnable {
            val base = try { head() } catch (e: Throwable) { DiffBase.Unavailable(e.message ?: "cannot read HEAD") }
            if (g != gen) return@Runnable
            when (base) {
                is DiffBase.Unavailable -> {
                    diff = null
                    status = base.reason
                }
                DiffBase.Binary -> {
                    diff = WorkingDiff(emptyList(), binary = true, note = "Binary file: no text diff")
                    status = "Binary file: no text diff"
                }
                else -> {
                    val d = WorkingDiffBuilder.build(if (base is DiffBase.Text) base.text else null, buffer(), context)
                    if (g != gen) return@Runnable
                    diff = d
                    status = when {
                        d.binary -> d.note
                        d.empty -> d.note
                        else -> "${d.added} added, ${d.removed} removed" + (if (d.newFile) "  (new file)" else "")
                    }
                }
            }
            clampTop()
        })
    }

    private fun clampTop() {
        val n = diff?.rows?.size ?: 0
        top = top.coerceIn(0, maxOf(0, n - 1))
    }

    private fun scrollTo(row: Int) {
        val n = diff?.rows?.size ?: 0
        val last = maxOf(0, n - rows.coerceAtLeast(1))
        top = if (row > top) maxOf(top, minOf(row, last)) else row.coerceIn(0, maxOf(0, n - 1))
    }

    fun jump(row: Int) {
        top = row
        clampTop()
    }

    fun maxCol(): Int = maxOf(0, (diff?.rows?.maxOfOrNull { it.text.length } ?: 0) - 8)

    fun handleKey(e: KeyEvent): Boolean {
        if (e.action != KeyEvent.ACTION_DOWN) return true
        if (e.isCtrlPressed && e.keyCode == KeyEvent.KEYCODE_R) { reload(); return true }
        val page = maxOf(1, rows - 2)
        when (e.keyCode) {
            KeyEvent.KEYCODE_ESCAPE -> closeRequested = true
            KeyEvent.KEYCODE_Q -> if (!e.isCtrlPressed && !e.isAltPressed) closeRequested = true
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> top = minOf(top + 1, maxOf(0, (diff?.rows?.size ?: 1) - 1))
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> top = maxOf(0, top - 1)
            KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_SPACE -> scrollTo(top + page)
            KeyEvent.KEYCODE_PAGE_UP -> scrollTo(top - page)
            KeyEvent.KEYCODE_MOVE_HOME -> scrollTo(0)
            KeyEvent.KEYCODE_MOVE_END -> scrollTo((diff?.rows?.size ?: 1) - rows)
            KeyEvent.KEYCODE_L, KeyEvent.KEYCODE_DPAD_RIGHT -> col = (col + 8).coerceAtMost(maxCol())
            KeyEvent.KEYCODE_H, KeyEvent.KEYCODE_DPAD_LEFT -> col = (col - 8).coerceAtLeast(0)
            KeyEvent.KEYCODE_N -> diff?.nextChange(top, forward = !e.isShiftPressed)?.let { jump(it) }
        }
        return true
    }
}

/**
 * Z6, the producer with the write removed: the six end-fill bodies against [PlainDiffState], the same fixtures, the
 * same windows, the same assertions, and the same teardown as Z1 - dispose everything and assert the count reaches
 * zero. Between this and DiffViewZ1EndFillDisposeTest the holder's two state fields are the only difference.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewZ6PlainFieldEndFillTest {
    @get:Rule val testName = TestName()
    private val created = mutableListOf<PlainDiffState>()

    @Before fun printThreadsBefore() { println("KPDIFF BEFORE " + testName.methodName + " count=" + kpDiffCount()) }

    // One @After, not two: JUnit does not order several @After methods in a class, and an AFTER line printed before
    // the dispose would report the wrong number for this cell.
    @After fun disposeEverything() {
        created.forEach { it.dispose() }
        created.clear()
        val left = waitForKpDiffZero()
        println("KPDIFF DISPOSE left=$left")
        println("KPDIFF AFTER " + testName.methodName + " count=" + kpDiffCount())
        assertEquals("dispose has to leave no kp-diff thread behind", 0, left)
    }

    private fun state(lines: Int): PlainDiffState {
        val body = (1..lines).joinToString("\n") { "page %03d".format(it) } + "\n"
        val st = PlainDiffState("paging.txt", "paging.txt", { DiffBase.Text("") }, { body })
        created += st
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        return st
    }

    private fun end() = KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MOVE_END)

    private fun drawn(st: PlainDiffState): Int {
        val n = st.diff!!.rows.size
        val first = st.top.coerceIn(0, maxOf(0, n - 1))
        val last = (first + st.rows).coerceAtMost(n)
        return last - first
    }

    @Test fun endLeavesTheLastScreenFull() {
        val st = state(60)
        val n = st.diff!!.rows.size
        assertEquals("fixture: a new 60 line file is 60 added rows", 60, n)
        st.rows = 13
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

    @Test fun aChangeJumpReachesAChangeInsideTheFinalWindow() {
        val base = (1..60).joinToString("\n") { "page %03d".format(it) } + "\n"
        val buf = base.replace("page 005\n", "page 005 changed\n").replace("page 055\n", "page 055 changed\n")
        val st = PlainDiffState("paging.txt", "paging.txt", { DiffBase.Text(base) }, { buf })
        created += st
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        val n = st.diff!!.rows.size
        st.rows = 13
        st.handleKey(key(KeyEvent.KEYCODE_N))
        st.handleKey(key(KeyEvent.KEYCODE_N))
        assertEquals("the jump lands on the second change block", true, st.diff!!.blockAt(st.top) != null)
        assertEquals("and that block is inside the final window, past the last full scroll", true, st.top > n - st.rows)
    }

    private fun changedState(): PlainDiffState {
        var base = (1..80).joinToString("\n") { "page %03d".format(it) } + "\n"
        var buf = base
        for (n in intArrayOf(5, 25, 45, 65)) buf = buf.replace("page %03d\n".format(n), "page %03d changed\n".format(n))
        val st = PlainDiffState("paging.txt", "paging.txt", { DiffBase.Text(base) }, { buf })
        created += st
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        return st
    }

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

    @Test fun repeatedPageDownStopsAtTheLastFullWindowAndPageUpReturnsToZero() {
        for (r in intArrayOf(17, 13, 11)) {
            val st = changedState()
            val n = st.diff!!.rows.size
            st.rows = r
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
 * Z5: the Z2 cell with the main looper drained immediately before it composes. Nothing else differs - the same
 * PaletteView call, the same zero-thread precondition, the same row guard.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZ5PaletteAfterLooperIdleTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun z5PaletteAfterLooperIdle() {
        val before = kpDiffCount()
        println("KPDIFF BEFORE z5 count=$before")
        assertTrue(
            "z5 has to start where no kp-diff thread is live, or a hang here cannot be attributed to their absence" +
                " (count=$before names=" + kpDiffNames() + ")",
            before == 0,
        )
        shadowOf(Looper.getMainLooper()).idle()
        println("KPDIFF z5 looper drained, count=" + kpDiffCount())
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
        println("KPDIFF AFTER z5 count=" + kpDiffCount())
    }
}

/**
 * Z7: the Z2 cell after Z6's producer - the same six diffs, no Compose state written from the worker. Identical to
 * Z2 in every other respect.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZ7PaletteAfterPlainFieldTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun z7PaletteAfterPlainFieldProducer() {
        val before = kpDiffCount()
        println("KPDIFF BEFORE z7 count=$before")
        assertTrue(
            "z7 has to start where no kp-diff thread is live, or it is not the disposed variant (count=$before names=" +
                kpDiffNames() + ")",
            before == 0,
        )
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
        println("KPDIFF AFTER z7 count=" + kpDiffCount())
    }
}

/**
 * Z5b: Z5 with one more call - Snapshot.sendApplyNotifications() after the looper drain. Its own dispatch, never in
 * the same class as an undrained cell, because both the drain and the notification are global mutations.
 *
 * Z5 idling means queued main-looper work and the fix is marshalling the off-thread writes to the main thread. Z5
 * hanging with Z5b idling means a pending global snapshot apply notification, and the fix is calling
 * sendApplyNotifications after the off-thread write - inside DiffViewState, not in the harness. Different files, so
 * the two cells have to be dispatched apart to be told apart.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZ5bPaletteAfterSnapshotNotifyTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun z5bPaletteAfterDrainAndSnapshotNotify() {
        val before = kpDiffCount()
        println("KPDIFF BEFORE z5b count=$before")
        assertTrue(
            "z5b has to start where no kp-diff thread is live, or a hang here cannot be attributed to their absence" +
                " (count=$before names=" + kpDiffNames() + ")",
            before == 0,
        )
        shadowOf(Looper.getMainLooper()).idle()
        androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        println("KPDIFF z5b looper drained and snapshot notified, count=" + kpDiffCount())
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
        println("KPDIFF AFTER z5b count=" + kpDiffCount())
    }
}
