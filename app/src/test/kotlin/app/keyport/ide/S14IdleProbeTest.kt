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
import java.util.concurrent.atomic.AtomicBoolean

/**
 * A probe, not a feature. It exists to answer one question in the census: is the main looper still
 * able to report idle when the classes before S7Test have run?
 *
 * S7Test, S8Test and S9Test each carry a class-level createAndroidComposeRule, and that rule idles at
 * teardown whether or not the test composed anything - which is why ten of the seventeen failures never
 * composed. So the stuck thing is the idling machinery and it is JVM-global, not a screen that will not
 * settle. This class sorts between S13Test and S7Test so it runs immediately before them, and it prints
 * the state it finds rather than only a verdict.
 *
 * The drain is bounded on purpose. A task that re-posts itself makes idle() loop for ever, and a census
 * that hangs reports nothing; running one task at a time up to a fixed cap answers the same question and
 * still leaves an XML behind.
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
        assertTrue("main looper still had work after $ran tasks; see KPPROBE lines above", idle)
    }

    private fun report(tag: String) {
        val stacks = Thread.getAllStackTraces()
        val live = stacks.keys.filter { !it.isDaemon }
        println("KPPROBE[$tag] threads=${stacks.size} liveNonDaemon=${live.size} pending=${pending()}")
        for (t in live) {
            val frames = stacks[t].orEmpty()
            val product = frames.firstOrNull { it.className.startsWith("app.keyport") }
            println("KPPROBE[$tag] thread '${t.name}' state=${t.state} at=${product ?: frames.firstOrNull()}")
        }
        for (name in firstTargets(8)) println("KPPROBE[$tag] queued=$name")
    }

    private fun pending(): Int {
        var m = head()
        var n = 0
        while (m != null && n < MAX_TASKS) {
            n++
            m = next(m)
        }
        return n
    }

    private fun firstTargets(max: Int): List<String> {
        val out = ArrayList<String>()
        var m = head()
        while (m != null && out.size < max) {
            out.add(m.target?.javaClass?.name ?: "no-target")
            m = next(m)
        }
        return out
    }

    // Message.next is not part of the compile SDK, so the chain is walked reflectively. The walk is capped by the
    // caller, because a repeating post makes it endless and a census that hangs reports nothing.
    private fun next(m: Message?): Message? = try {
        if (m == null) null else {
            val field = Message::class.java.getDeclaredField("next")
            field.isAccessible = true
            field.get(m) as? Message
        }
    } catch (t: Throwable) {
        null
    }

    private fun head(): Message? = try {
        val queue = Looper.getMainLooper().queue
        val field = queue.javaClass.getDeclaredField("mMessages")
        field.isAccessible = true
        field.get(queue) as? Message
    } catch (t: Throwable) {
        println("KPPROBE queue unreadable: ${t.javaClass.simpleName} ${t.message}")
        null
    }

    private companion object {
        const val MAX_TASKS = 2000
    }
}
