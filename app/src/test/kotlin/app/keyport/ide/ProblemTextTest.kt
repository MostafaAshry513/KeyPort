package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PROBLEMS: COPY AS TEXT - the open document's problems as `path:line:col: severity: message (source/code)`, one per
 * line in reading order, with an empty list refused rather than copied as an empty string.
 */
class ProblemTextTest {
    private fun diag(line: Int, col: Int, sev: Int, msg: String, source: String? = null, code: String? = null) =
        Diag(line, col, sev, msg, source, code)

    @Test fun oneProblemPerLineInReadingOrder() {
        val list = listOf(
            diag(9, 0, 2, "line too long", "pycodestyle", "E501"),
            diag(1, 4, 1, "unexpected indent", "pyflakes"),
        )
        assertEquals(
            "notes.py:2:5: error: unexpected indent (pyflakes)\nnotes.py:10:1: warning: line too long (pycodestyle/E501)",
            ProblemText.format("notes.py", list),
        )
    }

    @Test fun theSeverityWordsAreTheOnesAPersonReads() {
        assertEquals("error", ProblemText.severity(1))
        assertEquals("warning", ProblemText.severity(2))
        assertEquals("info", ProblemText.severity(3))
        assertEquals("hint", ProblemText.severity(4))
        assertEquals("problem", ProblemText.severity(0))
    }

    @Test fun aProblemWithoutASourceOrCodeIsNotPadded() {
        assertEquals("a.py:1:1: error: boom", ProblemText.format("a.py", listOf(diag(0, 0, 1, "boom"))))
        assertEquals("a.py:1:1: error: boom (mine)", ProblemText.format("a.py", listOf(diag(0, 0, 1, "boom", "mine"))))
    }

    @Test fun anEmptyListIsRefused() {
        assertNull(ProblemText.format("a.py", emptyList()))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Problems: Copy as Text\", \"\") { copyProblemsAsText() }"))
        assertTrue(act.contains("\"problems.copy\" to { copyProblemsAsText() }"))
        val helper = Regex("private fun copyProblemsAsText\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ProblemText.format(doc.name, problems)"))
        assertTrue(helper.contains("if (text == null) { say(\"problems.copy\", \"No problems to copy\"); return }"))
        assertTrue(helper.contains("setClipboard(text)"))
    }
}
