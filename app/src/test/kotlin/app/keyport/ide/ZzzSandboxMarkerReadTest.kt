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
        // Two assertions, one per question.
        // Calibration: same @Config(sdk=34), no qualifiers on either side. This must always hold; if it does not,
        // the marker machinery itself is broken and the second assertion means nothing.
        assertTrue("CALIBRATION: a writer with the same config as the reader has to be visible, saw " + seen +
            " with loader " + SandboxMarker.loaderId(), seen.contains("AaaSandboxMarkerWriteTest"))
        // The question: ChromeScreenshotTest carries per-method qualifiers, so Robolectric may put it in another
        // sandbox. This one is allowed to go red, and red is the answer we are looking for.
        assertTrue("QUESTION: a class with different @Config is in a different sandbox, so a static written there is " +
            "invisible here. ChromeScreenshotTest not visible: seen " + seen + ", loaders " + SandboxMarker.loaderOf("ChromeScreenshotTest") +
            " vs " + SandboxMarker.loaderId(), seen.contains("ChromeScreenshotTest"))
    }
}
