package app.keyport.ide

import org.eclipse.tm4e.core.grammar.IGrammar
import org.eclipse.tm4e.core.registry.IGrammarSource
import org.eclipse.tm4e.core.registry.Registry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * THE ADAPTER, DRIVEN BY A REAL GRAMMAR: the one the app ships for java.
 *
 * The first version of this test used a fake IGrammar written from the method names, and it did not compile against the
 * jar the app resolves - IToken also declares setStartIndex, IStateStack declares getDepth, and IGrammar declares six
 * members including the binary tokenizeLine2 pair. A fake whose shape was invented only proves the adapter matches the
 * invention.
 *
 * The grammar here is the real one, and the blocks below are the cases a per-line tokenizer gets wrong: the middle line
 * of a block comment and the middle line of a text block are what they are only because the line above them handed the
 * state on.
 *
 * Run from the app/ directory: the grammar is read from the source tree the way the app reads it from assets.
 */
class MdCodeTokenizerTest {

    private fun java(): IGrammar =
        Registry().addGrammar(IGrammarSource.fromFile(File("src/main/assets/textmate/java/syntaxes/java.tmLanguage.json")))

    @Test fun theStateIsThreadedSoTheSecondLineOfABlockCommentIsStillAComment() {
        val code = "/*\n * still a comment\n */\nint x = 1;"
        val got = MdCodeTokenizer.tokenize(java(), code)
        val middle = got.spans.filter { it.start >= 3 && it.end <= 22 }
        assertTrue("nothing was produced for the middle line: ${got.spans}", middle.isNotEmpty())
        assertTrue("the middle line is not coloured as a comment: ${middle.map { it.colorIndex }}",
            middle.any { it.colorIndex == MdCodeSpans.COMMENT })
    }

    /**
     * THE CLOCK IS THE PRODUCT'S, SO THIS CASE BRINGS ITS OWN BUDGET.
     *
     * This used to call tokenize() with the product's 50 ms per-line budget and assert `stoppedEarly == 0`. That
     * assertion is about wall-clock time on the machine the suite happens to run on, and it red CI on an unchanged
     * commit: run 52335576526 failed here and passed on an identical re-run of the identical head. Measured by hand
     * on an idle box, the same three-line block takes about 5 ms and the budget trips at 1 ms (12 spans instead of
     * 20), so there is roughly a tenfold margin - and the tokenizer's own comment records the first line of the first
     * block costing about 148 ms while the grammar compiles its regular expressions. A loaded CI box is inside that
     * window, and this case was measuring the box rather than the code.
     *
     * WHAT THIS CASE NO LONGER COVERS: the product's own 50 ms path. Nothing in this class asserts it now, and that is
     * deliberate rather than an oversight - asserting it needs a grammar that is slow on purpose, and a fake grammar
     * that ignores its budget would only prove the fake. The budget is a product decision about holding a frame; the
     * propagation of `stoppedEarly` is covered by the product code and would need that slow grammar to be tested here.
     *
     * What remains asserted is the property the case is named for: every span inside the block, in order, and none of
     * them lost to a budget this case cannot hit.
     */
    @Test fun everySpanStaysInsideTheBlockAndTheyAreInOrder() {
        val code = "public class A {\n  int x = 1; // one\n}"
        val got = MdCodeTokenizer.tokenize(java(), code, perLine = java.time.Duration.ofSeconds(30))
        assertTrue("no spans at all", got.spans.isNotEmpty())
        for (s in got.spans) {
            assertTrue("a span outside the block: $s", s.start >= 0 && s.end <= code.length && s.end > s.start)
        }
        val starts = got.spans.map { it.start }
        assertEquals("spans are not in order", starts.sorted(), starts)
        assertEquals("a block that fits the budget stopped early", 0, got.stoppedEarly)
    }

    @Test fun everyCharacterOfTheBlockIsCovered() {
        val code = "int x = 1;"
        val got = MdCodeTokenizer.tokenize(java(), code)
        val covered = BooleanArray(code.length)
        for (s in got.spans) for (i in s.start until s.end) covered[i] = true
        assertTrue("characters left with no span: ${covered.withIndex().filter { !it.value }.map { it.index }}",
            covered.all { it })
    }

    @Test fun aKeywordAndACommentGetDifferentSlots() {
        val got = MdCodeTokenizer.tokenize(java(), "int x = 1; // note")
        val slots = got.spans.map { it.colorIndex }.toSet()
        assertTrue("everything came back plain: $slots", slots.size > 1)
        assertTrue("the comment is not a comment: $slots", MdCodeSpans.COMMENT in slots)
    }

    @Test fun anEmptyBlockAsksTheGrammarNothing() {
        val got = MdCodeTokenizer.tokenize(java(), "")
        assertEquals(emptyList<MdCodeSpan>(), got.spans)
        assertEquals(0, got.stoppedEarly)
    }

    @Test fun theInnermostScopeDecidesTheSlot() {
        // punctuation.definition.string.begin is inside string.quoted.double: the quote is punctuation, not a string.
        assertEquals(MdCodeSpans.PUNCTUATION, MdCodeTokenizer.slotOf(listOf("source.kotlin", "string.quoted.double.kotlin", "punctuation.definition.string.begin.kotlin")))
        assertEquals(MdCodeSpans.STRING, MdCodeTokenizer.slotOf(listOf("source.kotlin", "string.quoted.double.kotlin")))
        assertEquals(MdCodeSpans.PLAIN, MdCodeTokenizer.slotOf(listOf("source.kotlin")))
        assertEquals(MdCodeSpans.PLAIN, MdCodeTokenizer.slotOf(emptyList()))
    }
}
