package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The dispatch, not the checkers.
 *
 * Every other DiagnosticsTest calls checkBrackets or checkJson directly, which is why the app could pass a TextMate
 * scope ("source.json") into check() and get emptyList() for every file without a single red test: the tests never
 * crossed the dispatch. These cases pass the value the call site actually passes.
 */
class DiagnosticsDispatchTest {
    private val badJson = "{\"a\": }"
    private val unclosed = "fun f() {\n  println(1)\n"

    @Test fun brokenJsonIsReportedForATextMateScope() {
        assertEquals(1, Diagnostics.check(badJson, "source.json").size)
    }

    @Test fun brokenJsonIsReportedForABareLanguageId() {
        assertEquals(1, Diagnostics.check(badJson, "json").size)
    }

    @Test fun unclosedBracketIsReportedForATextMateScope() {
        val d = Diagnostics.check(unclosed, "source.kotlin")
        assertEquals(1, d.size)
        assertEquals("'{' is never closed", d.single().message)
    }

    @Test fun unclosedBracketIsReportedForABareLanguageId() {
        assertEquals(1, Diagnostics.check(unclosed, "kt").size)
    }

    /** The python leg has no checker on the JVM, so the proof is that the checker was reached at all. */
    @Test fun pythonScopeReachesThePythonChecker() {
        val seen = ArrayList<String>()
        Diagnostics.pythonRunner = { src -> seen.add(src); "[]" }
        try {
            Diagnostics.check("def f(:\n", "source.python")
            assertTrue("checkPython was never reached for source.python", seen.isNotEmpty())
        } finally {
            Diagnostics.pythonRunner = null
        }
    }

    /** An unknown TextMate scope must not be guessed from its last segment: "text.html.basic" is not a language id. */
    @Test fun anUnknownScopeIsNotGuessed() {
        assertTrue(Diagnostics.check(badJson, "text.html.basic").isEmpty())
    }
}
