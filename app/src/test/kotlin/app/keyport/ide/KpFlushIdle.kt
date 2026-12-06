package app.keyport.ide

import androidx.compose.runtime.snapshots.Snapshot
import androidx.test.espresso.IdlingRegistry
import androidx.test.espresso.IdlingResource
import java.io.File

/**
 * Flushes the global snapshot from INSIDE the idle loop instead of before it.
 *
 * The four remaining reds read before=false at beforeTest: nothing is pending when the runner's flush runs, so the
 * pin is authored during the method - by the rules, or by the entry idle itself - and a flush before the rules are
 * built is outside that window by timing. This resource is registered with Espresso's registry, which the compose
 * test's waitForIdle polls on every pass of its own loop, so the flush lands between two isIdleNow calls rather than
 * once at the start. It always reports idle: it is not an idleness condition, it is a hook into the loop.
 *
 * This is an experiment on a scratch branch, not a landing candidate. If it works the term is a snapshot pending set
 * authored mid-method and the known-red row goes; if the four still spin at 60s, the pending set is not the term and
 * the registry reading is the only one left.
 */
internal object KpFlushIdle {
    private var armed = false
    private var polls = 0
    private var pendingSeen = 0
    private var cleared = 0

    @JvmStatic
    fun arm() {
        if (armed) return
        armed = true
        try {
            IdlingRegistry.getInstance().register(object : IdlingResource {
                override fun getName(): String = "KpFlushIdle"

                override fun isIdleNow(): Boolean {
                    polls++
                    val pending = try {
                        Snapshot.current.hasPendingChanges()
                    } catch (e: Throwable) {
                        false
                    }
                    if (pending) {
                        pendingSeen++
                        try {
                            Snapshot.sendApplyNotifications()
                            cleared++
                        } catch (e: Throwable) {
                            note("KPIDLE_FLUSH_FAILED ${e::class.java.name}: ${e.message}")
                        }
                    }
                    if (polls % 200 == 0) {
                        note("KPIDLE polls=$polls pending_seen=$pendingSeen cleared=$cleared")
                    }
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
