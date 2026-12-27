package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The outline the pane can jump to: the headings it draws, in its own order, named by its own index.
 */
class MdOutlineTest {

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
