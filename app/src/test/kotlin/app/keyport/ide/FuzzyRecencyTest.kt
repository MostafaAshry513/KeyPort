package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A TIE IN QUICK OPEN IS BROKEN BY RECENCY, NOT BY PATH LENGTH.
 *
 * Two files with the same name in different folders match the same query equally well, and before this the shorter path won - which
 * is not the file the reader was in a minute ago. Only a genuine tie is affected: the score still decides first.
 */
class FuzzyRecencyTest {
    @Test fun anEqualScoreGoesToTheFileOpenedMoreRecently() {
        val paths = listOf("b/app.py", "a/deep/very/app.py")
        // Both match "app.py" with the same score; without recency the shorter path wins.
        val plain = FuzzySearch.filter("app.py", paths, 8)
        assertEquals("b/app.py", plain.first().text)
        // With "a/deep/very/app.py" opened most recently, that is the row on top.
        val withRecent = FuzzySearch.filter("app.py", paths, 8, listOf("a/deep/very/app.py", "b/app.py"))
        assertEquals("a/deep/very/app.py", withRecent.first().text)
    }

    @Test fun scoreStillDecidesBeforeRecency() {
        // A poorer match stays below a better one even when it is the recent file: recency only breaks ties.
        val paths = listOf("app.py", "zzz/playground/apx.py")
        val r = FuzzySearch.filter("app.py", paths, 8, listOf("zzz/playground/apx.py"))
        assertEquals("app.py", r.first().text)
    }

    @Test fun candidatesOutsideTheRecentListKeepTheirOldOrder() {
        val paths = listOf("x/one.py", "y/two.py")
        val a = FuzzySearch.filter("py", paths, 8)
        val b = FuzzySearch.filter("py", paths, 8, emptyList())
        assertEquals(a.map { it.text }, b.map { it.text })
    }

    @Test fun thePalettePassesTheRecentFilesIn() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("FuzzySearch.filter(query, filePaths, 8, recentPathsIn(ws))"))
    }
}
