package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The line a heading is written on, which is what a tap in the pane jumps to.
 *
 * A wrong line here is not a cosmetic bug: the pane closes and the caret lands somewhere the reader did not ask for, so
 * the assertions are against the fixture's own line numbers rather than against "some number".
 */
class HeadingLineTest {

    private val doc = listOf(
        "# Top",                 // 0
        "",                      // 1
        "text",                  // 2
        "Setext",                // 3
        "======",                // 4
        "",                      // 5
        "```",                   // 6
        "# not a heading",       // 7
        "```",                   // 8
        "",                      // 9
        "### Deep",              // 10
    ).joinToString("\n")

    private fun headings(blocks: List<MdBlock>, out: MutableList<Triple<Int, Int, Int>>) {
        for (b in blocks) when (b) {
            is MdBlock.Heading -> out.add(Triple(b.level, b.line, b.spans.size))
            is MdBlock.ListBlock -> b.items.forEach { headings(it.blocks, out) }
            is MdBlock.BlockQuote -> headings(b.blocks, out)
            else -> {}
        }
    }

    @Test fun everyHeadingCarriesItsOwnDocumentLine() {
        val out = ArrayList<Triple<Int, Int, Int>>()
        headings(Markdown.parse(doc), out)
        // the setext heading is line 2, not 3: its text is the whole paragraph above the underline ("text" and
        // "Setext"), so the line a reader jumps to is where that paragraph starts. Asserting 3 would encode a
        // guess about the parser rather than its rule.
        assertEquals(listOf(0, 2, 10), out.map { it.second })
        assertEquals(listOf(1, 1, 3), out.map { it.first })
    }

    @Test fun aHeadingInsideAFenceIsNotAHeading() {
        val out = ArrayList<Triple<Int, Int, Int>>()
        headings(Markdown.parse(doc), out)
        assertEquals(3, out.size)   // the fenced "# not a heading" is code, so it has no line to jump to
    }
}
