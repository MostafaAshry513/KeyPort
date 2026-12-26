package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The order the completion popup shows jedi's fuzzy answer in.
 *
 * The names below are jedi's own answer for "os.pth" on this tree, in the order jedi returned them - path is seventh,
 * behind defpath, fpathconf, fspath, get_exec_path, O_PATH and P_DETACH. The first assertion is the defect this
 * change exists for; the rest are the rules that keep a rewrite from buying that fix with another wrong order.
 */
class FuzzyCompletionRankTest {
    private val pth = listOf(
        "defpath", "fpathconf", "fspath", "get_exec_path", "O_PATH", "P_DETACH", "path", "pathconf",
        "pathconf_names", "PathLike", "pathsep", "PRIO_DARWIN_THREAD", "_fspath",
    )

    @Test fun theMemberTheUserMeantComesFirstAndNotTheAlphabeticalOne() {
        val order = FuzzyCompletionRank.order("pth", pth)
        assertEquals("path", pth[order[0]])
        assertEquals("pathsep", pth[order[1]])
        assertEquals("pathconf", pth[order[2]])
    }

    @Test fun theWidestMatchIsLastNotFirst() {
        // PRIO_DARWIN_THREAD holds p, t and h across twelve characters: it is a match, and it is the worst one here
        val order = FuzzyCompletionRank.order("pth", pth)
        assertEquals("PRIO_DARWIN_THREAD", pth[order.last()])
    }

    @Test fun aNameThatDoesNotHoldTheTypedCharactersIsDropped() {
        val names = listOf("path", "zebra", "open_text")
        assertEquals(listOf("path"), FuzzyCompletionRank.order("pth", names).map { names[it] })
    }

    @Test fun aNameOfferedTwiceKeepsItsFirstPlace() {
        val names = listOf("path", "defpath", "path")
        assertEquals(listOf(0, 1), FuzzyCompletionRank.order("pth", names))
    }

    @Test fun theNarrowestWindowWinsAndTheEarlierStartBreaksTheTie() {
        // both hold "ab" in two characters, so the one that starts at the front is the better answer
        val names = listOf("aab", "ab")
        assertEquals(listOf(1, 0), FuzzyCompletionRank.order("ab", names))
        // three characters apart in one name, two in the other: the two-character window wins
        val spaced = listOf("aXXb", "zzab")
        assertEquals(listOf(1, 0), FuzzyCompletionRank.order("ab", spaced))
    }

    @Test fun aShorterNameBeatsALongerOneWithTheSameMatch() {
        val names = listOf("pathconf_names", "path")
        assertEquals(listOf(1, 0), FuzzyCompletionRank.order("path", names))
    }

    @Test fun theCaseOfTheTypedLettersDoesNotDecideTheMatch() {
        val names = listOf("Path", "defpath")
        assertEquals(listOf(0, 1), FuzzyCompletionRank.order("PTH", names))
    }

    @Test fun aBlankPrefixKeepsTheCallersOrder() {
        val names = listOf("zebra", "path", "alpha")
        assertEquals(listOf(0, 1, 2), FuzzyCompletionRank.order("", names))
        assertEquals(listOf(0, 1, 2), FuzzyCompletionRank.order("  ", names))
    }

    @Test fun theWindowIsTheNarrowestOneAndNotTheGreedyOne() {
        // greedy matching takes the first 'a' and spans three characters; the narrowest window starts at the second
        val w = FuzzyCompletionRank.window("ab", "aab")
        assertEquals(1, w!![0])
        assertEquals(2, w[1])
        assertNull(FuzzyCompletionRank.window("ab", "ba"))
        assertEquals(0, FuzzyCompletionRank.window("", "anything")!![0])
    }

    @Test fun everyKeptIndexIsInsideTheListAndNoIndexAppearsTwice() {
        val order = FuzzyCompletionRank.order("pth", pth)
        assertEquals(pth.size, order.size)
        assertEquals(order.size, order.toSet().size)
        assertTrue(order.all { it in pth.indices })
    }
}
