package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COPY THE SELECTION AS A SINGLE LINE - the fold is the same one Flatten makes, the buffer is not touched, and text
 * that was already flat is still copied rather than refused.
 */
class CopyFlatTest {
    @Test fun theRunsBecomeOneSpace() {
        assertEquals("a b c", CopyFlat.of("a   b\tc"))
        assertEquals("a b", CopyFlat.of("a\n\nb"))
        assertEquals("one line", CopyFlat.of("  one\n  line  "))
    }

    @Test fun alreadyFlatTextIsStillCopied() {
        assertEquals("hello", CopyFlat.of("hello"))
        assertEquals("a b", CopyFlat.of("a b"))
    }

    @Test fun nothingToCopyIsRefused() {
        assertNull(CopyFlat.of(""))
        assertNull(CopyFlat.of("   \n\t "))
    }

    @Test fun theContractDiffersFromTheEditingCommand() {
        assertEquals("editing answers null for text that is already flat", null, Flatten.oneLine("a b"))
        assertEquals("copying does not", "a b", CopyFlat.of("a b"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Copy the Selection as a Single Line\", id = \"edit.copyFlattened\", \"\") { copySelectionFlat() }"))
        assertTrue(act.contains("\"edit.copyFlattened\" to { copySelectionFlat() }"))
        val helper = Regex("private fun copySelectionFlat\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("CopyFlat.of("))
        assertTrue("a selection is required", helper.contains("if (!c.isSelected)"))
        assertTrue("the clipboard is written", helper.contains("setClipboard("))
        assertTrue("the buffer is NOT edited", !helper.contains("beginBatchEdit()") && !helper.contains("t.replace("))
        assertTrue("nothing to copy is said out loud", helper.contains("Nothing to copy"))
    }
}
