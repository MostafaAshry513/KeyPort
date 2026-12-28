package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES FOR THE SELECTION - the selected text becomes the project query without the copy step the
 * clipboard route needs: folded to one line, the scope cleared, and the existing runSearch does the work.
 */
class SearchForSelectionTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files for the Selection\", \"\") { searchInFilesForSelection() }"))
        assertTrue(act.contains("\"search.forSelection\" to { searchInFilesForSelection() }"))
    }

    @Test fun theHandlerUsesTheSelectionAndClearsTheScope() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun searchInFilesForSelection\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"search.forSelection\", \"Select the text to search for first\"); return }"))
        assertTrue(helper.contains("val q = ed.text.substring(c.left, c.right).replace('\\n', ' ').replace('\\r', ' ').trim()"))
        assertTrue(helper.contains("searchScope = null"))
        assertTrue(helper.contains("openPalette(PalMode.SEARCH)"))
        assertTrue(helper.contains("query = q"))
        assertTrue(helper.contains("runSearch()"))
    }
}
