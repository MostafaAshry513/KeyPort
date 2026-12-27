package app.keyport.ide

import org.junit.Test
import org.junit.Assert.*

class MdTaskToggleTest {
    private val doc = listOf(
        "# Title",
        "- [ ] first",
        "```",
        "- [ ] fenced, not a task item",
        "```",
        "1. [x] ordered done",
        "text with a [ ] bracket that is not a box",
        "  - [ ] nested",
    ).joinToString("\n")

    private fun boxes(blocks: List<MdBlock>, out: MutableList<Pair<Int, Boolean>>) {
        for (b in blocks) when (b) {
            is MdBlock.ListBlock -> for (it in b.items) {
                if (it.checked != null) out.add(it.line to it.checked!!)
                boxes(it.blocks, out)
            }
            is MdBlock.BlockQuote -> boxes(b.blocks, out)
            else -> {}
        }
    }

    /** the parser's line for a task item must be the document line that item is written on, not the nth bracket */
    @Test fun renderedItemCarriesItsOwnLine() {
        val out = ArrayList<Pair<Int, Boolean>>()
        boxes(Markdown.parse(doc), out)
        assertEquals(listOf(1 to false, 5 to true, 7 to false), out)
    }

    @Test fun flipsOnlyTheBox() {
        val after = MdTaskToggle.toggle(doc, 1, false)!!
        assertEquals(doc.lines().size, after.lines().size)
        doc.lines().forEachIndexed { i, l ->
            if (i == 1) assertEquals("- [x] first", after.lines()[i]) else assertEquals(l, after.lines()[i])
        }
        assertEquals(1, doc.indices.count { doc[it] != after[it] })
    }

    @Test fun orderedAndNestedItemsAreFound() {
        assertEquals("1. [ ] ordered done", MdTaskToggle.toggle(doc, 5, true)!!.lines()[5])
        assertEquals("  - [x] nested", MdTaskToggle.toggle(doc, 7, false)!!.lines()[7])
    }

    @Test fun refusesALineInsideAFence() {
        assertNull(MdTaskToggle.toggle(doc, 3, false))
    }

    @Test fun refusesALineThatIsNotABox() {
        assertNull(MdTaskToggle.toggle(doc, 6, false))
        assertNull(MdTaskToggle.toggle(doc, 0, false))
    }

    @Test fun refusesWhenTheLineIsNotInTheStateThePaneDrew() {
        assertNull(MdTaskToggle.toggle(doc, 1, true))    // drawn unchecked, line says unchecked
        assertNull(MdTaskToggle.toggle(doc, 5, false))
    }

    @Test fun refusesALineTheDocumentDoesNotHave() {
        assertNull(MdTaskToggle.toggle(doc, 99, false))
        assertNull(MdTaskToggle.toggle(doc, -1, false))
    }

    @Test fun keepsLineEndingsOfEveryOtherLine() {
        val crlf = doc.replace("\n", "\r\n")
        val after = MdTaskToggle.toggle(crlf, 1, false)!!
        assertEquals(crlf.lines().size, after.lines().size)
        assertEquals("- [x] first", after.lines()[1])          // lines() splits CRLF; the \r is checked below
        assertEquals(doc.lines()[2], after.lines()[2])
        assertEquals("\r\n", after.substring(after.indexOf("first") + 5, after.indexOf("first") + 7))
        assertEquals(1, crlf.indices.count { crlf[it] != after[it] })
    }

    @Test fun uncheckingAXKeepsTheOtherCharactersOfTheLine() {
        val c = "- [X] done  "
        assertEquals("- [ ] done  ", MdTaskToggle.toggle(c, 0, true))
    }

    @Test fun toggleAtReadsTheCurrentStateOffTheLineAndFlipsIt() {
        // The editor command has no preview tap to report the state; the line itself says unchecked here.
        val checked = MdTaskToggle.toggleAt(doc, 1)!!
        assertEquals(doc.lines().size, checked.lines().size)
        assertEquals("- [x] first", checked.lines()[1])
        assertEquals(1, doc.indices.count { doc[it] != checked[it] })
        // ... and checked here, so it goes back to unchecked without the caller saying so.
        assertEquals("1. [ ] ordered done", MdTaskToggle.toggleAt(doc, 5)!!.lines()[5])
        assertEquals("an uppercase X is checked too", "- [ ] done", MdTaskToggle.toggleAt("- [X] done", 0)!!)
    }

    @Test fun toggleAtKeepsEveryRefusalOfThePreviewToggle() {
        assertNull(MdTaskToggle.toggleAt(doc, 3))       // fenced code
        assertNull(MdTaskToggle.toggleAt(doc, 6))       // a bracket that is not a box
        assertNull(MdTaskToggle.toggleAt(doc, 99))      // past the document
        assertNull(MdTaskToggle.toggleAt(doc, -1))
    }

    @Test fun theEditorCommandAndBindableIdReachToggleAt() {
        val src = java.io.File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("Cmd(\"Markdown: Toggle Task Checkbox at Caret\", \"\") { toggleTaskAtCaret() }"))
        assertTrue(src.contains("\"markdown.toggleTask\" to { toggleTaskAtCaret() }"))
        val handler = Regex("private fun toggleTaskAtCaret\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("reads the caret's line", handler.contains("MdTaskToggle.toggleAt(before, ed.cursor.leftLine)"))
        assertTrue("refuses out loud", handler.contains("say(\"markdown.toggleTask\", \"This line is not a Markdown task checkbox\")"))
        assertTrue("writes only the flipped character", handler.contains("ed.text.replace(p.line, p.column, p.line, p.column + 1, after.substring(k, k + 1))"))
        assertTrue("the buffer is marked dirty", handler.contains("doc.dirty = true"))
    }
}
