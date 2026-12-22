package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Ctrl+P with an empty query used to show the first paths the folder scan published, so the top row was whichever file
 * the scanner reached first and Enter opened that one. The list looked like a suggestion and was an arbitrary slice.
 *
 * These pin the order the user gets instead: the files they were just in, most recent first, then the rest.
 */
class RecentFirstTest {
    private val paths = listOf("src/b.py", "src/a.py", "docs/readme.md", "tests/t.py")

    @Test fun theMostRecentFileIsTheTopRow() {
        assertEquals(listOf(1, 3, 0, 2), FuzzySearch.recentFirst(paths, listOf("src/a.py", "tests/t.py")))
    }

    @Test fun theRecentOrderIsTheOrderTheyWereOpened() {
        assertEquals(listOf(3, 0, 1, 2), FuzzySearch.recentFirst(paths, listOf("tests/t.py", "src/b.py")))
    }

    @Test fun aRecentFileThatIsNotInThisFolderHoldsNoRow() {
        assertEquals(listOf(1, 0, 2, 3), FuzzySearch.recentFirst(paths, listOf("elsewhere/z.py", "src/a.py")))
    }

    @Test fun aPathNamedTwiceKeepsItsMostRecentPlace() {
        assertEquals(listOf(2, 1, 0, 3), FuzzySearch.recentFirst(paths, listOf("docs/readme.md", "src/a.py", "docs/readme.md")))
    }

    @Test fun withNoRecentsTheScanOrderIsUnchanged() {
        assertEquals(listOf(0, 1, 2, 3), FuzzySearch.recentFirst(paths, emptyList()))
    }

    @Test fun theLimitIsRespectedAndNeverExceedsTheList() {
        assertEquals(listOf(1, 3), FuzzySearch.recentFirst(paths, listOf("src/a.py", "tests/t.py"), 2))
        assertEquals(emptyList<Int>(), FuzzySearch.recentFirst(paths, listOf("src/a.py"), 0))
        assertEquals(listOf(0), FuzzySearch.recentFirst(listOf("src/a.py"), listOf("src/a.py")))
    }

    /**
     * The counts here are the folder's and the limit's, not numbers written into the test: a list of four files is four
     * rows whatever the folder holds tomorrow, and a list cut at two is two. The order assertions above are the intent
     * and stay literal; only the sizes can be derived, so they are.
     */
    @Test fun aFullListIsAPermutationOfEveryIndexAndACutListIsExactlyTheLimit() {
        val recents = listOf("tests/t.py", "src/a.py")
        val full = FuzzySearch.recentFirst(paths, recents)
        assertEquals(paths.size, full.size)
        assertEquals(paths.indices.toSet(), full.toSet())
        for (limit in 1 until paths.size) {
            assertEquals(limit, FuzzySearch.recentFirst(paths, recents, limit).size)
        }
    }

    @Test fun anEmptyFolderProducesNoRows() {
        assertEquals(emptyList<Int>(), FuzzySearch.recentFirst(emptyList(), listOf("src/a.py")))
    }
}
