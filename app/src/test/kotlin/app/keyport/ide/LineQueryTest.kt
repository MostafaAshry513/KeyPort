package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES FOR THE CURRENT LINE - the ends are trimmed, the inside is left exactly as it is, a tab stays a
 * tab, and a blank line is refused.
 */
class LineQueryTest {
    @Test fun theIndentationGoesAndTheLineStays() {
        assertEquals("int x = 1;", LineQuery.of("    int x = 1;"))
        assertEquals("return a;", LineQuery.of("\treturn a;   "))
    }

    @Test fun theInsideIsNotNormalised() {
        assertEquals("a  b", LineQuery.of("  a  b  "))
        assertEquals("if (x) {\ty", LineQuery.of("if (x) {\ty"))
    }

    @Test fun aBlankLineIsRefused() {
        assertNull(LineQuery.of(""))
        assertNull(LineQuery.of("   "))
        assertNull(LineQuery.of("\t \t"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files for the Current Line\", id = \"search.forLine\", \"\") { searchInFilesForLine() }"))
        assertTrue(act.contains("\"search.forLine\" to { searchInFilesForLine() }"))
        val helper = Regex("private fun searchInFilesForLine\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("LineQuery.of("))
        assertTrue("the caret's line is the source", helper.contains("leftLine"))
        assertTrue("the scope is cleared to the whole workspace", helper.contains("searchScope = null"))
        assertTrue("the search is run", helper.contains("runSearch()"))
        assertTrue("a blank line is said out loud", helper.contains("is blank"))
    }
}
