package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES IN THIS FILE'S FOLDER - the project search limited to the open file's own folder: the folder
 * comes from the tab's path, the query from the find bar, and the plain Find in Files clears the scope again.
 */
class SearchInFolderTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files in This File's Folder\", \"\") { searchInThisFolder() }"))
        assertTrue(act.contains("\"search.inFolder\" to { searchInThisFolder() }"))
    }

    @Test fun thePlainSearchClearsTheScopeAndTheNewOneSetsIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("the plain row clears the scope", act.contains("Cmd(\"Search: Find in Files\", id = \"search.project\", \"Ctrl+Shift+F\") { searchScope = null; searchNameFilter = null; openPalette(PalMode.SEARCH) }"))
        assertTrue("and so does the router id", act.contains("\"search.project\" to { searchScope = null; searchNameFilter = null; openPalette(PalMode.SEARCH) }"))
        val helper = Regex("private fun searchInThisFolder\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val path = DocPath.full(doc.uri?.toString(), doc.name)"))
        assertTrue(helper.contains("searchScope = path.substringBeforeLast('/')"))
        assertTrue(helper.contains("query = findText"))
        assertTrue(helper.contains("runSearch()"))
        assertTrue(helper.contains("\"Type the query in the find bar first (Ctrl+F)\""))
    }

    @Test fun theSearchFiltersTheFileListByTheScope() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("val scope = searchScope"))
        assertTrue(act.contains(".filter { scope == null || it.path.startsWith(scope) }"))
    }
}
