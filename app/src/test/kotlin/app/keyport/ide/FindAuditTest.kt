package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class FindAuditTest {
    @Test fun backspaceDropsAWholeEmoji() {
        assertEquals("ab", TextOps.dropLastCodePoint("ab\uD83D\uDE00"))
        assertEquals("a", TextOps.dropLastCodePoint("ab"))
        assertEquals("", TextOps.dropLastCodePoint(""))
        assertEquals("\uD83D", TextOps.dropLastCodePoint("\uD83D\uD83D"))   // a lone high surrogate before: only one unit
    }

    @Test fun stringBuilderBackspaceDropsAWholeEmoji() {
        val sb = StringBuilder("ab\uD83D\uDE00")
        TextOps.dropLastCodePoint(sb); assertEquals("ab", sb.toString())
        TextOps.dropLastCodePoint(sb); assertEquals("a", sb.toString())
        TextOps.dropLastCodePoint(sb); assertEquals("", sb.toString())
        TextOps.dropLastCodePoint(sb); assertEquals("", sb.toString())   // empty is a no-op
    }

    @Test fun findFieldBackspaceDropsAWholeEmoji() {
        val f = FindField(); f.text = "x\uD83D\uDE00"; f.fresh = false
        f.backspace(); assertEquals("x", f.text)
    }

    @Test fun runawayRegexIsStoppedByTheBudget() {
        val text = "a".repeat(40) + "b"
        val t0 = System.nanoTime()
        val r = FindIndex.firstAtOrAfter(text, "(a+)+\$", true, false, 0, 200)
        assertNull(r)
        assertTrue("took too long: ${(System.nanoTime() - t0) / 1_000_000} ms", (System.nanoTime() - t0) < 3_000_000_000L)
    }

    @Test fun normalSearchStillWorks() {
        val r = FindIndex.firstAtOrAfter("one two one", "one", false, false, 1)!!
        assertEquals(8, r.start); assertEquals(2, r.count)
    }

    @Test fun aCappedSearchReportsAFloorRatherThanATotal() {
        val text = "ab ".repeat(1000)                                   // 1000 matches for "ab"
        val all = FindIndex.firstAtOrAfter(text, "ab", false, false, 0)!!
        assertEquals(1000, all.count); assertFalse(all.truncated)
        val capped = FindIndex.firstAtOrAfter(text, "ab", false, false, 0, 150, 10)!!
        assertEquals(10, capped.count); assertTrue(capped.truncated); assertEquals(0, capped.start)
    }

    @Test fun exactlyTheCapIsATotalNotAFloor() {
        val text = "ab ".repeat(10)                                    // exactly 10 matches, cap 10
        val r = FindIndex.firstAtOrAfter(text, "ab", false, false, 0, 150, 10)!!
        assertEquals(10, r.count); assertFalse(r.truncated)
    }

    @Test fun aCappedSearchStillLandsOnTheFirstMatchAtOrAfterTheCaret() {
        val text = "ab ".repeat(1000)                                  // match k starts at 3k
        val r = FindIndex.firstAtOrAfter(text, "ab", false, false, 100, 150, 40)!!
        assertEquals(102, r.start); assertEquals(34, r.index); assertEquals(40, r.count); assertTrue(r.truncated)
    }

    @Test fun aCappedSearchOverAMegabyteFinishesInTheUiThreadBudget() {
        val text = "line of text 1 abcdefghijklmnop\n".repeat(32_000)   // ~1 MB, ~1,000,000 matches for "l"
        val t0 = System.nanoTime()
        val r = FindIndex.firstAtOrAfter(text, "l", false, false, 0, 150, 2_000)!!
        val ms = (System.nanoTime() - t0) / 1_000_000
        assertEquals(2_000, r.count); assertTrue(r.truncated)
        assertTrue("took $ms ms", ms < 2_000)
    }
}

class MultiAuditTest {
    private val emoji = "\uD83D\uDE00"

    @Test fun backspaceRemovesAWholeEmoji() {
        val text = "a${emoji}b"
        val reps = MultiOps.backspace(text, listOf(Sel(3, 3)))
        assertEquals(1, reps.size); assertEquals(1, reps[0].start); assertEquals(3, reps[0].end)
        assertEquals("ab", MultiOps.apply(text, reps).first)
    }

    @Test fun deleteForwardRemovesAWholeEmoji() {
        val text = "a${emoji}b"
        assertEquals("ab", MultiOps.apply(text, MultiOps.deleteForward(text, listOf(Sel(1, 1)))).first)
    }

    @Test fun aSwallowedDrawingFailureIsSaidOncePerSite() {
        // Drawing runs on every repaint, so a permanent failure must not write a line per frame. The rule is the gate the
        // logger reads: first time true, every later time false, and a different site is its own first time.
        assertTrue(KpEditor.firstDrawFailure("extra caret"))
        assertFalse(KpEditor.firstDrawFailure("extra caret"))
        assertFalse(KpEditor.firstDrawFailure("extra caret"))
        assertTrue(KpEditor.firstDrawFailure("extra selection"))
        assertFalse(KpEditor.firstDrawFailure("extra selection"))
    }

    @Test fun theArrowStepIsTheCallersWhenItGivesOne() {
        val text = "abcd"
        // The editor passes a step that moves VISUALLY on a line carrying right-to-left text. MultiOps stays pure: it
        // must use the hook for both arrows and leave every other movement alone.
        val two = { off: Int -> (off + 2).coerceAtMost(text.length) }
        assertEquals(2, MultiOps.move(text, listOf(Sel(0, 0)), 'R', false, step = two)[0].head)
        assertEquals(3, MultiOps.move(text, listOf(Sel(1, 1)), 'L', false, step = two)[0].head)
        assertEquals(0, MultiOps.move(text, listOf(Sel(2, 2)), 'H', false, step = two)[0].head)   // home ignores the step
        // and with no step the movement is the logical one it always was
        assertEquals(1, MultiOps.move(text, listOf(Sel(0, 0)), 'R', false)[0].head)
        assertEquals(0, MultiOps.move(text, listOf(Sel(1, 1)), 'L', false)[0].head)
    }

    @Test fun arrowsStepOverAnEmoji() {
        val text = "a${emoji}b"
        assertEquals(1, MultiOps.move(text, listOf(Sel(3, 3)), 'L', false)[0].head)
        assertEquals(3, MultiOps.move(text, listOf(Sel(1, 1)), 'R', false)[0].head)
    }

    @Test fun strayBacktickDoesNotHideBracketsBelowTheNextBlankLine() {
        val text = "x = `oops\n\nfoo(bar)\n\n`later`\n"
        val mask = BracketTools.codeMask(text)
        val open = text.indexOf("foo(") + 3
        assertTrue(mask[open])
    }

    @Test fun realTemplateLiteralIsStillMasked() {
        val text = "a = `x(y)\nz`\n"
        val mask = BracketTools.codeMask(text)
        assertFalse(mask[text.indexOf("(")])
    }
}
