package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The quick-open hint, with the case that matters: an unfinished scan must never read as an empty folder.
 */
class PaletteHintTest {
    @Test fun aScanInFlightSaysSoInsteadOfNoMatch() {
        assertEquals("Scanning...", PaletteHint.files(scanning = true, matches = 0, note = ""))
        assertEquals("Scanning...", PaletteHint.files(scanning = true, matches = 0, note = "Only the first 20000 files are listed"))
    }

    @Test fun aFinishedScanWithNothingSaysNoMatch() {
        assertEquals("No match", PaletteHint.files(scanning = false, matches = 0, note = ""))
    }

    /** Why the list may be incomplete is carried with the refusal, not dropped when the scan ends. */
    @Test fun theNoteTravelsWithTheRefusal() {
        assertEquals("No match (3 folder(s) could not be read)",
            PaletteHint.files(scanning = false, matches = 0, note = "3 folder(s) could not be read"))
    }

    /** A query with matches needs no line under it. */
    @Test fun matchesNeedNoHint() {
        assertEquals("", PaletteHint.files(scanning = false, matches = 3, note = ""))
        assertEquals("", PaletteHint.files(scanning = true, matches = 3, note = "x"))
    }

    // ---- the project search ----

    @Test fun aSearchThatReadNothingStillSaysWhatItRead() {
        assertEquals("No results in 40 files  -  12 file(s) could not be read",
            PaletteHint.search(hits = 0, files = 40, unreadable = 12, capped = false, flags = ""))
    }

    @Test fun aCleanSearchIsJustTheCount() {
        assertEquals("3 results", PaletteHint.search(3, 40, 0, capped = false, flags = ""))
        assertEquals("No results in 40 files", PaletteHint.search(0, 40, 0, capped = false, flags = ""))
    }

    /** The control: a truncated answer says it is truncated, and the flags still ride along. */
    @Test fun aCappedSearchSaysSoAndKeepsTheFlags() {
        assertEquals("60 results (only the first 60 are listed)  [Aa]",
            PaletteHint.search(60, 900, 0, capped = true, flags = "  [Aa]"))
    }
}
