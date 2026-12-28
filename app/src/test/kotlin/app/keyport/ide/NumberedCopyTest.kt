package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COPY THE SELECTION WITH LINE NUMBERS - the real document line numbers in front, right-aligned to the widest,
 * separated by `: `, with a trailing newline kept.
 */
class NumberedCopyTest {
    @Test fun theNumbersAreTheDocumentsOwnAndRightAligned() {
        assertEquals(" 9: a\n10: b\n11: c", NumberedCopy.format("a\nb\nc", 8))
        assertEquals("1: a\n2: b", NumberedCopy.format("a\nb", 0))
    }

    @Test fun theAlignmentWidensAtTenAndAtAHundred() {
        assertEquals(" 99: x\n100: y", NumberedCopy.format("x\ny", 98))
    }

    @Test fun aTrailingNewlineIsKeptAndAnEmptyTextIsEmpty() {
        assertEquals("1: a\n", NumberedCopy.format("a\n", 0))
        assertEquals("", NumberedCopy.format("", 0))
    }

    @Test fun blankLinesKeepTheirNumbers() {
        assertEquals("1: a\n2: \n3: b", NumberedCopy.format("a\n\nb", 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Copy the Selection with Line Numbers\", \"\") { copyNumberedSelection() }"))
        assertTrue(act.contains("\"edit.copyNumbered\" to { copyNumberedSelection() }"))
        val helper = Regex("private fun copyNumberedSelection\\(\\) \\{([\\s\\S]{0,800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val first = c.leftLine"))
        assertTrue(helper.contains("val text = if (c.isSelected) t.substring(c.left, c.right) else t.toString()"))
        assertTrue(helper.contains("NumberedCopy.format(text, first)"))
        assertTrue(helper.contains("setClipboard(out)"))
    }
}
