package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: DUPLICATE THE SELECTION N TIMES - the original plus N copies in one edit, capped so a mistyped count cannot fill
 * the buffer, and refused when nothing is selected.
 */
class RepeatTextTest {
    private fun apply(content: String, e: RepeatText.Edit): String =
        content.substring(0, e.start) + e.text + content.substring(e.end)

    @Test fun theOriginalPlusTheCopies() {
        val e = RepeatText.plan("x", 0, 1, 3)!!
        assertEquals("xxxx", apply("x", e))
        assertEquals("the whole run is selected", 0, e.selStart)
        assertEquals(4, e.selEnd)
    }

    @Test fun theSurroundingTextIsUntouched() {
        val doc = "a|b"
        val e = RepeatText.plan(doc, 2, 3, 2)!!
        assertEquals("a|bbb", apply(doc, e))
    }

    @Test fun theCountIsClampedAndNothingSelectedIsRefused() {
        val e = RepeatText.plan("x", 0, 1, 999)!!
        assertEquals("the cap holds", RepeatText.MAX + 1, e.text.length)
        assertEquals("a zero still makes one copy", 2, RepeatText.plan("x", 0, 1, 0)!!.text.length)
        assertNull(RepeatText.plan("abc", 1, 1, 3))
        assertNull(RepeatText.plan("", 0, 0, 3))
    }

    @Test fun aBackwardsSelectionDuplicatesTheSameText() {
        assertEquals("abab", apply("ab", RepeatText.plan("ab", 2, 0, 1)!!))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Duplicate the Selection N Times...\", \"\") { duplicateSelectionNTimes() }"))
        assertTrue(act.contains("\"edit.duplicateNTimes\" to { duplicateSelectionNTimes() }"))
        val helper = Regex("private fun duplicateSelectionNTimes\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.duplicateNTimes\", \"Select the text to duplicate first\"); return }"))
        assertTrue(helper.contains("RepeatText.plan(ed.text.toString(), c.left, c.right, n)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"Use a number from 1 to \""))
    }
}
