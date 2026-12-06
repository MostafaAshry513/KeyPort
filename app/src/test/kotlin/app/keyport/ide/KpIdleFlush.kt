package app.keyport.ide

import androidx.compose.runtime.snapshots.Snapshot
import androidx.test.espresso.IdlingRegistry
import androidx.test.espresso.IdlingResource
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Applies the global snapshot from INSIDE Espresso's idle loop, which is the only place it can be applied early enough.
 *
 * The four tests that used to be known-red failed with AppNotIdleException after 60 seconds each, and the per-method
 * flush in KpRobolectricRunner.beforeTest could not reach them: their own KPFLUSH lines read before=false, so nothing
 * was pending when that flush ran. What is pending is authored during the method, by the composition's first frame.
 *
 * THE MECHANISM IS OBSERVED, NOT INFERRED. kp-arm-readcount (c6a4095, run 47703157456) read and counted
 * hasPendingChanges from this same loop without applying anything: on the four, it was true on EVERY poll from the
 * second one - 8,324,199 of 8,324,200 polls on S7Test.tappingATabSelectsIt, and the same ratio on the other three -
 * and the tests expired at 60.05s. kp-arm-idleflush2 (91bc543, run 47704711124) added the single line below, and the
 * same four passed in 0.046s to 0.265s with the suite finishing in 30s against 272s. Eight methods show a pending set
 * and eight show a flush; every flush lands at calls=2, and none of the eight needed 200 polls afterwards.
 *
 * A pending set that is never applied is the term. A pending set that clears is harmless: four ChromeScreenshotTest
 * methods saw one at the same second poll and were always green.
 *
 * WHY AN IDLING RESOURCE. It is the one hook that runs between two passes of the wait loop that is spinning. It always
 * reports idle, so it is not an idleness condition and it never changes what the wait does; it is a place to stand.
 *
 * THE LINES BELOW ARE THE PROOF OF LIFE, written from inside the sandbox and tagged with the method, because a flush
 * that is declared and never applied looks exactly like one that worked. The first call, the first pending observation,
 * the first flush, the first read failure and every 200th poll are each written unconditionally - the earlier arm gated
 * its note on `polls % 200 == 0` and a method that settled quickly never reached 200, so the file could not say
 * "did not measure". The treatment gate requires the armed line and at least one first_call line.
 */
internal object KpIdleFlush {
{
    @Volatile private var armed = false
    @Volatile private var method: String = "<unset>"

    private val calls = AtomicInteger(0)
    private val pendingSeen = AtomicInteger(0)
    private val flushed = AtomicInteger(0)
    private val firstCall = AtomicBoolean(false)
    private val firstPending = AtomicBoolean(false)
    private val firstFlush = AtomicBoolean(false)
    private val firstReadFailure = AtomicBoolean(false)

    @JvmStatic
    fun arm(tag: String) {
        method = tag
        calls.set(0)
        pendingSeen.set(0)
        flushed.set(0)
        firstCall.set(false)
        firstPending.set(false)
        firstFlush.set(false)
        firstReadFailure.set(false)
        if (armed) return
        armed = true
        try {
            IdlingRegistry.getInstance().register(object : IdlingResource {
                override fun getName(): String = "KpIdleFlush"

                override fun isIdleNow(): Boolean {
                    val m = method
                    val n = calls.incrementAndGet()
                    val pending = try {
                        Snapshot.current.hasPendingChanges()
                    } catch (e: Throwable) {
                        if (firstReadFailure.compareAndSet(false, true)) {
                            note("KPIDLE read_failed method=$m ${e::class.java.name}: ${e.message}")
                        }
                        false
                    }
                    if (pending) {
                        pendingSeen.incrementAndGet()
                        if (firstPending.compareAndSet(false, true)) {
                            note("KPIDLE first_pending method=$m calls=$n")
                        }
                        // THE FLUSH, OBSERVED. Applying the notifications is what lets the composition settle; the third
                        // arm showed the pending set never clears on its own. The first flush is written unconditionally
                        // and tagged with the method, which is the proof of life the flushloop arm could not produce.
                        try {
                            Snapshot.sendApplyNotifications()
                            flushed.incrementAndGet()
                            if (firstFlush.compareAndSet(false, true)) {
                                note("KPIDLE first_flush method=$m calls=$n")
                            }
                        } catch (e: Throwable) {
                            note("KPIDLE_FLUSH_FAILED method=$m ${e::class.java.name}: ${e.message}")
                        }
                    }
                    if (firstCall.compareAndSet(false, true)) {
                        note("KPIDLE first_call method=$m pending=$pending")
                    }
                    if (n % 200 == 0) {
                        note("KPIDLE polls method=$m calls=$n pending_seen=${pendingSeen.get()} flushed=${flushed.get()}")
                    }
                    // Always idle: this arm is a probe, not an idleness condition, and it must not change the wait.
                    return true
                }

                override fun registerIdleTransitionCallback(callback: IdlingResource.ResourceCallback?) {}
            })
            note("KPIDLE armed")
        } catch (e: Throwable) {
            note("KPIDLE_ARM_FAILED ${e::class.java.name}: ${e.message}")
        }
    }

    /** The same walk-up the runner uses: a test worker's working directory is the module, not the checkout. */
    private fun note(line: String) {
        try {
            val root = generateSequence(File("").absoluteFile) { it.parentFile }
                .firstOrNull { File(it, ".github/workflows/build.yml").isFile } ?: return
            val f = File(root, "arm-status/kp-idle.txt")
            f.parentFile?.mkdirs()
            synchronized(this) { f.appendText(line + "\n") }
        } catch (e: Throwable) {
        }
    }
}
