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
 *
 * THE SECOND WAY TO BE BEHIND IS A SYNC THAT THREW, and it is the one a comparison of versions cannot see: no push arrives
 * at all, so the version the server last published still looks level with the one that was sent. barBehind takes both
 * facts for that reason, and the cases below pin them apart so a later reader cannot fold the label back to one.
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

    @Test fun aClosedDocumentForgetsTheVersionItWasPublishedAt() {
        // A TAB CLOSED AT VERSION 9 AND REOPENED AT VERSION 1 must not read as behind a buffer it has nothing to do
        // with: the first push of the new document would otherwise compare 9 against 1 and warn about a stale list that
        // is actually current.
        val book = DiagBook()
        book.note("file:///a.py", 9)
        assertTrue("9 published against 11 sent is behind", book.behind("file:///a.py", 11))
        book.forget("file:///a.py")
        assertFalse("after the close there is nothing to be behind", book.behind("file:///a.py", 11))
    }

    @Test fun aServerThatSendsNoVersionLeavesNothingBehind() {
        val book = DiagBook()
        book.note("file:///a.py", 9)
        book.note("file:///a.py", null)
        assertFalse("a push that states no version is not a push about version 9", book.behind("file:///a.py", 11))
    }

    @Test fun aSyncThatThrewIsBehindWithTheVersionsLevel() {
        // THE CASE THE VERSION COMPARISON CANNOT SEE: nothing was published, so published and sent are level, and the copy
        // the server holds is still older than the buffer. Before barBehind this bar read "3 problems" as if it were
        // current, which is the whole item this came from.
        assertTrue("a stale server copy is behind on its own", LspFreshness.barBehind(publishedBehind = false, serverStale = true))
    }

    @Test fun eitherCauseAloneSaysBehind() {
        assertTrue("a push that stated an older version", LspFreshness.barBehind(publishedBehind = true, serverStale = false))
        assertTrue("both at once are still one sentence", LspFreshness.barBehind(publishedBehind = true, serverStale = true))
    }

    @Test fun neitherCauseIsQuiet() {
        // A level version and a server that is level are not two warnings: they are no warning, and a rule that reds here
        // would put "server behind" on every file that is fine.
        assertFalse("nothing is behind", LspFreshness.barBehind(publishedBehind = false, serverStale = false))
    }
}
