package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The words a problems row uses for the three states, and why the label comes before the message.
 *
 * THE RULE THIS HOLDS UP IS THE CALLER'S. ProblemCount.state had no caller in app/src/main: the panel and the palette
 * answered "No problems" or "Not checked yet" from a second copy of the rule, and a remembered list was drawn as if it
 * were a reading. These cases are written against the words, so a wiring that forgets the label fails here rather than
 * on a phone.
 */
class ProblemRowsTest {

    @Test fun aLiveRowIsSeverityThenThePosition() {
        assertEquals("E 12:4  unused variable", ProblemRows.prefix(1, false, null) + "12:4  unused variable")
        assertEquals("W ", ProblemRows.prefix(2, false, null))
    }

    @Test fun aRememberedRowSaysSoBeforeTheMessageThatGetsCut() {
        // The row is one line and the message is truncated to fit, so the label is placed where truncation cannot reach.
        assertEquals("E (last checked) 12:4  unused variable", ProblemRows.prefix(1, true, null) + "12:4  unused variable")
    }

    @Test fun theFileNameComesAfterTheLabelSoAMultiFileListReads() {
        assertEquals("E x.kt:", ProblemRows.prefix(1, false, "x.kt"))
        assertEquals("W (last checked) src/y.kt:", ProblemRows.prefix(2, true, "src/y.kt"))
    }

    @Test fun theEmptyNoteIsOneOfThreeAnswersAndOnlyOneIsAReading() {
        assertEquals("No problems", ProblemRows.emptyNote(ProblemCount.State.FRESH))
        assertEquals("Not checked yet", ProblemRows.emptyNote(ProblemCount.State.NOT_CHECKED))
        // LAST_CHECKED cannot reach the note (a memory is rows), and it is answered anyway so a fourth state is a
        // compile error rather than a sentence nobody chose.
        assertEquals("No problems", ProblemRows.emptyNote(ProblemCount.State.LAST_CHECKED))
    }

    @Test fun theListOpensAtTheFirstProblemAtOrBelowTheCaret() {
        assertEquals(listOf(1, 2, 0), ProblemRows.fromCaret(listOf(2, 5, 9), 5))
        assertEquals(listOf(2, 0, 1), ProblemRows.fromCaret(listOf(2, 5, 9), 6))
    }

    @Test fun aCaretAboveEveryProblemLeavesFileOrder() {
        assertEquals(listOf(0, 1, 2), ProblemRows.fromCaret(listOf(2, 5, 9), 0))
    }

    @Test fun aCaretPastTheLastProblemWrapsRatherThanEmptying() {
        assertEquals(listOf(0, 1, 2), ProblemRows.fromCaret(listOf(2, 5, 9), 99))
    }

    @Test fun anEmptyListHasNoOrderToChange() {
        assertEquals(emptyList<Int>(), ProblemRows.fromCaret(emptyList(), 4))
    }
}
