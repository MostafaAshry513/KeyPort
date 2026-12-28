package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: JOIN THE SELECTED LINES AS A QUOTED LIST - one trimmed item per non-blank line, the style's mark around each,
 * an inner mark escaped the way that style's language does it, and nothing to quote answered with null.
 */
class QuotedListTest {
    @Test fun aColumnBecomesAQuotedList() {
        assertEquals("'a', 'b', 'c'", QuotedList.join("a\nb\nc", QuotedList.Style.SINGLE))
        assertEquals("\"a\", \"b\"", QuotedList.join("a\nb", QuotedList.Style.DOUBLE))
        assertEquals("`a`, `b`", QuotedList.join("a\nb", QuotedList.Style.BACKTICK))
    }

    @Test fun theItemsAreTrimmedAndTheBlankLinesDropped() {
        assertEquals("'a', 'b'", QuotedList.join("  a  \n\n   \n\tb\t\n", QuotedList.Style.SINGLE))
        assertEquals("'a'", QuotedList.join("a\n\n", QuotedList.Style.SINGLE))
    }

    @Test fun anInnerMarkIsEscapedTheStylesWay() {
        assertEquals("'it''s', 'a'", QuotedList.join("it's\na", QuotedList.Style.SINGLE))
        assertEquals("\"say \"\"hi\"\"\"", QuotedList.join("say \"hi\"", QuotedList.Style.DOUBLE))
        assertEquals("`a\\`b`", QuotedList.join("a`b", QuotedList.Style.BACKTICK))
    }

    @Test fun theEscapeIsTheStylesOwn() {
        assertEquals("a''b", QuotedList.escape("a'b", QuotedList.Style.SINGLE))
        assertEquals("a\"\"b", QuotedList.escape("a\"b", QuotedList.Style.DOUBLE))
        assertEquals("a\\`b", QuotedList.escape("a`b", QuotedList.Style.BACKTICK))
        assertEquals("plain", QuotedList.escape("plain", QuotedList.Style.SINGLE))
    }

    @Test fun nothingToQuoteIsRefused() {
        assertNull(QuotedList.join("", QuotedList.Style.SINGLE))
        assertNull(QuotedList.join("\n\n   \n\t", QuotedList.Style.SINGLE))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Join the Selected Lines as a Quoted List...\", \"\") { joinLinesAsQuotedList() }"))
        assertTrue(act.contains("\"edit.joinQuoted\" to { joinLinesAsQuotedList() }"))
        val helper = Regex("private fun joinLinesAsQuotedList\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("a selection is required", helper.contains("if (!c.isSelected)"))
        assertTrue(helper.contains("QuotedList.join("))
        assertTrue("the style is a choice, not a hard-coded mark", helper.contains("QuotedList.Style.values()"))
        val apply = Regex("private fun applyQuotedList\\(style: QuotedList.Style\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("one batch edit, one undo", apply.contains("beginBatchEdit()") && apply.contains("endBatchEdit()"))
        assertTrue(apply.contains("doc.dirty = true"))
    }
}
