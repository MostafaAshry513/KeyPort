package app.keyport.ide

import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * SLEEP-CURVE 500 ms. No compose rule, no setContent, no assertions: it exists only to put a fixed amount of elapsed
 * wall clock between the producers and S7. Sorts after DiffViewEndFillTest and before S7Test.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewYSleepA500Test {
    @Test fun sleep500() {
        val t0 = System.currentTimeMillis()
        Thread.sleep(500)
        println("SLEEP_CURVE target=500 actualMs=" + (System.currentTimeMillis() - t0))
    }
}
