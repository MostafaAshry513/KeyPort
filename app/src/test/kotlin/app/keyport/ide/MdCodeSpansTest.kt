package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE PART OF CODE HIGHLIGHTING A MACHINE WITHOUT A SCREEN CAN HOLD: what an analyzer says turned into what a text
 * widget can draw, and which palette slot a scope belongs to.
 *
 * Every case sits on a state the code changes. A normaliser asserted only against a list that is already sorted, in
 * range and disjoint proves nothing, so each case below hands it one of the four things an analyzer can actually
 * produce - a run past the end, an overlap, an empty run, an unsorted list - and asserts the result is drawable.
 */
class MdCodeSpansTest {

    @Test fun aRunPastTheEndIsClampedToTheText() {
        // A re-analysis that raced an edit reports the block it saw, which can be longer than the text now.
        val out = MdCodeSpans.normalise(listOf(MdCodeSpan(4, 99, MdCodeSpans.KEYWORD)), 10)
        assertEquals(listOf(MdCodeSpan(4, 10, MdCodeSpans.KEYWORD)), out)
    }

    @Test fun aRunStartingBeforeZeroStartsAtZero() {
        val out = MdCodeSpans.normalise(listOf(MdCodeSpan(-3, 5, MdCodeSpans.STRING)), 10)
        assertEquals(listOf(MdCodeSpan(0, 5, MdCodeSpans.STRING)), out)
    }

    @Test fun anEmptyOrInvertedRunIsDroppedRatherThanDrawn() {
        val out = MdCodeSpans.normalise(
            listOf(MdCodeSpan(3, 3, MdCodeSpans.STRING), MdCodeSpan(6, 4, MdCodeSpans.NUMBER), MdCodeSpan(0, 2, MdCodeSpans.COMMENT)),
            10,
        )
        assertEquals(listOf(MdCodeSpan(0, 2, MdCodeSpans.COMMENT)), out)
    }

    @Test fun anUnsortedListComesBackInOrder() {
        val out = MdCodeSpans.normalise(
            listOf(MdCodeSpan(6, 9, MdCodeSpans.STRING), MdCodeSpan(0, 2, MdCodeSpans.KEYWORD), MdCodeSpan(3, 5, MdCodeSpans.NUMBER)),
            10,
        )
        assertEquals(listOf(0 to 2, 3 to 5, 6 to 9), out.map { it.start to it.end })
    }

    @Test fun anOverlapIsCutWhereTheRunsMeetAndTheFirstOneWins() {
        // A text widget takes non-overlapping ranges: an overlapping list is either an exception or silently one colour.
        val out = MdCodeSpans.normalise(
            listOf(MdCodeSpan(0, 6, MdCodeSpans.KEYWORD), MdCodeSpan(4, 9, MdCodeSpans.STRING)),
            10,
        )
        assertEquals(listOf(MdCodeSpan(0, 6, MdCodeSpans.KEYWORD), MdCodeSpan(6, 9, MdCodeSpans.STRING)), out)
    }

    @Test fun aRunInsideAnotherIsDroppedEntirely() {
        val out = MdCodeSpans.normalise(
            listOf(MdCodeSpan(0, 10, MdCodeSpans.STRING), MdCodeSpan(3, 5, MdCodeSpans.KEYWORD)),
            10,
        )
        assertEquals(listOf(MdCodeSpan(0, 10, MdCodeSpans.STRING)), out)
    }

    @Test fun theStyledRunsAndTheGapsTogetherAreTheWholeBlock() {
        val spans = listOf(MdCodeSpan(0, 3, MdCodeSpans.KEYWORD), MdCodeSpan(8, 12, MdCodeSpans.STRING), MdCodeSpan(20, 40, MdCodeSpans.COMMENT))
        val normal = MdCodeSpans.normalise(spans, 30)
        val gaps = MdCodeSpans.gaps(spans, 30)
        val all = (normal + gaps).sortedBy { it.start }
        assertEquals("the union covers the block with no hole and no overlap", 0, all.first().start)
        assertEquals(30, all.last().end)
        for (i in 1 until all.size) assertEquals("no gap between runs at ${all[i].start}", all[i - 1].end, all[i].start)
        assertTrue("the gaps are plain", gaps.all { it.colorIndex == MdCodeSpans.PLAIN })
    }

    @Test fun aBlockWithNoStyledRunIsOneGap() {
        assertEquals(listOf(MdCodeSpan(0, 7, MdCodeSpans.PLAIN)), MdCodeSpans.gaps(emptyList(), 7))
        assertEquals(emptyList<MdCodeSpan>(), MdCodeSpans.normalise(emptyList(), 0))
        assertEquals(emptyList<MdCodeSpan>(), MdCodeSpans.gaps(emptyList(), 0))
    }

    @Test fun aSliceIsDrawnWithTheRunsThatFallInsideIt() {
        // A block tokenized whole, then cut into slices: the run that starts in the first slice and ends in the second
        // has to be cut at both edges, and the result indexes the slice, not the block.
        val block = listOf(
            MdCodeSpan(0, 4, MdCodeSpans.KEYWORD),
            MdCodeSpan(6, 14, MdCodeSpans.STRING),
            MdCodeSpan(20, 24, MdCodeSpans.COMMENT),
        )
        assertEquals(listOf(MdCodeSpan(0, 4, MdCodeSpans.KEYWORD), MdCodeSpan(6, 14, MdCodeSpans.STRING)), MdCodeSpans.clip(block, 0, 16))
        assertEquals("a run that starts before the slice is cut at its start", listOf(MdCodeSpan(0, 4, MdCodeSpans.STRING)), MdCodeSpans.clip(block, 10, 20))
        assertEquals("a slice with no run in it is empty, not a crash", emptyList<MdCodeSpan>(), MdCodeSpans.clip(block, 15, 19))
        assertEquals(emptyList<MdCodeSpan>(), MdCodeSpans.clip(block, 5, 5))
    }

    @Test fun theRunsAreConsecutiveAndCoverEveryCharacterOnce() {
        val spans = listOf(MdCodeSpan(2, 5, MdCodeSpans.KEYWORD), MdCodeSpan(9, 11, MdCodeSpans.STRING))
        val runs = MdCodeSpans.runs(spans, 15)
        assertEquals(listOf(0 to 2, 2 to 5, 5 to 9, 9 to 11, 11 to 15), runs.map { it.start to it.end })
        assertEquals(listOf(MdCodeSpans.PLAIN, MdCodeSpans.KEYWORD, MdCodeSpans.PLAIN, MdCodeSpans.STRING, MdCodeSpans.PLAIN), runs.map { it.colorIndex })
        assertEquals("every character once", 15, runs.sumOf { it.end - it.start })
    }

    @Test fun aScopeIsDrawnInTheSlotOfItsFamily() {
        assertEquals(MdCodeSpans.COMMENT, MdCodeSpans.indexFor("comment.line.double-slash.kotlin"))
        assertEquals(MdCodeSpans.STRING, MdCodeSpans.indexFor("string.quoted.double.python"))
        assertEquals(MdCodeSpans.KEYWORD, MdCodeSpans.indexFor("keyword.control.flow"))
        assertEquals(MdCodeSpans.KEYWORD, MdCodeSpans.indexFor("storage.type.java"))
        assertEquals(MdCodeSpans.NUMBER, MdCodeSpans.indexFor("constant.numeric.hex"))
        assertEquals(MdCodeSpans.FUNCTION, MdCodeSpans.indexFor("entity.name.function.php"))
        assertEquals(MdCodeSpans.TYPE, MdCodeSpans.indexFor("entity.name.type.class"))
        assertEquals(MdCodeSpans.TYPE, MdCodeSpans.indexFor("support.class.builtin"))
        assertEquals(MdCodeSpans.VARIABLE, MdCodeSpans.indexFor("variable.parameter"))
        assertEquals(MdCodeSpans.PUNCTUATION, MdCodeSpans.indexFor("punctuation.separator.comma"))
        assertEquals(MdCodeSpans.PUNCTUATION, MdCodeSpans.indexFor("operator.arithmetic"))
    }

    @Test fun aScopeNobodyTaughtItIsPlainAndNotTheNearestGuess() {
        // A wrong colour on a token is worse than the block's own colour: the reader reads a keyword that is not one.
        assertEquals(MdCodeSpans.PLAIN, MdCodeSpans.indexFor("meta.tagged.something"))
        assertEquals(MdCodeSpans.PLAIN, MdCodeSpans.indexFor("invalid.illegal"))
        assertEquals(MdCodeSpans.PLAIN, MdCodeSpans.indexFor(""))
        assertEquals(MdCodeSpans.PLAIN, MdCodeSpans.indexFor(null))
    }

    @Test fun theCaseAndSpacingOfAScopeDoesNotChangeItsSlot() {
        assertEquals(MdCodeSpans.COMMENT, MdCodeSpans.indexFor("  Comment.Line.Kotlin  "))
        assertEquals(MdCodeSpans.STRING, MdCodeSpans.indexFor("STRING.QUOTED"))
    }

    @Test fun everySlotIsInsideThePalette() {
        val scopes = listOf("comment", "string", "keyword", "constant.numeric", "entity.name.function", "entity.name.type", "variable", "punctuation", "meta")
        for (s in scopes) {
            val i = MdCodeSpans.indexFor(s)
            assertTrue("$s -> $i is inside 0..${MdCodeSpans.PALETTE_SIZE - 1}", i >= 0 && i < MdCodeSpans.PALETTE_SIZE)
        }
    }

    @Test fun aSpanThatStartsBeforeTheTextIsClampedToItsStart() {
        // THE CLAMP HAD NO CASE, so a mutation that removed it red nothing and the class read as unguarded when it was
        // only unasked. A tokenizer can report a run that begins before the slice it belongs to - the block's first run
        // is clipped from the block's own start - and a negative offset would then be drawn at a position that does not
        // exist. The clamp is what makes that run start at zero.
        val kept = MdCodeSpans.normalise(listOf(MdCodeSpan(-5, 3, 2)), 10)
        assertEquals("a run that starts before the text starts at zero", 0, kept.single().start)
        assertEquals("and it keeps the part that is inside", 3, kept.single().end)
        assertEquals("with its own slot", 2, kept.single().colorIndex)
        // AND THE CASE HAS TO RED WHEN THE CLAMP GOES: with maxOf(0, s.start) removed this assertion sees -5.
        assertEquals("no negative offset survives normalise", true, kept.all { it.start >= 0 })
    }
}
