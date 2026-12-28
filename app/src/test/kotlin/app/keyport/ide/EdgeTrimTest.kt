package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: TRIM BLANK LINES AT THE EDGES - only the blank edges go; the interior, the indentation and the text are kept
 * byte for byte, and a block with no blank edge is refused.
 */
class EdgeTrimTest {
    @Test fun theBlankEdgesGoAndTheInteriorStays() {
        assertEquals("a\n\nb", EdgeTrim.trim("\n\na\n\nb\n\n\n"))
        assertEquals("a", EdgeTrim.trim("\na\n"))
        assertEquals("the interior blank line is a paragraph break", "a\n\nb", EdgeTrim.trim("a\n\nb\n"))
    }

    @Test fun indentationIsNotAnEdgeBlankLine() {
        assertEquals("  a\n\tb", EdgeTrim.trim("\n  a\n\tb\n"))
    }

    @Test fun aBlockOfNothingButBlanksBecomesEmpty() {
        assertEquals("", EdgeTrim.trim("\n\n   \n"))
    }

    @Test fun nothingToTrimIsRefused() {
        assertNull(EdgeTrim.trim("a\nb"))
        assertNull(EdgeTrim.trim("a"))
        assertNull(EdgeTrim.trim(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Trim Blank Lines at the Edges\", \"\") { trimEdgeBlankLines() }"))
        assertTrue(act.contains("\"edit.trimEdges\" to { trimEdgeBlankLines() }"))
        val helper = Regex("private fun trimEdgeBlankLines\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val start = if (selected) c.left else 0"))
        assertTrue(helper.contains("EdgeTrim.trim(before)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No blank lines at the edges\""))
    }
}
