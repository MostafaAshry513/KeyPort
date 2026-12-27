package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A PROBLEMS ROW NAMES ITS PRODUCER. Several checkers ship now, so the row has to say which one spoke - otherwise "my YAML is wrong"
 * and "the app misread my YAML" look the same in the list.
 */
class ProblemsListTest {
    @Test fun theRowCarriesSeverityPositionMessageAndProducer() {
        assertEquals(
            "E 12:5  Tab in YAML indentation: YAML indents with spaces  \u2014 yaml TAB",
            ProblemsList.row(Diag(11, 4, 1, "Tab in YAML indentation: YAML indents with spaces", "yaml", "TAB")),
        )
        assertEquals("W 1:1  something", ProblemsList.row(Diag(0, 0, 2, "something")))
        // A code with no producer still shows: the token is the part a reader greps for.
        assertEquals("W 1:1  something  \u2014 DUP", ProblemsList.row(Diag(0, 0, 2, "something", code = "DUP")))
    }

    @Test fun aLongMessageIsCappedAndABlankProducerIsNotShown() {
        val long = ProblemsList.row(Diag(0, 0, 1, "x".repeat(200), source = "  "))
        assertTrue("capped: $long", long.length < ProblemsList.MESSAGE_MAX + 20)
        assertTrue(long.endsWith("\u2026"))
        assertTrue("a blank producer adds nothing", !long.contains("\u2014"))
    }

    @Test fun theProblemsPaletteUsesIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("PRow(ProblemsList.row(d)) {"))
    }
}
