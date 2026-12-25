package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The outline: every heading in the document, in order, with its text and level. */
class MdOutlineTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    private val doc = "# One\n\ntext\n\n## Two\n\ntext\n\n### Three\n\n## Four\n"

    @Test fun everyHeadingInOrder() {
        val items = items(doc)
        val heads = MdOutline.headings(items)
        assertEquals(listOf("One", "Two", "Three", "Four"), heads.map { at -> MdOutline.label(items, at) })
    }

    @Test fun levelsComeWithThem() {
        val items = items(doc)
        val heads = MdOutline.headings(items)
        assertEquals(listOf(1, 2, 3, 2), heads.map { at -> MdOutline.level(items, at) })
    }

    @Test fun aDocumentWithNoHeadingsHasAnEmptyOutline() {
        val items = items("just text\n\nmore\n")
        assertEquals(emptyList<Int>(), MdOutline.headings(items))
    }

    @Test fun theWindowKeepsTheChosenRowOnIt() {
        // a document with more headings than fit must be walkable AND visible: the slice slides with the selection
        assertEquals(0 until 14, MdOutline.window(0, 25, 14))
        assertEquals(6 until 20, MdOutline.window(13, 25, 14))
        assertEquals(11 until 25, MdOutline.window(24, 25, 14))
        // fewer headings than the window: the window is the list, not padding
        assertEquals(0 until 4, MdOutline.window(3, 4, 14))
        assertEquals(0 until 0, MdOutline.window(0, 0, 14))
        // every selection is inside its own window
        for (sel in 0 until 25) assertTrue("sel $sel inside its window", sel in MdOutline.window(sel, 25, 14))
    }

    @Test fun outOfRangeAnswersAreEmpty() {
        val items = items(doc)
        assertEquals("", MdOutline.label(items, -1))
        assertEquals("", MdOutline.label(items, items.size + 5))
        assertEquals(0, MdOutline.level(items, -1))
        assertEquals("", MdOutline.label(items, 1))   // a paragraph is not a heading
    }
}
