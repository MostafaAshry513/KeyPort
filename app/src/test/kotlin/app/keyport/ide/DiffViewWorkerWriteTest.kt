package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.material3.Text
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * WW: the durable guard for the non-idle defect, and the only row on this board with no ordering in it.
 *
 * IT IS NOT THE REPRODUCTION, and it must not be quoted as one. Run alone, in a JVM with nothing else in it, it is
 * GREEN (47634840668, 1 test, 0 failures, 6.145s): one state, one worker write and one composition are not enough.
 * The defect needs the ordering, which is what the factorial shows - S7 fails if and only if ChromeScreenshotTest
 * and DiffViewEndFillTest both ran before it. This row exists to go red the day the publish becomes unsafe again,
 * and to be the one assertion on this board that never depends on what ran first.
 *
 * One DiffViewState, one worker write, one composition. Nothing else runs in the JVM, so a failure here is the
 * defect itself and not an artefact of which class ran first. DiffViewState builds its WorkingDiff on a background
 * thread and publishes it into Compose state from that thread; if that publish is what leaves the composition
 * machinery unable to reach idle, this row is red on today's code and green once the publish is snapshot-safe.
 *
 * Both assertions can go red: the first if the worker never publishes, the second if the composition after the
 * write cannot settle or the diff the worker built is gone.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewWorkerWriteTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun body(lines: Int) = (1..lines).joinToString("\n") { "line %03d".format(it) } + "\n"

    @Test fun aWorkerWriteDoesNotStopTheNextComposition() {
        val st = DiffViewState("worker.txt", "worker.txt", { DiffBase.Text("") }, { body(60) })
        val deadline = System.currentTimeMillis() + 5000
        while (st.diff == null && System.currentTimeMillis() < deadline) Thread.sleep(10)
        assertNotNull("the worker has to publish the diff before anything composes", st.diff)
        val rowsBefore = st.diff!!.rows.size

        rule.setContent { Text("x") }
        rule.waitForIdle()

        assertTrue("the diff the worker built is still there after a composition", (st.diff?.rows?.size ?: 0) > 0)
        assertTrue("and it is the same diff the worker published ($rowsBefore rows)", st.diff!!.rows.size == rowsBefore)
    }
}
