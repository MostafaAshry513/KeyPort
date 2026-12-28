package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND REFERENCES TO THIS FILE - the active file's basename as the project query, both filters cleared, refused
 * when the tab has no name.
 */
class SearchFileRefsTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find References to This File\", \"\") { searchFileReferences() }"))
        assertTrue(act.contains("\"search.fileRefs\" to { searchFileReferences() }"))
    }

    @Test fun theQueryIsTheBasenameAndBothFiltersAreCleared() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun searchFileReferences\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the query is the file name, not the device path", helper.contains("val name = DocPath.fileName(doc.name)"))
        assertTrue(helper.contains("if (name.isEmpty()) { say(\"search.fileRefs\", \"This tab has no name to search for\"); return }"))
        assertTrue(helper.contains("searchScope = null"))
        assertTrue(helper.contains("searchNameFilter = null"))
        assertTrue(helper.contains("query = name"))
        assertTrue(helper.contains("runSearch()"))
    }

    @Test fun theNameRuleIsDocPaths() {
        assertTrue(DocPath.fileName("/sdcard/kpproj/sub/sym_a.py") == "sym_a.py")
        assertTrue(DocPath.fileName("notes.md") == "notes.md")
    }
}
