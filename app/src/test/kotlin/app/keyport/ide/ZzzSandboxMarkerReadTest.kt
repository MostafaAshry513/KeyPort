package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * SBX reader, the last class in the run. No compose rule: it has to print its lines even when the sandbox is poisoned,
 * which a rule-carrying probe cannot do.
 *
 * Green means two test classes in one run share a sandbox and every cross-class result in the bisect stands.
 * Red means they do not, and the cross-class ladder has to be re-read before another arm is spent on it.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ZzzSandboxMarkerReadTest {
    @Test fun seesWhatTheEarlierClassesWrote() {
        val seen = SandboxMarker.seen()
        println("MARKER_READ_Zzz " + SandboxMarker.line())
        println("MARKER_VISIBLE_early_writer=" + seen.contains("AaaSandboxMarkerWriteTest"))
        println("MARKER_VISIBLE_producer=" + seen.contains("ChromeScreenshotTest"))
        println("MARKER_THREADS=" + Thread.getAllStackTraces().keys.map { it.name }.filter { "Main" in it || "SDK" in it }.distinct())
        assertTrue("two test classes in one run have to share a sandbox, otherwise every cross-class result in this " +
            "bisect is unread; saw " + seen + " with loader " + SandboxMarker.loaderId(), seen.isNotEmpty())
    }
}
