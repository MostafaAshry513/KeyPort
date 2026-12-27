package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The multi-caret core: the pure string logic every extra caret goes through.
 *
 * It had no test until now, and the two paths it sits between are not the same code: a single caret deletes through
 * sora's own cursor, which steps over a whole grapheme cluster, and every extra caret deletes through [MultiOps], which
 * stepped by code point. In Arabic that is the difference between removing a letter and removing the haraka above it -
 * "مَرْحَبً" loses its fathatan and keeps the letter it was written over - so the same backspace key does two different
 * things depending on how many carets are active. The Arabic cases below are that defect, and they are why the cluster
 * step exists.
 */
class MultiOpsTest {
    private val arabicWithHarakat = "مَرْحَبً" // meem-fatha reh-sukun hah-fatha beh-fathatan

    @Test fun overlappingSelectionsAreMergedAndOrdered() {
        val merged = MultiOps.normalize(listOf(Sel(5, 8), Sel(0, 3), Sel(2, 6)))
        assertEquals(listOf(Sel(0, 8)), merged)
    }

    @Test fun twoTouchingEmptySelectionsStayTwoCarets() {
        assertEquals(listOf(Sel(1, 1), Sel(2, 2)), MultiOps.normalize(listOf(Sel(2, 2), Sel(1, 1))))
    }

    @Test fun everyReplacementLandsAndTheCaretsFollowTheNewText() {
        val (text, carets) = MultiOps.apply("abc", listOf(Rep(0, 1, "X"), Rep(2, 3, "YZ")))
        assertEquals("XbYZ", text)
        assertEquals(listOf(1, 4), carets)
    }

    @Test fun typingAtTwoCaretsWritesAtBoth() {
        val reps = MultiOps.typed(listOf(Sel(0, 0), Sel(3, 3)), "x")
        assertEquals(listOf(Rep(0, 0, "x"), Rep(3, 3, "x")), reps)
    }

    @Test fun backspaceAtTwoCaretsRemovesTheCharacterBeforeEach() {
        val reps = MultiOps.backspace("abcdef", listOf(Sel(1, 1), Sel(4, 4)))
        assertEquals(listOf(Rep(0, 1, ""), Rep(3, 4, "")), reps)
    }

    @Test fun backspaceAfterArabicLettersRemovesOneLetter() {
        val reps = MultiOps.backspace("مرحبا", listOf(Sel(5, 5)))
        assertEquals(listOf(Rep(4, 5, "")), reps)
    }

    @Test fun backspaceRemovesTheWholeClusterAndNotOnlyTheMarkAboveTheLetter() {
        // the single-caret path takes "بً" in one press; the extra-caret path took only "ً" and left the letter bare
        val reps = MultiOps.backspace(arabicWithHarakat, listOf(Sel(arabicWithHarakat.length, arabicWithHarakat.length)))
        assertEquals(listOf(Rep(arabicWithHarakat.length - 2, arabicWithHarakat.length, "")), reps)
    }

    @Test fun deleteForwardRemovesTheWholeClusterAndNotOnlyTheLetterUnderIt() {
        val reps = MultiOps.deleteForward(arabicWithHarakat, listOf(Sel(0, 0)))
        assertEquals(listOf(Rep(0, 2, "")), reps)
    }

    @Test fun aLatinLetterWithACombiningAccentIsOneCluster() {
        val text = "cafe\u0301" // e with a combining acute
        assertEquals(listOf(Rep(3, 5, "")), MultiOps.backspace(text, listOf(Sel(5, 5))))
        assertEquals(listOf(Rep(3, 5, "")), MultiOps.deleteForward(text, listOf(Sel(3, 3))))
    }

    @Test fun aSurrogatePairIsStillOneStep() {
        val text = "a\uD83D\uDE00" // a then an emoji
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.backspace(text, listOf(Sel(3, 3))))
    }

    @Test fun theComposingMirrorRemovesTheCodePointsItCountedAndNotAWholeCluster() {
        // the IME paths diff strings and know exactly how many characters changed; a cluster step there would delete
        // the letter under a haraka the keyboard had only just added
        val text = "cafe\u0301"
        assertEquals(listOf(Rep(4, 5, "")), MultiOps.backspaceCodePoints(text, listOf(Sel(5, 5)), 1))
        assertEquals(listOf(Rep(3, 5, "")), MultiOps.backspaceCodePoints(text, listOf(Sel(5, 5)), 2))
        assertEquals(listOf(Rep(3, 4, "")), MultiOps.deleteForwardCodePoints(text, listOf(Sel(3, 3)), 1))
        assertEquals(listOf(Rep(3, 5, "")), MultiOps.deleteForwardCodePoints(text, listOf(Sel(3, 3)), 2))
        // a count of zero is not an edit, and it must not produce a range at all
        assertEquals(listOf(Rep(5, 5, "")), MultiOps.backspaceCodePoints(text, listOf(Sel(5, 5)), 0))
    }

    @Test fun backspaceAtTheStartOfTheTextDoesNothing() {
        assertEquals(listOf(Rep(0, 0, "")), MultiOps.backspace("abc", listOf(Sel(0, 0))))
    }

    @Test fun deleteForwardAtTheEndOfTheTextDoesNothing() {
        assertEquals(listOf(Rep(3, 3, "")), MultiOps.deleteForward("abc", listOf(Sel(3, 3))))
    }

    @Test fun newlineCarriesTheIndentationOfEachLine() {
        val text = "  one\ntwo"
        val reps = MultiOps.newline(text, listOf(Sel(5, 5), Sel(9, 9)))
        assertEquals(listOf(Rep(5, 5, "\n  "), Rep(9, 9, "\n")), reps)
    }

    @Test fun pasteGivesEachCaretOneLineWhenTheLinesMatchTheCarets() {
        val sels = listOf(Sel(0, 0), Sel(2, 2))
        assertEquals(listOf(Rep(0, 0, "a"), Rep(2, 2, "b")), MultiOps.paste(sels, "a\nb\n"))
        // three lines for two carets is not a pairing: every caret gets the whole clipboard
        assertEquals(listOf(Rep(0, 0, "a\nb\nc"), Rep(2, 2, "a\nb\nc")), MultiOps.paste(sels, "a\nb\nc"))
    }

    @Test fun arrowsStepThroughArabicText() {
        val text = "مرحبا"
        assertEquals(listOf(Sel(4, 4)), MultiOps.move(text, listOf(Sel(5, 5)), 'L', false))
        assertEquals(listOf(Sel(1, 1)), MultiOps.move(text, listOf(Sel(0, 0)), 'R', false))
    }

    @Test fun aSelectionCollapsesToItsEdgeOnTheFirstArrow() {
        assertEquals(listOf(Sel(1, 1)), MultiOps.move("abc", listOf(Sel(1, 3)), 'L', false))
        assertEquals(listOf(Sel(3, 3)), MultiOps.move("abc", listOf(Sel(1, 3)), 'R', false))
    }

    @Test fun aBareArrowCollapsingASelectionKeepsTheLogicalEndWithoutAHook() {
        val s = Sel(0, 11)
        assertEquals(0, MultiOps.collapseTarget(s, 'L', null))
        assertEquals(11, MultiOps.collapseTarget(s, 'R', null))
    }

    @Test fun collapsingAsksTheCallerForTheEndTheReaderPressed() {
        // "مرحبا world" is a right-to-left line, so offset 0 is its RIGHTMOST character: a reader who selects it all and
        // presses Left keeps offset 11. The logical rule kept offset 0, the far end of the line on screen, so the caret
        // moved right while the key pressed was left. These two ends disagree, which is the point of the case - on a
        // Latin line both rules answer the same offset and the test would pass either way.
        val text = "مرحبا world"
        val s = Sel(0, 11)
        val edge: (Int, Int, Char) -> Int = { a, b, k -> if (k == 'L') b else a }
        assertEquals(listOf(Sel(11, 11)), MultiOps.move(text, listOf(s), 'L', false, edge = edge))
        assertEquals(listOf(Sel(0, 0)), MultiOps.move(text, listOf(s), 'R', false, edge = edge))
    }

    @Test fun aHookThatAnswersOutsideTheSelectionIsClampedIntoIt() {
        // the same clamp addLine puts on its target, through the same helper: a caller cannot put the caret outside the
        // range this function owns
        val s = Sel(4, 9)
        assertEquals(9, MultiOps.collapseTarget(s, 'L') { _, _, _ -> 40 })
        assertEquals(4, MultiOps.collapseTarget(s, 'L') { _, _, _ -> -3 })
    }

    @Test fun aBareArrowWithNoSelectionStillStepsAndNeverAsksTheHook() {
        var asked = 0
        val edge: (Int, Int, Char) -> Int = { _, _, _ -> asked++; 0 }
        assertEquals(listOf(Sel(5, 5)), MultiOps.move("مرحبا", listOf(Sel(4, 4)), 'R', false, edge = edge))
        assertEquals(0, asked)
    }

    @Test fun shiftArrowExtendsFromTheAnchor() {
        assertEquals(listOf(Sel(1, 2)), MultiOps.move("abc", listOf(Sel(1, 1)), 'R', true))
    }

    @Test fun theCallerStepIsUsedWhenItCanAnswerBetterThanTheString() {
        // the editor passes a visual step on a bidi line; the core must use it rather than its own logical one
        val sels = MultiOps.move("abc", listOf(Sel(2, 2)), 'R', false) { 9 }
        assertEquals(listOf(Sel(9, 9)), sels)
    }

    @Test fun aLineCaretIsAddedAtTheSameColumn() {
        val text = "abc\ndefgh\nij"
        assertEquals(Sel(5, 5), MultiOps.addLine(text, listOf(Sel(1, 1)), true))
        assertEquals(Sel(12, 12), MultiOps.addLine(text, listOf(Sel(6, 6)), true))
        assertEquals(Sel(1, 1), MultiOps.addLine(text, listOf(Sel(5, 5)), false))
    }

    @Test fun theCallerMappingDecidesWhereTheNewCaretLands() {
        // THE CASE WHERE THE LOGICAL COLUMN AND THE VISIBLE ONE DISAGREE: the reference caret sits at logical column 1,
        // and on a line carrying right-to-left text the place a reader sees it is three characters in from the left.
        // Keeping the logical column would put the new caret at 5; the mapping is what says 7.
        val text = "abc\ndefgh\nij"
        assertEquals(Sel(5, 5), MultiOps.addLine(text, listOf(Sel(1, 1)), true))
        assertEquals(Sel(7, 7), MultiOps.addLine(text, listOf(Sel(1, 1)), true) { _, ns -> ns + 3 })
    }

    @Test fun theMappingIsAskedWithTheReferenceOffsetAndTheTargetLineStart() {
        val text = "abc\ndefgh"
        var asked: Pair<Int, Int>? = null
        MultiOps.addLine(text, listOf(Sel(2, 2)), true) { ref, ns -> asked = ref to ns; ns }
        assertEquals(2 to 4, asked)
    }

    @Test fun theMappingCannotPutTheCaretOutsideTheTargetLine() {
        val text = "abc\nde"
        assertEquals(Sel(6, 6), MultiOps.addLine(text, listOf(Sel(1, 1)), true) { _, _ -> 999 })
        assertEquals(Sel(4, 4), MultiOps.addLine(text, listOf(Sel(1, 1)), true) { _, _ -> 0 })
    }

    @Test fun theMappingIsUsedGoingUpToo() {
        val text = "abc\ndefgh\nij"
        assertEquals(Sel(2, 2), MultiOps.addLine(text, listOf(Sel(6, 6)), false))
        assertEquals(Sel(3, 3), MultiOps.addLine(text, listOf(Sel(6, 6)), false) { _, _ -> 3 })
    }

    @Test fun aLongTargetLineIsNotTreatedDifferently() {
        // THE LINE THE OLD CAP FIRED ON. The editor's first cut stopped scanning a target line over 400 columns and
        // silently fell back to the logical column, which is the defect the mapping exists to remove - a minified file
        // or a long string literal is where a reader meets it. The pure layer has no such limit, and this asserts the
        // mapping's answer is used 900 columns into a 1000-column line.
        val long = "a".repeat(1000)
        val text = "abc\n" + long
        assertEquals(Sel(904, 904), MultiOps.addLine(text, listOf(Sel(1, 1)), true) { _, ns -> ns + 900 })
    }

    @Test fun noLineCaretPastTheLastOrBeforeTheFirstLine() {
        assertNull(MultiOps.addLine("abc", listOf(Sel(1, 1)), true))
        assertNull(MultiOps.addLine("abc", listOf(Sel(1, 1)), false))
    }

    @Test fun aLineCaretIsNotAddedWhereOneAlreadySits() {
        assertNull(MultiOps.addLine("ab\ncd", listOf(Sel(0, 3)), true))
    }

    @Test fun theNextOccurrenceIsFoundAfterTheLastSelectionAndWraps() {
        val text = "word x word y word"
        assertEquals(Sel(7, 11), MultiOps.nextOccurrence(text, listOf(Sel(0, 4)), "word"))
        assertEquals(Sel(0, 4), MultiOps.nextOccurrence(text, listOf(Sel(14, 18)), "word"))
        assertNull(MultiOps.nextOccurrence(text, listOf(Sel(0, 4), Sel(7, 11), Sel(14, 18)), "word"))
    }

    @Test fun anArabicWordIsFoundTheSameWay() {
        val text = "قل مرحبا ثم مرحبا"
        val first = Sel(3, 8)
        val second = MultiOps.nextOccurrence(text, listOf(first), "مرحبا")
        assertEquals(Sel(12, 17), second)
    }

    @Test fun aWordStepStopsAtTheEdgeOfTheWord() {
        val text = "hello world"
        assertEquals(6, MultiOps.wordLeft(text, 11))
        assertEquals(0, MultiOps.wordLeft(text, 6))
        assertEquals(11, MultiOps.wordRight(text, 6))
        assertEquals(5, MultiOps.wordRight(text, 0))
    }

    @Test fun punctuationAndSpacesAreNotWords() {
        val text = "foo(bar, baz)"
        assertEquals(4, MultiOps.wordLeft(text, 8))
        assertEquals(0, MultiOps.wordLeft(text, 4))
        assertEquals(12, MultiOps.wordRight(text, 9))
        assertEquals(3, MultiOps.wordRight(text, 0))
    }

    @Test fun anArabicWordIsOneWordAndItsHarakatBelongToIt() {
        // a word test that only asked isLetterOrDigit would split this at every haraka
        val text = "قل مَرْحَبً ثم"
        assertEquals(3, MultiOps.wordLeft(text, 12))
        assertEquals(0, MultiOps.wordLeft(text, 3))
        assertEquals(11, MultiOps.wordRight(text, 3))
        assertEquals(2, MultiOps.wordRight(text, 0))
    }

    @Test fun underscoresArePartOfTheWord() {
        val text = "a_b c"
        assertEquals(0, MultiOps.wordLeft(text, 3))
        assertEquals(5, MultiOps.wordRight(text, 3))
    }

    @Test fun aWordStepAtEitherEndStaysPut() {
        assertEquals(0, MultiOps.wordLeft("abc", 0))
        assertEquals(3, MultiOps.wordRight("abc", 3))
    }

    @Test fun theWordStepMovesEveryCaretAndMergesTheOnesThatMeet() {
        // the device row's fixture, as a pure test: three carets at the ends of alpha, beta and gamma
        val text = "alpha beta gamma"
        val left: (Int) -> Int = { MultiOps.wordLeft(text, it) }
        val start = listOf(Sel(5, 5), Sel(10, 10), Sel(16, 16))
        assertEquals(listOf(Sel(0, 0), Sel(6, 6), Sel(11, 11)), MultiOps.move(text, start, 'L', false, step = left))
        // a second press puts two carets on the same offset, and normalize merges them: 3 carets become 2
        assertEquals(listOf(Sel(0, 0), Sel(6, 6)), MultiOps.move(text, listOf(Sel(0, 0), Sel(6, 6), Sel(11, 11)), 'L', false, step = left))
        val right: (Int) -> Int = { MultiOps.wordRight(text, it) }
        // 5 -> 10, 10 -> 16, 16 stays, and the two carets at 16 merge
        assertEquals(listOf(Sel(10, 10), Sel(16, 16)), MultiOps.move(text, start, 'R', false, step = right))
    }

    @Test fun theWordStepExtendsTheSelectionFromItsAnchor() {
        val text = "alpha beta gamma"
        val left: (Int) -> Int = { MultiOps.wordLeft(text, it) }
        val start = listOf(Sel(5, 5), Sel(10, 10), Sel(16, 16))
        assertEquals(listOf(Sel(5, 0), Sel(10, 6), Sel(16, 11)), MultiOps.move(text, start, 'L', true, step = left))
    }

    @Test fun anEmptyNeedleFindsNothing() {
        assertNull(MultiOps.nextOccurrence("abc", listOf(Sel(0, 0)), ""))
    }

    @Test fun twoCaretsOnOneLineStayTwoEntriesAndBothType() {
        val text = "abcdef"
        val sels = listOf(Sel(2, 2), Sel(5, 5))
        assertEquals("the caret list must not collapse same-line entries", sels, MultiOps.normalize(sels))
        val (after, carets) = MultiOps.apply(text, MultiOps.typed(sels, "x"))
        assertEquals("abxcdexf", after)
        assertEquals(listOf(3, 7), carets)
    }

    @Test fun toggleCaretAddsASecondCaretOnOneLineWithoutMovingThePrimary() {
        assertEquals(
            CaretToggle.Changed(Sel(2, 2), listOf(Sel(5, 5))),
            MultiOps.toggleCaret("abcdef", Sel(2, 2), emptyList(), 5),
        )
    }

    @Test fun toggleCaretRemovesAnExtraAndLeavesThePrimaryAlone() {
        assertEquals(
            CaretToggle.Changed(Sel(2, 2), emptyList()),
            MultiOps.toggleCaret("abcdef", Sel(2, 2), listOf(Sel(5, 5)), 5),
        )
    }

    @Test fun toggleCaretRemovesThePrimaryAndPromotesTheNextSurvivor() {
        assertEquals(
            CaretToggle.Changed(Sel(5, 5), listOf(Sel(8, 8))),
            MultiOps.toggleCaret("abcdefghi", Sel(2, 2), listOf(Sel(5, 5), Sel(8, 8)), 2),
        )
    }

    @Test fun toggleCaretRefusesToRemoveTheOnlyCaret() {
        assertEquals(
            CaretToggle.Refused("the last caret stays"),
            MultiOps.toggleCaret("abc", Sel(1, 1), emptyList(), 1),
        )
    }

    @Test fun toggleCaretRefusesInsideOrAtTheEdgeOfASelection() {
        val selection = Sel(1, 3)
        assertEquals(CaretToggle.Refused("the click is inside a selection"), MultiOps.toggleCaret("abcdef", selection, emptyList(), 2))
        assertEquals(CaretToggle.Refused("the click is inside a selection"), MultiOps.toggleCaret("abcdef", selection, emptyList(), 1))
        assertEquals(CaretToggle.Refused("the click is inside a selection"), MultiOps.toggleCaret("abcdef", selection, emptyList(), 3))
    }

    @Test fun arrowsMoveBothCaretsOnOneLine() {
        val text = "abcdef"
        assertEquals(listOf(Sel(2, 2), Sel(5, 5)), MultiOps.move(text, listOf(Sel(1, 1), Sel(4, 4)), 'R', false))
        assertEquals(listOf(Sel(0, 0), Sel(3, 3)), MultiOps.move(text, listOf(Sel(1, 1), Sel(4, 4)), 'L', false))
    }

    @Test fun addLineWorksWhenTwoCaretsShareTheReferenceLine() {
        val text = "abcdef\nghijkl"
        assertEquals(Sel(11, 11), MultiOps.addLine(text, listOf(Sel(1, 1), Sel(4, 4)), true))
        assertEquals(Sel(1, 1), MultiOps.addLine(text, listOf(Sel(8, 8), Sel(11, 11)), false))
    }

    @Test fun theCollapseEdgeHookChoosesTheEdgeForEachSelection() {
        val text = "abcdef"
        // A reversed mapping stands for a right-to-left line, where the logical start is the visual right edge.
        // The hook is the product's own edge hook shape (start, end, key). moveWithCollapse, the (Sel, Char) adapter the
        // features branch carried, had no product caller and is gone (report 2026-12-27-524622f7): this test now drives
        // move()'s edge parameter, which is what KpEditor passes.
        val hook: (Int, Int, Char) -> Int = { a, b, key -> if (key == 'L') b else a }
        assertEquals(listOf(Sel(3, 3)), MultiOps.move(text, listOf(Sel(1, 3)), 'L', false, hook))
        assertEquals(listOf(Sel(1, 1)), MultiOps.move(text, listOf(Sel(1, 3)), 'R', false, hook))
        // Extending a selection still moves its head; the hook is a collapse rule, not a movement rule.
        assertEquals(listOf(Sel(1, 4)), MultiOps.move(text, listOf(Sel(1, 3)), 'R', true, hook))
    }
}
