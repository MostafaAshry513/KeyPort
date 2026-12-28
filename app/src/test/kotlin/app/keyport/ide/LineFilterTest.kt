package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: KEEP ONLY LINES CONTAINING THE SELECTION - a literal case-sensitive substring filter: the lines that contain it
 * stay in order, the rest go, and nothing that would empty the file or change nothing is applied.
 */
class LineFilterTest {
    private fun apply(content: String, needle: String): String {
        val r = LineFilter.keep(content, needle) ?: return content
        return content.substring(0, r.start) + r.text + content.substring(r.end)
    }

    @Test fun onlyTheMatchingLinesStayInOrder() {
        val log = "ok start\nERROR one\nfine\nERROR two\n"
        assertEquals("ERROR one\nERROR two\n", apply(log, "ERROR"))
        val r = LineFilter.keep(log, "ERROR")!!
        assertEquals(2, r.kept)
        assertEquals(2, r.removed)
    }

    @Test fun theMatchIsLiteralAndCaseSensitive() {
        assertEquals("a dot is a dot, not any character", "a.c", apply("a.c\nabc", "a.c"))
        assertEquals("the case must match too", "ABC", apply("abc\nABC", "ABC"))
        assertNull("Abc matches neither line", LineFilter.keep("abc\nABC", "Abc"))
    }

    @Test fun nothingToDoIsRefused() {
        assertNull("every line already matches", LineFilter.keep("a\nab", "a"))
        assertNull("nothing matches", LineFilter.keep("a\nb", "zzz"))
        assertNull("an empty needle", LineFilter.keep("a", ""))
        assertNull("an empty document", LineFilter.keep("", "a"))
    }

    @Test fun aTrailingNewlineSurvives() {
        assertEquals("x1\n", apply("x1\ny\n", "x1"))
        assertEquals("x1", apply("x1\ny", "x1"))
    }

    @Test fun theDropHalfRemovesTheMatchingLines() {
        val log = "INFO a\nERROR b\nINFO c\n"
        val r = LineFilter.drop(log, "INFO")!!
        assertEquals("ERROR b\n", log.substring(0, r.start) + r.text + log.substring(r.end))
        assertEquals(1, r.kept)
        assertEquals(2, r.removed)
        assertNull("nothing to drop", LineFilter.drop(log, "zzz"))
        assertNull("dropping every line would empty the file", LineFilter.drop("INFO a\nINFO b", "INFO"))
        assertNull(LineFilter.drop(log, ""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Keep Only Lines Containing the Selection\", \"\") { keepLinesContainingSelection() }"))
        assertTrue(act.contains("\"edit.filterLines\" to { keepLinesContainingSelection() }"))
        assertTrue(act.contains("Cmd(\"Edit: Remove Lines Containing the Selection\", \"\") { dropLinesContainingSelection() }"))
        assertTrue(act.contains("\"edit.dropLines\" to { dropLinesContainingSelection() }"))
        val helper = Regex("private fun keepLinesContainingSelection\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.filterLines\", \"Select the text the lines must contain first\"); return }"))
        assertTrue(helper.contains("LineFilter.keep(ed.text.toString(), needle)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"Kept \" + r.kept + \" line(s), removed \" + r.removed"))
    }
}
