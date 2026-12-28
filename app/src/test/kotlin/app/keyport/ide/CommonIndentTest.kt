package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: REMOVE THE COMMON INDENTATION - the longest whitespace prefix every non-blank line shares, blank lines untouched,
 * and nothing to remove answered with null rather than a rewrite.
 */
class CommonIndentTest {
    @Test fun theSharedIndentGoes() {
        assertEquals("a\nb", CommonIndent.remove("    a\n    b"))
        assertEquals("a\n  b", CommonIndent.remove("  a\n    b"))
        assertEquals("a\n\tb", CommonIndent.remove("\ta\n\t\tb"))
    }

    @Test fun blankLinesAreLeftExactlyAsTheyAre() {
        assertEquals("a\n\nb", CommonIndent.remove("  a\n\n  b"))
        assertEquals("a\n   \nb", CommonIndent.remove("  a\n   \n  b"))
    }

    @Test fun nothingCommonIsRefused() {
        assertNull("one line at column 0 means there is no block indent", CommonIndent.remove("a\n    b"))
        assertNull(CommonIndent.remove("a\nb"))
        assertNull(CommonIndent.remove(""))
        assertNull(CommonIndent.remove("\n\n"))
    }

    @Test fun mixedTabsAndSpacesOnlyLoseWhatTheyTrulyShare() {
        assertNull(CommonIndent.remove("\ta\n  b"))
        assertEquals("a\nb", CommonIndent.remove("\t\ta\n\t\tb"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove the Common Indentation\", \"\") { removeCommonIndent() }"))
        assertTrue(act.contains("\"edit.dedentCommon\" to { removeCommonIndent() }"))
        val helper = Regex("private fun removeCommonIndent\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("CommonIndent.remove(ed.text.substring(start, end))"))
        assertTrue(helper.contains("\"No indentation is shared by every line\""))
        assertTrue("the selection is used when there is one", helper.contains("val start = if (selected) c.left else 0"))
    }
}
