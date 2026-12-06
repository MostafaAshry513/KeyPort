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
 * sorts first in this JVM, as A00, so it runs before every other class here, and it prints what it finds instead
 * of only a verdict. It is the same body as S14IdleProbeTest, which keeps the back position immediately before
 * S7Test: two copies of one instrument, one at each end, so a composition can be placed on either side of a
 * drain.
 *
 * WHAT THIS CLASS CAN AND CANNOT SETTLE. It runs before everything, so every later composition in this JVM
 * happens after a looper drain has already taken place. If A01ComposeProbeTest, which sorts immediately behind
 * this class, idles, that clears ADJACENCY to a drain - it does not clear the drain itself. Only a run with no
 * looper probe anywhere in it would clear the drain, and this is not that run.
 *
 * Three rules this file keeps, because a probe that lies is worse than no probe:
 * - A queue that could not be walked is never reported as an empty queue. "No pending messages" is one of the
 *   answers the whole hunt turns on, so a reflection failure is printed as its own line, says how far it got and
 *   which class the field came from, and fails the test rather than passing off zero as a measurement.
 * - The field is looked up through the superclass chain. Robolectric's paused queue can inherit mMessages from
 *   MessageQueue, and a lookup that searches only the runtime class would fail for a structural reason and read as
 *   a measurement.
 * - Nothing here can hang. idle() is never called unguarded: a self-reposting task makes it loop for ever, the test
 *   never finishes, no XML is written, and the census reports an empty run that measured perfectly well. The bounded
 *   drain already carries the answer - the cap being reached with the looper still not idle IS "the looper cannot
 *   reach idle" - so that case is named in its own line and fails with a message saying so.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class A00LooperProbeTest {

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
        val capped = !idle && ran >= MAX_TASKS
        returned.set(true)
        println("KPPROBE ran=$ran idle=$idle capped=$capped nextTask=${shadow.nextScheduledTaskTime}")
        if (capped) println("KPPROBE cap reached ran=$ran - the looper never reached idle within $MAX_TASKS tasks")
        report("after")
        assertTrue(
            if (capped) {
                "drain cap reached after $ran tasks and the main looper was still not idle - this is the cap branch"
            } else {
                "main looper still had work after $ran tasks; see the KPPROBE lines above"
            },
            idle,
        )
    }

    /** One pass over the main looper's queue, saying what it read and where it stopped. */
    private class Walk(val reached: Boolean, val count: Int, val targets: List<String>, val where: String)

    private fun walk(maxTargets: Int): Walk {
        val looper = Looper.getMainLooper()
        val queue = looper.queue
        val found = queueField(queue.javaClass)
            ?: return Walk(false, -1, emptyList(), "field mMessages not found on ${queue.javaClass.name} or any superclass")
        var m = try {
            found.get(queue) as? Message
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
        return Walk(true, n, targets, "walked, field from ${found.declaringClass.name}")
    }

    // mMessages lives on MessageQueue or on a superclass of Robolectric's paused queue, so the chain is searched.
    private fun queueField(start: Class<*>?): Field? {
        var c = start
        while (c != null) {
            try {
                val f = c.getDeclaredField("mMessages")
                f.isAccessible = true
                return f
            } catch (e: NoSuchFieldException) {
                c = c.superclass
            }
        }
        return null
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
                "field=mMessages where=${walked.where}",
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
