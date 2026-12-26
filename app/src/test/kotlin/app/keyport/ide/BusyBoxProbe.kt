package app.keyport.ide

import java.io.File
import java.util.concurrent.TimeUnit

/**
 * Does this host run the bundled x86_64 BusyBox?
 *
 * THE PROBE IS BOUNDED, AND THAT IS THE WHOLE POINT. `ProcessBuilder(bb.path, "--help").start().waitFor()` has no
 * timeout: on a host where the shipped binary never returns, the test worker waits forever and the suite produces no
 * XML at all. Report 2026-12-26-584e5f3 is that state - the full unit run hung in AppletInstallTest.runnable() at
 * AppletInstallTest.kt:51, and the same unbounded probe is in S7Test and S11Test, so excluding one class only moved
 * the hang to the next. A probe that cannot answer in [TIMEOUT_SECONDS] means "this host cannot run it", which is what
 * every caller already assumes away; the child is killed so it cannot outlive the test.
 */
internal object BusyBoxProbe {
    const val TIMEOUT_SECONDS = 5L

    fun runs(bb: File): Boolean = runCatching {
        val p = ProcessBuilder(bb.path, "--help").redirectErrorStream(true).start()
        val answered = p.waitFor(TIMEOUT_SECONDS, TimeUnit.SECONDS)
        if (!answered) {
            p.destroyForcibly()
            p.waitFor(2, TimeUnit.SECONDS)
        }
        answered && p.exitValue() >= 0
    }.getOrDefault(false)
}
