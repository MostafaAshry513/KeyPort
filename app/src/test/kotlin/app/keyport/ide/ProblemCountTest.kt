package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The count the bar and the status line may draw, and the tab switch that made it a claim about the wrong file.
 *
 * A SWITCH DOES NOT RE-CHECK THE FILE YOU SWITCHED TO. The list keeps the previous file's problems and the chrome drew
 * that number beside the new file's name until the next edit replaced it - the palette and the step key already asked
 * whether the list was about the document in front of you, and the bar and the status line did not.
 */
class ProblemCountTest {

    @Test fun theListIsDrawableForTheDocumentItCameFrom() {
        val doc = Any()
        assertEquals(listOf("a", "b"), ProblemCount.forDoc(listOf("a", "b"), doc, doc))
    }

    @Test fun aListAboutAnotherDocumentIsNotACountForThisOne() {
        // THE CASE THIS EXISTS FOR: same list, different document in front, and the count must be nothing.
        val produced = Any(); val shown = Any()
        assertEquals(emptyList<String>(), ProblemCount.forDoc(listOf("a", "b"), produced, shown))
    }

    @Test fun noDocumentDrawsNoCount() {
        assertEquals(emptyList<String>(), ProblemCount.forDoc(listOf("a"), Any(), null))
    }

    @Test fun theThreeStatesAreDistinct() {
        val doc = Any()
        // The document in front produced this list: a reading, whatever it holds.
        assertEquals(ProblemCount.State.FRESH, ProblemCount.state(doc, doc, remembered = false))
        assertEquals(ProblemCount.State.FRESH, ProblemCount.state(doc, doc, remembered = true))
        // Another tab's list, with this uri still holding rows from the last time the file was open: a memory.
        assertEquals(ProblemCount.State.LAST_CHECKED, ProblemCount.state(Any(), doc, remembered = true))
        // Nothing produced it and nothing is remembered: not a clean file, an unchecked one.
        assertEquals(ProblemCount.State.NOT_CHECKED, ProblemCount.state(Any(), doc, remembered = false))
        assertEquals(ProblemCount.State.NOT_CHECKED, ProblemCount.state(null, null, remembered = false))
    }

    @Test fun anEmptyListStaysEmptyForItsOwnDocument() {
        val doc = Any()
        assertEquals(emptyList<String>(), ProblemCount.forDoc(emptyList<String>(), doc, doc))
    }
}
