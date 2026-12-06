package app.keyport.ide

import androidx.test.espresso.IdlingRegistry
import androidx.test.espresso.IdlingResource
import java.io.File

/**
 * THE CONTROL FOR KpFlushIdle: the same registration, the same call site, and nothing else.
 *
 * Run 47698469954 (kp-arm-flushloop, 1b47b2a) came back with all 67 classes and all 375 tests green in 26 seconds,
 * including the four blessed reds, and kp-idle.txt contained a single line - "KPIDLE armed" - with no polls line at
 * all. So the flush that arm added was never called, and the green cannot be attributed to it. What both arms share is
 * registering an Espresso IdlingResource at beforeTest. This arm keeps the registration and removes the flush, so:
 * green here means the effect is the registration itself and the flush was never the fix; red here means something in
 * the other arm's flush did run after all and my reading of the poll counter is wrong.
 */
internal object KpFlushIdle {
    private var armed = false

    @JvmStatic
    fun arm() {
        if (armed) return
        armed = true
        try {
            IdlingRegistry.getInstance().register(object : IdlingResource {
                override fun getName(): String = "KpNoopIdle"
                override fun isIdleNow(): Boolean = true
                override fun registerIdleTransitionCallback(callback: IdlingResource.ResourceCallback?) {}
            })
            note("KPNOOP armed")
        } catch (e: Throwable) {
            note("KPNOOP_ARM_FAILED ${e::class.java.name}: ${e.message}")
        }
    }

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
