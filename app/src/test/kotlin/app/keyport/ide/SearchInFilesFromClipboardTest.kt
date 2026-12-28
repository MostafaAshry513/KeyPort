package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES FROM CLIPBOARD - a token copied from the terminal opens project search with that query and
 * starts the search immediately, instead of typing it into the SEARCH palette.
 */
class SearchInFilesFromClipboardTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files from Clipboard\", \"\") { searchInFilesFromClipboard() }"))
        assertTrue(act.contains("\"search.fromClipboard\" to { searchInFilesFromClipboard() }"))
    }

    @Test fun theHandlerFoldsTheClipboardOpensSearchPaletteAndRunsTheSearch() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun searchInFilesFromClipboard\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("reads and folds clipboard", helper.contains("val clip = clipboardText().replace('\\n', ' ').replace('\\r', ' ').trim()"))
        assertTrue("empty clipboard refused", helper.contains("say(\"search.clipboard\", \"The clipboard is empty\")"))
        assertTrue("opens the project search palette", helper.contains("openPalette(PalMode.SEARCH)"))
        assertTrue("sets the query", helper.contains("query = clip"))
        assertTrue("starts from no prior query", helper.contains("searchedQuery = \"\""))
        assertTrue("runs the search immediately", helper.contains("runSearch()"))
    }
}
