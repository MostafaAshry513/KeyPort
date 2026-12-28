package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: REPLACE IN FILES IN THIS FILE'S FOLDER - the folder replace limited to the open file's own folder through the
 * same `searchScope` the plan builder filters by, and every other replace entry point clearing it so a plain replace is
 * never silently narrowed.
 */
class ReplaceInFolderTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Replace in Files in This File's Folder\", \"\") { replaceInThisFolder() }"))
        assertTrue(act.contains("\"search.replaceInFolder\" to { replaceInThisFolder() }"))
    }

    @Test fun theOtherReplaceEntryPointsClearTheScope() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("\"search.replaceInFiles\" to { searchScope = null; startReplace(false) }"))
        assertTrue(act.contains("\"remote.replaceInFiles\" to { searchScope = null; startReplace(true) }"))
    }

    @Test fun theHandlerSetsTheScopeAndStartsTheLocalReplace() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun replaceInThisFolder\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val path = DocPath.full(doc.uri?.toString(), doc.name)"))
        assertTrue(helper.contains("searchScope = path.substringBeforeLast('/')"))
        assertTrue(helper.contains("startReplace(false)"))
        assertTrue(helper.contains("\"This tab has no folder to replace in\""))
        assertTrue(helper.contains("\"Type the query in the find bar first (Ctrl+F)\""))
    }

    @Test fun thePlanBuilderFiltersTheLocalFilesByTheScope() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("val scope = searchScope"))
        assertTrue(act.contains("val planFiles = (workspace?.files ?: emptyList()).filter { scope == null || it.path.startsWith(scope) }"))
        assertTrue(act.contains("for (e in planFiles) {"))
    }
}
