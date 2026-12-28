package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * BOTH QUESTIONS MdOutline ANSWERS, from both sides of the merge: the note's headings as indented text to copy, and the
 * headings the pane draws, each with the item index a row jumps to.
 */
class MdOutlineTest {

    @Test fun theOutlineKeepsTheDocumentOrderAndIndentsByLevel() {
        val note = "# One\ntext\n## Two\n### Three\n## Four"
        assertEquals(
            "One\n  Two\n    Three\n  Four",
            MdOutline.outline(MdOutline.headings(note)!!),
        )
    }

    @Test fun theIndentIsRelativeToTheShallowestHeadingPresent() {
        val note = "## Two\n### Three"
        assertEquals("Two\n  Three", MdOutline.outline(MdOutline.headings(note)!!))
    }

    @Test fun closingHashesAndFencedHeadingsAreHandled() {
        val note = "# Title ##\n```\n# code\n```\n# Real"
        val h = MdOutline.headings(note)!!
        assertEquals(2, h.size)
        assertEquals("Title", h[0].text)
        assertEquals("Real", h[1].text)
    }

    @Test fun aNoteWithNoHeadingsIsRefused() {
        assertNull(MdOutline.headings("just prose"))
        assertNull(MdOutline.headings("#\n##   "))
        assertNull(MdOutline.headings(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy the Headings\", \"\") { copyMarkdownHeadings() }"))
        assertTrue(act.contains("\"markdown.copyHeadings\" to { copyMarkdownHeadings() }"))
        val helper = Regex("private fun copyMarkdownHeadings\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.scope != \"text.html.markdown\")"))
        assertTrue(helper.contains("MdOutline.headings(doc.content.toString())"))
        assertTrue(helper.contains("setClipboard(MdOutline.outline(headings))"))
        assertTrue(helper.contains("\"No headings in this note\""))
    }

    private fun entries(src: String) = MdOutline.entries(MdFlatten.display(Markdown.parse(src), null))

    @Test fun theHeadingsComeBackInDocumentOrder() {
        val e = entries("# One\n\ntext\n\n## Two\n\n### Three\n")
        assertEquals(listOf("One", "Two", "Three"), e.map { it.text })
        assertEquals(listOf(1, 2, 3), e.map { it.level })
    }

    @Test fun theIndexIsThePanesItemIndexAndNotTheSourceLine() {
        // A code block is one item and three lines, so the heading after it sits at item 2 and line 4. The pane scrolls by
        // item; handing it the line number would land on whatever item happens to be there.
        val src = "# One\n\n```\na\nb\nc\n```\n\n## Two\n"
        val items = MdFlatten.display(Markdown.parse(src), null)
        val e = MdOutline.entries(items)
        assertEquals(2, e.size)
        assertEquals("One", e[0].text)
        assertEquals(0, e[0].index)
        assertEquals("Two", e[1].text)
        assertEquals(2, e[1].index)
        assertTrue("the index really points at the heading", items[e[1].index] is MdItem.Heading)
    }

    @Test fun everyIndexPointsAtAHeading() {
        val items = MdFlatten.display(Markdown.parse("intro\n\n# A\n\n- b\n- c\n\n## D\n\n> ### E\n"), null)
        val e = MdOutline.entries(items)
        assertEquals(3, e.size)
        for (x in e) assertTrue("item ${x.index} is a heading", items[x.index] is MdItem.Heading)
        assertEquals("a heading inside a quote is still a heading the reader can see", "E", e[2].text)
    }

    @Test fun theTextHasTheMarksFlattenedOut() {
        val e = entries("## **Bold** and `code` and [a link](#x)\n")
        assertEquals("Bold and code and a link", e.single().text)
    }

    @Test fun aDocumentWithNoHeadingsIsAnEmptyOutline() {
        assertTrue(entries("just a paragraph\n\nand another\n").isEmpty())
        assertTrue(entries("").isEmpty())
    }

    @Test fun indentationNeverGoesBackwards() {
        assertEquals(0, MdOutline.indent(1))
        assertEquals(1, MdOutline.indent(2))
        assertEquals(0, MdOutline.indent(0))
    }
}
