package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Line-level staging: the content the index should hold after only the marked lines are staged.
 *
 * Every case states the exact bytes, because "something was staged" is satisfied by staging the wrong lines. The two
 * cases that hold the whole rule together are the first two: marking nothing returns the index text byte for byte, and
 * marking every line returns the buffer byte for byte - so no implementation that quietly rewrites a line can pass both.
 */
class GitStageTest {
    private val none = emptySet<Int>()

    @Test fun markingNothingKeepsTheIndex() {
        assertEquals("a\nb\nc\n", GitStage.stagedContent("a\nb\nc\n", "a\nB\nc\n", none, none))
    }

    @Test fun markingEveryLineIsTheBuffer() {
        assertEquals("a\nB\nc\n", GitStage.stagedContent("a\nb\nc\n", "a\nB\nc\n", setOf(2), setOf(2)))
    }

    @Test fun oneAddedLineOfThree() {
        assertEquals("a\ny\n", GitStage.stagedContent("a\n", "a\nx\ny\nz\n", setOf(3), none))
    }

    @Test fun oneRemovedLineOfTwo() {
        assertEquals("a\nb\nd\n", GitStage.stagedContent("a\nb\nc\nd\n", "a\nd\n", none, setOf(3)))
    }

    @Test fun crlfStaysCrlf() {
        assertEquals("a\r\nB\r\n", GitStage.stagedContent("a\r\nb\r\n", "a\r\nB\r\n", setOf(2), setOf(2)))
    }

    @Test fun aFileWithNoFinalNewlineKeepsHavingNone() {
        assertEquals("a\nB", GitStage.stagedContent("a\nb", "a\nB", setOf(2), setOf(2)))
    }

    @Test fun aPathGitHasNeverSeenStagesOnlyTheMarkedLines() {
        assertEquals("y\n", GitStage.stagedContent("", "x\ny\n", setOf(2), none))
    }

    @Test fun onlyTheMarkedBlockMoves() {
        // Two blocks; the second one is not marked and its line 5 must still be there in the staged content.
        assertEquals("1\n2\nX\n3\n4\n5\n", GitStage.stagedContent("1\n2\n3\n4\n5\n", "1\nX\n3\n4\nY\n", setOf(2), none))
    }

    @Test fun aMarkForALineTheDiffDoesNotHaveChangesNothing() {
        assertEquals("a\nb\nc\n", GitStage.stagedContent("a\nb\nc\n", "a\nB\nc\n", setOf(99), setOf(99)))
    }

    @Test fun anUnchangedFileIsUntouched() {
        assertEquals("a\nb\n", GitStage.stagedContent("a\nb\n", "a\nb\n", setOf(1), none))
    }

    @Test fun aFinalNewlineOnlyChangeHasNoLineToMark() {
        assertEquals("a\nb", GitStage.stagedContent("a\nb", "a\nb\n", setOf(2), none))
    }

    @Test fun everyLineRemovedAndMarkedGivesAnEmptyFile() {
        assertEquals("", GitStage.stagedContent("a\nb\n", "", none, setOf(1, 2)))
    }

    @Test fun anAddedLineAboveLineOne() {
        assertEquals("new\na\nb\n", GitStage.stagedContent("a\nb\n", "new\na\nb\n", setOf(1), none))
    }
}
