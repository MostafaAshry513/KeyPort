package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: STRAIGHTEN THE SELECTION'S DASHES - every dash a word processor writes becomes the hyphen a program accepts, the
 * ASCII hyphen is already the answer, the ellipsis is not a dash, and text with none of them is refused.
 */
class DashTextTest {
    @Test fun theEnAndEmDashesBecomeHyphens() {
        assertEquals("2020-2024", DashText.toHyphens("2020\u20132024"))
        assertEquals("a-b", DashText.toHyphens("a\u2014b"))
    }

    @Test fun everyDashOnTheListBecomesAHyphen() {
        for (c in listOf('\u2010', '\u2011', '\u2012', '\u2013', '\u2014', '\u2015', '\u2212', '\uFE58', '\uFE63', '\uFF0D')) {
            assertEquals("removed " + c.code.toString(16), "a-b", DashText.toHyphens("a" + c + "b"))
        }
    }

    @Test fun aMinusSignBecomesAFlag() {
        assertEquals("--verbose", DashText.toHyphens("\u2212\u2212verbose"))
    }

    @Test fun theAsciiHyphenIsAlreadyTheAnswer() {
        assertNull(DashText.toHyphens("2020-2024"))
        assertNull(DashText.toHyphens("--flag"))
    }

    @Test fun theEllipsisIsNotADash() {
        assertNull("an ellipsis is not a dash and this command says dashes", DashText.toHyphens("wait\u2026"))
    }

    @Test fun nothingToChangeIsRefused() {
        assertNull(DashText.toHyphens(""))
        assertNull(DashText.toHyphens("plain text"))
        assertNull(DashText.toHyphens("  "))
    }

    @Test fun theRestOfTheTextIsUntouched() {
        assertEquals("if (x - 1) { a-b }", DashText.toHyphens("if (x \u2212 1) { a\u2013b }"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Straighten the Selection's Dashes\", \"\") { straightenDashes() }"))
        assertTrue(act.contains("\"edit.straightDashes\" to { straightenDashes() }"))
        val helper = Regex("private fun straightenDashes\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("DashText.toHyphens("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to straighten is said out loud", helper.contains("No typographic dashes"))
    }
}
