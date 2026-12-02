package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class LineDiffTest {
    private fun d(a: String, b: String) = LineDiff.hunks(a.split("\n"), b.split("\n"))

    @Test fun identicalHasNoHunks() = assertTrue(d("a\nb\nc", "a\nb\nc").isEmpty())

    @Test fun addedLine() {
        val h = d("a\nc", "a\nb\nc")
        assertEquals(listOf(GitHunk(2, 1, 0)), h)
        assertEquals('a', h[0].kind)
    }

    @Test fun changedLine() {
        val h = d("a\nb\nc", "a\nB\nc")
        assertEquals(listOf(GitHunk(2, 1, 1)), h)
        assertEquals('c', h[0].kind)
    }

    @Test fun deletedLineMarksTheLineThatFollows() {
        val h = d("a\nb\nc", "a\nc")
        assertEquals(listOf(GitHunk(2, 0, 1)), h)
        assertEquals('d', h[0].kind)
    }

    @Test fun deletedAtTheEnd() = assertEquals(listOf(GitHunk(3, 0, 1)), d("a\nb\nc", "a\nb"))

    @Test fun twoSeparateHunks() {
        val h = d("a\nb\nc\nd\ne", "a\nB\nc\nd\nE\nF")
        assertEquals(listOf(GitHunk(2, 1, 1), GitHunk(5, 2, 1)), h)
    }

    @Test fun matchesGitParseOnTheSameEdit() {
        // git diff -U0 for: b -> B (line 2 of 3) prints "@@ -2 +2 @@"
        assertEquals(GitParse.parseHunks("@@ -2 +2 @@\n-b\n+B"), d("a\nb\nc", "a\nB\nc"))
        // and for a deletion of old line 2: "@@ -2 +1,0 @@" (new side counts after line 1): GitParse shifts to 2
        assertEquals(GitParse.parseHunks("@@ -2 +1,0 @@\n-b"), d("a\nb\nc", "a\nc"))
    }

    @Test fun emptyBaseMakesEveryLineAdded() {
        val h = LineDiff.hunks(emptyList(), listOf("x", "y"))
        assertEquals(listOf(GitHunk(1, 2, 0)), h)
    }

    @Test fun hugeInputsFallBackToOneHunk() {
        val a = (1..3000).map { "a$it" }
        val b = (1..3000).map { "b$it" }
        val h = LineDiff.hunks(a, b)
        assertEquals(1, h.size)
        assertEquals(3000, h[0].newCount)
    }

    @Test fun crlfBaseAgainstLfBufferHasNoHunks() {
        assertTrue(LineDiff.hunks(GitBaseText.lines("a\r\nb\r\nc"), GitBaseText.lines("a\nb\nc")).isEmpty())
    }

    @Test fun crlfBaseWithOneChange() {
        assertEquals(listOf(GitHunk(2, 1, 1)), LineDiff.hunks(GitBaseText.lines("a\r\nb\r\nc"), GitBaseText.lines("a\nB\nc")))
    }

    @Test fun firstLineThatLooksLikeAnErrorIsJustText() {
        assertTrue(LineDiff.hunks(GitBaseText.lines("error: x\nb"), GitBaseText.lines("error: x\nb")).isEmpty())
    }
}
