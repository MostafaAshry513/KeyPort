package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: STRAIGHTEN THE SELECTION'S QUOTES - the typographic marks a word processor writes become the characters a
 * compiler, a JSON file and a shell accept; guillemets, primes and dashes are left alone on purpose.
 */
class SmartQuotesTest {
    @Test fun theDoubleQuotesBecomeStraight() {
        assertEquals("\"a\"", SmartQuotes.straighten("\u201Ca\u201D"))
        assertEquals("\"a\"", SmartQuotes.straighten("\u201Ea\u201F"))
    }

    @Test fun theSingleQuotesAndTheApostropheBecomeStraight() {
        assertEquals("'a'", SmartQuotes.straighten("\u2018a\u2019"))
        assertEquals("don't", SmartQuotes.straighten("don\u2019t"))
        assertEquals("'a'", SmartQuotes.straighten("\u201Aa\u201B"))
    }

    @Test fun aJsonStringBecomesValidAgain() {
        assertEquals("{\"name\": \"KeyPort\"}", SmartQuotes.straighten("{\u201Cname\u201D: \u201CKeyPort\u201D}"))
    }

    @Test fun guillemetsPrimesAndDashesAreLeftAlone() {
        assertNull(SmartQuotes.straighten("\u00ABa\u00BB"))
        assertNull(SmartQuotes.straighten("5\u203210\u2033"))
        assertNull(SmartQuotes.straighten("a\u2013b\u2014c"))
    }

    @Test fun straightTextIsRefused() {
        assertNull(SmartQuotes.straighten(""))
        assertNull(SmartQuotes.straighten("already \"straight\" and 'fine'"))
    }

    @Test fun theRestOfTheTextIsUntouched() {
        assertEquals("if (x == \"y\") { print('z') }", SmartQuotes.straighten("if (x == \u201Cy\u201D) { print(\u2018z\u2019) }"))
        assertNull("text with no quote in it is not rewritten", SmartQuotes.straighten("  a b  "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Straighten the Selection's Quotes\", \"\") { straightenQuotes() }"))
        assertTrue(act.contains("\"edit.straightQuotes\" to { straightenQuotes() }"))
        val helper = Regex("private fun straightenQuotes\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("SmartQuotes.straighten("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to straighten is said out loud", helper.contains("No typographic quotes"))
    }
}
