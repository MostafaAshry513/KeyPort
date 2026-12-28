package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: WRAP THE SELECTION IN QUOTES - the two marks go on the ends, a selection that already carries them loses them,
 * and nothing to quote is answered with null rather than a pair of quotes around nothing.
 */
class QuoteWrapTest {
    @Test fun everyStyleWrapsBothEnds() {
        assertEquals("\"a b\"", QuoteWrap.toggle("a b", QuoteWrap.Style.DOUBLE))
        assertEquals("'a b'", QuoteWrap.toggle("a b", QuoteWrap.Style.SINGLE))
        assertEquals("`a b`", QuoteWrap.toggle("a b", QuoteWrap.Style.BACKTICK))
        assertEquals("\u00ABa b\u00BB", QuoteWrap.toggle("a b", QuoteWrap.Style.GUILLEMET))
    }

    @Test fun theSecondRunTakesThemOff() {
        for (s in QuoteWrap.Style.values()) {
            val once = QuoteWrap.toggle("value", s)!!
            assertEquals("a second run removes what the first added", "value", QuoteWrap.toggle(once, s))
        }
        assertEquals("value", QuoteWrap.toggle("\"value\"", QuoteWrap.Style.DOUBLE))
        assertEquals("a\"b", QuoteWrap.toggle("\"a\"b\"", QuoteWrap.Style.DOUBLE))
    }

    @Test fun aDifferentStyleIsNotRemoved() {
        assertEquals("'\"value\"'", QuoteWrap.toggle("\"value\"", QuoteWrap.Style.SINGLE))
        assertFalse(QuoteWrap.isWrapped("\u00ABvalue\u201D", QuoteWrap.Style.GUILLEMET))
        assertFalse("half the marks is not a wrap", QuoteWrap.isWrapped("\"value", QuoteWrap.Style.DOUBLE))
        assertFalse("a lone mark is shorter than the pair", QuoteWrap.isWrapped("\"", QuoteWrap.Style.DOUBLE))
    }

    @Test fun theMarksAreTheStylesOwn() {
        assertEquals("\u00AB\u00BB", QuoteWrap.Style.GUILLEMET.marks)
        assertEquals("\"\"", QuoteWrap.Style.DOUBLE.marks)
        assertTrue(QuoteWrap.isWrapped("\u00ABx\u00BB", QuoteWrap.Style.GUILLEMET))
    }

    @Test fun nothingToQuoteIsRefused() {
        assertNull(QuoteWrap.toggle("", QuoteWrap.Style.DOUBLE))
        assertNull(QuoteWrap.toggle("   ", QuoteWrap.Style.SINGLE))
        assertNull(QuoteWrap.toggle("\n\t ", QuoteWrap.Style.BACKTICK))
    }

    @Test fun aMultiLineSelectionKeepsItsLines() {
        assertEquals("\"a\nb\"", QuoteWrap.toggle("a\nb", QuoteWrap.Style.DOUBLE))
        assertEquals("a\nb", QuoteWrap.toggle("\"a\nb\"", QuoteWrap.Style.DOUBLE))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Wrap the Selection in Quotes...\", \"\") { wrapSelectionInQuotes() }"))
        assertTrue(act.contains("\"edit.wrapQuotes\" to { wrapSelectionInQuotes() }"))
        val helper = Regex("private fun wrapSelectionInQuotes\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the selection is required before any list is shown", helper.contains("if (!c.isSelected)"))
        assertTrue(helper.contains("QuoteWrap.isWrapped(body, s)"))
        val apply = Regex("private fun applyQuoteWrap\\(style: QuoteWrap.Style\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(apply.contains("QuoteWrap.toggle("))
        assertTrue("one batch edit, one undo", apply.contains("beginBatchEdit()") && apply.contains("endBatchEdit()"))
        assertTrue(apply.contains("doc.dirty = true"))
    }
}
