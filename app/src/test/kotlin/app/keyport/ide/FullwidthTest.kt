package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: FOLD FULLWIDTH CHARACTERS - U+FF01..U+FF5E fold by the Unicode offset, the ideographic space folds to a space,
 * a CJK ideograph is untouched, and text with nothing to fold is refused.
 */
class FullwidthTest {
    @Test fun theFullwidthPunctuationFolds() {
        assertEquals("a, b", Fullwidth.fold("a\uFF0C b"))
        assertEquals("f(x): y", Fullwidth.fold("f\uFF08x\uFF09\uFF1A y"))
        assertEquals("\"q\" 'a'", Fullwidth.fold("\uFF02q\uFF02 \uFF07a\uFF07"))
    }

    @Test fun theFullwidthLettersAndDigitsFold() {
        assertEquals("abc123", Fullwidth.fold("\uFF41\uFF42\uFF43\uFF11\uFF12\uFF13"))
        assertEquals("A = B", Fullwidth.fold("\uFF21 \uFF1D \uFF22"))
    }

    @Test fun theIdeographicSpaceFolds() {
        assertEquals("a b", Fullwidth.fold("a\u3000b"))
    }

    @Test fun aCjkIdeographIsNotAFullwidthLatinCharacter() {
        assertNull(Fullwidth.fold("\u4F60\u597D"))
        assertEquals("\u4F60\u597D,", Fullwidth.fold("\u4F60\u597D\uFF0C"))
    }

    @Test fun nothingToFoldIsRefused() {
        assertNull(Fullwidth.fold(""))
        assertNull(Fullwidth.fold("plain ascii"))
        assertNull(Fullwidth.fold("  "))
    }

    @Test fun theRestOfTheTextIsUntouched() {
        assertEquals("if (x == 1) { y = 2 }", Fullwidth.fold("if \uFF08x == 1\uFF09 { y = 2 }"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Fold Fullwidth Characters\", id = \"edit.foldFullwidth\", \"\") { foldFullwidth() }"))
        assertTrue(act.contains("\"edit.foldFullwidth\" to { foldFullwidth() }"))
        val helper = Regex("private fun foldFullwidth\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("Fullwidth.fold("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to fold is said out loud", helper.contains("No fullwidth"))
    }
}
