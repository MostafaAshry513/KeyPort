package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * CONVERTING A FILE'S INDENTATION, and the things it must not touch while doing it.
 *
 * The setting decides what Tab types next; it cannot change a byte already in the file. The cases that matter are the
 * boundaries: a run that is not a whole number of tab widths, a mixed run of spaces and tabs, and everything to the right
 * of the indent - alignment, trailing whitespace, a tab inside a literal - which is not this command's business.
 */
class IndentConvertTest {
    @Test fun tabsBecomeTheConfiguredWidthInSpaces() {
        assertEquals("    a", IndentConvert.convert("\ta", true, 4))
        assertEquals("        a", IndentConvert.convert("\t\ta", true, 4))
        assertEquals("  a", IndentConvert.convert("\ta", true, 2))
        assertEquals("            a", IndentConvert.convert("\ta", true, 12))
    }

    @Test fun spacesBecomeTabsOnlyInWholeGroups() {
        assertEquals("\ta", IndentConvert.convert("    a", false, 4))
        assertEquals("\t\ta", IndentConvert.convert("        a", false, 4))
        // Six spaces are one tab and two spaces: the remainder stays, because turning it into a tab would move the text.
        assertEquals("\t  a", IndentConvert.convert("      a", false, 4))
        assertEquals("a", IndentConvert.convert("a", false, 4))
    }

    @Test fun aMixedRunIsConvertedOneCharacterAtATime() {
        // To spaces the tab is the only thing that changes.
        assertEquals("      a", IndentConvert.convert("  \ta", true, 4))
        // To tabs the two spaces are not a group, so the run is already what it would be.
        assertEquals("  \ta", IndentConvert.convert("  \ta", false, 4))
    }

    @Test fun onlyTheLeadingRunIsTouched() {
        val line = "\tif (a) {   \t  }  "
        assertEquals("    if (a) {   \t  }  ", IndentConvert.convert("\tif (a) {   \t  }  ", true, 4))
        assertTrue("the trailing tab and spaces survive", IndentConvert.convert(line, true, 4).endsWith("{   \t  }  "))
    }

    @Test fun alignmentInsideALineIsNotIndentation() {
        // The second tab is inside the line, not in front of it, so a tab-to-spaces conversion leaves it alone.
        assertEquals("    a\t= 1", IndentConvert.convert("\ta\t= 1", true, 4))
    }

    @Test fun linesThatAreAlreadyRightAreNotRewritten() {
        assertNull(IndentConvert.rewrite("    a", true, 4))
        assertNull(IndentConvert.rewrite("\ta", false, 4))
        assertNull(IndentConvert.rewrite("a", true, 4))
        assertNull(IndentConvert.rewrite("", true, 4))
        assertNull(IndentConvert.rewrite("   ", true, 4))       // spaces only: nothing to convert
        // ... and a tab-indented line written as spaces is a real change, not a no-op.
        assertEquals("    a", IndentConvert.rewrite("\ta", true, 4)?.plus("a"))
    }

    @Test fun blankLinesAndEmptyTextAreUntouched() {
        assertEquals("", IndentConvert.convert("", true, 4))
        assertEquals("\n\n", IndentConvert.convert("\n\n", true, 4))
        // The blank line stays blank and the trailing newline stays: only the two indents move.
        assertEquals("    a\n\n    b\n", IndentConvert.convert("\ta\n\n\tb\n", true, 4))
    }

    @Test fun theConversionIsIdempotent() {
        val once = IndentConvert.convert("\ta\n\t\tb\n", true, 4)
        assertEquals(once, IndentConvert.convert(once, true, 4))
        val back = IndentConvert.convert(once, false, 4)
        assertEquals("\ta\n\t\tb\n", back)
    }

    @Test fun theWidthIsClampedToTheSettingsRange() {
        assertEquals(" a", IndentConvert.convert("\ta", true, 0))
        assertTrue(IndentConvert.convert("\ta", true, 1000).length > 8)
    }

    /**
     * THE COMMAND, READ FROM THE SOURCE, the way this project pins a palette entry: a converter nobody can reach is the F17
     * failure mode - a setting or a function that exists and changes nothing.
     */
    @Test fun bothCommandsExistAndCallTheConverter() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Convert Indentation to Spaces\", \"\"\\) \\{ editOp \\{ convertIndent\\(it, true\\) } }").containsMatchIn(src))
        assertTrue(Regex("Cmd\\(\"Edit: Convert Indentation to Tabs\", \"\"\\) \\{ editOp \\{ convertIndent\\(it, false\\) } }").containsMatchIn(src))
        assertTrue(Regex("\"edit\\.indentToSpaces\" to \\{").containsMatchIn(src))
        assertTrue(Regex("\"edit\\.indentToTabs\" to \\{").containsMatchIn(src))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(
            "the edit is one batch, so one undo takes the whole conversion back",
            Regex("fun convertIndent\\(ed: CodeEditor, toSpaces: Boolean, width: Int\\): Int \\{[\\s\\S]{0,600}?beginBatchEdit\\(\\)[\\s\\S]{0,600}?endBatchEdit\\(\\)").containsMatchIn(ops),
        )
    }
}
