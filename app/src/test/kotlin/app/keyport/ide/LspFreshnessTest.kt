package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A PROBLEMS LIST ABOUT AN OLDER BUFFER IS NOT A PROBLEMS LIST ABOUT THIS ONE.
 *
 * The server states the version its diagnostics are about; this app counts its own on every sync. Nothing compared them,
 * so a list about the text before the last edit looked exactly like a list about the text on screen. LspFreshness is the
 * comparison and the sentence the chrome shows, held here without a device and without a server.
 */
class LspFreshnessTest {

    @Test fun aPushAboutAnOlderBufferIsBehind() {
        assertTrue("version 3 of a document now at 5 is behind", LspFreshness.behind(3, 5))
    }

    @Test fun aPushAboutThisBufferIsCurrent() {
        assertFalse("version 5 of a document at 5 is current", LspFreshness.behind(5, 5))
        assertFalse("a push from the future is not behind", LspFreshness.behind(6, 5))
    }

    @Test fun silenceIsNotStaleness() {
        // Most servers omit the field. Treating that as "behind" would put a warning on every push from every one of
        // them, which is the same failure as a warning that never fires, in the other direction.
        assertFalse("no published version says nothing", LspFreshness.behind(null, 5))
        assertFalse("no sent version says nothing", LspFreshness.behind(3, null))
        assertFalse("nothing on either side says nothing", LspFreshness.behind(null, null))
    }

    @Test fun theLabelSaysTheCountAndThenSaysItIsBehind() {
        assertEquals("2 problems", LspFreshness.label(2, false))
        assertEquals("1 problems", LspFreshness.label(1, false))
        assertEquals("2 problems (server behind)", LspFreshness.label(2, true))
        assertEquals("server behind", LspFreshness.label(0, true))
        assertEquals("", LspFreshness.label(0, false))
    }
}
