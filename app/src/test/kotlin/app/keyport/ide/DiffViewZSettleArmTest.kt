package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * SETTLE ARM: does the composition that owns the screen settle at all, and does the product's own pane change that?
 *
 * Why this exists: in 47655705690 (kp-vol, the real DiffViewState with diff, status and top as plain @Volatile fields,
 * so no Compose state is written from any worker) DiffViewZ2PaletteAfterDisposeTest still hung 60.079s at 5,658,788
 * attempts. Z2's own body composes only PaletteView, and its predecessor class DiffViewZ1EndFillDisposeTest composes
 * nothing at all - EndFillBody only builds DiffViewState objects and drives handleKey - so the poison is not a
 * composition the producer left behind. These four cells ask the narrower question: is the composition that cannot
 * settle DiffView.Content itself?
 *
 * Every cell is a single setContent plus waitForIdle, and the datum is the elapsed wall time of that waitForIdle,
 * printed with the cell's name. A cell that hangs raises AppNotIdleException at 60s and its XML row carries the time.
 *
 * NO TEST ON MAIN OR ON ANY ARM HAS EVER COMPOSED DiffView.Content. Every hang in this investigation is a palette cell
 * standing in for the pane, so these four cells are the first thing that measures whether the pane itself settles.
 *
 * Order matters and it is alphabetical, so the controls run first and the no-diff cell runs before the with-diff one:
 * Pa (Text), Pb (Box), Pc (DiffView.Content whose diff never arrives), Pd (DiffView.Content with a diff already
 * delivered). The no-diff cell sorts first because a 60s AppNotIdleException in front of the other would make its
 * green unattributable. Pd is the only cell that reaches DiffView.kt:202 `SideEffect { s.rows = rows }`, because the
 * diff is in the state before the first composition; kp-vol2 already showed the SideEffect is not NECESSARY for the Z2
 * hang, so Pd can only name it sufficient at most.
 */
private fun elapsed(start: Long) = System.currentTimeMillis() - start

private fun stateWithDiff(lines: Int): DiffViewState {
    val body = (1..lines).joinToString("\n") { "page %03d".format(it) } + "\n"
    val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Text("") }, { body })
    val deadline = System.currentTimeMillis() + 5000
    while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
    return st
}

private fun stateWithoutDiff(): DiffViewState {
    val st = DiffViewState("paging.txt", "paging.txt", { DiffBase.Unavailable("no head") }, { "" })
    val deadline = System.currentTimeMillis() + 5000
    while (st.status == "Reading HEAD..." && System.currentTimeMillis() < deadline) Thread.sleep(10)
    return st
}

/** Pa, the control: a composition with no container, no constraint reading and no product code. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPaControlTextTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun paATextSettles() {
        val t0 = System.currentTimeMillis()
        rule.setContent { Text("x") }
        rule.waitForIdle()
        println("KPSETTLE cell=pa result=idle ms=" + elapsed(t0))
    }
}

/** Pb, the second control: a layout container that reads its own constraints, with nothing inside it. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPbControlBoxTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun pbABoxSettles() {
        val t0 = System.currentTimeMillis()
        rule.setContent { Box(Modifier.fillMaxSize()) }
        rule.waitForIdle()
        println("KPSETTLE cell=pb result=idle ms=" + elapsed(t0))
    }
}

/** Pc, the subject without content: the same pane while its diff never arrives. Sorts before Pd on purpose. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPcContentNoDiffTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun pcThePaneSettlesWithNoDiff() {
        val st = stateWithoutDiff()
        println("KPSETTLE cell=pc diffNull=" + (st.diff == null) + " status=" + st.status + " threads=" + kpDiffCount())
        val t0 = System.currentTimeMillis()
        rule.setContent { DiffView.Content(st) }
        rule.waitForIdle()
        println("KPSETTLE cell=pc result=idle ms=" + elapsed(t0) + " rows=" + st.rows)
        st.dispose()
        println("KPSETTLE cell=pc threadsAfter=" + waitForKpDiffZero())
    }
}

/**
 * Pd, the subject with content: the real pane, its diff already in the state before the first composition.
 *
 * The rows probe is what makes this cell able to report its own subject: nothing on this path reads st.rows, so
 * setting it to -1 before setContent is inert, and the only thing that can put it above zero is
 * DiffView.kt:202 `SideEffect { s.rows = rows }` actually running. A cell that prints 30 whether the side effect ran
 * or not cannot report the case it exists to observe.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPdContentWithDiffTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun pdThePaneSettlesWithADiff() {
        val st = stateWithDiff(60)
        println("KPSETTLE cell=pd diffRows=" + (st.diff?.rows?.size ?: -1) + " threads=" + kpDiffCount())
        st.rows = -1
        val t0 = System.currentTimeMillis()
        rule.setContent { DiffView.Content(st) }
        rule.waitForIdle()
        println("KPSETTLE cell=pd result=idle ms=" + elapsed(t0) + " rows=" + st.rows + " top=" + st.top)
        org.junit.Assert.assertTrue(
            "pd has to report its own subject: rows=" + st.rows + " means DiffView.kt:202 never ran, so this cell " +
                "measured nothing about the pane's diff branch",
            st.rows > 0,
        )
        st.dispose()
        println("KPSETTLE cell=pd threadsAfter=" + waitForKpDiffZero())
    }
}

/**
 * Pe, THE REPRODUCTION, and it is self-contained so its position in the alphabetical run does not matter: one test
 * builds six states of 60 lines each - the same COUNT as the producer and about the same work, not the same fixtures,
 * since Z1 builds 60, 5, 60, 80, 80 and 80-line ones - spins until each has its diff, asserts all six diffs are real,
 * disposes them all, waits for the kp-diff count to reach zero, and only then composes the intact PaletteView and calls
 * waitForIdle.
 *
 * If this hangs, the whole effect is inside one test body and every other cell in this file is a bisect inside a known
 * reproduction. If it idles, the effect needs something a single test body does not reproduce, and the bisect names
 * which: a class boundary and the sandbox reset between classes, the fixture mix, or the @After teardown firing at
 * class end rather than right after the six builds.
 *
 * The zero-thread assertion can go red: if dispose does not stop the workers this cell says so instead of measuring a
 * JVM it did not clean.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPeReproduceInOneTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun peSixStatesThenThePaletteInOneTest() {
        val created = mutableListOf<DiffViewState>()
        repeat(6) { created += stateWithDiff(60) }
        val rows = created.map { it.diff?.rows?.size ?: -1 }
        println("KPSETTLE cell=pe built=6 rows=" + rows + " threads=" + kpDiffCount())
        org.junit.Assert.assertTrue("pe must build six real diffs, got " + rows, rows.all { it > 0 })
        created.forEach { it.dispose() }
        created.clear()
        val left = waitForKpDiffZero()
        println("KPSETTLE cell=pe threadsBeforeCompose=" + left)
        org.junit.Assert.assertEquals("pe may not compose on a JVM it did not clean", 0, left)
        val t0 = System.currentTimeMillis()
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        println("KPSETTLE cell=pe result=idle ms=" + elapsed(t0))
        textGuard(rule)
    }
}
