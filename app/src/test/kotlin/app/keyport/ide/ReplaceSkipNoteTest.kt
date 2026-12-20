package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The toast after a folder replace said only how many files it did not touch, so a user who replaced across a folder
 * could not tell which file still held the old text: an unsaved tab, a file changed since the plan and a write that
 * could not open all became one number. The note names them, up to a few, and says how many it did not name.
 */
class ReplaceSkipNoteTest {
    @Test fun nothingSkippedSaysNothing() {
        assertEquals("", ProjectReplace.skipNote(emptyList()))
    }

    @Test fun oneFileIsNamed() {
        assertEquals(", 1 skipped: a.py", ProjectReplace.skipNote(listOf("a.py")))
    }

    @Test fun threeFilesAreNamed() {
        assertEquals(", 3 skipped: a.py, b.py, c.py", ProjectReplace.skipNote(listOf("a.py", "b.py", "c.py")))
    }

    @Test fun beyondTheLimitTheRestIsCounted() {
        assertEquals(", 5 skipped: a.py, b.py, c.py and 2 more (see replace.skip in the log)",
            ProjectReplace.skipNote(listOf("a.py", "b.py", "c.py", "d.py", "e.py")))
    }

    @Test fun fourFilesIsTheBoundaryOfTheTruncation() {
        // 3 names + "and 1 more": the off-by-one in "and N more" only shows at the first size past the cap.
        assertEquals(", 4 skipped: a.py, b.py, c.py and 1 more (see replace.skip in the log)",
            ProjectReplace.skipNote(listOf("a.py", "b.py", "c.py", "d.py")))
    }

    @Test fun eachReasonIsItsOwnToken() {
        val tokens = ProjectReplace.Skip.values().map { it.token }
        assertEquals(listOf("unsaved", "changed-on-server", "changed-since-plan", "write-failed"), tokens)
        assertEquals(tokens.size, tokens.toSet().size)
    }

    @Test fun aSkipLineIsTheFileNameAndTheToken() {
        assertEquals("a.py reason=unsaved", ProjectReplace.skipLine("a.py", ProjectReplace.Skip.UNSAVED))
        assertEquals("b.py reason=write-failed", ProjectReplace.skipLine("b.py", ProjectReplace.Skip.WRITE_FAILED))
    }

    @Test fun theLimitIsTheCallersChoice() {
        assertEquals(", 2 skipped: a.py and 1 more (see replace.skip in the log)",
            ProjectReplace.skipNote(listOf("a.py", "b.py"), limit = 1))
    }
}
