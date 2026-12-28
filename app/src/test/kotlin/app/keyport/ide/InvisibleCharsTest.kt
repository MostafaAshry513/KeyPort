package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: REMOVE INVISIBLE CHARACTERS - the six characters that render as nothing and are not nothing come out, ordinary
 * spaces stay, the count is reported, and text with none of them is refused rather than rewritten.
 */
class InvisibleCharsTest {
    @Test fun theZeroWidthSpaceGoes() {
        assertEquals("key", InvisibleChars.strip("ke\u200By"))
        assertEquals("id", InvisibleChars.strip("id\u200B"))
    }

    @Test fun everyCharacterOnTheListGoes() {
        for (c in listOf('\u200B', '\u200C', '\u200D', '\u2060', '\uFEFF', '\u00AD')) {
            assertEquals("removed " + c.code.toString(16), "ab", InvisibleChars.strip("a" + c + "b"))
        }
    }

    @Test fun theByteOrderMarkAtTheStartGoes() {
        assertEquals("\"id\"", InvisibleChars.strip("\uFEFF\"id\""))
    }

    @Test fun ordinarySpacesAndTabsStay() {
        assertEquals("a b\tc", InvisibleChars.strip("a b\tc").let { it ?: "a b\tc" })
        assertNull("a space is not invisible", InvisibleChars.strip("a b\tc"))
        assertNull(InvisibleChars.strip("  "))
    }

    @Test fun theCountIsWhatWasRemoved() {
        assertEquals(3, InvisibleChars.count("a\u200Bb\u200Bc\u200B"))
        assertEquals(0, InvisibleChars.count("plain text"))
        assertEquals(1, InvisibleChars.count("\uFEFFx"))
    }

    @Test fun nothingToRemoveIsRefused() {
        assertNull(InvisibleChars.strip(""))
        assertNull(InvisibleChars.strip("plain text"))
        assertNull(InvisibleChars.strip("\n\t "))
    }

    @Test fun theRestOfTheTextIsUntouched() {
        assertEquals("def f(x):\n    return x", InvisibleChars.strip("def\u200B f(x):\n    return x"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove Invisible Characters\", \"\") { stripInvisibleChars() }"))
        assertTrue(act.contains("\"edit.stripInvisible\" to { stripInvisibleChars() }"))
        val helper = Regex("private fun stripInvisibleChars\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("InvisibleChars.strip("))
        assertTrue(helper.contains("InvisibleChars.count("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing removed is said out loud", helper.contains("No invisible characters"))
    }
}
