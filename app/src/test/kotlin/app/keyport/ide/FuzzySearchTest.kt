package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Pins what quick-open promises: non-Latin names match, case folds in Greek and Cyrillic,
 * an exact name ranks first, and odd input (emoji, a character whose lowercase changes
 * length, an empty query) never throws.
 */
class FuzzySearchTest {
    private val arFile = "/p/\u0645\u0634\u0631\u0648\u0639/\u062a\u0642\u0631\u064a\u0631.py"

    @Test
    fun arabicQueryMatchesArabicPath() {
        assertNotNull(FuzzySearch.match("\u062a\u0642\u0631\u064a\u0631", arFile))
        assertNotNull(FuzzySearch.match("\u062a\u0631", arFile))
        assertNull(FuzzySearch.match("\u0643\u0644\u0627\u0633", arFile))
    }

    @Test
    fun greekAndCyrillicFoldCase() {
        assertNotNull(FuzzySearch.match("\u03b1\u03bb\u03c6\u03b1", "src/\u0391\u03bb\u03c6\u03b1.kt"))
        assertNotNull(FuzzySearch.match("\u0444\u0443\u043d", "src/\u0424\u0443\u043d\u043a\u0446\u0438\u044f.py"))
    }

    @Test
    fun positionsPointAtTheMatchedCharacters() {
        val m = FuzzySearch.match("\u062a\u0631", arFile)!!
        assertEquals(2, m.second.size)
        for (p in m.second) assertTrue(arFile[p] == '\u062a' || arFile[p] == '\u0631')
    }

    @Test
    fun exactNameRanksFirst() {
        val c = listOf("a/main.kt", "a/domain.kt", "main.kt", "x/y/main.kt.bak")
        assertEquals("main.kt", FuzzySearch.filter("main.kt", c, 10).first().text)
        assertEquals("Foo.kt", FuzzySearch.filter("foo.kt", listOf("a/Foo.kt", "Foo.kt", "a/b/c/food.kt"), 10).first().text)
        val ar = listOf("/p/other.py", arFile, "/p/\u062a\u0642\u0631\u064a\u0631.txt")
        assertEquals(arFile, FuzzySearch.filter(arFile, ar, 10).first().text)
    }

    @Test
    fun filterRespectsLimitAndEmptyQuery() {
        val c = listOf("a", "b", "c")
        assertEquals(2, FuzzySearch.filter("", c, 2).size)
        assertEquals(0, FuzzySearch.filter("a", c, 0).size)
        assertEquals(1, FuzzySearch.filter("a", c, 5).size)
    }

    @Test
    fun oddInputDoesNotThrow() {
        FuzzySearch.match("a\uD83D\uDE00", "x/a\uD83D\uDE00.txt")
        FuzzySearch.match("i", "\u0130stanbul.txt")
        FuzzySearch.match("\u0130", "i.txt")
        assertNull(FuzzySearch.match("abcdef", "abc"))
        assertEquals(0, FuzzySearch.match("  ", "abc")!!.first)
    }

    @Test
    fun backslashPathsGetTheFileNameBoost() {
        val c = listOf("a\\b\\domain.kt", "a\\b\\main.kt")
        assertEquals("a\\b\\main.kt", FuzzySearch.filter("main.kt", c, 10).first().text)
        assertEquals(listOf(4, 5, 6, 7, 8, 9, 10), FuzzySearch.match("main.kt", c[1])!!.second)
    }

    @Test
    fun surrogatePairPositionsCoverBothHalves() {
        val cand = "x/\uD83D\uDE00ab.txt"
        val pos = FuzzySearch.match("\uD83D\uDE00a", cand)!!.second
        assertEquals(listOf(2, 3, 4), pos)
    }
}
