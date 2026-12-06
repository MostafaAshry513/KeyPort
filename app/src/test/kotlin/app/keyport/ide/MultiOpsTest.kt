package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/**
 * R07 multi-caret: the pure edit logic, asserted as exact text rather than as "something changed".
 *
 * Every multi-caret row here has a one-caret twin that asserts a different result on the same text, so
 * a change that quietly keeps only the primary caret fails the multi row while still passing the twin.
 * The editor's own wiring (KpEditor.applyReps, addCaretLine) is not covered here; tools/qa/multicaret_rows.sh
 * covers that on a device.
 */
class MultiOpsTest {

    private val doc = "AAA\nBBB\nCCC\nDDD"          // four 3-char lines, newline separated
    private fun at(vararg offs: Int) = offs.map { Sel(it, it) }

    @Test fun typingWithOneCaretTouchesOneLine() {
        val (text, carets) = MultiOps.apply(doc, MultiOps.typed(at(0), "x"))
        assertEquals("xAAA\nBBB\nCCC\nDDD", text)
        assertEquals(listOf(1), carets)
    }

    @Test fun typingWithFourCaretsTouchesEveryLine() {
        val (text, carets) = MultiOps.apply(doc, MultiOps.typed(at(0, 4, 8, 12), "x"))
        assertEquals("xAAA\nxBBB\nxCCC\nxDDD", text)
        assertEquals(listOf(1, 6, 11, 16), carets)
    }

    @Test fun backspaceAtColumnTwoWithFourCaretsClearsEveryDigit() {
        val t = "A1Z\nB2Z\nC3Z\nD4Z"
        val (text, _) = MultiOps.apply(t, MultiOps.backspace(t, at(2, 6, 10, 14)))
        assertEquals("AZ\nBZ\nCZ\nDZ", text)
    }

    @Test fun backspaceAtColumnTwoWithOneCaretClearsOnlyTheFirst() {
        val t = "A1Z\nB2Z\nC3Z\nD4Z"
        val (text, _) = MultiOps.apply(t, MultiOps.backspace(t, at(2)))
        assertEquals("AZ\nB2Z\nC3Z\nD4Z", text)
    }

    @Test fun deleteForwardWithFourCaretsClearsTheFirstCharOfEveryLine() {
        val (text, _) = MultiOps.apply(doc, MultiOps.deleteForward(doc, at(0, 4, 8, 12)))
        assertEquals("AA\nBB\nCC\nDD", text)
    }

    @Test fun backspaceAtColumnZeroJoinsEveryLineExceptTheFirst() {
        // Caret 1 has nothing to its left, so it deletes nothing; the other three delete the newline
        // before them and the four lines become one. The old R07 row asserted that "one" and "four" were
        // still on screen, which is true of both this result and a single-caret no-op - it could not fail.
        val (text, _) = MultiOps.apply(doc, MultiOps.backspace(doc, at(0, 4, 8, 12)))
        assertEquals("AAABBBCCCDDD", text)
    }

    @Test fun backspaceAtColumnZeroWithOneCaretIsANoOp() {
        val (text, _) = MultiOps.apply(doc, MultiOps.backspace(doc, at(0)))
        assertEquals(doc, text)
    }

    @Test fun newlineCarriesTheIndentOfTheCaretLine() {
        val t = "  foo"
        val (text, _) = MultiOps.apply(t, MultiOps.newline(t, at(5)))
        assertEquals("  foo\n  ", text)
    }

    @Test fun pasteGivesEachCaretItsOwnLineWhenCountsMatch() {
        val (text, _) = MultiOps.apply(doc, MultiOps.paste(at(0, 4, 8, 12), "a\nb\nc\nd"))
        assertEquals("aAAA\nbBBB\ncCCC\ndDDD", text)
    }

    @Test fun pasteOfOneLineGoesToEveryCaret() {
        val (text, _) = MultiOps.apply(doc, MultiOps.paste(at(0, 4), "x"))
        assertEquals("xAAA\nxBBB\nCCC\nDDD", text)
    }

    @Test fun addLineDownStepsToTheNextLineAtTheSameColumn() {
        assertEquals(Sel(5, 5), MultiOps.addLine(doc, at(1), true))
        assertEquals(Sel(9, 9), MultiOps.addLine(doc, at(5), true))
    }

    @Test fun addLineClampsToAShorterLine() {
        val t = "AAAA\nBB\nCCCC"
        assertEquals(Sel(7, 7), MultiOps.addLine(t, at(3), true))
    }

    @Test fun addLineStopsAtTheLastLine() {
        assertNull(MultiOps.addLine(doc, at(13), true))
    }

    @Test fun addLineStopsWhenTheTargetIsAlreadyCovered() {
        // A selection from line 3 to the end already holds the next line's start, so no new caret.
        assertNull(MultiOps.addLine(doc, listOf(Sel(8, 16)), true))
    }

    @Test fun nextOccurrenceSkipsTheOneAlreadySelected() {
        val t = "foo bar foo baz foo"
        assertEquals(Sel(8, 11), MultiOps.nextOccurrence(t, listOf(Sel(0, 3)), "foo"))
        assertEquals(Sel(16, 19), MultiOps.nextOccurrence(t, listOf(Sel(0, 3), Sel(8, 11)), "foo"))
    }

    @Test fun nextOccurrenceWrapsToTheStart() {
        val t = "foo bar foo"
        assertEquals(Sel(0, 3), MultiOps.nextOccurrence(t, listOf(Sel(8, 11)), "foo"))
    }

    @Test fun normalizeMergesOverlappingSelections() {
        assertEquals(listOf(Sel(0, 5)), MultiOps.normalize(listOf(Sel(0, 3), Sel(2, 5))))
    }

    @Test fun prevCpStepsOverASurrogatePair() {
        val t = "a\uD83D\uDE00b"
        assertEquals(1, MultiOps.prevCp(t, 3))
        assertEquals(3, MultiOps.nextCp(t, 1))
    }
}
