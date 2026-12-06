package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * MINIMAL POISON ARM: is it the WRITE to Compose state from the test thread, or only the state object's existence?
 *
 * Why this exists: in 47656731041 (kp-vol2, every DiffViewState field plain, no Compose state in the object at all)
 * DiffViewZ2PaletteAfterDisposeTest idled in 0.077s after six real DiffViewStates had been built and disposed. In
 * 47655705690 (kp-vol, the same tree with col, rows and closeRequested still Compose state) the same population hung
 * 60.079s. The one variable between those two runs is the presence of three Compose state objects in an object no
 * composition ever observes, one of which Z1's fixtures write from the test thread (st.rows = 13/17/11).
 *
 * These two cells ask the smaller question with no DiffViewState in sight. The datum is the elapsed wall time of
 * waitForIdle, printed with the cell's name; a hang raises AppNotIdleException at 60s in its own XML row.
 *
 *   Pe0  one mutableIntStateOf(0), never written, then the palette and waitForIdle - the CONTROL, and it sorts
 *        first on purpose so it cannot be read after a 60s AppNotIdleException in the same JVM
 *   Pe1  one mutableIntStateOf(0), WRITTEN from the test thread, then the palette and waitForIdle
 *
 * Reads: Pe1 hang + Pe0 idle names the write. Both hang names the object's existence. Both idle means the minimal
 * case needs the fixture's shape - six objects, six real diffs, six disposed workers - and the count is the next
 * variable.
 */
private fun elapsedMs(start: Long) = System.currentTimeMillis() - start

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPe1WriteTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun pe1AComposeStateWrittenFromTheTestThread() {
        val rows = mutableIntStateOf(30)
        rows.intValue = 13
        println("KPSETTLE cell=pe1 wrote=13 value=" + rows.intValue + " threads=" + kpDiffCount())
        val t0 = System.currentTimeMillis()
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        println("KPSETTLE cell=pe1 result=idle ms=" + elapsedMs(t0))
        textGuard(rule)
    }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPe0ExistsTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun pe0AComposeStateThatIsNeverWritten() {
        val rows = mutableIntStateOf(30)
        println("KPSETTLE cell=pe0 wrote=nothing value=" + rows.intValue + " threads=" + kpDiffCount())
        val t0 = System.currentTimeMillis()
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        println("KPSETTLE cell=pe0 result=idle ms=" + elapsedMs(t0))
        textGuard(rule)
    }
}
