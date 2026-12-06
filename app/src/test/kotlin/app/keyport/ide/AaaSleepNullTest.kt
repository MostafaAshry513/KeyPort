package app.keyport.ide

import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * SLEEP-NULL: the same 2000ms filler as kp-sleep, but placed BEFORE the pair instead of after it. Sorts first, so
 * ChromeScreenshotTest and DiffViewEndFillTest run after it. If S7 still recovers, the sleep is not draining the
 * producers' residue - it is doing something to the JVM that helps whatever runs later.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AaaSleepNullTest {
    @Test fun sleepBeforeThePair() {
        val t0 = System.currentTimeMillis()
        Thread.sleep(2000)
        println("SLEEP_NULL target=2000 actualMs=" + (System.currentTimeMillis() - t0))
    }
}
