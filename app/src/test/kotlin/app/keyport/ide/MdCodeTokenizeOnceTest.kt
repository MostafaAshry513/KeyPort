package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A FENCED BLOCK IS TOKENIZED ONCE, WHEN THE MODEL IS BUILT, AND NEVER WHILE THE PANE DRAWS.
 *
 * The pane used to tokenize the whole block inside a composable, once per visible slice. Measured against the java
 * grammar this app ships: 70 ms for a 40-line block and 344 ms for a 400-line one, per slice, on the main thread - a
 * visible freeze on a long file and a repeated one on every scroll. The fix is not a cache: the work moved to the
 * loader, and each slice now carries the runs that fall inside it.
 *
 * What is measurable without a device is exactly the property that was broken: how many times the tokenizer is asked.
 */
class MdCodeTokenizeOnceTest {

    private fun longBlock(lines: Int) = (1..lines).joinToString("\n") { "  int value$it = $it;" }

    private fun countCalls(src: String, spans: (String) -> List<MdCodeSpan> = { listOf(MdCodeSpan(0, 3, MdCodeSpans.KEYWORD)) }):
        Pair<Int, List<MdItem>> {
        var calls = 0
        val items = MdFlatten.display(Markdown.parse(src), null) { _, code -> calls++; spans(code) }
        return calls to items
    }

    @Test fun aBlockTenSlicesLongIsTokenizedOnce() {
        val (calls, items) = countCalls("```java\n${longBlock(MdFlatten.CODE_CHUNK_LINES * 10)}\n```\n")
        val slices = items.filterIsInstance<MdItem.Code>()
        assertEquals("the block really was cut into ten slices", 10, slices.size)
        assertEquals("the tokenizer ran once per block, not once per slice", 1, calls)
    }

    @Test fun twoBlocksInTwoLanguagesAreTokenizedOnceEach() {
        val src = "```java\n${longBlock(MdFlatten.CODE_CHUNK_LINES * 3)}\n```\n\ntext\n\n```kotlin\n${longBlock(MdFlatten.CODE_CHUNK_LINES * 2)}\n```\n"
        val (calls, items) = countCalls(src)
        assertEquals(2, calls)
        assertEquals(5, items.filterIsInstance<MdItem.Code>().size)
    }

    @Test fun everySliceCarriesTheRunsThatFallInsideItInItsOwnCoordinates() {
        // One run covering the whole block: every slice must get a run covering exactly that slice.
        val code = longBlock(MdFlatten.CODE_CHUNK_LINES * 2)
        val items = MdFlatten.display(Markdown.parse("```java\n$code\n```\n"), null) { _, c -> listOf(MdCodeSpan(0, c.length, MdCodeSpans.STRING)) }
        val slices = items.filterIsInstance<MdItem.Code>()
        assertEquals(2, slices.size)
        for (s in slices) {
            val spans = s.spans
            assertEquals("one run per slice", 1, spans.size)
            assertEquals("the run starts at the slice's own first character", 0, spans[0].start)
            assertEquals("and ends at its last", s.code.length, spans[0].end)
            assertEquals(MdCodeSpans.STRING, spans[0].colorIndex)
        }
    }

    @Test fun aRunThatStartsInOneSliceDoesNotColourTheNextOne() {
        val code = longBlock(MdFlatten.CODE_CHUNK_LINES * 2)
        // a run over the last 5 characters of the first slice only
        val firstSliceLength = MdFlatten.CODE_CHUNK_LINES * "  int value1 = 1;".length + (MdFlatten.CODE_CHUNK_LINES - 1)
        val items = MdFlatten.display(Markdown.parse("```java\n$code\n```\n"), null) { _, _ ->
            listOf(MdCodeSpan(firstSliceLength - 5, firstSliceLength, MdCodeSpans.COMMENT))
        }
        val slices = items.filterIsInstance<MdItem.Code>()
        assertEquals("the first slice ends with the run", firstSliceLength - 5 to firstSliceLength,
            slices[0].spans.single().start to slices[0].spans.single().end)
        assertTrue("the second slice must not inherit it: ${slices[1].spans}", slices[1].spans.isEmpty())
    }

    @Test fun noTokenizerMeansEverySliceIsPlain() {
        val items = MdFlatten.display(Markdown.parse("```java\nint x = 1;\n```\n"), null)
        assertTrue(items.filterIsInstance<MdItem.Code>().all { it.spans.isEmpty() })
    }
}
