package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE SENTENCE A REPLACE-ALL IS CONFIRMED WITH.
 *
 * The bar replaces blind, so this is the only thing standing between a reader and a wrong global edit: the count, quoted, in one
 * line. The cases that matter are the ones a bare number gets wrong - one match reads as "match", a count the searcher capped is
 * a floor and says so, and a replacement that carries a newline or is very long must not break the row it is printed in.
 */
class ReplacePreviewTest {
    @Test fun theCountIsSpelledForOneAndForMany() {
        assertEquals("Replace 1 match with \"x\"", ReplacePreview.sentence(1, false, "x"))
        assertEquals("Replace 12 matches with \"x\"", ReplacePreview.sentence(12, false, "x"))
    }

    @Test fun aCappedCountIsSaidToBeAtLeast() {
        // A preview that promises a total it did not compute is worse than no preview.
        assertEquals("Replace at least 2000 matches with \"x\"", ReplacePreview.sentence(2000, true, "x"))
    }

    @Test fun theReplacementIsQuotedAndStaysOnOneLine() {
        assertEquals("\"foo\"", ReplacePreview.quote("foo"))
        // A newline would draw over the row below, so it becomes a note instead.
        assertEquals("\"a\" (+2 lines)", ReplacePreview.quote("a\nb\nc"))
        assertEquals("\"a b\"", ReplacePreview.quote("a\tb"))
        val long = ReplacePreview.quote("x".repeat(200))
        assertTrue("elided: $long", long.length <= ReplacePreview.QUOTE_MAX + 3)
        assertTrue(long.startsWith("\""))
        assertTrue(long.endsWith("\u2026\""))
    }

    @Test fun anEmptyReplacementIsStillQuoted() {
        assertEquals("Replace 3 matches with \"\"", ReplacePreview.sentence(3, false, ""))
    }

    /**
     * THE WIRING, READ FROM THE SOURCE: a preview nothing opens, or one that counts on its own, would be a second opinion rather
     * than the find row's. The command, its id, the searcher's own count, the floor flag and the Cancel row all have to be there.
     */
    @Test fun theCommandConfirmsWithTheSearchersOwnCountAndOffersCancel() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Find: Replace All \\(preview\\)\", \"\"\\) \\{ replaceAllPreview\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"find.replacePreview\" to { replaceAllPreview() }"))
        assertTrue("the count is the running search's", Regex("private fun replaceAllPreview\\(\\)[\\s\\S]{0,2000}?val n = ed\\.searcher\\.matchedPositionCount").containsMatchIn(act))
        assertTrue("a capped count is passed on as a floor", act.contains("val truncated = ed.searcher.isResultTruncated"))
        assertTrue("the row that writes is the confirm row", act.contains("PRow(ReplacePreview.sentence(n, truncated, replText))"))
        assertTrue("and there is a way out that writes nothing", act.contains("PRow(\"Cancel\") { }"))
    }
}
