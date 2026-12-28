package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES AGAIN - re-runs the last project search from the query the last run actually used, leaving the
 * scope and name filter alone so the repeat is the same search, and refusing when nothing has run yet.
 */
class SearchAgainTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files Again (last query)\", \"\") { searchAgain() }"))
        assertTrue(act.contains("\"search.again\" to { searchAgain() }"))
    }

    @Test fun theHandlerRepeatsTheLastQueryAndRefusesWhenThereIsNone() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun searchAgain\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val q = searchedQuery"))
        assertTrue(helper.contains("if (q.isEmpty()) { say(\"search.again\", \"No search to repeat\"); return }"))
        assertTrue(helper.contains("query = q"))
        assertTrue(helper.contains("runSearch()"))
        assertTrue("the scope and the name filter are left alone", !helper.contains("searchScope =") && !helper.contains("searchNameFilter ="))
    }
}
