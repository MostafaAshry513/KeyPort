package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Before
import org.junit.BeforeClass
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The prefix arm's measuring stick: one composition, one wait for idle, appended last so it runs after the whole
 * prefix. It composes a BasicText and nothing else, so a hang here is the 60-second policy expiring and a pass is
 * milliseconds - there is no middle reading to interpret.
 *
 * It sorts last by name on purpose. Nothing in the prefix is a probe: the arm is "the first N classes of the real
 * population, then this", so a hang says the poison is present at or before the prefix and a pass says it is not.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ZzComposeProbeTest {
    companion object {
        @JvmStatic
        @BeforeClass
        fun kpClassStart() = kpSnap("beforeclass")
    }

    @Before
    fun kpBefore() = kpSnap("before")

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() {
        val started = System.currentTimeMillis()
        println("KPPROBE[prefix] class=ZzComposeProbeTest setting one Text")
        rule.setContent { BasicText("kp-probe") }
        rule.waitForIdle()
        println("KPPROBE[prefix] class=ZzComposeProbeTest idled=true ms=${System.currentTimeMillis() - started}")
    }
}

/**
 * Snapshot state at class start and at @Before, written to a FILE because a hung class loses its stdout.
 * GITHUB_WORKSPACE is the repo root in the runner; the workflow uploads arm-status/kp-snapshot.txt with if: always().
 */
private fun kpSnap(tag: String) {
    val line = try {
        val cur = Snapshot.current
        "KP_SNAP $tag pendingChanges=${cur.hasPendingChanges()} snapshotId=${cur.id} " +
            "threads=${Thread.getAllStackTraces().size} at=${System.currentTimeMillis()}"
    } catch (e: Throwable) {
        "KP_SNAP $tag THREW ${e::class.java.name}: ${e.message} at=${System.currentTimeMillis()}"
    }
    println(line)
    try {
        val f = java.io.File(System.getenv("GITHUB_WORKSPACE") ?: ".", "arm-status/kp-snapshot.txt")
        f.parentFile?.mkdirs()
        f.appendText(line + "\n")
    } catch (e: Throwable) {
        println("KP_SNAP_WRITE_FAILED $tag ${e::class.java.name}: ${e.message}")
    }
}
