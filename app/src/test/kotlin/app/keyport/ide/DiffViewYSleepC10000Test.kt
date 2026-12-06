package app.keyport.ide

import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * SLEEP-CURVE 10000 ms. No compose rule, no setContent, no assertions: it exists only to put a fixed amount of elapsed
 * wall clock between the producers and S7. Sorts after DiffViewEndFillTest and before S7Test.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewYSleepC10000Test {
    @Test fun sleep10000() {
        val t0 = System.currentTimeMillis()
        Thread.sleep(10000)
        println("SLEEP_CURVE target=10000 actualMs=" + (System.currentTimeMillis() - t0))
    }
}
