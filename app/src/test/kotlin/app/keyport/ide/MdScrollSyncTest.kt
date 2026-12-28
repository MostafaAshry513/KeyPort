package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * THE TWO TRANSLATIONS, MEASURED ON A DOCUMENT THAT IS NOT UNIFORM.
 *
 * Every case uses items whose lines are uneven and some of which have none (-1), because that is what the parser
 * produces: a heading, a paragraph, a code block of eight lines, a rule with no line, and a footnote body printed at the
 * end. A fixture with 0, 1, 2, 3 would pass on an implementation that just counted.
 */
class MdScrollSyncTest {

    private fun item(line: Int) = MdItem.Para(emptyList(), line = line)

    // 0 heading, 2 paragraph, 4 a fence, 4..12 its slices, 14 a rule with no line, 15 paragraph, -1 a footnote body.
    private val doc = listOf(
        item(0), item(2), item(4), item(5), item(6), MdItem.Rule(line = -1), item(15), item(-1),
    )

    @Test fun aCaretInsideAnItemLandsOnThatItem() {
        assertEquals(0, MdScrollSync.itemForLine(doc, 0))
        assertEquals(0, MdScrollSync.itemForLine(doc, 1))
        assertEquals(1, MdScrollSync.itemForLine(doc, 2))
        assertEquals(1, MdScrollSync.itemForLine(doc, 3))
        assertEquals(2, MdScrollSync.itemForLine(doc, 4))
        assertEquals(4, MdScrollSync.itemForLine(doc, 6))
    }

    @Test fun aCaretPastTheLastItemWithALineStaysOnIt() {
        // The rule has no line and the footnote body is -1: neither is a place the caret can be sent to.
        assertEquals(4, MdScrollSync.itemForLine(doc, 7))
        assertEquals(6, MdScrollSync.itemForLine(doc, 15))
        assertEquals(6, MdScrollSync.itemForLine(doc, 999))
    }

    @Test fun aCaretAboveTheFirstItemGoesToTheTopNotNowhere() {
        // A document whose first block starts at line 2 (two blank lines): line 0 and 1 are still the top of the page.
        val shifted = listOf(item(2), item(5))
        assertEquals(0, MdScrollSync.itemForLine(shifted, 0))
        assertEquals(0, MdScrollSync.itemForLine(shifted, 2))
        assertEquals(1, MdScrollSync.itemForLine(shifted, 5))
    }

    @Test fun anItemWithNoLineIsNeverTheAnswerForACaret() {
        // The rule sits between 6 and 15; a caret on 10 belongs to the code block above it, not to the rule.
        assertEquals(4, MdScrollSync.itemForLine(doc, 10))
        assertEquals(-1, MdScrollSync.itemForLine(listOf(MdItem.Rule(line = -1)), 3))
    }

    @Test fun anEmptyOrNegativeQuestionHasNoAnswer() {
        assertEquals(-1, MdScrollSync.itemForLine(emptyList(), 0))
        assertEquals(-1, MdScrollSync.itemForLine(doc, -1))
        assertEquals(-1, MdScrollSync.itemForLine(listOf(MdItem.Para(emptyList())), 5))
    }

    @Test fun scrollingToAnItemWithNoLineAsksTheNextOneThatHasOne() {
        assertEquals(0, MdScrollSync.lineForItem(doc, 0))
        assertEquals(4, MdScrollSync.lineForItem(doc, 2))
        assertEquals("the rule has no line, so the paragraph after it answers", 15, MdScrollSync.lineForItem(doc, 5))
        assertEquals("and past the end, the last item with a line", 15, MdScrollSync.lineForItem(doc, 7))
    }

    @Test fun anItemWithNoLineAndNothingAfterItFallsBackToTheOneBefore() {
        val tail = listOf(item(3), MdItem.Rule(line = -1))
        assertEquals(3, MdScrollSync.lineForItem(tail, 1))
        assertEquals(-1, MdScrollSync.lineForItem(tail, 5))
        assertEquals(-1, MdScrollSync.lineForItem(emptyList(), 0))
    }
}
