package app.keyport.ide

import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The property that was false this morning: every extension the table claims reaches a checker at all.
 *
 * The extension list is read from the table, so a language added there is covered without touching this file. The
 * sample is picked by checker kind, and a language with a kind this file has no sample for FAILS rather than being
 * skipped: a loop over a table passes by omission the moment it is allowed to skip.
 */
class DiagnosticsCoverageTest {

    private val sample = mapOf(
        LangSpec.Checker.PYTHON to "import os\nx = undefined_name\n",
        LangSpec.Checker.JSON to "{\"a\": }\n",
        LangSpec.Checker.BRACKETS to "fun f( {\n",
    )

    @Test fun everySupportedExtensionReachesItsChecker() {
        // The python checker shells out through pythonRunner, which is null in a JVM test and only set on a device
        // once Chaquopy is up. So for that kind the property is "the checker was entered", not "it returned a row":
        // the runner is the checker's entry point, and a dispatch that never reaches it is the defect.
        var pythonCalls = 0
        Diagnostics.pythonRunner = { pythonCalls++; "[]" }
        try {
            var checked = 0
            for (spec in Languages.all) {
                if (spec.checker == LangSpec.Checker.NONE) continue
                for (ext in spec.extensions) {
                    if (spec.checker == LangSpec.Checker.PYTHON) {
                        val before = pythonCalls
                        Diagnostics.check("import os\nx = undefined_name\n", spec.scope)
                        assertTrue(".$ext (${spec.scope}) never reached the python runner", pythonCalls == before + 1)
                    } else {
                        val text = sample[spec.checker]
                            ?: throw AssertionError("${spec.scope}: no sample text for checker ${spec.checker}")
                        // Exactly what the app passes: Doc.scope, the TextMate scope, not a bare language id.
                        val d = Diagnostics.check(text, spec.scope)
                        assertTrue(".$ext (${spec.scope}, ${spec.checker}) produced no diagnostic", d.isNotEmpty())
                    }
                    checked++
                }
            }
            assertTrue("no extension was checked at all", checked >= 15)
        } finally {
            Diagnostics.pythonRunner = null
        }
    }

    /** The other direction: a language the table does not know must not invent a diagnostic from a guess. */
    @Test fun anUnknownScopeProducesNothing() {
        assertTrue(Diagnostics.check("fun f( {\n", "source.ruby").isEmpty())
        assertTrue(Diagnostics.check("fun f( {\n", null).isEmpty())
    }
}
