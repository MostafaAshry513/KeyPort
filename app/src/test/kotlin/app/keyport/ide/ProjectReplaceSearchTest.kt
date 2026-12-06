package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Find-in-files and replace-in-files compile the same regex (MainActivity:3928 and :3977) but list results through
 * matchLines and apply through replaceAll. matchLines tested each line on its own, so a pattern that matches across a
 * line break was replaced by a replace run and never listed by the search that comes before it: the user searches
 * `foo\s+bar`, the palette says nothing matched, and the same pattern silently changes files. The palette is the only
 * place the user sees what a replace will touch, so a hit it cannot show is a hit the user cannot review.
 */
class ProjectReplaceSearchTest {
    private val rx = SearchOpts(regex = true)

    @Test fun aPatternThatSpansALineBreakIsListedOnTheLineItStarts() {
        val text = "a\nfoo\nbar\nb\n"
        val re = ProjectReplace.compile("foo\\s+bar", rx)
        assertEquals(1, ProjectReplace.replaceAll(text, re, "X", rx)?.second)
        assertEquals(listOf(2 to "foo"), ProjectReplace.matchLines(text, re, 60))
    }

    @Test fun aMultiLineMatchShowsTheLineItStartsOn() {
        val text = "one\ntwo\nthree\n"
        val re = ProjectReplace.compile("two\\nthree", rx)
        assertEquals(listOf(2 to "two"), ProjectReplace.matchLines(text, re, 60))
    }

    @Test fun oneEntryPerMatchingLineEvenWithSeveralMatchesOnIt() {
        val text = "aa\nb\n aaa\n"
        val re = ProjectReplace.compile("a", rx)
        assertEquals(listOf(1 to "aa", 3 to "aaa"), ProjectReplace.matchLines(text, re, 60))
    }

    @Test fun lineNumbersStayRightAfterAMultiLineMatch() {
        val text = "foo\nbar\nx\nfoo\nbar\n"
        val re = ProjectReplace.compile("foo\\nbar", rx)
        assertEquals(listOf(1 to "foo", 4 to "foo"), ProjectReplace.matchLines(text, re, 60))
    }

    @Test fun aMatchOnTheFirstCharacterIsLineOne() {
        assertEquals(listOf(1 to "foo bar"), ProjectReplace.matchLines("foo bar\nbaz\n", ProjectReplace.compile("foo", rx), 60))
    }

    @Test fun theLimitStopsTheScan() {
        val text = "a\nb\na\nb\na\n"
        assertEquals(2, ProjectReplace.matchLines(text, ProjectReplace.compile("a", rx), 2).size)
    }

    @Test fun aZeroLimitListsNothing() {
        assertEquals(emptyList<Pair<Int, String>>(), ProjectReplace.matchLines("a\na\n", ProjectReplace.compile("a", rx), 0))
    }

    @Test fun caseInsensitiveSearchStillMatches() {
        assertEquals(listOf(1 to "Foo"), ProjectReplace.matchLines("Foo\n", ProjectReplace.compile("foo", SearchOpts(regex = false)), 60))
    }

    @Test fun plainTextSearchIsLiteral() {
        val re = ProjectReplace.compile("a.c", SearchOpts(regex = false))
        assertEquals(emptyList<Pair<Int, String>>(), ProjectReplace.matchLines("abc\n", re, 60))
        assertEquals(listOf(1 to "a.c"), ProjectReplace.matchLines("a.c\n", re, 60))
    }
}
