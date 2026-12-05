package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The big-file viewer laid each line out at a fixed 16.dp and sized its window from a fixed 56.dp header
 * allowance. A dp row ignores the system font scale, so at 1.3 the text grows past its row and the last line is
 * clipped, which is the defect the diff pane just came out of. The row has to come from sp and be a whole number
 * of pixels, and the window has to be the list height divided by that row height.
 */
class BigViewerRowHeightTest {
    private fun src() = File("src/main/kotlin/app/keyport/ide/BigViewer.kt").readText()

    @Test fun theRowHeightFollowsTheFontScaleAndTheWindowIsWholePixels() {
        val s = src()
        assertTrue("a fixed dp row height ignores the font scale and clips the last line",
            !Regex("""val lineH = 16\.dp""").containsMatchIn(s))
        assertTrue("the row height has to be derived from sp so it grows with the font scale",
            Regex("""val lineH = with\(density\) \{ 16\.sp\.toDp\(\) \}""").containsMatchIn(s))
        assertTrue("the row height has to be a whole number of pixels, or the rows stack past the list edge",
            Regex("""val rowPx = with\(density\) \{ lineH\.toPx\(\) \}\.toInt\(\)\.coerceAtLeast\(1\)""").containsMatchIn(s))
        assertTrue("the window must be the list pixels divided by the whole-pixel row height",
            Regex("""maxOf\(5, listPx / rowPx\)""").containsMatchIn(s))
        assertTrue("every line must be laid out at that same whole-pixel height",
            Regex("""\.height\(rowH\)""").containsMatchIn(s))
    }
}
