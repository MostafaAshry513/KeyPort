package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: FLATTEN THE SELECTION TO ONE LINE - every whitespace run becomes one space, the ends are trimmed, and text that is
 * already one line with single spaces is refused rather than rewritten.
 */
class FlattenTest {
    @Test fun aWrappedParagraphBecomesOneLine() {
        assertEquals("one two three", Flatten.oneLine("one\ntwo\nthree"))
        assertEquals("one two", Flatten.oneLine("  one   two  "))
        assertEquals("tabs count as whitespace", "a b", Flatten.oneLine("a\tb"))
        assertEquals("a b c", Flatten.oneLine("a\n\n\nb\t\tc"))
    }

    @Test fun alreadyFlatTextIsRefused() {
        assertNull(Flatten.oneLine("one two"))
        assertNull(Flatten.oneLine(""))
        assertNull("nothing but whitespace has no line to make", Flatten.oneLine("   \n\t "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Flatten the Selection to One Line\", \"\") { flattenSelection() }"))
        assertTrue(act.contains("\"edit.flatten\" to { flattenSelection() }"))
        val helper = Regex("private fun flattenSelection\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.flatten\", \"Select the text to flatten first\"); return }"))
        assertTrue(helper.contains("Flatten.oneLine(ed.text.substring(c.left, c.right))"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"Already one line\""))
    }
}
