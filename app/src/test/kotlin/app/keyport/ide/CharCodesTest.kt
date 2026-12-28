package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SHOW THE CHARACTER CODES OF THE SELECTION - the code points of the text, with the invisible characters named and
 * a count when the selection is longer than the cap.
 */
class CharCodesTest {
    @Test fun ordinaryCharactersAreNamedByTheirCodePoint() {
        assertEquals("U+0061 U+0062", CharCodes.describe("ab"))
        assertEquals("U+0041", CharCodes.describe("A"))
    }

    @Test fun theInvisibleOnesAreNamed() {
        assertEquals("U+00A0(NBSP)", CharCodes.describe("\u00A0"))
        assertEquals("U+200B(ZWSP)", CharCodes.describe("\u200B"))
        assertEquals("U+000D(CR) U+000A(LF)", CharCodes.describe("\r\n"))
        assertEquals("U+FEFF(BOM)", CharCodes.describe("\uFEFF"))
    }

    @Test fun aLongSelectionIsCappedAndCounted() {
        val text = "a".repeat(CharCodes.LIMIT + 3)
        val out = CharCodes.describe(text)!!
        assertTrue(out.endsWith("+3 more"))
        assertEquals("the cap is what is named", CharCodes.LIMIT, out.substringBefore(" +").split(" ").size)
    }

    @Test fun anEmojiIsOneCodePoint() {
        assertEquals("U+1F600", CharCodes.describe("\uD83D\uDE00"))
    }

    @Test fun nothingToInspectIsRefused() {
        assertNull(CharCodes.describe(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Show the Character Codes of the Selection\", \"\") { showCharCodes() }"))
        assertTrue(act.contains("\"edit.charCodes\" to { showCharCodes() }"))
        val helper = Regex("private fun showCharCodes\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MultiOps.wordAt(ed.text.toString(), c.left)"))
        assertTrue(helper.contains("CharCodes.describe(text)"))
        assertTrue("nothing is edited", !helper.contains("doc.dirty"))
    }
}
