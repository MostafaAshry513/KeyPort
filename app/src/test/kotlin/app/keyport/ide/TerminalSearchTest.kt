package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/** The numbers the search hint shows: which match this is, out of how many. */
class TerminalSearchTest {

    private val rows = listOf(
        "ash-1.36$ ls",
        "alpha.txt  beta.txt",
        "ash-1.36$ grep alpha alpha.txt",
        "alpha alpha alpha",
        "ash-1.36$ echo ALPHA",
    )

    @Test fun countsEveryOccurrenceCaseInsensitively() {
        // rows: 0, 1 (alpha.txt), 2 (alpha and alpha.txt), 3 (three), 4 (ALPHA) = 7 occurrences
        assertEquals(7, TerminalSearch.ordinal(rows, "alpha", 0, 0).second)
    }

    @Test fun firstMatchIsOneOf() {
        val (ordinal, total) = TerminalSearch.ordinal(rows, "alpha", 1, 0)
        assertEquals(1, ordinal)
        assertEquals(7, total)
    }

    @Test fun aHitMidLineCountsTheEarlierOnes() {
        // 3 occurrences before row 3, then the one at column 0 of row 3, so the hit at column 6 is the fifth
        val (ordinal, _) = TerminalSearch.ordinal(rows, "alpha", 3, 6)
        assertEquals(5, ordinal)
    }

    @Test fun theLastMatchIsTheTotal() {
        val (ordinal, total) = TerminalSearch.ordinal(rows, "ALPHA", 4, 0)
        assertEquals(total, ordinal)
    }

    @Test fun anEmptyNeedleIsZeroOfZero() {
        assertEquals(0 to 0, TerminalSearch.ordinal(rows, "", 0, 0))
    }

    @Test fun aNeedleThatIsNotThereStillReportsTheTotal() {
        // the hint only asks for the ordinal of a hit it already found, but the count must not invent one
        val (ordinal, total) = TerminalSearch.ordinal(rows, "zzz", 0, 0)
        assertEquals(1, ordinal)
        assertEquals(0, total)
    }
}
