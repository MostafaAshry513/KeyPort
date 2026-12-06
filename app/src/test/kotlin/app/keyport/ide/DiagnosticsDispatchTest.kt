package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The dispatch bug as tests, because it was invisible for as long as it existed.
 *
 * Diagnostics.check received Doc.scope, which is a TextMate scope ("source.json"), and matched bare language ids only
 * ("json"), so every real file fell through to emptyList() and no local diagnostic ever ran in the shipped app. Only
 * tests that passed a bare id ever exercised a checker, which is why the suite was green while the feature was dead.
 */
class DiagnosticsDispatchTest {
    @Test fun aRealJsonFileGetsAJsonDiagnostic() {
        assertTrue(Diagnostics.check("{\"a\": }", "source.json").isNotEmpty())
    }

    @Test fun aRealKotlinFileGetsABracketDiagnostic() {
        assertTrue(Diagnostics.check("fun f() {\n  println(1)\n", "source.kotlin").isNotEmpty())
    }

    @Test fun sourceRustResolvesToTheIdTheCheckerSpells() {
        // check() spells Rust "rs". Stripping the scope's last segment would give "rust" and lose the checker.
        assertEquals("brackets", Diagnostics.checkerFor("source.rust"))
        assertEquals("rs", Syntax.langIdFor("source.rust"))
    }

    @Test fun bareIdsStillWorkForTheExistingCallers() {
        assertEquals("brackets", Diagnostics.checkerFor("kt"))
        assertEquals("json", Diagnostics.checkerFor("json"))
        assertEquals("python", Diagnostics.checkerFor("py"))
        assertTrue(Diagnostics.check("x = 1)\n", "kt").isNotEmpty())
    }

    @Test fun anUnknownOrAbsentScopeHasNoChecker() {
        assertEquals(null, Diagnostics.checkerFor(null))
        assertEquals(null, Diagnostics.checkerFor(""))
        assertEquals(null, Diagnostics.checkerFor("text.plain.unknown"))
    }

    /**
     * THE BUG WAS ONE TABLE DRIFTING FROM ANOTHER, in silence: an unmapped scope returns emptyList() and nothing says
     * so. This walks every scope extToScope can produce and requires each one either to resolve to a checker or to be
     * on the explicit checker-less list. A language added to extToScope without a checker now fails here instead of
     * going quiet in the app, and a scope parked on the list that in fact has a checker fails too, so the list cannot
     * be used to hide a regression.
     */
    @Test fun everyScopeResolvesToACheckerOrIsOnTheCheckerlessList() {
        val checkerless = setOf(
            "text.xml", "text.html.basic", "text.html.markdown", "source.css",
            "source.yaml", "source.toml", "source.sql", "source.dockerfile", "source.shell",
        )
        val unresolved = Syntax.scopes().filter { Diagnostics.checkerFor(it) == null && it !in checkerless }
        assertEquals(emptyList<String>(), unresolved)
        val wronglyListed = checkerless.filter { Diagnostics.checkerFor(it) != null }
        assertEquals(emptyList<String>(), wronglyListed)
        // And the list itself has to name scopes the editor can actually produce, or it is a place bugs go to hide.
        assertEquals(emptySet<String>(), checkerless - Syntax.scopes())
    }
}
