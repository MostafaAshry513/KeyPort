package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: CURLY THE SELECTION'S QUOTES - the first straight quote on a line opens and the next closes, an apostrophe is not
 * a quote and does not flip the state, the state resets at every newline, and text with no straight quote is refused.
 */
class CurlyQuotesTest {
    @Test fun aPairBecomesAnOpeningAndAClosingMark() {
        assertEquals("\u201Chello\u201D", CurlyQuotes.of("\"hello\""))
        assertEquals("\u2018a\u2019", CurlyQuotes.of("'a'"))
    }

    @Test fun theSecondPairOpensAgain() {
        assertEquals("\u201Ca\u201D and \u201Cb\u201D", CurlyQuotes.of("\"a\" and \"b\""))
    }

    @Test fun anApostropheIsNotAQuote() {
        assertEquals("don\u2019t", CurlyQuotes.of("don't"))
        assertEquals("don\u2019t \u201Cquote\u201D me", CurlyQuotes.of("don't \"quote\" me"))
        assertEquals("\u2018tis", CurlyQuotes.of("'tis"))
    }

    @Test fun theStateResetsAtEveryNewline() {
        assertEquals("\u201Ca\u201D\n\u201Cb\u201D", CurlyQuotes.of("\"a\"\n\"b\""))
        assertEquals("unbalanced \u201C\n\u201Cb\u201D", CurlyQuotes.of("unbalanced \"\n\"b\""))
    }

    @Test fun nothingToChangeIsRefused() {
        assertNull(CurlyQuotes.of(""))
        assertNull("already curly", CurlyQuotes.of("\u201Ca\u201D"))
        assertNull(CurlyQuotes.of("plain text"))
    }

    @Test fun theRestOfTheTextIsUntouched() {
        assertEquals("if (x == \u201Cy\u201D) { print(\u2018z\u2019) }", CurlyQuotes.of("if (x == \"y\") { print('z') }"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Curly the Selection's Quotes\", \"\") { curlyQuotes() }"))
        assertTrue(act.contains("\"edit.curlyQuotes\" to { curlyQuotes() }"))
        assertTrue("the straightening command keeps its own id", act.contains("\"edit.straightQuotes\" to { straightenQuotes() }"))
        val helper = Regex("private fun curlyQuotes\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("CurlyQuotes.of("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to change is said out loud", helper.contains("No straight quotes"))
    }
}
