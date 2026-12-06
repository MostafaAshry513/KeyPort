package app.keyport.ide

import android.os.Looper
import android.os.Message
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowPausedLooper
import java.lang.reflect.Field
import java.util.concurrent.atomic.AtomicBoolean

/**
 * A probe, not a feature. It exists to answer one question in the census: is the main looper still able to report
 * idle by the time S7Test runs?
 *
 * S7Test, S8Test and S9Test each carry a class-level createAndroidComposeRule, and that rule idles at teardown
 * whether or not the test composed anything - which is why ten of the seventeen failures never composed. So the
 * stuck thing is the idling machinery, and it is JVM-global rather than a screen that will not settle. This class
 * sorts between S13Test and S7Test, so it runs immediately before them, and it prints what it finds instead of only
 * a verdict.
 *
 * Two rules this file keeps, because a probe that lies is worse than no probe:
 * - A queue that could not be walked is never reported as an empty queue. "No pending messages" is one of the
 *   answers the whole hunt turns on, so a reflection failure is printed as its own line, says how far it got and
 *   which class it was reading, and fails the test rather than passing off zero as a measurement.
 * - The drain is bounded. A task that re-posts itself makes idle() loop for ever, and a census that hangs reports
 *   nothing; one task at a time up to a fixed cap answers the same question and still leaves an XML behind.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class S14IdleProbeTest {

    @Before
    fun reportWhatTheClassesBeforeThisOneLeftBehind() {
        report("before")
    }

    @Test
    fun theMainLooperStillDrains() {
        val walked = walk(FIRST_TARGETS)
        assertTrue(
            "the queue walk failed, so this probe cannot say whether the looper is idle: ${walked.where}",
            walked.reached,
        )

        val shadow = shadowOf(Looper.getMainLooper()) as ShadowPausedLooper
        val returned = AtomicBoolean(false)
        val watchdog = Thread {
            try {
                Thread.sleep(5000)
            } catch (e: InterruptedException) {
                return@Thread
            }
            if (!returned.get()) {
                println("KPPROBE idle did not return within 5000ms")
                report("watchdog")
            }
        }
        watchdog.isDaemon = true
        watchdog.start()

        var ran = 0
        while (!shadow.isIdle && ran < MAX_TASKS) {
            shadow.runOneTask()
            ran++
        }
        val idle = shadow.isIdle
        if (idle) shadow.idle()
        returned.set(true)
        println("KPPROBE ran=$ran idle=$idle nextTask=${shadow.nextScheduledTaskTime}")
        report("after")
        assertTrue("main looper still had work after $ran tasks; see the KPPROBE lines above", idle)
    }

    /** One pass over the main looper's queue, saying what it read and where it stopped. */
    private class Walk(val reached: Boolean, val count: Int, val targets: List<String>, val where: String)

    private fun walk(maxTargets: Int): Walk {
        val looper = Looper.getMainLooper()
        val queue = looper.queue
        val field = try {
            queue.javaClass.getDeclaredField("mMessages").also { it.isAccessible = true }
        } catch (t: Throwable) {
            return Walk(false, -1, emptyList(), "field mMessages not reachable on ${queue.javaClass.name} (${t.javaClass.simpleName}: ${t.message})")
        }
        var m = try {
            field.get(queue) as? Message
        } catch (t: Throwable) {
            return Walk(false, -1, emptyList(), "field mMessages unreadable on ${queue.javaClass.name} (${t.javaClass.simpleName})")
        }
        val targets = ArrayList<String>()
        var n = 0
        while (m != null && n < MAX_TASKS) {
            n++
            if (targets.size < maxTargets) targets.add(m.target?.javaClass?.name ?: "no-target")
            val nxt = try {
                next(m)
            } catch (t: Throwable) {
                return Walk(false, n, targets, "chain broke after $n messages (${t.javaClass.simpleName}: ${t.message})")
            }
            m = nxt
        }
        return Walk(true, n, targets, "walked")
    }

    private var nextField: Field? = null

    // Message.next is package-private, so the chain is walked reflectively. The caller caps the walk.
    private fun next(m: Message): Message? {
        var field = nextField
        if (field == null) {
            field = Message::class.java.getDeclaredField("next")
            field.isAccessible = true
            nextField = field
        }
        return field.get(m) as? Message
    }

    private fun report(tag: String) {
        val stacks = Thread.getAllStackTraces()
        val live = stacks.keys.filter { !it.isDaemon }
        val looper = Looper.getMainLooper()
        val walked = walk(FIRST_TARGETS)
        println("KPPROBE[$tag] threads=${stacks.size} liveNonDaemon=${live.size}")
        for (t in live) {
            val frames = stacks[t].orEmpty()
            val product = frames.firstOrNull { it.className.startsWith("app.keyport") }
            println("KPPROBE[$tag] thread '${t.name}' state=${t.state} at=${product ?: frames.firstOrNull()}")
        }
        println(
            "KPPROBE[$tag] queue=${looper.queue.javaClass.name} looperThread='${looper.thread.name}' " +
                "field=mMessages resolvedFrom=${looper.queue.javaClass.name}",
        )
        if (walked.reached) {
            println("KPPROBE[$tag] walk=OK pending=${walked.count}")
            for (name in walked.targets) println("KPPROBE[$tag] queued=$name")
        } else {
            println("KPPROBE[$tag] walk=FAILED ${walked.where}")
            println("KPPROBE[$tag] pending=UNAVAILABLE - the queue was not walked, so this is NOT an empty queue")
        }
    }

    private companion object {
        const val MAX_TASKS = 2000
        const val FIRST_TARGETS = 8
    }
}
