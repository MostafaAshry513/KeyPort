package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The one thing this change claims is arithmetic: filter() prepares the query once for the whole list instead of
 * rebuilding its whitespace-stripped and lower-cased forms inside matchCore, which ran twice per candidate - once for
 * the whole path and once for the file name.
 *
 * Nothing about the ranking changes, so FuzzySearchTest cannot see the difference and neither can a device: the count
 * is the claim. The count is required to be 1 at four list sizes, because "once per list" and "once per candidate"
 * agree at exactly one candidate, and a test written with one candidate would pass on both.
 */
class FuzzySearchPrepareTest {
    private fun paths(n: Int) = (1..n).map { "src/module$it/SomeFile$it.kt" }

    @Test fun oneFilterPreparesTheQueryOnceWhateverTheListSize() {
        for (n in listOf(1, 5, 50, 500)) {
            FuzzySearch.resetPrepareCount()
            val hits = FuzzySearch.filter("somefile", paths(n), 8)
            assertTrue("'somefile' should match in a list of $n", hits.isNotEmpty())
            assertEquals("filter() over $n candidates prepared the query this many times", 1, FuzzySearch.prepareCount)
        }
    }

    @Test fun aFilterThatMatchesNothingStillPreparesOnce() {
        FuzzySearch.resetPrepareCount()
        assertTrue("zzz is not a subsequence of the paths", FuzzySearch.filter("zzz", paths(50), 8).isEmpty())
        assertEquals("a list with no hit still prepared once", 1, FuzzySearch.prepareCount)
    }

    @Test fun aDirectMatchPreparesOncePerCall() {
        FuzzySearch.resetPrepareCount()
        FuzzySearch.match("somefile", "src/SomeFile.kt")
        assertEquals("one match() call prepares once, not twice for the path and the file name", 1, FuzzySearch.prepareCount)
        FuzzySearch.match("somefile", "src/Other.kt")
        assertEquals("two match() calls prepare twice", 2, FuzzySearch.prepareCount)
    }

    @Test fun twoFiltersPrepareTwiceAndRankTheSameBothTimes() {
        // the prepared value is per call, not cached across calls: a stale preparation would rank the second call with
        // the first call's query, so the same query twice must give the same order and two preparations
        val list = listOf("src/SomeFile.kt", "src/small.txt", "src/smelly.rs", "lib/sm.lua")
        FuzzySearch.resetPrepareCount()
        val first = FuzzySearch.filter("sml", list, 4).map { it.text }
        val second = FuzzySearch.filter("sml", list, 4).map { it.text }
        assertEquals("the same query over the same list ranks the same way twice", first, second)
        assertEquals("two filter() calls prepared twice", 2, FuzzySearch.prepareCount)
        assertEquals("every candidate was scored, so every candidate is in the ranking", list.size, first.size)
    }

    @Test fun oneFilterBuildsOneLineAndTheLineCarriesTheCountTheRowReads() {
        // the device row can see nothing else about this change: the matching behaviour is the same as before, so the
        // one line per list is what makes the claim measurable outside a JVM test
        val lines = ArrayList<String>()
        FuzzySearch.log = { lines.add(it) }
        try {
            FuzzySearch.resetPrepareCount()
            FuzzySearch.filter("somefile", paths(50), 8)
            assertEquals("one line per list build, not one per candidate", 1, lines.size)
            assertEquals("fuzzy: prepare=1 items=50 prefix='somefile'", lines[0])
        } finally {
            FuzzySearch.log = {}
        }
    }

    @Test fun aListThatIsNotBuiltLogsNothing() {
        val lines = ArrayList<String>()
        FuzzySearch.log = { lines.add(it) }
        try {
            FuzzySearch.filter("somefile", paths(10), 0)
            assertEquals("limit 0 builds no list, so there is nothing to report", 0, lines.size)
        } finally {
            FuzzySearch.log = {}
        }
    }
}
