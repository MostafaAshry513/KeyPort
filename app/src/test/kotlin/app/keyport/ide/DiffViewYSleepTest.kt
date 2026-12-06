package app.keyport.ide

import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * CONTROL, not a test. No compose rule, no composition, no activity. It sleeps for the wall-clock the compose probe
 * took (about two seconds) in the same slot, so the next arm can tell a leak from elapsed time.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiffViewYSleepTest {
    @Test fun sleepTwoSeconds() {
        val t0 = System.currentTimeMillis()
        Thread.sleep(2000)
        println("SLEEP slept=${System.currentTimeMillis() - t0}ms")
    }
}
