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
