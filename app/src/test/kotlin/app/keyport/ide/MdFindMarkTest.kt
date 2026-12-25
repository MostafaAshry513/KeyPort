package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** Where the matches are, so the pane can draw them and not only count them. */
class MdFindMarkTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    @Test fun everyOccurrenceInOrder() {
        assertEquals(listOf(0..0, 5..5, 7..7), MdFind.mark("code c c", "c"))
        assertEquals(listOf(0..1, 2..3, 4..5), MdFind.mark("ababab", "ab"))
    }

    @Test fun caseIsIgnoredLikeTheCount() {
        assertEquals(listOf(0..1, 5..6), MdFind.mark("Code code", "co"))
    }

    @Test fun runsDoNotOverlap() {
        assertEquals(listOf(0..1), MdFind.mark("aaa", "aa"))
    }

    @Test fun nothingToMark() {
        assertEquals(emptyList<IntRange>(), MdFind.mark("abc", ""))
        assertEquals(emptyList<IntRange>(), MdFind.mark("abc", "zzz"))
        assertEquals(emptyMap<Int, List<IntRange>>(), MdFind.markAll(items("# H\n"), ""))
    }

    @Test fun markAllAgreesWithTheCount() {
        // the same fixture the find row uses: "c" is in two items, six times
        val it = items("# Heading\n- item one\n\n    code line\n\n| c1 | c2 | c3 | c4 | c5 |\n| --- | --- | --- | --- | --- |\n| w1 | w2 | w3 | w4 | w5 |\n")
        val marks = MdFind.markAll(it, "c")
        assertEquals("the same two items the count finds", MdFind.matches(it, "c").toSet(), marks.keys)
        assertEquals("six runs across those two items", 6, marks.values.sumOf { r -> r.size })
    }
}
