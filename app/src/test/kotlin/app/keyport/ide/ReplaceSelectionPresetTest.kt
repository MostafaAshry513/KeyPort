package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Ctrl+Shift+H opened an empty find box while the in-file find already opened with the editor selection, so the user
 * retyped the word they had just selected. The selection is the search text when it can be one; these are the edges
 * that decide "can be one", because the prompt is a single line and a bad preset searches for something the user never
 * saw. A selection of only spaces is no selection, not an empty search.
 */
class ReplaceSelectionPresetTest {
    @Test fun aWordBecomesTheSearchText() {
        assertEquals("token", ProjectReplace.selectionForFind("token"))
    }

    @Test fun theSpacesAroundASelectedWordAreTrimmed() {
        assertEquals("token", ProjectReplace.selectionForFind("  token\n".trimEnd()))
        assertEquals("token", ProjectReplace.selectionForFind("   token  "))
    }

    @Test fun aSelectionOfOnlySpacesIsNoSelection() {
        assertEquals("", ProjectReplace.selectionForFind("   "))
        assertEquals("", ProjectReplace.selectionForFind("\t\t"))
    }

    @Test fun aSelectionWithALineBreakIsNotUsed() {
        assertEquals("", ProjectReplace.selectionForFind("one\ntwo"))
        assertEquals("", ProjectReplace.selectionForFind("one\r\ntwo"))
    }

    @Test fun nothingSelectedIsNoSearchText() {
        assertEquals("", ProjectReplace.selectionForFind(null))
        assertEquals("", ProjectReplace.selectionForFind(""))
    }

    @Test fun aWholeFileSelectedIsNotASearchText() {
        val big = "x".repeat(ProjectReplace.MAX_SELECTION + 1)
        assertEquals("", ProjectReplace.selectionForFind(big))
        assertEquals(big.dropLast(1), ProjectReplace.selectionForFind(big.dropLast(1)))
    }
}
