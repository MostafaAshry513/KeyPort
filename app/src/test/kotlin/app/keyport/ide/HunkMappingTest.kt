package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * R11a: the map from a drawn change block to the hunk `git add` numbers.
 *
 * [GitPatch.hunkIndexForNewLine] answers "which hunk of a `git diff -U0` is this line of the new file in", and
 * every wrong answer stages a change the reader was not looking at. So each edge of a hunk's range is a case
 * here rather than a sample: a line on the hunk's first new line, one on its last, one in the gap between two
 * hunks, one above the first hunk, an empty list, a hunk at the top of a new file, a hunk at the end, two hunks
 * that touch, and a deletion-only hunk, which has no new lines of its own and anchors on the line its text sat
 * after.
 *
 * Every case runs twice: through the map, which has to answer as documented, and through the stub the feature
 * replaced (`hunks.indices.firstOrNull()`, which ignored the line and answered the first hunk), which must NOT
 * answer the same way - a case that cannot go red on the stub is not a case. Two of them are accidentally right
 * under the stub (the first hunk's own first line, and the empty list), and they are named as such at the end so
 * nobody counts them as evidence for the map.
 */
class HunkMappingTest {

    /** The map under test, called the way the app calls it: hunks from `git diff -U0`, a 1-based new-file line. */
    private fun map(hunks: List<GitHunk>, newLine: Int): Int? = GitPatch.hunkIndexForNewLine(hunks, newLine)

    /** The stub R11a replaced: the line is ignored and every answer is the first hunk. */
    private fun stub(hunks: List<GitHunk>): Int? = hunks.indices.firstOrNull()

    /**
     * Two changes twelve lines apart, as `git diff -U0` writes them: one line each, at new lines 5 and 20. Parsed
     * from real diff text rather than built by hand, so the map is tested against the numbers the parser actually
     * produces, which is where a line-number bug would live.
     */
    private fun twoHunks() = GitParse.parseHunks(
        """
        @@ -5 +5 @@
        -line 5
        +line 5 CHANGED
        @@ -20 +20 @@
        -line 20
        +line 20 CHANGED
        """.trimIndent()
    )

    /** A hunk that changes two lines, for the last-line edge: new lines 10 and 11. */
    private fun twoLineHunk() = GitParse.parseHunks(
        """
        @@ -10,2 +10,2 @@
        -line 10
        -line 11
        +line 10 CHANGED
        +line 11 CHANGED
        """.trimIndent()
    )

    /** A file with no context above its first change: git writes the hunk as `-0,0 +1,n`, i.e. from new line 1. */
    private fun newFileHunks() = GitParse.parseHunks(
        """
        @@ -0,0 +1,3 @@
        +one
        +two
        +three
        """.trimIndent()
    )

    /** A change at the end of a 40-line file: new lines 39 and 40, and nothing after them. */
    private fun endOfFileHunks() = GitParse.parseHunks(
        """
        @@ -38,2 +39,2 @@
        -line 39
        -line 40
        +line 39 CHANGED
        +line 40 CHANGED
        """.trimIndent()
    )

    /** A hunk that only deletes: `-5,2 +4,0` removes old lines 5 and 6, which sat after new line 4. */
    private fun deletionOnlyHunks() = GitParse.parseHunks(
        """
        @@ -5,2 +4,0 @@
        -line 5
        -line 6
        """.trimIndent()
    )

    // ---- the edges, each one a case ---------------------------------------------------------------------------

    /** The line a hunk starts on belongs to it, and it is the first hunk. */
    @Test fun theFirstNewLineOfAHunkMapsToThatHunk() {
        val hs = twoHunks()
        assertEquals("the fixture has to be two hunks or this proves nothing", 2, hs.size)
        assertEquals(0, map(hs, 5))
        assertEquals("and the second hunk's own first line is the second hunk", 1, map(hs, 20))
    }

    /** The line a hunk ends on belongs to it, and the line after it does not. */
    @Test fun theLastNewLineOfAHunkMapsToItAndTheNextLineDoesNot() {
        val hs = twoLineHunk()
        assertEquals(0, map(hs, 10))
        assertEquals("the last new line of the hunk", 0, map(hs, 11))
        assertNull("the line after the hunk is outside it", map(hs, 12))
    }

    /** A line between two hunks belongs to neither: the caller has to stage nothing rather than the nearest hunk. */
    @Test fun aLineInTheGapBetweenTwoHunksMapsToNothing() {
        val hs = twoHunks()
        for (line in 6..19) assertNull("line $line sits between the two hunks", map(hs, line))
    }

    /** Above the first hunk is still outside every hunk, which is where the stub answers 0 and stages the wrong one. */
    @Test fun aLineAboveTheFirstHunkMapsToNothing() {
        val hs = twoHunks()
        for (line in 1..4) assertNull("line $line sits above the first hunk", map(hs, line))
    }

    /** No hunks at all: there is no index to answer, and 0 would point at nothing. */
    @Test fun anEmptyHunkListMapsToNothing() {
        assertNull(map(emptyList(), 1))
        assertNull(map(emptyList(), 40))
    }

    /** A hunk at the top of a new file has no context above it, and starts at new line 1. */
    @Test fun aHunkAtTheTopOfANewFileMapsFromLineOne() {
        val hs = newFileHunks()
        assertEquals(1, hs.size)
        assertEquals("new line 1", 0, map(hs, 1))
        assertEquals("the last line the hunk adds", 0, map(hs, 3))
        assertNull("the file has three lines, so line 4 is outside the hunk", map(hs, 4))
    }

    /** A hunk at the end of the file covers its last lines and stops there. */
    @Test fun aHunkAtTheEndOfTheFileMapsItsLastLines() {
        val hs = endOfFileHunks()
        assertEquals(0, map(hs, 39))
        assertEquals("the file's last line", 0, map(hs, 40))
        assertNull("there is no line 41", map(hs, 41))
    }

    /** Two hunks whose ranges touch: the boundary line belongs to the first, and the next line to the second. */
    @Test fun twoHunksThatTouchKeepTheirOwnLines() {
        val hs = listOf(GitHunk(newStart = 5, newCount = 2, oldCount = 2), GitHunk(newStart = 7, newCount = 2, oldCount = 2))
        assertEquals(0, map(hs, 5))
        assertEquals("the first hunk's last line", 0, map(hs, 6))
        assertEquals("the second hunk's first line, which is the line after it", 1, map(hs, 7))
        assertEquals(1, map(hs, 8))
        assertNull("the line before both hunks", map(hs, 4))
        assertNull("the line after both hunks", map(hs, 9))
    }

    /** A hunk that only deletes has no new lines: it matches the line its text sat after, and no other. */
    @Test fun aDeletionOnlyHunkMapsTheLineItSatAfter() {
        val hs = deletionOnlyHunks()
        assertEquals("the parser anchors a deletion on the line after which the text sat", 1, hs.size)
        assertEquals(5, hs[0].newStart)
        assertEquals(0, hs[0].newCount)
        assertEquals(0, map(hs, 5))
        assertNull("the line before the deletion is not it", map(hs, 4))
        assertNull("and neither is the line after", map(hs, 6))
    }

    /** The same, at the top of the file: a deletion of the first lines anchors on new line 1. */
    @Test fun aDeletionOnlyHunkAtTheTopOfTheFileMapsLineOne() {
        val hs = GitParse.parseHunks(
            """
            @@ -1,2 +0,0 @@
            -line 1
            -line 2
            """.trimIndent()
        )
        assertEquals(1, hs.size)
        assertEquals(0, map(hs, 1))
        assertNull("the file's next line is not the deletion's anchor", map(hs, 2))
    }

    // ---- the control: the same cases against the stub ----------------------------------------------------------

    /**
     * The stub has to get every discriminating case wrong. This is the control the whole class rests on: if the
     * stub answered any of these the way the map does, that case could not have caught the bug it describes.
     */
    @Test fun theStubMapAnswersEveryDiscriminatingCaseDifferently() {
        val two = twoHunks()
        val lines = twoLineHunk()
        val top = newFileHunks()
        val end = endOfFileHunks()
        val del = deletionOnlyHunks()
        val touch = listOf(GitHunk(5, 2, 2), GitHunk(7, 2, 2))
        val cases = listOf(
            Triple("the second hunk's own first line", two, 20),
            Triple("a line in the gap", two, 12),
            Triple("a line above the first hunk", two, 1),
            Triple("the line after a two-line hunk", lines, 12),
            Triple("the line after a new-file hunk", top, 4),
            Triple("the line after the last hunk", end, 41),
            Triple("the second of two touching hunks", touch, 7),
            Triple("the line before a deletion-only hunk", del, 4),
            Triple("the line after a deletion-only hunk", del, 6),
        )
        for ((name, hs, line) in cases) {
            val real = map(hs, line)
            val wrong = stub(hs)
            assertEquals("$name: the stub has to answer 0 whatever the line is, or this case cannot catch it", 0, wrong)
            assertEquals("$name: the map and the stub must disagree, or the case proves nothing", true, real != wrong)
        }
    }

    /**
     * And the two cases the stub is accidentally right about, stated so nobody reads them as evidence for the map:
     * the first hunk's own first line, and an empty list. They belong here as coverage of the edges, not as proof
     * that the map is doing anything.
     */
    @Test fun theStubIsAccidentallyRightOnTwoCasesAndTheyAreNotEvidenceForTheMap() {
        assertEquals("the first hunk's first line: 0 either way", 0, map(twoHunks(), 5))
        assertEquals("the first hunk's first line: 0 either way", 0, stub(twoHunks()))
        assertNull(map(emptyList(), 1))
        assertNull("no hunks: nothing to answer either way", stub(emptyList()))
    }
}
