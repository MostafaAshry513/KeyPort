package app.keyport.ide

import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** SBX writer. No compose rule, so it runs and prints in any sandbox state. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AaaSandboxMarkerWriteTest {
    @Test fun writesAMarkerTheLaterClassCanLookFor() {
        SandboxMarker.write("AaaSandboxMarkerWriteTest")
        println("MARKER_WRITE_Aaa " + SandboxMarker.line())
        assertTrue("the writer has to see its own write in its own sandbox, saw " + SandboxMarker.seen(),
            SandboxMarker.seen().contains("AaaSandboxMarkerWriteTest"))
    }
}
