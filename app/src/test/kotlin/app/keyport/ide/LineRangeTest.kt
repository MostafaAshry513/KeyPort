package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SELECT LINES - the prompt's range: `40-52`, `40` or `40:52`, ordered, clamped to the document, refused when it is
 * not two numbers or starts past the end.
 */
class LineRangeTest {
    @Test fun aRangeIsOrderedAndInclusive() {
        val r = LineRange.parse("40-52", 100)!!
        assertEquals(39, r.first)
        assertEquals(51, r.last)
        assertEquals(13, r.count)
    }

    @Test fun oneLineAndTheColonFormWork() {
        assertEquals(39 to 39, LineRange.parse("40", 100)!!.let { it.first to it.last })
        assertEquals(39 to 51, LineRange.parse("40:52", 100)!!.let { it.first to it.last })
        assertEquals("spaces are tolerated", 39 to 51, LineRange.parse(" 40 - 52 ", 100)!!.let { it.first to it.last })
    }

    @Test fun aBackwardsRangeIsTheSameBlock() {
        assertEquals(39 to 51, LineRange.parse("52-40", 100)!!.let { it.first to it.last })
    }

    @Test fun theDocumentClampsTheEnd() {
        val r = LineRange.parse("40-999", 50)!!
        assertEquals(39, r.first)
        assertEquals("the document is the authority on how many lines it has", 49, r.last)
    }

    @Test fun nonsenseIsRefused() {
        assertNull(LineRange.parse("", 100))
        assertNull(LineRange.parse("abc", 100))
        assertNull(LineRange.parse("40-", 100))
        assertNull(LineRange.parse("1-2-3", 100))
        assertNull("zero is not a line", LineRange.parse("0-5", 100))
        assertNull("past the end", LineRange.parse("200-210", 100))
        assertNull("an empty document has no lines", LineRange.parse("1", 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select Lines...\", \"\") { selectLinesPrompt() }"))
        assertTrue(act.contains("\"edit.selectLines\" to { selectLinesPrompt() }"))
        val helper = Regex("private fun selectLinesPrompt\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("LineRange.parse(spec, ed.text.lineCount)"))
        assertTrue(helper.contains("ed.setSelectionRegion(r.first, 0, r.last, end)"))
        assertTrue(helper.contains("\"Use first-last, e.g. 40-52 (1-\""))
    }
}
