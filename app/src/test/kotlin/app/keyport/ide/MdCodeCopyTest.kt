package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * THE COPY BUTTON'S ONE HARD PART: a block is several items, and a copy that took one of them would hand back a fragment.
 *
 * Every case here is a block that is not a single item, because that is the state the code exists to handle - a test
 * written against one slice would pass on a copy that never reassembled anything.
 */
class MdCodeCopyTest {

    private fun c(code: String, opens: Boolean = false, closes: Boolean = false, lang: String? = null) =
        MdItem.Code(code, opens, closes, language = lang)

    // A block of three slices, as a long block arrives from the parser: the fence opens on the first, the last closes it.
    private val long = listOf(
        MdItem.Para(emptyList()),
        c("fun main() {\n", opens = true, lang = "kotlin"),
        c("    println(1)\n"),
        c("}\n", closes = true),
        MdItem.Para(emptyList()),
        c("val x = 2", opens = true, closes = true, lang = "kotlin"),
    )

    private fun codes(items: List<MdItem>) = items.filterIsInstance<MdItem.Code>()

    @Test fun aCopyFromTheMiddleSliceTakesTheWholeBlock() {
        val items = codes(long)
        assertEquals("fun main() {\n    println(1)\n}\n", MdCodeCopy.textOf(items, 1))
        assertEquals("the first slice gives the same text", MdCodeCopy.textOf(items, 0), MdCodeCopy.textOf(items, 1))
        assertEquals("and so does the last", MdCodeCopy.textOf(items, 2), MdCodeCopy.textOf(items, 0))
    }

    @Test fun theSlicesAreJoinedWithNothingSoNoBlankLineAppears() {
        // Joining with "\n" would insert a blank line at every boundary of a long block: the slices already carry their
        // own newlines, because they were cut out of the source, not out of a rendered list.
        val items = codes(listOf(c("a\n", opens = true), c("b\n"), c("c", closes = true)))
        assertEquals("a\nb\nc", MdCodeCopy.textOf(items, 1))
    }

    @Test fun theNextBlockIsNotCopiedWithIt() {
        val items = codes(long)
        assertEquals("val x = 2", MdCodeCopy.textOf(items, 3))
    }

    @Test fun aBlockThatNeverClosesIsTakenToTheEndRatherThanDropped() {
        // A document that ends inside a fence: the parser has no closing slice to point at, and the code that is there is
        // the code the reader saw.
        val items = codes(listOf(c("x = 1\n", opens = true), c("y = 2")))
        assertEquals("x = 1\ny = 2", MdCodeCopy.textOf(items, 0))
    }

    @Test fun theFenceAndTheLanguageAreNotPartOfTheText() {
        val items = codes(listOf(c("val a = 1", opens = true, closes = true, lang = "kotlin")))
        assertEquals("val a = 1", MdCodeCopy.textOf(items, 0))
        assertEquals("copy kotlin", MdCodeCopy.labelOf(items, 0))
    }

    @Test fun aBlockWithNoLanguageSaysNothingRatherThanText() {
        val items = codes(listOf(c("plain", opens = true, closes = true)))
        assertEquals("copy", MdCodeCopy.labelOf(items, 0))
        val blank = codes(listOf(c("plain", opens = true, closes = true, lang = "   ")))
        assertEquals("copy", MdCodeCopy.labelOf(blank, 0))
    }

    @Test fun twoBlocksWithTheSameCodeDoNotCopyEachOther() {
        // `==` on a data class says these two slices are the same item; the reader pressed on one of them.
        val first = c("val a = 1", opens = true, closes = true, lang = "kotlin")
        val second = c("val a = 1", opens = true, closes = true, lang = "python")
        val items = listOf<MdItem>(first, MdItem.Para(emptyList()), second)
        assertEquals("copy kotlin", MdCodeCopy.labelContaining(items, first))
        assertEquals("copy python", MdCodeCopy.labelContaining(items, second))
        assertEquals("val a = 1", MdCodeCopy.textContaining(items, first))
    }

    @Test fun aSliceThatIsNotInTheListGivesNothing() {
        val items = listOf<MdItem>(c("x", opens = true, closes = true))
        assertEquals(emptyList<MdItem.Code>(), MdCodeCopy.slicesContaining(items, c("y", opens = true, closes = true)))
        assertEquals("", MdCodeCopy.textContaining(items, c("y", opens = true, closes = true)))
    }

    @Test fun eachSliceKnowsWhereItStartsInItsBlock() {
        val items = codes(long)
        assertEquals(0, MdCodeCopy.offsetInBlock(long, items[0]))
        assertEquals("fun main() {\n".length, MdCodeCopy.offsetInBlock(long, items[1]))
        assertEquals("fun main() {\n    println(1)\n".length, MdCodeCopy.offsetInBlock(long, items[2]))
        assertEquals("the next block starts at zero again", 0, MdCodeCopy.offsetInBlock(long, items[3]))
    }

    @Test fun aSliceThatIsNotInTheListHasNoOffset() {
        val items = listOf<MdItem>(c("x", opens = true, closes = true))
        assertEquals(-1, MdCodeCopy.offsetInBlock(items, c("y", opens = true, closes = true)))
    }

    @Test fun anIndexThatIsNotASliceGivesNothingInsteadOfThrowing() {
        val items = codes(long)
        assertEquals(emptyList<MdItem.Code>(), MdCodeCopy.slicesOf(items, 99))
        assertEquals(emptyList<MdItem.Code>(), MdCodeCopy.slicesOf(items, -1))
        assertEquals("", MdCodeCopy.textOf(emptyList(), 0))
    }
}
