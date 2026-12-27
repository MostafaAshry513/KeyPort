package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE PROBLEMS LIST IS ORDERED BY SEVERITY, THEN BY POSITION - because the phone shows six rows and an error below the fold reads as
 * "no errors".
 */
class ProblemsOrderTest {
    private fun d(line: Int, col: Int = 0, sev: Int = 2, msg: String = "m") = Diag(line, col, sev, msg, "checker")

    @Test fun errorsComeBeforeWarningsAndEachGroupReadsTopToBottom() {
        val out = ProblemsList.order(listOf(d(9), d(4, sev = 1), d(1), d(4, 5, sev = 1)))
        // The two errors first (line 4, columns 0 then 5), then the warnings in document order.
        assertEquals(listOf(4 to 0, 4 to 5, 1 to 0, 9 to 0), out.map { it.line to it.col })
        assertTrue("both errors first", out.take(2).all { it.severity == 1 })
    }

    @Test fun equalKeysKeepTheOrderTheyArrivedIn() {
        val a = d(3, msg = "first")
        val b = d(3, msg = "second")
        assertEquals(listOf("first", "second"), ProblemsList.order(listOf(a, b)).map { it.message })
        assertEquals(emptyList<Diag>(), ProblemsList.order(emptyList()))
    }

    @Test fun theProblemsPaletteUsesIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("PalMode.PROBLEMS -> palRows = ProblemsList.order(problems).also { palInfo = ProblemsList.header(it) }.map { d ->"))
    }

    @Test fun theHeaderCountsWhatIsThere() {
        val e = Diag(0, 0, 1, "e", "x")
        val w = Diag(0, 0, 2, "w", "x")
        assertEquals("problems: none", ProblemsList.header(emptyList()))
        assertEquals("problems: 1 error", ProblemsList.header(listOf(e)))
        assertEquals("problems: 2 warnings", ProblemsList.header(listOf(w, w)))
        assertEquals("problems: 2 errors, 1 warning", ProblemsList.header(listOf(e, e, w)))
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("palInfo = ProblemsList.header(it)"))
    }
}
