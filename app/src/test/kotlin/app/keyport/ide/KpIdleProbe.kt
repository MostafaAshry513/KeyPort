package app.keyport.ide

import androidx.compose.runtime.snapshots.Snapshot
import androidx.test.espresso.IdlingRegistry
import androidx.test.espresso.IdlingResource
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * THE FOURTH ARM: the third arm's probe with the flush put back, so the green of kp-arm-flushloop can be attributed to
 * a flush that is now OBSERVED to have run on a named method rather than inferred from a duration.
 *
 * The third arm (c6a4095, run 47703157456) read and counted and did not flush, and the four stayed red at 60.05s each,
 * so the read is not the effect. Its probe also caught the mechanism directly: on the four, hasPendingChanges was true
 * on every poll from the second one - 8,324,199 of 8,324,200 on tappingATabSelectsIt, 8,354,799 of 8,354,800 on
 * paletteRowsAreAtLeast30dpTall, 8,372,799 of 8,372,800 on paletteCloseButtonCallsOnClose, 8,263,398 of 8,263,400 on
 * ctrlBacktickMovesFocusToTerminalAndTextFollows - while four ChromeScreenshotTest methods saw a pending set at the
 * same second poll and settled before 200 polls. So a pending set alone is not the term: a pending set that is never
 * APPLIED is. This arm applies it, from inside the loop, and writes the first flush unconditionally per method.
 *
 * What it separates. kp-arm-flushloop (1b47b2a, run 47698469954) went green in 26s with the four blessed reds passing;
 * kp-arm-noopidle (f4d8e69, run 47700224980) returned true from isIdleNow and did nothing else, and the four stayed red
 * at 273s. Both register a resource at beforeTest, so the difference between them is the body of isIdleNow: one reads
 * the snapshot and flushes it, the other returns true. That made the flush the cause by differential. What it did not
 * establish is that the read has no effect of its own - reading hasPendingChanges touches Snapshot.current, and a
 * reader can move state as surely as a writer if anything in the path is lazy. This arm reads and counts and does not
 * flush, so: red like noopidle means the flush is the whole effect, green like flushloop means the read was doing it.
 *
 * THE INSTRUMENT IS FIXED HERE. In the flushloop arm the note was gated on `polls % 200 == 0`, and a method that goes
 * green quickly never reaches 200 polls - so "no polls line" could not tell "never called" from "called fewer than 200
 * times", and the channel could not say "did not measure". Here the first call, the first pending observation, the
 * first read failure and the first poll multiple are each written unconditionally, once per method, tagged with the
 * method, so a green or a red can be attributed to a specific method rather than to a class.
 *
 * This is an experiment on a scratch branch, not a landing candidate.
 */
internal object KpIdleProbe {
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
                override fun getName(): String = "KpIdleProbe"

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
