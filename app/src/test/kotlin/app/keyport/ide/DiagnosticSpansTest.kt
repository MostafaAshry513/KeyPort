package app.keyport.ide

import io.github.rosemoe.sora.lang.diagnostic.DiagnosticRegion
import io.github.rosemoe.sora.text.Content
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The squiggle a diagnostic draws, asserted as a range in the editor's own text instead of a red
 * underline someone has to look at. Each case names the regression it catches.
 */
class DiagnosticSpansTest {
    private val code = "import os\nfoo = 1\nbar = foo\n"   // line starts: 0, 10, 18

    private fun one(text: String, d: Diag): List<DiagnosticRegion> = DiagnosticSpans.regions(Content(text), listOf(d))

    @Test fun theIdentifierUnderTheColumnIsCovered() {
        // F11 "a red squiggle appears": the span is the offending token, not the line and not one character.
        val r = one(code, Diag(1, 0, 1, "undefined name 'foo'")).single()
        assertEquals(10, r.startIndex); assertEquals(13, r.endIndex)
        assertEquals(DiagnosticRegion.SEVERITY_ERROR, r.severity)
    }

    @Test fun aColumnInsideTheIdentifierStillCoversToItsEnd() {
        val r = one(code, Diag(1, 1, 1, "undefined name 'foo'")).single()
        assertEquals(11, r.startIndex); assertEquals(13, r.endIndex)
    }

    @Test fun aColumnThatIsNotOnAnIdentifierCoversOneCharacter() {
        // The diagnostic points at the space in "foo = 1": the squiggle must still be visible.
        val r = one(code, Diag(1, 3, 2, "missing operator")).single()
        assertEquals(13, r.startIndex); assertEquals(14, r.endIndex)
        assertEquals(DiagnosticRegion.SEVERITY_WARNING, r.severity)
    }

    @Test fun underscoreCountsAsPartOfTheIdentifier() {
        val r = one("foo_bar = 1\n", Diag(0, 2, 1, "x")).single()
        assertEquals(2, r.startIndex); assertEquals(7, r.endIndex)
    }

    @Test fun aDiagnosticOnTheThirdLineLandsOnTheThirdLine() {
        // Near miss: an offset that forgets the line separator would put this span on line 1.
        val r = one(code, Diag(2, 0, 1, "undefined name 'bar'")).single()
        assertEquals(18, r.startIndex); assertEquals(21, r.endIndex)
    }

    @Test fun twoDiagnosticsKeepTheirOrderAndTheirSeverity() {
        val rs = DiagnosticSpans.regions(Content(code), listOf(Diag(1, 0, 1, "e"), Diag(2, 0, 2, "w")))
        assertEquals(2, rs.size)
        assertEquals(10, rs[0].startIndex); assertEquals(DiagnosticRegion.SEVERITY_ERROR, rs[0].severity)
        assertEquals(18, rs[1].startIndex); assertEquals(DiagnosticRegion.SEVERITY_WARNING, rs[1].severity)
    }

    @Test fun aLinePastTheEndDrawsNothingInsteadOfCrashing() {
        assertTrue(one(code, Diag(9, 0, 1, "stale diagnostic after an undo")).isEmpty())
    }

    @Test fun anEmptyLineDrawsNothing() {
        assertTrue(one("a\n\nb\n", Diag(1, 0, 1, "x")).isEmpty())
    }

    @Test fun noDiagnosticsMeansNoRegions() {
        assertTrue(DiagnosticSpans.regions(Content(code), emptyList()).isEmpty())
    }
}
