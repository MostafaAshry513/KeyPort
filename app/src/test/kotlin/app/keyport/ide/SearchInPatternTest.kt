package app.keyport.ide

import java.io.File
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES MATCHING A PATTERN - the project search narrowed to the files whose name matches a glob, with
 * the plain Find in Files clearing the filter so nothing is silently narrowed later.
 */
class SearchInPatternTest {
    @Test fun theGlobMatchesNamesWithTwoWildcards() {
        assertTrue(GlobMatch.matches("notes.py", "*.py"))
        assertTrue(GlobMatch.matches("test_a.sh", "test_?.sh"))
        assertTrue(GlobMatch.matches("a.md", "a.md"))
        assertTrue("an empty glob matches everything", GlobMatch.matches("anything", ""))
        assertFalse(GlobMatch.matches("notes.pyc", "*.py"))
        assertFalse(GlobMatch.matches("NOTES.PY", "*.py"))
        assertFalse("a dot is literal", GlobMatch.matches("aXmd", "a.md"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files Matching a Pattern...\", \"\") { searchInFilesMatching() }"))
        assertTrue(act.contains("\"search.inPattern\" to { searchInFilesMatching() }"))
    }

    @Test fun thePlainSearchClearsTheFilterToo() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files\", id = \"search.project\", \"Ctrl+Shift+F\") { searchScope = null; searchNameFilter = null; openPalette(PalMode.SEARCH) }"))
        assertTrue(act.contains("\"search.project\" to { searchScope = null; searchNameFilter = null; openPalette(PalMode.SEARCH) }"))
    }

    @Test fun theHandlerAsksForThePatternAndTheSearchFiltersByIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun searchInFilesMatching\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (findText.isEmpty()) { say(\"search.inPattern\", \"Type the query in the find bar first (Ctrl+F)\"); return }"))
        assertTrue(helper.contains("searchNameFilter = g"))
        assertTrue(helper.contains("runSearch()"))
        assertTrue(act.contains(".filter { glob == null || GlobMatch.matches(it.path.substringAfterLast('/'), glob) }"))
    }
}
