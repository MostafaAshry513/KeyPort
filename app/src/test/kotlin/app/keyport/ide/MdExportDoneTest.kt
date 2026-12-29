package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The line after the save, and the two actions that make the file reachable: a saved file the reader cannot open or
 * send is the export failing at the last step, which is the step nobody demos.
 */
class MdExportDoneTest {

    @Test fun savedBesideTheMarkdownSaysSoAndWarnsAboutNothing() {
        val d = MdExportDone.done(MdExportDone.Where.BESIDE, "notes.html", 3)
        assertEquals("HTML saved beside the markdown: notes.html", d.line)
        assertFalse("beside the markdown the relative targets resolve, so there is nothing to warn about",
            d.line.contains("will not resolve"))
    }

    @Test fun savedElsewhereCarriesTheCountTheQuestionPromised() {
        val d = MdExportDone.done(MdExportDone.Where.PICKER, "notes.html", 3)
        assertTrue("the count is in the note: ${d.line}", d.line.contains("3 relative images or links"))
        assertTrue("the warning says what will not resolve: ${d.line}", d.line.contains("will not resolve"))
    }

    @Test fun savedElsewhereWithNothingRelativeCarriesNoWarning() {
        val d = MdExportDone.done(MdExportDone.Where.PICKER, "notes.html", 0)
        assertEquals("HTML saved: notes.html", d.line)
    }

    @Test fun theTwoActionsAreOfferedExactlyWhenAFileWasWritten() {
        val written = MdExportDone.done(MdExportDone.Where.PICKER, "notes.html", 0)
        assertTrue("a written file can be opened", written.open)
        assertTrue("a written file can be sent", written.share)
        for (blank in listOf("", "   ")) {
            val none = MdExportDone.done(MdExportDone.Where.PICKER, blank, 0)
            assertFalse("nothing was written, so there is nothing to open", none.open)
            assertFalse("nothing was written, so there is nothing to send", none.share)
        }
    }

    @Test fun theLineCarriesTheTwoKeysThatActOnTheFile() {
        val d = MdExportDone.done(MdExportDone.Where.BESIDE, "notes.html", 0, openKey = "Ctrl+Alt+O", sendKey = "Ctrl+Alt+X")
        assertTrue("the open chord is in the line: ${d.line}", d.line.contains("Ctrl+Alt+O opens it"))
        assertTrue("the send chord is in the line: ${d.line}", d.line.contains("Ctrl+Alt+X sends it"))
        // Nothing was written, so there is nothing for a key to act on and the line must not pretend otherwise.
        val none = MdExportDone.done(MdExportDone.Where.PICKER, "", 0, openKey = "Ctrl+Alt+O", sendKey = "Ctrl+Alt+X")
        assertFalse("no file, no keys offered: ${none.line}", none.line.contains("opens it"))
    }

    @Test fun theLineNamesTheFileTheReaderHasToFindAgain() {
        for (w in MdExportDone.Where.values()) {
            val d = MdExportDone.done(w, "a.b.html", 1)
            assertTrue("$w names the file: ${d.line}", d.line.contains("a.b.html"))
        }
    }
}
