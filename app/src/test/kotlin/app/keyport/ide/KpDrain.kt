package app.keyport.ide

import android.os.Looper
import java.time.Duration

/**
 * Drains the paused looper once and names the idling terms after each pass, without touching product code.
 *
 * idleFor, not idle: ShadowPausedLooper.idle() runs only messages that are due at the current SystemClock, and a
 * Choreographer traversal is posted with a `when` in the future, so idle() is a silent no-op here. idleFor walks each
 * scheduled task time, sets SystemClock to it and idles - that is what reaches the traversal.
 *
 * Three bounded passes, not one, because the traversal a drain triggers can itself write measure-only state (a
 * programmatic scroll writes ScrollState.value, which verticalScroll reads during MEASURE), which re-arms a pending
 * layout with no composition work behind it. The terms are printed after every pass so the result is a read: one
 * pass converging is the deadlock clearing; three passes still reading hadPendingMeasureLayout is a re-arm, and
 * whether the other terms are false says which kind.
 *
 * Main thread only: ShadowPausedLooper.executeOnLooper runs inline on the looper's own thread and throws otherwise.
 * The test thread is that thread under Robolectric's sandbox, so call sites in test bodies are fine; never call this
 * from a watchdog thread.
 */
internal object KpDrain {
    @JvmStatic
    fun drain(rule: Any, tag: String) {
        var converged = false
        for (pass in 1..3) {
            val threw = try {
                org.robolectric.Shadows.shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(32))
                null
            } catch (e: Throwable) {
                e::class.java.name + ": " + e.message
            }
            val terms = KpIdle.terms(rule)
            KpDrain.write(
                "KPDRAIN tag=$tag pass=$pass $terms wall=${System.currentTimeMillis()}" +
                    (threw?.let { " threw=$it" } ?: ""),
            )
            if (threw == null && terms.contains("hadPendingMeasureLayout=false") &&
                terms.contains("hadRecomposerChanges=false") &&
                terms.contains("hadSnapshotChanges=false") &&
                terms.contains("hadAwaitersOnMainClock=false")
            ) {
                converged = true
                break
            }
        }
        if (!converged) KpDrain.write("KPDRAIN tag=$tag converged=false wall=${System.currentTimeMillis()}")
    }

    private fun write(line: String) {
        println(line)
        try {
            val f = java.io.File(System.getenv("GITHUB_WORKSPACE") ?: ".", "arm-status/kp-drain.txt")
            f.parentFile?.mkdirs()
            f.appendText(line + "\n")
        } catch (e: Throwable) {
            println("KPDRAIN_WRITE_FAILED ${e::class.java.name}: ${e.message}")
        }
    }
}
