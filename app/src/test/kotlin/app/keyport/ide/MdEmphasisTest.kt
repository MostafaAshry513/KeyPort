package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: TOGGLE BOLD / ITALIC - wrap the selection in `**` or `_`, unwrap when the markers are already there
 * (inside or just outside the selection), or with no selection insert an empty pair with the caret between it.
 *
 * The pure edit describes the replace against the original text and the selection offsets in the text after it; the
 * handler applies one batch replace, sets that selection, marks the doc dirty and reports which marker toggled.
 */
class MdEmphasisTest {
    @Test fun aSelectionIsWrappedAndTheInnerTextStaysSelected() {
        val e = MdEmphasis.toggle("hello world", 0, 5, "**")!!
        assertEquals(0, e.replaceStart)
        assertEquals(5, e.replaceEnd)
        assertEquals("**hello**", e.replacement)
        assertEquals(2, e.selStart)
        assertEquals(7, e.selEnd)
        assertEquals("**hello** world", "hello world".substring(0, 0) + e.replacement + "hello world".substring(5))
    }

    @Test fun markersInsideTheSelectionAreRemoved() {
        val e = MdEmphasis.toggle("**hello** world", 0, 9, "**")!!
        assertEquals("hello", e.replacement)
        assertEquals(0, e.selStart)
        assertEquals(5, e.selEnd)
    }

    @Test fun markersJustOutsideTheSelectionAreRemovedToo() {
        val e = MdEmphasis.toggle("**hello** world", 2, 7, "**")!!
        assertEquals(0, e.replaceStart)
        assertEquals(9, e.replaceEnd)
        assertEquals("hello", e.replacement)
        assertEquals(0, e.selStart)
        assertEquals(5, e.selEnd)
    }

    @Test fun anEmptyCaretGetsAnEmptyPairWithTheCaretBetween() {
        val e = MdEmphasis.toggle("ab", 1, 1, "**")!!
        assertEquals(1, e.replaceStart)
        assertEquals(1, e.replaceEnd)
        assertEquals("****", e.replacement)
        assertEquals(3, e.selStart)
        assertEquals(3, e.selEnd)
    }

    @Test fun aHalfWrappedSelectionIsWrappedAndItalicUsesItsOwnMarker() {
        val half = MdEmphasis.toggle("**hello", 2, 7, "**")!!
        assertEquals("**hello**", half.replacement)
        assertEquals(7, half.replaceEnd)
        // The italic marker is distinct, so it never mistakes bold's ** for its own pair.
        val italic = MdEmphasis.toggle("hello", 0, 5, "_")!!
        assertEquals("_hello_", italic.replacement)
        assertNull(MdEmphasis.toggle("x", 0, 1, ""))
    }

    @Test fun strikethroughWrapsAndUnwrapsWithTildes() {
        val wrapped = MdEmphasis.toggle("old", 0, 3, "~~")!!
        assertEquals("~~old~~", wrapped.replacement)
        assertEquals(2, wrapped.selStart)
        assertEquals(5, wrapped.selEnd)
        val unwrapped = MdEmphasis.toggle("~~old~~", 0, 7, "~~")!!
        assertEquals("old", unwrapped.replacement)
    }

    @Test fun inlineCodeWrapsAndUnwrapsWithBackticks() {
        val wrapped = MdEmphasis.toggle("x = 1", 0, 5, "`")!!
        assertEquals("`x = 1`", wrapped.replacement)
        assertEquals(1, wrapped.selStart)
        assertEquals(6, wrapped.selEnd)
        val unwrapped = MdEmphasis.toggle("`x = 1`", 0, 7, "`")!!
        assertEquals("x = 1", unwrapped.replacement)
    }

    @Test fun thePaletteRowsAndHandlerWiringExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Bold\", \"\") { toggleMarkdownEmphasis(\"**\", \"markdown.bold\", \"bold\") }"))
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Italic\", \"\") { toggleMarkdownEmphasis(\"_\", \"markdown.italic\", \"italic\") }"))
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Inline Code\", \"\") { toggleMarkdownEmphasis(\"`\", \"markdown.inlineCode\", \"inline code\") }"))
        assertTrue(act.contains("\"markdown.bold\" to { toggleMarkdownEmphasis(\"**\", \"markdown.bold\", \"bold\") }"))
        assertTrue(act.contains("\"markdown.italic\" to { toggleMarkdownEmphasis(\"_\", \"markdown.italic\", \"italic\") }"))
        assertTrue(act.contains("\"markdown.inlineCode\" to { toggleMarkdownEmphasis(\"`\", \"markdown.inlineCode\", \"inline code\") }"))
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Strikethrough\", \"\") { toggleMarkdownEmphasis(\"~~\", \"markdown.strikethrough\", \"strikethrough\") }"))
        assertTrue(act.contains("\"markdown.strikethrough\" to { toggleMarkdownEmphasis(\"~~\", \"markdown.strikethrough\", \"strikethrough\") }"))
        val helper = Regex("private fun toggleMarkdownEmphasis\\(marker: String, id: String, label: String\\) \\{([\\s\\S]{0,1300}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdEmphasis.toggle(ed.text.toString(), c.left, c.right, marker)"))
        assertTrue(helper.contains("t.replace(e.replaceStart, e.replaceEnd, e.replacement)"))
        assertTrue(helper.contains("ed.setSelectionRegion(p.line, p.column, q.line, q.column)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("say(id, \"Toggled \$label\")"))
    }
}
