package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COUNT THE OCCURRENCES OF THE SELECTION - how many times the selected text appears, counted with the same
 * non-overlapping rule the carets use and capped so a one-character needle cannot walk a huge file.
 */
class CountOccurrencesTest {
    @Test fun theCountIsTheNonOverlappingOne() {
        assertEquals(3, MultiOps.allOccurrences("alpha beta alpha gamma alpha", "alpha").size)
        assertEquals("overlaps do not count twice", 2, MultiOps.allOccurrences("aaaa", "aa").size)
        assertEquals(0, MultiOps.allOccurrences("nothing here", "zzz").size)
    }

    @Test fun theCapStopsTheWalk() {
        val text = "a ".repeat(500)
        assertEquals(3, MultiOps.allOccurrences(text, "a", 3).size)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Count the Occurrences of the Selection\", \"\") { countOccurrences() }"))
        assertTrue(act.contains("\"edit.countOccurrences\" to { countOccurrences() }"))
        val helper = Regex("private fun countOccurrences\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.countOccurrences\", \"Select the text to count first\"); return }"))
        assertTrue(helper.contains("MultiOps.allOccurrences(ed.text.toString(), needle, cap)"))
        assertTrue(helper.contains("\" occurrence(s)\""))
        assertTrue("nothing is edited", !helper.contains("doc.dirty"))
    }
}
