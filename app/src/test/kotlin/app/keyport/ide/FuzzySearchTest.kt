package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FuzzySearch is what the command palette and the file picker rank with, and until now nothing tested it: the
 * behaviour below is what a wrong rewrite of the matcher would break first.
 *
 * These assert properties, not scores. An exact number here would red the test the first time anyone tunes a weight,
 * which is not a regression - so the tests use orderings ("this beats that") and invariants ("these offsets really
 * are the characters that matched"). The values quoted in the comments are what the matcher returned when the test
 * was written; they are evidence for the ordering, not the assertion itself.
 */
class FuzzySearchTest {
    @Test fun aQueryMatchesAsAnOrderedSubsequence() {
        assertNotNull("an ordered subsequence matches", FuzzySearch.match("abc", "aXXXbXXXc.txt"))
        assertNull("the same letters out of order must not match", FuzzySearch.match("acb", "abc.txt"))
        assertNull("a letter that is not there must not match", FuzzySearch.match("abz", "abc.txt"))
    }

    @Test fun thePositionsAreTheCharactersThatMatched() {
        // the editor highlights exactly these offsets, so a matcher that scores correctly and reports the wrong
        // offsets colours the wrong characters - and every assertion above would still pass
        val pairs = listOf(
            "abc" to "aXXXbXXXc.txt",
            "util" to "src/util.kt",
            "kt" to "src/Main.kt",
            "main" to "main.kt",
        )
        for ((query, candidate) in pairs) {
            val m = FuzzySearch.match(query, candidate)
            assertNotNull("$query should match $candidate", m)
            val positions = m!!.second
            val q = query.filter { !it.isWhitespace() }
            assertEquals("one position per query character for '$query' in '$candidate'", q.length, positions.size)
            assertEquals("positions are strictly increasing", positions.sorted().distinct(), positions)
            positions.forEachIndexed { i, p ->
                assertTrue("position $p is inside '$candidate'", p in candidate.indices)
                assertEquals(
                    "position $p of '$candidate' is the character '$query' matched",
                    q[i].lowercaseChar(), candidate[p].lowercaseChar(),
                )
            }
        }
    }

    @Test fun anExactPrefixOutscoresAScatteredMatch() {
        val prefix = FuzzySearch.score("abc", "abc.txt")
        val scattered = FuzzySearch.score("abc", "aXXXbXXXc.txt")
        assertNotNull(prefix); assertNotNull(scattered)
        assertTrue("a contiguous prefix ($prefix) must outrank a scattered match ($scattered)", prefix!! > scattered!!)
    }

    @Test fun aMatchInTheFileNameBeatsTheSameMatchInADirectory() {
        // VS Code quick-open behaviour: what you typed in the file's own name is what you meant
        val inName = FuzzySearch.score("util", "src/util.kt")
        val inDir = FuzzySearch.score("util", "util/src/thing.kt")
        assertNotNull(inName); assertNotNull(inDir)
        assertTrue("the file name ($inName) must outrank the directory ($inDir)", inName!! > inDir!!)
    }

    @Test fun aBareNameIsNotPenalisedAgainstAPathWithTheSameBasename() {
        // the file-name bonus used to be applied only when the candidate contained a separator, so "src/map.kt"
        // outranked "map.kt" by 40 points for the same prefix - a mixed list would have been ranked by whether a
        // path happened to be attached to the name. A bare name is all file name, so it must not rank below the path.
        val bare = FuzzySearch.score("ma", "map.kt")
        val path = FuzzySearch.score("ma", "src/map.kt")
        assertNotNull(bare); assertNotNull(path)
        assertTrue(
            "a bare name ($bare) must not rank below the same basename behind a path ($path)",
            bare!! >= path!!,
        )
        // and the bonus itself is still there: the query inside the basename beats the same query spread over a path
        val inDir = FuzzySearch.score("ma", "ma/src/thing.kt")
        assertNotNull(inDir)
        assertTrue("the basename match ($bare) must still outrank a directory match ($inDir)", bare > inDir!!)
    }

    @Test fun caseAndWhitespaceInTheQueryAreIgnored() {
        val lower = FuzzySearch.score("main", "main.kt")
        assertEquals("an upper-case query scores the same", lower, FuzzySearch.score("MAIN", "main.kt"))
        assertEquals("whitespace in the query is ignored", lower, FuzzySearch.score("m a i n", "main.kt"))
    }

    @Test fun aQueryLongerThanTheCandidateNeverMatches() {
        assertNull(FuzzySearch.match("abcd", "abc"))
        assertNull(FuzzySearch.match("main.ktx", "main.kt"))
    }

    @Test fun filterSortsByScoreKeepsTheInputIndicesAndRespectsTheLimit() {
        val candidates = listOf("main.kt", "Makefile", "readme.md", "src/map.kt")
        val all = FuzzySearch.filter("ma", candidates, 10)
        assertEquals("readme.md does not match 'ma'", 3, all.size)
        assertEquals("highest score first", all.map { it.score }.sortedDescending(), all.map { it.score })
        for (m in all) {
            assertEquals("index points into the input list", candidates[m.index], m.text)
        }
        val limited = FuzzySearch.filter("ma", candidates, 2)
        assertEquals(2, limited.size)
        assertEquals("the limit keeps the best two, in the same order", all.take(2), limited)
    }

    @Test fun anEmptyQueryReturnsEveryCandidateInItsOriginalOrder() {
        // THE CANDIDATES MUST DIFFER IN LENGTH OR THIS TEST CANNOT FAIL. It used z.kt, a.kt and m.kt - four characters
        // each - so the sort by text length preserved the input order whatever the matcher did, and the claim held
        // while the remote file palette was listing the shortest paths in the folder. A long path first is the case
        // that tells the two behaviours apart.
        val candidates = listOf("src/very/long/path/to/component.kt", "b.kt", "src/a.kt", "main.kt")
        val out = FuzzySearch.filter("", candidates, 10)
        assertEquals("every candidate is returned", candidates, out.map { it.text })
        assertEquals("in the order it was given", candidates.indices.toList(), out.map { it.index })
        assertEquals("a blank query scores everything the same", List(candidates.size) { 0 }, out.map { it.score })
    }

    @Test fun aBlankQueryIsNotASearch() {
        val candidates = listOf("deeply/nested/module/file.kt", "a.kt", "b.kt")
        assertEquals(listOf("deeply/nested/module/file.kt"), FuzzySearch.filter("   ", candidates, 1).map { it.text })
    }

    @Test fun theSameInputGivesTheSameOrder() {
        val candidates = listOf("main.kt", "Makefile", "map.kt", "src/map.kt", "m.kt")
        assertEquals(FuzzySearch.filter("ma", candidates, 10), FuzzySearch.filter("ma", candidates, 10))
    }

    @Test fun aScatteredQueryRanksTheFileItNamesAndNotTheOneBesideIt() {
        // THE ORDERING IS THE CLAIM, NOT THE NUMBER. `mactv` is the shape people type: the initials and the humps of
        // MainActivity. The measured scores when this was written were 179 against 119 for activity_main.xml, and they
        // are recorded here as evidence for the ordering rather than asserted, so tuning a weight does not red the test
        // while reversing the order does.
        val files = listOf(
            "app/src/main/kotlin/app/keyport/ide/MainActivity.kt",
            "app/src/main/res/layout/activity_main.xml",
        )
        assertEquals("the file the query names comes first", files[0], FuzzySearch.filter("mactv", files, 2).first().text)
        // and the whole word beats the scattered one on the same candidate
        val whole = FuzzySearch.score("mainactivity", "MainActivity.kt")
        val scattered = FuzzySearch.score("mactv", "MainActivity.kt")
        assertNotNull(whole); assertNotNull(scattered)
        assertTrue("typing the whole name must outrank typing its letters", whole!! > scattered!!)
    }

    @Test fun aListIsSearchedByContainsUntilItIsLongEnoughToNeedSearching() {
        // the palette shows a folder's children and a file's symbols in the same mode, so the matcher is chosen by the
        // size of the list: a short list is all on screen and fuzzy matching there invents near-misses.
        assertFalse(FuzzySearch.usesFuzzyForList(0))
        assertFalse(FuzzySearch.usesFuzzyForList(FuzzySearch.LIST_FUZZY_FLOOR))
        assertTrue(FuzzySearch.usesFuzzyForList(FuzzySearch.LIST_FUZZY_FLOOR + 1))
    }
}
