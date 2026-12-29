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
}
