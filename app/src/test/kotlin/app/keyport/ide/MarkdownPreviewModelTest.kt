package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * F16 "preview renders": the pane is a canvas view with no accessibility text, so a picture of it is the only
 * thing a device row could capture. What the pane draws is this model, so the model is what is asserted here.
 */
class MarkdownPreviewModelTest {
    private fun items(md: String): List<MdItem> = MdFlatten.display(Markdown.parse(md))

    private fun flat(i: MdItem): String = when (i) {
        is MdItem.Heading -> i.pieces.joinToString("") { it.text }
        is MdItem.Para -> i.pieces.joinToString("") { it.text }
        is MdItem.Code -> i.code
        is MdItem.Bullet -> i.marker + i.pieces.joinToString("") { it.text }
        is MdItem.TableRow -> i.cells.joinToString("|") { c -> c.joinToString("") { it.text } }
        is MdItem.Rule -> ""
        is MdItem.Pending -> i.lines.joinToString("\n")
    }

    @Test fun aHeadingIsDrawnAsAHeadingWithItsOwnText() {
        val h = items("# Section Alpha\n\nBody text here.\n").first()
        assertTrue("a heading must stay a heading, not become a paragraph", h is MdItem.Heading)
        assertEquals(1, (h as MdItem.Heading).level)
        assertEquals("Section Alpha", flat(h))
    }

    @Test fun theRawSourceLineNeverReachesThePane() {
        // Near miss: a preview that echoed the source would pass "the heading is there" and fail this.
        assertFalse(items("# Section Alpha\n").any { flat(it).contains("# Section Alpha") })
    }

    @Test fun aHeadingBelowTheFirstLineIsStillAHeading() {
        val d = items("Intro paragraph.\n\n# Deeper Heading\n")
        assertTrue(d[1] is MdItem.Heading)
        assertEquals("Deeper Heading", flat(d[1]))
    }

    @Test fun aSecondLevelHeadingKeepsItsLevel() {
        assertEquals(2, (items("# One\n\n## Two\n").last() as MdItem.Heading).level)
    }

    @Test fun aHashLineInsideAFencedBlockStaysCode() {
        val md = "```\n# Not a heading\n```\n"
        assertTrue(items(md).any { it is MdItem.Code && flat(it).contains("# Not a heading") })
        assertEquals(0, items(md).count { it is MdItem.Heading })
    }

    @Test fun inlineBoldResolvesToItsPlainTextAndKeepsTheStyle() {
        val h = items("## **Bold** one\n").first() as MdItem.Heading
        assertEquals("Bold one", h.pieces.joinToString("") { it.text })
        assertTrue(h.pieces.first { it.text == "Bold" }.bold)
    }
}
