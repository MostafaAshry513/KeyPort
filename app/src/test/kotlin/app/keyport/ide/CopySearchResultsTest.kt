package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: COPY THE LAST FIND-IN-FILES RESULTS - the hit list of the last project search on the clipboard, one
 * `path:line  text` per line, filled when a search finishes and refused when nothing has run.
 */
class CopySearchResultsTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Copy the Last Find-in-Files Results\", \"\") { copySearchResults() }"))
        assertTrue(act.contains("\"search.copyResults\" to { copySearchResults() }"))
    }

    @Test fun theResultsAreRecordedWhenASearchFinishes() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("private var lastSearchLines: List<String> = emptyList()"))
        assertTrue(act.contains("lastSearchLines = hits.map { it.label }"))
    }

    @Test fun theHandlerCopiesOrRefuses() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun copySearchResults\\(\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (lastSearchLines.isEmpty()) { say(\"search.copyResults\", \"No find-in-files results to copy\"); return }"))
        assertTrue(helper.contains("setClipboard(lastSearchLines.joinToString(\"\\n\"))"))
        assertTrue(helper.contains("\"Copied \" + lastSearchLines.size + \" result(s)\""))
    }
}
