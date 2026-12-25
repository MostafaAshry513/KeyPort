package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** The pane's top-edge heading: it names the heading the reader is under, and says nothing when there is nothing to name. */
class MdStickyTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    private val doc = "# One\n\ntext a\n\ntext b\n\n## Two\n\ntext c\n"

    @Test fun aboveTheFirstHeadingThereIsNothingToShow() {
        val it = items(doc)
        assertEquals(-1, MdSticky.headingUnder(it, 0))
        assertEquals("", MdSticky.label(it, -1))
    }

    @Test fun aHeadingAtTheTopIsNotRepeated() {
        val it = items(doc)
        val at = it.indexOfFirst { it is MdItem.Heading }
        assertEquals(0, at)
        assertEquals("a heading that is itself on top is already on screen", -1, MdSticky.headingUnder(it, at))
    }

    @Test fun betweenHeadingsItNamesTheOneAbove() {
        val it = items(doc)
        val second = it.indexOfLast { it is MdItem.Heading }
        assertEquals("Two", MdSticky.label(it, second))
        for (i in second + 1 until it.size) assertEquals("under the second heading at $i", second, MdSticky.headingUnder(it, i))
    }

    @Test fun aDocumentWithNoHeadingsNeverShowsOne() {
        val it = items("just text\n\nmore text\n")
        for (i in 0 until it.size) assertEquals(-1, MdSticky.headingUnder(it, i))
    }

    @Test fun theNearestHeadingWins() {
        val it = items(doc)
        assertEquals("One", MdSticky.label(it, MdSticky.headingUnder(it, 3)))
    }
}
