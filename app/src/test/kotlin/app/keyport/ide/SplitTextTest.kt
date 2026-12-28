package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SPLIT SELECTION INTO LINES - the inverse of Join Lines: one item per line at a literal delimiter, items
 * trimmed, empty items dropped, and a refusal when the delimiter is empty or absent.
 */
class SplitTextTest {
    @Test fun aCommaListBecomesOneItemPerLine() {
        assertEquals("a\nb\nc", SplitText.split("a, b, c", ","))
        assertEquals("a\nb\nc", SplitText.split("a,b,c", ","))
    }

    @Test fun theDelimiterIsLiteralNotARegex() {
        assertEquals("a dot is a dot", "a\nb\nc", SplitText.split("a.b.c", "."))
        assertEquals("a pipe is a pipe", "x\ny", SplitText.split("x|y", "|"))
        assertEquals("a star is a star", "a\nb", SplitText.split("a*b", "*"))
    }

    @Test fun everyLineIsSplitAndEmptyItemsAreDropped() {
        assertEquals("a\nb\nc\nd", SplitText.split("a,b\nc,d", ","))
        assertEquals("a\nb", SplitText.split("a,,b,", ","))
        assertEquals("a multi-character delimiter works", "a\nb", SplitText.split("a::b", "::"))
    }

    @Test fun nothingToSplitIsRefused() {
        assertNull("no delimiter in the text", SplitText.split("no delimiter here", ","))
        assertNull("an empty delimiter", SplitText.split("a,b", ""))
        assertNull("empty text", SplitText.split("", ","))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Split Selection into Lines...\", \"\") { splitSelectionIntoLines() }"))
        assertTrue(act.contains("\"edit.splitLines\" to { splitSelectionIntoLines() }"))
        val helper = Regex("private fun splitSelectionIntoLines\\(\\) \\{([\\s\\S]{0,2200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.splitLines\", \"Select the text to split first\"); return }"))
        assertTrue(helper.contains("SplitText.split(ed.text.substring(c.left, c.right), delim)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("No \\\"\" + delim + \"\\\" in the selection"))
    }
}
