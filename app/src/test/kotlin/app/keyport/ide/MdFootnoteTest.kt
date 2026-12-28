package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: INSERT FOOTNOTE - the marker in the sentence and the definition at the end, with the next free number and
 * the blank line CommonMark needs before the definition.
 */
class MdFootnoteTest {
    @Test fun theNextNumberIsTheHighestPlusOne() {
        assertEquals(1, MdFootnote.nextNumber("no footnotes"))
        assertEquals(2, MdFootnote.nextNumber("text[^1]"))
        assertEquals("a deleted footnote does not free its number", 4, MdFootnote.nextNumber("a[^1] b[^3]"))
        assertEquals(3, MdFootnote.nextNumber("a[^1]\n\n[^2]: note"))
    }

    @Test fun theReferenceIsTheMarker() {
        assertEquals("[^2]", MdFootnote.reference(2))
    }

    @Test fun theDefinitionIsAppendedWithTheBlankLineCommonMarkNeeds() {
        assertEquals("\n\n[^1]: note", MdFootnote.definition("text", 1, "note"))
        assertEquals("one blank line is enough when the note ends with one", "\n[^1]: note", MdFootnote.definition("text\n", 1, "note"))
        assertEquals("[^1]: note", MdFootnote.definition("text\n\n", 1, "note"))
        assertEquals("an empty document gets no blank lines", "[^1]: note", MdFootnote.definition("", 1, "note"))
    }

    @Test fun theTextIsFoldedToOneLineAndTrimmed() {
        assertEquals("\n\n[^1]: a b", MdFootnote.definition("text", 1, "  a\nb  "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Insert Footnote...\", \"\") { insertMarkdownFootnote() }"))
        assertTrue(act.contains("\"markdown.footnote\" to { insertMarkdownFootnote() }"))
        val helper = Regex("private fun insertMarkdownFootnote\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val n = MdFootnote.nextNumber(content)"))
        assertTrue(helper.contains("MdFootnote.reference(n)"))
        assertTrue(helper.contains("MdFootnote.definition(content, n, note)"))
        assertTrue(helper.contains("t.insert(t.length, 0, def)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"A footnote needs some text\""))
    }
}
