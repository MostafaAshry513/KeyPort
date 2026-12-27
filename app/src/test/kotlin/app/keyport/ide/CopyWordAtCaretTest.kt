package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COPY WORD AT CARET - copy the word under the caret without selecting it by hand first.
 *
 * The word boundaries are MultiOps.wordAt's (the same rule Select All Occurrences and Expand Selection use), so the
 * helper must read the whole document and the caret's offset, put the resulting substring on the clipboard and name
 * it; no word at the caret is refused with a message rather than an empty clipboard.
 */
class CopyWordAtCaretTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Copy Word at Caret\", \"\") { copyWordAtCaret() }"))
        assertTrue(act.contains("\"edit.copyWord\" to { copyWordAtCaret() }"))
    }

    @Test fun theHelperReadsTheWordAtTheCaretAndCopiesItOutLoud() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun copyWordAtCaret\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no editor is refused with a message", helper.contains("say(\"edit.copyWord\", \"No editor to copy from\")"))
        assertTrue("reads the whole buffer and the cursor offset", helper.contains("MultiOps.wordAt(text, ed.cursor.left)"))
        assertTrue("no word is refused with a message", helper.contains("say(\"edit.copyWord\", \"No word at the caret\")"))
        assertTrue("the word substring is copied", helper.contains("text.substring(at.first, at.second)"))
        assertTrue(helper.contains("setClipboard(word)"))
        assertTrue(helper.contains("say(\"edit.copyWord\", \"Copied "))
    }

    @Test fun wordAtPicksTheWordUnderTheCaretWithTheLeftSideRule() {
        assertEquals(0 to 5, MultiOps.wordAt("alpha beta", 2))
        assertEquals(0 to 5, MultiOps.wordAt("alpha beta", 5))
        assertEquals(6 to 10, MultiOps.wordAt("alpha beta", 11))
        assertNull(MultiOps.wordAt("alpha  beta", 6))
    }
}
